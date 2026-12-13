class_name XRayLayer
extends Node2D
## Raio-X da IA (ferramenta de desenvolvimento): ordem e motivo de cada exército, objetivos dos
## teatros (compartilhados entre aliados), linhas de suprimento e controle das ocupações.

var zoom_level := 1.0
var _font: Font


func _ready() -> void:
	_font = ThemeDB.fallback_font
	z_index = 5


func _process(_dt: float) -> void:
	if visible and Engine.get_process_frames() % 15 == 0:
		var mv := get_parent() as MapView
		if mv != null:
			zoom_level = mv.zoom_level
		queue_redraw()


func _arrow(a: Vector2, b: Vector2, col: Color, w: float) -> void:
	draw_line(a, b, col, w)
	var d := (b - a).normalized()
	var n := Vector2(-d.y, d.x)
	var s := w * 4.0
	draw_colored_polygon(PackedVector2Array([b, b - d * s + n * s * 0.6, b - d * s - n * s * 0.6]), col)


func _text(pos: Vector2, text: String, col: Color) -> void:
	var z := maxf(zoom_level, 0.05)
	draw_set_transform(pos, 0.0, Vector2(1.0 / z, 1.0 / z))
	draw_string_outline(_font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0, 0, 0, 0.9))
	draw_string(_font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw() -> void:
	if not Game.loaded:
		return
	var z := maxf(zoom_level, 0.05)
	var view: Rect2 = get_canvas_transform().affine_inverse() * get_viewport_rect()
	var srcs := {}
	for id in Game.armies.keys():
		var a: Army = Game.armies[id]
		var from: Vector2 = Game.provinces[a.province_id].center
		var col: Color = Game.countries[a.owner_id].color.lightened(0.3)
		if a.is_moving():
			_arrow(from, Game.provinces[a.path.back()].center, col, 2.0 / z)
		# só quem está em guerra ou marchando: o resto polui a tela
		if not view.has_point(from) or z < 1.0 or (not a.is_moving() and Game.wars_of(a.owner_id).is_empty()):
			continue
		if not srcs.has(a.owner_id):
			srcs[a.owner_id] = Game._supply_sources(a.owner_id)
		var route: Array = Game._supply_route(a.province_id, a.owner_id, srcs[a.owner_id])
		if int(route[1]) >= 0 and int(route[1]) != a.province_id:
			draw_dashed_line(Game.provinces[int(route[1])].center, from, Color(0.4, 0.9, 1.0, 0.6), 1.4 / z, 6.0 / z)
		_text(from + Vector2(20.0, 16.0) / z, "#%d M%d S%d %s · %s" % [a.id, a.morale, a.supply, WarRules.TRAITS[WarRules.trait_of(a)], str(Game.ai_notes.get(a.id, "-"))], col)
	for cid in Game.ai_theaters.keys():
		for t in Game.ai_theaters[cid]:
			var obj: int = int(t["objective"])
			if obj >= 0 and view.has_point(Game.provinces[obj].center):
				var c: Color = Game.countries[int(cid)].color.lightened(0.3)
				draw_arc(Game.provinces[obj].center, 18.0 / z, 0, TAU, 24, c, 2.5 / z)
				_text(Game.provinces[obj].center + Vector2(20.0, -10.0) / z, "%s: %s p%d" % [Game.countries[int(cid)].tag, str(t["plan"]), int(t["priority"])], c)
	for pid in WarRules.occupied_ids(Game):
		var p: Province = Game.provinces[pid]
		if view.has_point(p.center) and z >= 1.0:
			_text(p.center + Vector2(-14.0, 30.0) / z, "ocup. %d%%" % p.occ, Color(1, 0.85, 0.4))
