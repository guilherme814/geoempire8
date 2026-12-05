class_name DiplomacyHub
extends VBoxContainer
## Central de Relações Exteriores (G4): resumo + diretório de países (filtros, rolagem própria) +
## ficha do país com abas Visão geral / Ações / Guerra e paz. Camada de apresentação: lê DiplomacyData
## (→ Game) e envia os comandos de sempre por Game.submit_command.

var target := -1

var _summary: HBoxContainer
var _filters: SegmentedTabs
var _dir_box: VBoxContainer
var _detail: VBoxContainer
var _tabs: SegmentedTabs
var _tab_content: VBoxContainer
var _built := false


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary = HBoxContainer.new()
	_summary.add_theme_constant_override("separation", 10)
	add_child(_summary)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 12)
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(cols)
	# diretório (esquerda)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(320, 0)
	left.add_theme_constant_override("separation", 6)
	cols.add_child(left)
	_filters = SegmentedTabs.new().setup(["Todos", "Aliados", "Guerra", "Tratados"])
	_filters.selected.connect(func(_i: int): refresh())
	left.add_child(_filters)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(0, _list_h())
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(sc)
	_dir_box = VBoxContainer.new()
	_dir_box.add_theme_constant_override("separation", 4)
	_dir_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_dir_box)
	# ficha (direita)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	cols.add_child(right)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 6)
	right.add_child(_detail)
	_tabs = SegmentedTabs.new().setup(["Visão geral", "Ações", "Guerra e paz"])
	_tabs.selected.connect(func(_i: int): refresh())
	right.add_child(_tabs)
	var sc2 := ScrollContainer.new()
	sc2.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc2.custom_minimum_size = Vector2(0, _list_h() - 70.0)
	sc2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(sc2)
	_tab_content = VBoxContainer.new()
	_tab_content.add_theme_constant_override("separation", 8)
	_tab_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc2.add_child(_tab_content)
	_built = true


func _list_h() -> float:
	return clampf(get_viewport().get_visible_rect().size.y - 330.0, 220.0, 460.0)


static func status_color(kind: String) -> Color:
	match kind:
		"war":
			return UIKit.NEG
		"vassal", "overlord":
			return UIKit.GOLD_BRIGHT
		"vassal_of":
			return UIKit.GOLD
		"ally":
			return UIKit.POS
		"embargo":
			return UIKit.WARN
		"truce":
			return UIKit.TEXT_DIM
	return UIKit.TEXT


func refresh() -> void:
	if not _built or not Game.loaded:
		return
	var me: int = Game.player_country
	var sm := DiplomacyData.summary(Game, me)
	UIKit.clear(_summary)
	_summary.add_child(StatusCard.stat("%d" % int(sm["allies"]), "aliado(s)", UIKit.POS if int(sm["allies"]) > 0 else UIKit.TEXT))
	_summary.add_child(StatusCard.stat("%d" % int(sm["vassals"]), "vassalo(s)"))
	_summary.add_child(StatusCard.stat("%d" % int(sm["wars"]), "guerra(s)", UIKit.NEG if int(sm["wars"]) > 0 else UIKit.TEXT))
	_summary.add_child(StatusCard.stat("%d" % int(sm["treaties"]), "tratado(s)"))
	_summary.add_child(StatusCard.stat("%d" % int(sm["embargoes"]), "embargo(s)"))
	_summary.add_child(StatusCard.stat("%d" % int(sm["infamy"]), "sua infâmia", UIKit.NEG if int(sm["infamy"]) >= Game.INFAMY_BAD else UIKit.TEXT))
	if int(sm["overlord"]) >= 0:
		_summary.add_child(StatusCard.stat("%d%%" % Game.VASSAL_TRIBUTE_PCT, "tributo a %s" % Game.countries[int(sm["overlord"])].name, UIKit.WARN))
	# diretório
	var rows := DiplomacyData.directory(Game, me, _filters.current)
	UIKit.clear(_dir_box)
	if target < 0 or target == me or not Game.countries[target].is_alive():
		var all := DiplomacyData.directory(Game, me, 0)
		target = int(all[0]["id"]) if not all.is_empty() else -1
	if rows.is_empty():
		_dir_box.add_child(StatusCard.note("Nenhum país neste filtro."))
	for r in rows:
		var tid: int = int(r["id"])
		var st: Dictionary = r["status"]
		var b := Button.new()
		b.flat = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 44)
		b.clip_text = true
		b.text = "%s%s — %s (%+d)" % ["▶ " if tid == target else "", str(r["name"]), str(st["text"]), int(r["op"])]
		b.add_theme_font_size_override("font_size", 16)
		b.add_theme_color_override("font_color", UIKit.GOLD_BRIGHT if tid == target else status_color(str(st["kind"])))
		b.pressed.connect(func():
			target = tid
			refresh())
		_dir_box.add_child(b)
	# ficha
	UIKit.clear(_detail)
	UIKit.clear(_tab_content)
	if target < 0:
		return
	var tc: Country = Game.countries[target]
	var st2 := DiplomacyData.status(Game, me, target)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_detail.add_child(head)
	var fl := FlagRect.new()
	fl.custom_minimum_size = Vector2(54, 36)
	fl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fl.set_country(tc.tag, tc.color)
	head.add_child(fl)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(col)
	col.add_child(UIKit.serif_label(tc.name, 22, UIKit.GOLD_BRIGHT))
	col.add_child(UIKit.label(str(st2["text"]), 16, status_color(str(st2["kind"]))))
	var at_war := Game.at_war(me, target)
	_tabs.set_label(2, "Guerra e paz" if at_war else "Guerra")
	match _tabs.current:
		0:
			_overview(me, target)
		1:
			_actions(me, target)
		_:
			_war(me, target, at_war)


func _overview(me: int, t: int) -> void:
	var tc: Country = Game.countries[t]
	var card := StatusCard.card(_tab_content, "Relação bilateral", "flag")
	var op: int = Game.opinion(me, t)
	card.add_child(UIKit.kv_row("Opinião sobre você", "%+d" % op, UIKit.POS if op > 10 else (UIKit.NEG if op < -10 else UIKit.TEXT)))
	var inf: int = tc.infamy
	var inf_state := "pária" if inf >= Game.INFAMY_PARIAH else ("mal visto" if inf >= Game.INFAMY_BAD else "respeitado")
	card.add_child(UIKit.kv_row("Infâmia dele", "%d (%s)" % [inf, inf_state], UIKit.NEG if inf >= Game.INFAMY_BAD else UIKit.TEXT))
	var mil := StatusCard.card(_tab_content, "Poder comparado", "sword")
	mil.add_child(UIKit.kv_row("Províncias", "%d × %d (você)" % [tc.province_ids.size(), Game.countries[me].province_ids.size()]))
	mil.add_child(UIKit.kv_row("Regimentos", "%d × %d (você)" % [Game.regiments_of(t), Game.regiments_of(me)]))
	mil.add_child(UIKit.kv_row("Navios", "%d × %d (você)" % [tc.ships, Game.countries[me].ships]))
	var acc := StatusCard.card(_tab_content, "Acordos vigentes", "scroll")
	var any := false
	for tk in 2:
		if Game.treaty_active(me, t, tk):
			any = true
			acc.add_child(UIKit.kv_row(Game.TREATY_NAMES[tk], "vence em %d dias" % (int(Game.treaties.get(Game._pair(me, t) * 10 + tk, 0)) - Game.tick)))
	if Game.allied(me, t):
		any = true
		acc.add_child(UIKit.label("Aliança militar", 16, UIKit.POS))
	if Game.embargoes.has(me * 1000 + t):
		any = true
		acc.add_child(UIKit.label("Você embargou este país", 16, UIKit.WARN))
	if Game.embargoes.has(t * 1000 + me):
		any = true
		acc.add_child(UIKit.label("Este país embargou você", 16, UIKit.WARN))
	if not any:
		acc.add_child(StatusCard.note("Nenhum acordo vigente."))
	if tc.overlord == me:
		var vc := StatusCard.card(_tab_content, "Vassalagem", "crown")
		var left_days := maxi(0, Game.ANNEX_MIN_DAYS - (Game.tick - tc.overlord_since))
		vc.add_child(UIKit.kv_row("Tributo mensal", Money.fmt(maxi(0, tc.last_income) * Game.VASSAL_TRIBUTE_PCT / 100), UIKit.POS))
		vc.add_child(UIKit.kv_row("Anexação", "pronta" if left_days == 0 else "em %d dias" % left_days))


func _actions(me: int, t: int) -> void:
	for grp in DiplomacyData.action_groups(Game, me, t):
		var card := StatusCard.card(_tab_content, str(grp["title"]))
		for a in grp["actions"]:
			var b := UIKit.button(str(a["label"]), Vector2(0, 46))
			b.disabled = not bool(a["enabled"])
			var cmd: Dictionary = a["cmd"]
			b.pressed.connect(func():
				Game.submit_command(cmd)
				refresh())
			card.add_child(b)
			card.add_child(StatusCard.note(("" if bool(a["enabled"]) else "Indisponível agora · ") + str(a["hint"]), UIKit.TEXT_DIM, 13))


func _war(me: int, t: int, at_war: bool) -> void:
	if not at_war:
		_tab_content.add_child(StatusCard.note("Vocês não estão em guerra."))
		var why := DiplomacyData.war_block_reason(Game, me, t)
		if why != "":
			_tab_content.add_child(StatusCard.note(why, UIKit.WARN))
		return
	var wc := StatusCard.card(_tab_content, "Guerra e paz", "sword")
	var mine_sc: int = Game.war_score(me, t)
	var their_sc: int = Game.war_score(t, me)
	wc.add_child(UIKit.kv_row("Pontuação de guerra (você × eles)", "%d × %d" % [mine_sc, their_sc], UIKit.POS if mine_sc > their_sc else UIKit.NEG))
	if not Game.is_human(t):
		var wl: String = AiDiplomacy.willingness(Game, t, me)
		wc.add_child(UIKit.kv_row("Disposição a negociar", wl.capitalize(), UIKit.POS if wl == "alta" else (UIKit.TEXT if wl == "média" else UIKit.NEG)))
	var left_d: int = Game.WAR_MIN_DAYS - Game.war_days(me, t)
	if left_d > 0:
		wc.add_child(StatusCard.note("Paz possível em %d dias." % left_d))
	for o in DiplomacyData.peace_rows(Game, me, t):
		var need := int(o["need"])
		var b := UIKit.button(str(o["label"]) + ("" if need == 0 else " (≥%d)" % need), Vector2(0, 46))
		b.disabled = not bool(o["ok"])
		var cmd: Dictionary = o["cmd"]
		b.pressed.connect(func():
			Game.submit_command(cmd)
			refresh())
		wc.add_child(b)
	wc.add_child(StatusCard.note("Conquistar províncias, cercar e tomar a capital aumenta a pontuação.", UIKit.TEXT_DIM, 14))
