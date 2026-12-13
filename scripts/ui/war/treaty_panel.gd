class_name TreatyPanel
extends CanvasLayer
## Mesa de paz: o jogador escolhe quais territórios exigir, dentro do orçamento de pontos de guerra.
## Só monta o pedido; quem valida e aplica é o motor (Cmd.cede_peace).

var enemy := -1
var _root: Control
var _list: VBoxContainer
var _total: Label
var _ok: Button
var _picked := {}


func _ready() -> void:
	layer = 72
	var me: int = Game.player_country
	_root = Control.new()
	_root.theme = UIKit.make_theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0.02, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var side := maxf(16.0, (vp.x - 720.0) * 0.5)
	panel.offset_left = side
	panel.offset_right = -side
	panel.offset_top = 24
	panel.offset_bottom = -24
	_root.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)
	col.add_child(UIKit.serif_label("Tratado de paz com %s" % Game.countries[enemy].name, 26, UIKit.GOLD_BRIGHT))
	col.add_child(UIKit.label("Territórios ocupados custam bem menos; reivindicados, metade. Sem ocupação o preço é 2,5x.", 15, UIKit.TEXT_DIM))
	_total = UIKit.label("", 18, UIKit.TEXT)
	col.add_child(_total)
	var sc := TouchScroll.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(sc)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_list)
	for pid in WarRules.cede_auto(Game, me, enemy):
		_picked[int(pid)] = true
	var rows: Array = []
	for pid in Game.countries[enemy].province_ids:
		var p: Province = Game.provinces[int(pid)]
		var held: bool = p.ctrl >= 0 and WarRules.friendly(Game, p.ctrl, me)
		rows.append([0 if held else 1, WarRules.cede_cost(Game, me, enemy, p.id), p.id])
	rows.sort()
	for r in rows.slice(0, 40):
		var p: Province = Game.provinces[int(r[2])]
		var tags: Array[String] = []
		if int(r[0]) == 0:
			tags.append("ocupada %d%%" % p.occ)
		if p.core_owner == me:
			tags.append("reivindicada")
		if Game.countries[enemy].capital == p.id:
			tags.append("capital")
		var cb := CheckButton.new()
		cb.text = "%s — %d pts%s" % [p.name, int(r[1]), ("  (%s)" % ", ".join(PackedStringArray(tags))) if not tags.is_empty() else ""]
		cb.button_pressed = _picked.has(p.id)
		cb.custom_minimum_size = Vector2(0, 46)
		var id: int = p.id
		cb.toggled.connect(func(on: bool):
			if on:
				_picked[id] = true
			else:
				_picked.erase(id)
			_update())
		_list.add_child(cb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	var cancel := UIKit.button("Cancelar", Vector2(0, 54))
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(queue_free)
	row.add_child(cancel)
	_ok = UIKit.button("Assinar tratado", Vector2(0, 54), "PrimaryButton")
	_ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ok.pressed.connect(func():
		var ids: Array = _picked.keys()
		ids.sort()
		Game.submit_command(Cmd.cede_peace(enemy, ids))
		queue_free())
	row.add_child(_ok)
	_update()


func _update() -> void:
	var me: int = Game.player_country
	var sum := 0
	for pid in _picked.keys():
		sum += WarRules.cede_cost(Game, me, enemy, int(pid))
	var budget := WarRules.cede_budget(Game, me, enemy)
	_total.text = "Pontos exigidos: %d de %d  ·  %d território(s)" % [sum, budget, _picked.size()]
	_total.add_theme_color_override("font_color", UIKit.NEG if sum > budget else UIKit.POS)
	var ids: Array = _picked.keys()
	_ok.disabled = not (Game.can_make_peace(me, enemy) and WarRules.cede_valid(Game, me, enemy, ids))
