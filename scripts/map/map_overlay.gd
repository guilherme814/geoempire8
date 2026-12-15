class_name MapOverlay
extends Node2D
## Camada DINÂMICA do mapa (filha de MapView, desenhada por cima): destaque da província
## selecionada, marcadores de exércitos e a rota do exército selecionado.
## Redesenha em eventos de exército, seleção, a cada dia (se houver exércitos) e no zoom.

const MARKER_W := 34.0   # tamanho na TELA, em pixels (convertido pelo zoom)
const MARKER_H := 20.0

var selected_province: int = -1
var selected_army: int = -1
var selected_fleet: int = -1
var zoom_level: float = 1.0
var group_order := false     # marchar leva junto os exércitos vizinhos (planejador de frente)

var _font: Font
var _supply_icons: MultiMeshInstance2D   # alertas de suprimento num único lote de desenho
const LOW_SUPPLY := 55
const FAR_ZOOM := 1.2     # abaixo disto somem setas secundárias e enfeites dos exércitos alheios


func _ready() -> void:
	_font = ThemeDB.fallback_font
	_build_supply_icons()
	Events.province_selected.connect(set_selected_province)
	Events.army_selected.connect(set_selected_army)
	Events.fleet_selected.connect(set_selected_fleet)
	Events.fleet_changed.connect(_on_army_event)
	Events.fleet_removed.connect(_on_army_event)
	Events.day_changed.connect(_on_day_changed)
	Events.army_changed.connect(_on_army_event)
	Events.army_removed.connect(_on_army_event)
	Events.state_loaded.connect(queue_redraw)


func set_selected_province(pid: int) -> void:
	selected_province = pid
	queue_redraw()


func set_selected_army(aid: int) -> void:
	selected_army = aid
	queue_redraw()


func set_selected_fleet(fid: int) -> void:
	selected_fleet = fid
	queue_redraw()


func set_zoom_level(z: float) -> void:
	zoom_level = z
	queue_redraw()


func _on_day_changed(_date: Dictionary) -> void:
	if not Game.armies.is_empty() or not Game.fleets.is_empty():
		queue_redraw()


var _blink := 0.0


## Pulso do ícone de choque: só anima enquanto houver batalha na tela.
func _process(dt: float) -> void:
	_blink += dt
	if _blink < 0.1:
		return
	_blink = 0.0
	for a in Game.armies.values():
		if a.bdays > 0 and _show_owner(a.owner_id):
			queue_redraw()
			return


func _on_army_event(_aid: int) -> void:
	queue_redraw()


## Retorna o id do exército cujo marcador está sob a posição do mundo, ou -1.
func army_at(world_pos: Vector2) -> int:
	var hit := -1
	for m in _layout():
		var r: Rect2 = m["rect"]
		if r.grow(2.0 / maxf(zoom_level, 0.05)).has_point(world_pos):
			hit = int(m["id"])   # o último desenhado fica por cima
	return hit


## Retorna o id da frota cujo marcador está sob a posição do mundo, ou -1.
func fleet_at(world_pos: Vector2) -> int:
	var hit := -1
	for m in _fleet_layout():
		var r: Rect2 = m["rect"]
		if r.grow(3.0 / maxf(zoom_level, 0.05)).has_point(world_pos):
			hit = int(m["id"])
	return hit


func _fleet_layout() -> Array:
	var z := maxf(zoom_level, 0.05)
	var w := MARKER_W / z
	var h := MARKER_H / z
	var by_cell := {}
	var ids: Array = Game.fleets.keys()
	ids.sort()
	for id in ids:
		var f: Fleet = Game.fleets[id]
		if not _show_owner(f.owner_id):
			continue
		if not by_cell.has(f.cell):
			by_cell[f.cell] = []
		by_cell[f.cell].append(f.id)
	var out: Array = []
	for cell in by_cell.keys():
		var list: Array = by_cell[cell]
		var center := Game.cell_center(int(cell))
		for i in list.size():
			var off := (float(i) - float(list.size() - 1) * 0.5) * (w + 2.0 / z)
			out.append({"id": int(list[i]), "rect": Rect2(center + Vector2(off - w * 0.5, -h * 0.5), Vector2(w, h))})
	return out


## Silhueta de navio (F5): casco com convés e canhoneiras, três mastros com velas, galhardete na cor
## do país e esteira de espuma na água.
func _draw_ship_icon(r: Rect2, col: Color, z: float) -> void:
	var u := r.size.x / 34.0
	var base := Vector2(r.position.x + r.size.x * 0.5, r.position.y)
	var wood := Color(0.16, 0.1, 0.06)
	for k in 3:                                                                           # esteira
		draw_arc(base + Vector2((-9.0 + 9.0 * float(k)) * u, 1.5 * u), 4.0 * u, PI * 1.1, PI * 1.9, 6, Color(1, 1, 1, 0.55), 1.0 / z)
	var hull := PackedVector2Array([base + Vector2(-12, -2) * u, base + Vector2(12, -2) * u, base + Vector2(8, -7) * u, base + Vector2(-8, -7) * u, base + Vector2(-13, -8) * u])
	draw_colored_polygon(hull, wood)
	draw_line(base + Vector2(-11, -5) * u, base + Vector2(10, -5) * u, Color(0.85, 0.75, 0.4, 0.8), 0.8 / z)
	for k in 4:
		draw_rect(Rect2(base + Vector2(-8.0 + 4.5 * float(k), -4.5) * u, Vector2(1.6, 1.2) * u), Color(0, 0, 0, 0.8))
	for k in 3:
		var mx: float = (-6.0 + 6.0 * float(k)) * u
		var mh: float = (15.0 if k == 1 else 12.0) * u
		draw_line(base + Vector2(mx, -7.0 * u), base + Vector2(mx, -7.0 * u - mh), wood, 1.2 / z)
		draw_colored_polygon(PackedVector2Array([base + Vector2(mx - 0.5 * u, -7.0 * u - mh + 1.0 * u), base + Vector2(mx - 5.5 * u, -9.0 * u), base + Vector2(mx - 0.5 * u, -9.0 * u)]), Color(0.96, 0.93, 0.82))
		draw_colored_polygon(PackedVector2Array([base + Vector2(mx + 0.5 * u, -7.0 * u - mh + 1.0 * u), base + Vector2(mx + 5.5 * u, -9.0 * u), base + Vector2(mx + 0.5 * u, -9.0 * u)]), Color(0.9, 0.87, 0.76))
	draw_colored_polygon(PackedVector2Array([base + Vector2(0, -22) * u, base + Vector2(6, -21) * u, base + Vector2(0, -19.5) * u]), col.lightened(0.2))     # galhardete


## Triângulo amarelo com "!" gerado em código.
func _build_supply_icons() -> void:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var half := float(y - 2) * 0.55
			if y < 2 or y > 30 or absf(float(x) - 15.5) > half + 0.5:
				continue
			var edge := y > 27 or absf(float(x) - 15.5) > half - 2.5
			var mark := absf(float(x) - 15.5) < 2.0 and ((y >= 11 and y <= 20) or (y >= 23 and y <= 26))
			img.set_pixel(x, y, Color(0.12, 0.08, 0.02) if edge or mark else Color(1.0, 0.78, 0.12))
	var quad := QuadMesh.new()
	quad.size = Vector2(15, 15)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.mesh = quad
	_supply_icons = MultiMeshInstance2D.new()
	_supply_icons.multimesh = mm
	_supply_icons.texture = ImageTexture.create_from_image(img)
	add_child(_supply_icons)


func _update_supply_icons(spots: Array, z: float) -> void:
	var mm := _supply_icons.multimesh
	if mm.instance_count < spots.size():
		mm.instance_count = spots.size() + 16
	mm.visible_instance_count = spots.size()
	for i in spots.size():
		# o quad tem Y para cima: escala negativa em Y deixa a textura em pé
		mm.set_instance_transform_2d(i, Transform2D(Vector2(1.0 / z, 0), Vector2(0, -1.0 / z), spots[i]))


## Cor da ordem de marcha: verde com vantagem, amarelo equilibrado, vermelho arriscado ou sem suprimento.
func _order_color(a: Army) -> Color:
	var dest: int = a.path.back()
	var enemies: Array = Game.wars_of(a.owner_id)
	if a.supply < LOW_SUPPLY:
		return Color(0.92, 0.22, 0.20, 0.92)
	var adv := AiWar.advantage(Game, a, dest, enemies)
	if adv >= 9999:
		return Color(0.98, 0.80, 0.25, 0.85)   # sem resistência no destino
	if adv >= 120:
		return Color(0.18, 0.78, 0.42, 0.92)
	if adv >= 90:
		return Color(0.95, 0.70, 0.14, 0.92)
	return Color(0.92, 0.22, 0.20, 0.92)


## Soldados e bandeira sobre o marcador do exército (F6): 1 a 3 silhuetas conforme o tamanho.
func _draw_army_flair(r: Rect2, col: Color, regs: int, z: float) -> void:
	var u := r.size.x / 34.0
	var top := Vector2(r.position.x + r.size.x * 0.5, r.position.y)
	draw_line(top + Vector2(-8, 0) * u, top + Vector2(-8, -17) * u, Color(0.25, 0.18, 0.1), 1.3 / z)
	draw_colored_polygon(PackedVector2Array([top + Vector2(-8, -17) * u, top + Vector2(1, -15) * u, top + Vector2(-8, -11) * u]), col.lightened(0.15))
	draw_circle(top + Vector2(-8, -17.5) * u, 1.1 * u, Color(0.9, 0.78, 0.3))
	var n: int = 1 if regs < 5 else (2 if regs < 15 else 3)
	for k in n:
		var sx: float = (float(k) * 6.0 - float(n - 1) * 3.0 + 3.0) * u
		draw_circle(top + Vector2(sx, -9.0 * u), 1.6 * u, Color(0.9, 0.75, 0.6))
		draw_rect(Rect2(top + Vector2(sx - 1.6 * u, -7.5 * u), Vector2(3.2, 6.0) * u), col.darkened(0.15))
		draw_line(top + Vector2(sx + 2.2 * u, -1.5 * u), top + Vector2(sx + 2.2 * u, -13.0 * u), Color(0.2, 0.2, 0.22), 0.9 / z)      # fuzil
		draw_line(top + Vector2(sx - 3.5 * u, -1.3 * u), top + Vector2(sx + 3.5 * u, -1.3 * u), Color(0, 0, 0, 0.25), 0.8 / z)


## Texto em pixels de tela, centrado em `pos` (mundo): nítido e do mesmo tamanho em qualquer zoom.
func _draw_screen_text(pos: Vector2, text: String, px: int, col: Color, z: float) -> void:
	draw_set_transform(pos, 0.0, Vector2(1.0 / z, 1.0 / z))
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var at := Vector2(-w * 0.5, float(px) * 0.36)
	draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 4, Color(0, 0, 0, 0.9))
	draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Barra de moral, postura e ícone de choque pulsante no selo do exército.
func _draw_war_badge(a: Army, r: Rect2, z: float) -> void:
	var at_war := not Game.wars_of(a.owner_id).is_empty()
	if not at_war and a.morale >= 100:
		return
	var bar := Rect2(Vector2(r.position.x, r.end.y + 1.5 / z), Vector2(r.size.x, 3.5 / z))
	draw_rect(bar.grow(0.8 / z), Color(0, 0, 0, 0.8))
	var m := clampf(float(a.morale) / 100.0, 0.0, 1.0)
	var col := Color(0.35, 0.85, 0.40) if m >= 0.6 else (Color(0.95, 0.75, 0.20) if m >= 0.3 else Color(0.90, 0.22, 0.16))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * m, bar.size.y)), col)
	if a.posture != WarRules.P_NORMAL and z >= 1.6:
		var tag: String = ["", "»", "▣", "◎", "?"][a.posture]
		_draw_screen_text(Vector2(r.end.x + 8.0 / z, r.get_center().y), tag, 14, Color(1, 0.9, 0.5), z)
	if a.bdays > 0:
		var pulse := 1.0 + 0.25 * sin(float(Time.get_ticks_msec()) * 0.008)
		var c := Vector2(r.get_center().x, r.position.y - 24.0 / z)
		var s := 7.0 * pulse / z
		draw_circle(c, s * 1.35, Color(0.55, 0.05, 0.03, 0.9))
		for dx in [-1.0, 1.0]:
			draw_line(c + Vector2(-s * dx, -s) * 0.75, c + Vector2(s * dx, s) * 0.75, Color(1, 0.93, 0.75), 2.0 / z)


## De longe, só mostra o que importa (seus exércitos/frotas e os de países em guerra com você).
func _show_owner(owner: int) -> bool:
	if zoom_level >= 2.0:
		return true
	return owner == Game.player_country or Game.at_war(Game.player_country, owner)


## Posições dos marcadores: exércitos na mesma província ficam lado a lado.
## Só visual: se o marcador cairia em cima de uma letra do nome curvo do país, desce para baixo dela.
## O mesmo retângulo vale para o desenho e para o toque, então nada fica fora de lugar.
func _clear_of_country_label(center: Vector2, _owner: int, w: float, h: float, z: float) -> Vector2:
	var view := get_parent() as MapView
	if view == null or z > 3.6:
		return center
	for lb in view.country_label_geometry():
		var fs := float(lb["fs"])
		if fs * z < 8.0 or not (lb["box"] as Rect2).grow(maxf(w, h)).has_point(center):
			continue
		var half := minf(fs, float(MapView.LABEL_MAX_PX) / z) * 0.55
		var low := -1.0e9
		for l in lb["letters"]:
			var d: Vector2 = center - (l[1] as Vector2)
			if absf(d.x) < half + w * 0.5 and absf(d.y) < half + h * 0.5:
				low = maxf(low, (l[1] as Vector2).y)
		if low > -1.0e9:
			return Vector2(center.x, low + half + h * 0.5 + 2.0 / z)
	return center


func _layout() -> Array:
	var z := maxf(zoom_level, 0.05)
	var w := MARKER_W / z
	var h := MARKER_H / z
	var by_prov := {}
	for id in Game.armies.keys():
		var a: Army = Game.armies[id]
		if not _show_owner(a.owner_id):
			continue
		if not by_prov.has(a.province_id):
			by_prov[a.province_id] = []
		by_prov[a.province_id].append(a.id)
	var out: Array = []
	for pid in by_prov.keys():
		var ids: Array = by_prov[pid]
		var pv: Province = Game.provinces[int(pid)]
		# Âncoras separadas (PDF, seção 3): o ícone fica acima do polo da província e o nome abaixo,
		# então os dois nunca disputam o mesmo pixel. O deslocamento entra junto com os nomes (zoom ~2).
		var lift := (h * 0.5 + 3.0 / z) * clampf((z - 1.8) / 0.5, 0.0, 1.0)
		var center := _clear_of_country_label(pv.label_pos - Vector2(0.0, lift), pv.owner_id, w, h, z)
		for i in ids.size():
			var off := (float(i) - float(ids.size() - 1) * 0.5) * (w + 2.0 / z)
			var rect := Rect2(center + Vector2(off - w * 0.5, -h * 0.5), Vector2(w, h))
			out.append({"id": int(ids[i]), "rect": rect})
	return out


func _draw() -> void:
	if not Game.loaded:
		return
	var z := maxf(zoom_level, 0.05)

	# Província selecionada
	if selected_province >= 0 and selected_province < Game.provinces.size():
		var sp := Game.provinces[selected_province]
		draw_colored_polygon(sp.shape, Color(1, 1, 1, 0.25))
		var outline: PackedVector2Array = sp.shape.duplicate()
		outline.append(sp.shape[0])
		draw_polyline(outline, Color(1.0, 0.92, 0.35), 3.0 / z)

	# Território conquistado: tom do dono original por baixo e contorno na cor de quem tomou.
	for p in Game.provinces:
		if p.core_owner < 0 or p.owner_id < 0 or p.owner_id == p.core_owner:
			continue
		var oc: Color = Game.countries[p.core_owner].color
		draw_colored_polygon(p.shape, Color(oc.r, oc.g, oc.b, 0.38))
		var ring: PackedVector2Array = p.shape.duplicate()
		ring.append(p.shape[0])
		var nc: Color = Game.countries[p.owner_id].color.lightened(0.45)
		draw_polyline(ring, Color(nc.r, nc.g, nc.b, 0.9), (3.0 if p.owner_id == Game.player_country else 1.8) / z)

	# Cercos em andamento: arco de progresso sobre a província
	for spid in Game.sieges.keys():
		var sp2 := Game.provinces[int(spid)]
		var frac := clampf(float(int(Game.sieges[spid]["days"])) / float(Game.SIEGE_DAYS), 0.0, 1.0)
		draw_arc(sp2.center, 14.0 / z, -PI / 2.0, -PI / 2.0 + TAU * frac, 20, Color(1.0, 0.45, 0.2, 0.95), 3.5 / z, true)

	# Passagens estratégicas (estreitos, cabos)
	for gi in Game.gates.size():
		var g: Dictionary = Game.gates[gi]
		var gp := Vector2(float(g["x"]), float(g["y"]))
		var gctrl := Game.gate_controller(gi)
		var gcol := Color(0.95, 0.85, 0.5, 0.9)
		if gctrl >= 0:
			gcol = Game.countries[gctrl].color.lightened(0.35)
			gcol.a = 0.95
		var gr := 7.0 / z
		draw_arc(gp, gr, 0.0, TAU, 18, gcol, 2.0 / z, true)
		draw_circle(gp, gr * 0.35, gcol)
		if z >= 0.45:
			var gfs := maxi(8, int(12.0 / z))
			draw_string_outline(_font, gp + Vector2(gr + 3.0 / z, 4.0 / z), str(g["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, gfs, 3, Color(0, 0, 0, 0.8))
			draw_string(_font, gp + Vector2(gr + 3.0 / z, 4.0 / z), str(g["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, gfs, Color(0.95, 0.9, 0.7, 0.95))

	# Rota do exército selecionado: linha tracejada com seta e dias restantes
	# Rota da frota selecionada
	var fsel: Fleet = Game.fleets.get(selected_fleet)
	if fsel != null and fsel.is_moving():
		var fpts := PackedVector2Array()
		fpts.append(Game.cell_center(fsel.cell))
		for c in fsel.path:
			fpts.append(Game.cell_center(c))
		draw_polyline(fpts, Color(0.45, 0.85, 1.0, 0.75), 2.0 / z)
		var ftip: Vector2 = fpts[fpts.size() - 1]
		draw_circle(ftip, 5.0 / z, Color(0.45, 0.85, 1.0, 0.95))
		var feta := "%d d" % Game.fleet_eta_days(fsel)
		var fpos := ftip + Vector2(8.0 / z, -8.0 / z)
		draw_string_outline(_font, fpos, feta, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(8, int(13.0 / z)), 3, Color(0, 0, 0, 0.8))
		draw_string(_font, fpos, feta, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(8, int(13.0 / z)), Color(0.85, 0.95, 1))

	# Planejador de frente: setas de avanço dos seus outros exércitos em guerra
	if z >= FAR_ZOOM and not Game.wars_of(Game.player_country).is_empty():
		for a2 in Game.armies.values():
			if a2.owner_id != Game.player_country or not a2.is_moving() or a2.id == selected_army:
				continue
			var from2: Vector2 = Game.provinces[a2.province_id].center
			var to2: Vector2 = Game.provinces[a2.path.back()].center
			var d2 := (to2 - from2).normalized()
			var n2 := Vector2(-d2.y, d2.x) * 6.0 / z
			var col2 := _order_color(a2)
			draw_line(from2, to2 - d2 * 8.0 / z, col2, 3.0 / z, true)
			draw_colored_polygon(PackedVector2Array([to2, to2 - d2 * 12.0 / z + n2, to2 - d2 * 12.0 / z - n2]), col2)

	var sel: Army = Game.armies.get(selected_army)
	if sel != null and sel.is_moving():
		var pts := PackedVector2Array()
		pts.append(Game.provinces[sel.province_id].center)
		for pid in sel.path:
			pts.append(Game.provinces[pid].center)
		var rc := _order_color(sel) if sel.owner_id == Game.player_country else Color(0.55, 0.12, 0.08, 0.95)
		for i in range(pts.size() - 1):
			draw_dashed_line(pts[i], pts[i + 1], rc, 2.5 / z, 7.0 / z)
		var tip: Vector2 = pts[pts.size() - 1]
		var dir: Vector2 = (tip - pts[pts.size() - 2]).normalized()
		var sz := 11.0 / z
		var nrm := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([tip + dir * sz, tip - dir * sz * 0.6 + nrm * sz * 0.7, tip - dir * sz * 0.6 - nrm * sz * 0.7]), rc)
		var eta := "%d d" % Game.eta_days(sel)
		draw_string_outline(_font, tip + Vector2(sz * 0.8, -sz), eta, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(8, int(13.0 / z)), 3, Color(0, 0, 0, 0.8))
		draw_string(_font, tip + Vector2(sz * 0.8, -sz), eta, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(8, int(13.0 / z)), Color(1, 0.95, 0.7))

	# Marcadores
	var hungry: Array = []
	for m in _layout():
		var a: Army = Game.armies[int(m["id"])]
		var r: Rect2 = m["rect"]
		var col := Color(0.5, 0.5, 0.5)
		if a.owner_id >= 0 and a.owner_id < Game.countries.size():
			col = Game.countries[a.owner_id].color
		var is_sel := a.id == selected_army
		var near_view := z >= FAR_ZOOM or a.owner_id == Game.player_country or is_sel
		if near_view:
			_draw_army_flair(r, col, a.regiments, z)
		draw_rect(r.grow(1.5 / z), Color(0.96, 0.93, 0.82))
		Flag.draw(self, r, Game.countries[a.owner_id].tag if a.owner_id >= 0 and a.owner_id < Game.countries.size() else "", col)
		draw_rect(r, Color(1, 1, 0.3) if is_sel else Color(0, 0, 0, 0.85), false, (2.5 if is_sel else 1.2) / z)
		if near_view:
			_draw_screen_text(r.get_center(), str(a.regiments), 15, Color.WHITE, z)
		_draw_war_badge(a, r, z)
		if a.supply < LOW_SUPPLY and not Game.wars_of(a.owner_id).is_empty():
			hungry.append(Vector2(r.position.x - 6.0 / z, r.position.y))
	_update_supply_icons(hungry, z)

	# Frotas
	for m in _fleet_layout():
		var f: Fleet = Game.fleets[int(m["id"])]
		var fr: Rect2 = m["rect"]
		var fcol := Color(0.5, 0.5, 0.5)
		var ftag := ""
		if f.owner_id >= 0 and f.owner_id < Game.countries.size():
			fcol = Game.countries[f.owner_id].color
			ftag = Game.countries[f.owner_id].tag
		_draw_ship_icon(fr, fcol, z)
		draw_rect(fr.grow(1.5 / z), Color(0.96, 0.93, 0.82))
		Flag.draw(self, fr, ftag, fcol)
		var fsel_on := f.id == selected_fleet
		draw_rect(fr, Color(0.3, 0.9, 1) if fsel_on else Color(0, 0, 0, 0.85), false, (2.5 if fsel_on else 1.2) / z)
		_draw_screen_text(fr.get_center(), str(f.ships), 15, Color.WHITE, z)
