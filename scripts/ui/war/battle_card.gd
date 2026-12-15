class_name BattleCard
extends PanelContainer
## Cartão compacto de batalha (no máximo ~24% da altura da tela): efetivo, moral e suprimento dos
## dois lados, o fator que está decidindo o combate e os botões de recuar e reforçar.
## Só lê o estado; as ordens saem como comandos normais de marcha (vale no online).

const BTN_H := 48.0
const GAP := 10
const REINFORCE_MAX := 2
const REINFORCE_HOPS := 6

signal close_pressed

var province: int = -1

var _title: Label
var _factor: Label
var _rows: Array = []        # [nome, barra, detalhe] por lado
var _buttons: HBoxContainer
var _btn_retreat: Button
var _btn_reinforce: Button


func _init() -> void:
	theme_type_variation = "CardPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	add_child(col)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", GAP)
	col.add_child(head)
	_title = UIKit.serif_label("", 17, UIKit.GOLD_BRIGHT)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	head.add_child(_title)
	_factor = UIKit.label("", 14, Color(1.0, 0.86, 0.45))
	head.add_child(_factor)

	var sides := HBoxContainer.new()
	sides.add_theme_constant_override("separation", 14)
	col.add_child(sides)
	for i in 2:
		var side := VBoxContainer.new()
		side.add_theme_constant_override("separation", 1)
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sides.add_child(side)
		var name_lb := UIKit.label("", 14)
		name_lb.clip_text = true
		side.add_child(name_lb)
		var bar := UIKit.bar(0.0, 100.0, Color(0.30, 0.70, 0.35), 9.0)
		side.add_child(bar)
		var info := UIKit.label("", 13, UIKit.TEXT_DIM)
		info.clip_text = true
		side.add_child(info)
		_rows.append([name_lb, bar, info])

	_buttons = HBoxContainer.new()
	_buttons.add_theme_constant_override("separation", GAP)
	col.add_child(_buttons)
	_btn_retreat = UIKit.button("Retirada tática", Vector2(130, BTN_H))
	_btn_retreat.pressed.connect(retreat)
	_btn_reinforce = UIKit.button("Reforçar frente", Vector2(130, BTN_H))
	_btn_reinforce.pressed.connect(reinforce)
	var close := UIKit.button("Província", Vector2(100, BTN_H))
	close.pressed.connect(func(): close_pressed.emit())
	for b in [_btn_retreat, _btn_reinforce, close]:
		(b as Button).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		(b as Button).add_theme_font_size_override("font_size", 15)
		_buttons.add_child(b)


## Exércitos da província separados em [meu lado, outro lado]. Vazio se não há batalha ali.
static func sides_at(g: Node, pid: int) -> Array:
	var here: Array = []
	var ids: Array = g.armies.keys()
	ids.sort()
	for id in ids:
		var a = g.armies[id]
		if a.province_id == pid:
			here.append(a)
	var first = null
	var second = null
	for x in here:
		for y in here:
			if g.at_war(x.owner_id, y.owner_id):
				first = x
				second = y
				break
		if first != null:
			break
	if first == null:
		return []
	var me: int = g.player_country
	if me >= 0 and WarRules.friendly(g, me, second.owner_id):
		var t = first
		first = second
		second = t
	var mine: Array = []
	var theirs: Array = []
	for a in here:
		if g.at_war(a.owner_id, second.owner_id):
			mine.append(a)
		elif g.at_war(a.owner_id, first.owner_id):
			theirs.append(a)
	return [mine, theirs]


## Mostra a batalha de `pid`; devolve false (e se esconde) se não houver combate ali.
func show_battle(pid: int) -> bool:
	province = pid
	var sides: Array = sides_at(Game, pid) if pid >= 0 else []
	if sides.is_empty():
		visible = false
		return false
	var days := 0
	for a in sides[0]:
		days = maxi(days, a.bdays)
	_title.text = "Batalha de %s" % Game.provinces[pid].name
	if days > 0:
		_title.text += " · %s" % WarRules.PHASE_NAMES[days % 3]
	var lead: Array = []
	for i in 2:
		var regs := 0
		var morale := 0
		var supply := 0
		var big = sides[i][0]
		for a in sides[i]:
			regs += a.regiments
			morale += a.morale * a.regiments
			supply += a.supply * a.regiments
			if a.regiments > big.regiments:
				big = a
		lead.append(big)
		morale /= maxi(1, regs)
		supply /= maxi(1, regs)
		(_rows[i][0] as Label).text = "%s · %d reg." % [Game.countries[big.owner_id].name, regs]
		(_rows[i][1] as ProgressBar).value = morale
		var col := Color(0.30, 0.70, 0.35) if morale >= 60 else (Color(0.85, 0.66, 0.18) if morale >= 30 else Color(0.80, 0.22, 0.16))
		(_rows[i][1] as ProgressBar).add_theme_stylebox_override("fill", UIKit.box(col, col.lightened(0.25), 3, 1, 0))
		(_rows[i][2] as Label).text = "Moral %d%% · Suprimento %d%%" % [morale, supply]
	var attacker = lead[1] if WarRules.is_defending(Game, lead[0]) else lead[0]
	var defender = lead[0] if attacker == lead[1] else lead[1]
	_factor.text = WarRules.decisive_factor(Game, attacker, defender)
	var me: int = Game.player_country
	var own := _own_here(pid)
	_btn_retreat.visible = not own.is_empty()
	_btn_reinforce.visible = me >= 0 and (WarRules.friendly(Game, me, lead[0].owner_id))
	visible = true
	return true


func _own_here(pid: int) -> Array:
	var out: Array = []
	for a in Game.armies.values():
		if a.province_id == pid and a.owner_id == Game.player_country:
			out.append(a)
	out.sort_custom(func(x, y): return x.id < y.id)
	return out


func retreat() -> void:
	var by_prov := {}
	for a in Game.armies.values():
		if not by_prov.has(a.province_id):
			by_prov[a.province_id] = []
		by_prov[a.province_id].append(a)
	var sent := 0
	for a in _own_here(province):
		var to := WarRules.retreat_target(Game, a, by_prov)
		if to >= 0:
			Game.submit_command(Cmd.move_army(a.id, to))
			sent += 1
	Events.notice.emit("Retirada ordenada." if sent > 0 else "Sem saída: não há província amiga livre ao lado.")


## Manda até 2 exércitos próprios livres e abastecidos, os mais próximos primeiro.
func reinforce() -> void:
	var cands: Array = []
	for a in Game.armies.values():
		if a.owner_id != Game.player_country or a.province_id == province or a.bdays > 0 or a.supply < AiWar.SUPPLY_RETREAT:
			continue
		if a.is_moving() and a.path.back() == province:
			continue
		var hops := AiWar.path_len(Game, a.province_id, province)
		if hops > 0 and hops <= REINFORCE_HOPS:
			cands.append([hops, a.id])
	cands.sort()
	for i in mini(cands.size(), REINFORCE_MAX):
		Game.submit_command(Cmd.move_army(int(cands[i][1]), province))
	if cands.is_empty():
		Events.notice.emit("Nenhum exército livre e abastecido por perto.")
	else:
		Events.notice.emit("%d exército(s) a caminho para reforçar." % mini(cands.size(), REINFORCE_MAX))
