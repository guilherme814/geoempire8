class_name MapView
extends Node2D
## Camada ESTÁTICA do mapa: malha colorida das províncias (GPU), fronteiras, costas e nomes.
## Só é redesenhada quando algo muda (dono, modo de mapa) ou o zoom muda de "faixa";
## seleção, exércitos e marcações dinâmicas ficam em MapOverlay.
##
## A malha é uma única ArrayMesh (todas as províncias, triangulação feita uma vez em
## Province.from_dict), então zoom e pan não custam CPU.

enum Mode { POLITICAL, TERRAIN, POPULATION, RESOURCE, UNREST, CULTURE, FAITH, WAR, ATLAS, SUPPLY }

const MODE_NAMES: Array[String] = ["Político", "Terreno", "População", "Recursos", "Revolta", "Cultura", "Religião", "Guerra", "Atlas diplomático", "Teatros e Suprimentos"]
const GRID_SIZE := 100.0
const UNOWNED_COLOR := Color(0.86, 0.80, 0.64)  # pergaminho: terra sem dono
const ZOOM_STEP := 1.35   # o zoom é agrupado em faixas deste fator para redesenhar pouco

var mode: int = Mode.POLITICAL
var zoom_level: float = 1.0

var _terrain_colors: Dictionary = {
	"plains": Color("a9c26b"), "hills": Color("8f9a5b"), "mountains": Color("8a7f78"),
	"forest": Color("4f7f4a"), "desert": Color("d9bd7a"), "jungle": Color("2f6b3a"),
	"tundra": Color("c9d1cf"),
}
var _resource_colors: Dictionary = {
	"grain": Color("e3c75a"), "livestock": Color("c98f5a"), "fish": Color("4aa3c7"),
	"timber": Color("5b8a43"), "furs": Color("8a6a4a"), "wool": Color("e8e2d0"),
	"cotton": Color("f1ede0"), "coal": Color("3d3d46"), "iron": Color("8c96a3"),
	"salt": Color("d8d8f0"), "wine": Color("8a2f5a"), "sugar": Color("f4d6e8"),
	"tobacco": Color("9a7a3a"), "coffee": Color("5a3a22"), "tea": Color("7aa84a"),
	"silk": Color("d86aa8"), "spices": Color("d8662a"), "opium": Color("a06ad8"),
	"gold": Color("ffc61a"),
}

var _fills: Array[Color] = []
var _grid: Dictionary = {}        # Vector2i -> Array[int] de ids de províncias
var _prov_lines: PackedVector2Array = PackedVector2Array()
var _country_lines: PackedVector2Array = PackedVector2Array()
var _sel_lines: PackedVector2Array = PackedVector2Array()   # contorno do país da província selecionada
var _sel_owner: int = -1
var _coast_lines: PackedVector2Array = PackedVector2Array()
var _front_lines: PackedVector2Array = PackedVector2Array()   # fronteiras entre países em guerra
var _sea_lines: PackedVector2Array = PackedVector2Array()
var _ocean: OceanLayer
var _water: WaterLayer
var _band: BorderBand
var _front_fx: FrontFx
var _occupation: OccupationLayer
var _labels: Array = []          # geometria dos nomes curvos (CountryLabels)
var _labels_dirty := true
var _mesh_node: MeshInstance2D
var _font: Font
var _max_pop: int = 1
var _bucket: int = 0
var _debug_draw := true
var _fx: UnrestFx
var _bfx: BuildingFx
var _sfx: ShipTrafficFx
var _relief: ReliefLayer
var _cfx: CityFx
var _rfx: RoadFx
var _tfx: TerrainFx
var _wfx: WeatherFx
var _unrest_sig := 0


func _ready() -> void:
	_font = ThemeDB.fallback_font

	# Filhos "atrás do pai": oceano, terra, faixa de fronteira, relevo e rios, nesta ordem.
	_ocean = OceanLayer.new()
	_ocean.setup(Game.map_size)
	add_child(_ocean)
	_mesh_node = MeshInstance2D.new()
	_mesh_node.show_behind_parent = true
	add_child(_mesh_node)
	_band = BorderBand.new()
	add_child(_band)
	_relief = ReliefLayer.new()
	_relief.setup(Game.map_size)
	add_child(_relief)
	_occupation = OccupationLayer.new()
	add_child(_occupation)
	_water = WaterLayer.new()
	add_child(_water)
	_front_fx = FrontFx.new()
	add_child(_front_fx)
	_sync_relief()
	_sync_msaa()

	_fx = UnrestFx.new()
	add_child(_fx)
	_wfx = WeatherFx.new()
	add_child(_wfx)
	_tfx = TerrainFx.new()
	add_child(_tfx)
	_rfx = RoadFx.new()
	add_child(_rfx)
	_cfx = CityFx.new()
	add_child(_cfx)
	_bfx = BuildingFx.new()
	add_child(_bfx)
	_sfx = ShipTrafficFx.new()
	add_child(_sfx)
	var pacer := FramePacer.new()
	pacer.note.connect(func(m: String): Events.trace.emit("desempenho", m))
	add_child(pacer)
	MapShapes.apply(Game.provinces)
	_build_grid()
	_build_coast_and_sea()
	_refresh_all()
	Events.province_changed.connect(_on_province_changed)
	Events.gfx_changed.connect(_on_gfx_changed)
	Events.month_changed.connect(_on_month_changed)
	Events.state_loaded.connect(_refresh_all)
	Events.province_selected.connect(_on_selection_for_outline)
	Events.war_changed.connect(_refresh_all)


# ---------------------------------------------------------------------------
# API pública
# ---------------------------------------------------------------------------
func set_zoom_level(z: float) -> void:
	var b := int(floor(log(maxf(z, 0.01)) / log(ZOOM_STEP)))
	if b == _bucket:
		return
	_bucket = b
	zoom_level = pow(ZOOM_STEP, float(b))
	_water.set_zoom(zoom_level)
	_relief.set_zoom(zoom_level)
	_front_fx.set_zoom(zoom_level)
	_occupation.set_zoom(zoom_level)
	queue_redraw()


## Só para o teste de desempenho: liga/desliga camadas.
func debug_layers(halo: bool, mesh: bool, ocean: bool, draw: bool) -> void:
	if _band != null:
		_band.visible = halo
	if _water != null:
		_water.visible = halo
	if _mesh_node != null:
		_mesh_node.visible = mesh
	if _ocean != null:
		_ocean.visible = ocean
	if draw != _debug_draw:
		_debug_draw = draw
		queue_redraw()


## O relevo só faz sentido nos modos político e de terreno, e some em qualidade gráfica mínima.
func _sync_relief() -> void:
	if _relief == null:
		return
	_relief.visible = (mode == Mode.POLITICAL or mode == Mode.TERRAIN) and AppSettings.gfx_quality() >= 1
	_relief.set_strength(1.0 if AppSettings.gfx_quality() >= 2 else 0.75)
	_ocean.set_quality(AppSettings.gfx_quality())


## Suavização das bordas de polígonos e linhas: 2x só na qualidade alta (custo de banda na GPU móvel).
func _sync_msaa() -> void:
	var vp := get_viewport()
	if vp != null:
		vp.msaa_2d = Viewport.MSAA_2X if AppSettings.gfx_quality() >= 3 else Viewport.MSAA_DISABLED


func set_mode(m: int) -> void:
	mode = wrapi(m, 0, Mode.size())
	_sync_relief()
	_recolor()
	queue_redraw()
	Events.map_mode_changed.emit(mode)


func cycle_mode() -> void:
	set_mode(mode + 1)


## Retorna o id da província sob a posição do mundo, ou -1 (mar).
func province_at(world_pos: Vector2) -> int:
	var key := Vector2i(int(floor(world_pos.x / GRID_SIZE)), int(floor(world_pos.y / GRID_SIZE)))
	if not _grid.has(key):
		return -1
	for pid in _grid[key]:
		if Geometry2D.is_point_in_polygon(world_pos, Game.provinces[pid].shape):
			return pid
	return -1


# ---------------------------------------------------------------------------
# Construção de dados de desenho
# ---------------------------------------------------------------------------
func _refresh_all() -> void:
	MapShapes.apply(Game.provinces)
	_rebuild_borders()
	_recolor()
	queue_redraw()


## Várias províncias mudam de dono no mesmo instante (anexação, paz): refaz fronteiras e cores
## UMA vez por quadro, e não uma por província (no celular isso passava de 1 s).
var _refresh_pending := false


func _on_province_changed(_pid: int) -> void:
	if _refresh_pending:
		return
	_refresh_pending = true
	_flush_refresh.call_deferred()


func _flush_refresh() -> void:
	_refresh_pending = false
	_refresh_all()


func _on_gfx_changed() -> void:
	_sync_relief()
	_sync_msaa()
	queue_redraw()


func _on_month_changed(_date: Dictionary) -> void:
	if mode == Mode.POPULATION:
		_recolor()
	elif mode == Mode.WAR or mode == Mode.ATLAS or mode == Mode.SUPPLY:
		_recolor()
	elif mode == Mode.CULTURE or mode == Mode.FAITH:
		var cs := _calc_cult_sig()
		if cs != _unrest_sig:
			_unrest_sig = cs
			_recolor()
	elif mode == Mode.POLITICAL or mode == Mode.UNREST:
		var sg := _calc_unrest_sig()
		if sg != _unrest_sig:
			_unrest_sig = sg
			_recolor()


## Assinatura de cultura/religião (o mapa só recolore quando alguma província muda).
func _calc_cult_sig() -> int:
	var h := 11
	for p in Game.provinces:
		h = (h * 31 + (p.culture if mode == Mode.CULTURE else p.religion) + p.id) & 0x7fffffff
	return h


## Assinatura das faixas de agitação (para só recolorir o mapa quando algo muda).
func _calc_unrest_sig() -> int:
	var h := 7
	for p in Game.provinces:
		var u := p.unrest
		if mode == Mode.UNREST:
			h = (h * 31 + u / 8 + p.id) & 0x7fffffff
		elif u >= Game.UNREST_PROTEST:
			h = (h * 31 + (2 if u >= Game.UNREST_REBEL else 1) + p.id) & 0x7fffffff
	return h


func _build_grid() -> void:
	_grid.clear()
	for p in Game.provinces:
		var x0 := int(floor((p.bounds.position.x - 3.0) / GRID_SIZE))
		var x1 := int(floor((p.bounds.end.x + 3.0) / GRID_SIZE))
		var y0 := int(floor((p.bounds.position.y - 3.0) / GRID_SIZE))
		var y1 := int(floor((p.bounds.end.y + 3.0) / GRID_SIZE))
		for gx in range(x0, x1 + 1):
			for gy in range(y0, y1 + 1):
				var key := Vector2i(gx, gy)
				if not _grid.has(key):
					_grid[key] = []
				_grid[key].append(p.id)


func _on_map_boundary(a: Vector2, b: Vector2) -> bool:
	var w := Game.map_size.x
	var h := Game.map_size.y
	if a.x <= 0.5 and b.x <= 0.5:
		return true
	if a.x >= w - 0.5 and b.x >= w - 0.5:
		return true
	if a.y <= 0.5 and b.y <= 0.5:
		return true
	if a.y >= h - 0.5 and b.y >= h - 0.5:
		return true
	return false


## Costa e rotas marítimas não mudam durante o jogo: calculadas uma vez.
func _build_coast_and_sea() -> void:
	_coast_lines.clear()
	_sea_lines.clear()
	for p in Game.provinces:
		var n := p.shape.size()
		if p.shape_edges.size() == n:
			for i in n:
				if p.shape_edges[i] >= 0:
					continue
				var a := p.shape[i]
				var b := p.shape[(i + 1) % n]
				if not _on_map_boundary(a, b):
					_coast_lines.append(a)
					_coast_lines.append(b)
		for s in p.sea_links:
			if s > p.id:
				_sea_lines.append(p.center)
				_sea_lines.append(Game.provinces[s].center)


## Contorno externo (fronteiras e costa) do país do dono dado. Só desenho: não toca no estado.
func _rebuild_selection_outline() -> void:
	_sel_lines.clear()
	if _sel_owner < 0 or not Game.loaded:
		return
	for pid in Game.countries[_sel_owner].province_ids:
		var p: Province = Game.provinces[int(pid)]
		var n := p.shape.size()
		if p.shape_edges.size() != n:
			continue
		for i in n:
			var nb: int = p.shape_edges[i]
			if nb >= 0 and Game.provinces[nb].owner_id == _sel_owner:
				continue
			_sel_lines.append(p.shape[i])
			_sel_lines.append(p.shape[(i + 1) % n])


func _on_selection_for_outline(pid: int) -> void:
	var o := -1
	if pid >= 0 and pid < Game.provinces.size():
		o = Game.provinces[pid].owner_id
	if o == _sel_owner:
		return
	_sel_owner = o
	_rebuild_selection_outline()
	queue_redraw()


## Fronteiras mudam quando uma província troca de dono.
func _rebuild_borders() -> void:
	_rebuild_selection_outline()
	_prov_lines.clear()
	_country_lines.clear()
	_front_lines.clear()
	for p in Game.provinces:
		var n := p.shape.size()
		if p.shape_edges.size() != n:
			continue   # polígono substituído pelo casco convexo
		for i in n:
			var nb: int = p.shape_edges[i]
			if nb < 0:
				continue
			# A aresta costuma existir nos dois lados; desenha uma vez só.
			if nb < p.id and Game.provinces[nb].shape_edges.has(p.id):
				continue
			var a := p.shape[i]
			var b := p.shape[(i + 1) % n]
			# a frente segue quem segura o terreno, não o dono legal
			var h0: int = p.holder()
			var h1: int = Game.provinces[nb].holder()
			if h0 >= 0 and h1 >= 0 and h0 != h1 and Game.at_war(h0, h1):
				_front_lines.append(a)
				_front_lines.append(b)
			if Game.provinces[nb].owner_id != p.owner_id:
				_country_lines.append(a)
				_country_lines.append(b)
			else:
				_prov_lines.append(a)
				_prov_lines.append(b)
	_labels_dirty = true
	if _front_fx != null:
		_front_fx.set_lines(_front_lines)


func _recolor() -> void:
	_fills.clear()
	if mode == Mode.WAR:
		_war_roles = WarData.war_map(Game, Game.player_country)
	elif mode == Mode.ATLAS:
		_atlas = DiplomacyData.atlas_map(Game, Game.player_country, atlas_kind)
	if mode == Mode.SUPPLY:
		_supply_map = Game.supply_map(Game.player_country)
	_max_pop = 1
	for p in Game.provinces:
		_max_pop = maxi(_max_pop, p.population)
	for p in Game.provinces:
		_fills.append(_province_color(p))
	_rebuild_mesh()
	_band.rebuild(mode == Mode.POLITICAL)


const WAR_COLORS := {
	"siege": Color(0.72, 0.30, 0.90), "taken_me": Color(0.35, 0.85, 0.40), "taken_foe": Color(0.95, 0.55, 0.12),
	"enemy": Color(0.82, 0.18, 0.16), "mine": Color(0.20, 0.52, 0.85), "ally": Color(0.45, 0.70, 0.92),
}
var _war_roles: Dictionary = {}
var atlas_kind := 0
var _supply_map: Dictionary = {}
var _atlas: Dictionary = {}
const ATLAS_COLORS := {
	"me": Color(0.20, 0.52, 0.85), "ally": Color(0.30, 0.78, 0.45), "war": Color(0.82, 0.18, 0.16),
	"treaty": Color(0.35, 0.75, 0.85), "embargo": Color(0.95, 0.55, 0.12),
	"vassal": Color(0.92, 0.78, 0.25), "overlord": Color(0.78, 0.45, 0.90), "other_vassal": Color(0.62, 0.55, 0.40),
	"independent": Color(0.30, 0.34, 0.40), "none": Color(0.22, 0.25, 0.30),
}
func set_atlas(kind: int) -> void:
	atlas_kind = clampi(kind, 0, DiplomacyData.ATLAS_KINDS.size() - 1)
	if mode != Mode.ATLAS:
		set_mode(Mode.ATLAS)
	else:
		_recolor()
		queue_redraw()
		Events.map_mode_changed.emit(mode)


func _province_color(p: Province) -> Color:
	var shade := float((p.id * 7) % 5) * 0.02   # variação sutil para distinguir províncias
	if mode == Mode.ATLAS:
		if p.owner_id < 0 or not _atlas.has(p.owner_id):
			return Color(0.17, 0.20, 0.24).darkened(shade)
		var info: Dictionary = _atlas[p.owner_id]
		var rl: String = str(info["role"])
		if rl == "gradient":
			return DiplomacyData.atlas_gradient(atlas_kind, float(info["t"])).darkened(shade)
		return (ATLAS_COLORS.get(rl, ATLAS_COLORS["none"]) as Color).darkened(shade)
	if mode == Mode.SUPPLY:
		var me := Game.player_country
		if _supply_map.has(p.id):
			var v: int = _supply_map[p.id]
			var sc := Color(0.26, 0.62, 0.32) if v >= 75 else (Color(0.90, 0.70, 0.18) if v >= 35 else Color(0.78, 0.22, 0.16))
			return sc.darkened(shade)
		var h: int = p.holder()
		if h == me or (h >= 0 and Game.at_war(me, h)):
			return Color(0.45, 0.10, 0.09).darkened(shade)      # zona de atrito: sem linha de suprimento
		return Color(0.17, 0.20, 0.24).darkened(shade)
	if mode == Mode.WAR:
		var role: String = str(_war_roles.get(p.id, ""))
		if role == "":
			return Color(0.17, 0.20, 0.24).darkened(shade)
		return (WAR_COLORS[role] as Color).darkened(shade)
	if mode == Mode.TERRAIN:
		var tc: Color = _terrain_colors.get(p.terrain, Color.GRAY)
		return tc.darkened(shade)
	if mode == Mode.RESOURCE:
		var rc: Color = _resource_colors.get(p.resource_type, Color.GRAY)
		return rc.darkened(shade)
	if mode == Mode.POPULATION:
		var t := pow(float(p.population) / float(_max_pop), 0.3)   # curva suave: realça diferenças
		return Color(0.95, 0.92, 0.80).lerp(Color(0.62, 0.12, 0.08), t)
	if mode == Mode.CULTURE or mode == Mode.FAITH:
		if p.owner_id < 0:
			return Color(0.20, 0.22, 0.25)
		var cc: Color = Cultures.color(p.culture) if mode == Mode.CULTURE else Cultures.rcolor(p.religion)
		return cc.darkened(shade * 0.5)
	if mode == Mode.UNREST:
		if p.owner_id < 0:
			return Color(0.20, 0.22, 0.25)
		var t2 := clampf(float(p.unrest) / 80.0, 0.0, 1.0)
		var calm := Color(0.30, 0.52, 0.38)
		var hot := Color(0.86, 0.14, 0.10)
		var mid := Color(0.95, 0.72, 0.20)
		return (calm.lerp(mid, t2 * 2.0) if t2 < 0.5 else mid.lerp(hot, (t2 - 0.5) * 2.0)).darkened(shade * 0.5)
	# Político
	if p.owner_id < 0 or p.owner_id >= Game.countries.size():
		return UNOWNED_COLOR.darkened(shade)
	var base: Color = Game.countries[p.owner_id].color
	base.s = minf(base.s * 1.12, 1.0)   # cores um pouco mais vivas
	base.v = minf(base.v * 1.04 + 0.02, 1.0)
	var tc2: Color = _terrain_colors.get(p.terrain, base)
	var out: Color = base.lerp(tc2, 0.14).darkened(shade * 0.8)
	if p.unrest >= Game.UNREST_REBEL:
		out = out.lerp(Color(0.80, 0.08, 0.06), 0.55)        # rebeldes
	elif p.unrest >= Game.UNREST_PROTEST:
		out = out.lerp(Color(0.95, 0.55, 0.12), 0.28)        # protestos e greves
	return out


## Uma única malha com todas as províncias (cor por vértice).
func _rebuild_mesh() -> void:
	var verts := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for p in Game.provinces:
		var base := verts.size()
		var col := _fills[p.id]
		verts.append_array(p.shape)
		for i in p.shape.size():
			colors.append(col)
		for t in p.shape_tris:
			indices.append(base + t)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mesh_node.mesh = mesh


# ---------------------------------------------------------------------------
# Desenho
# ---------------------------------------------------------------------------
func _draw() -> void:
	if not Game.loaded or not _debug_draw:
		return
	var z := maxf(zoom_level, 0.05)

	if mode == Mode.POLITICAL:
		_draw_graticule(z)
		_draw_ocean_labels(z)
	# Divisões internas só aparecem com zoom (fade entre 1,2x e 2,4x): mapa limpo de longe.
	var prov_alpha := clampf((z - 1.2) / 1.2, 0.0, 1.0) * 0.35
	if prov_alpha > 0.01:
		draw_multiline(_prov_lines, Color(1.0, 1.0, 1.0, prov_alpha * 0.9), -1.0)       # 1 px fixo na tela
	var q := AppSettings.gfx_quality()
	if q >= 2:
		draw_multiline(_country_lines, Color(1.0, 0.95, 0.80, 0.10), 9.0 / z)          # brilho quente da fronteira
	if q >= 1:
		draw_multiline(_country_lines, Color(0.0, 0.0, 0.0, 0.16), 5.5 / z)            # sombra suave
	draw_multiline(_country_lines, Color(0.07, 0.09, 0.12, 0.94), 2.2 / z)
	if q >= 1:
		draw_multiline(_country_lines, Color(0.98, 0.84, 0.50, 0.28), 0.8 / z)         # filete dourado fino
	if not _sel_lines.is_empty():
		draw_multiline(_sel_lines, Color(0.0, 0.0, 0.0, 0.45), 5.0 / z)                # realce do país selecionado
		draw_multiline(_sel_lines, Color(1.0, 0.86, 0.40, 0.95), 2.5 / z)
	if q >= 1:
		draw_multiline(_coast_lines, Color(0.90, 0.97, 1.0, 0.22), 2.6 / z)            # aro claro da costa
	draw_multiline(_coast_lines, Color(0.04, 0.12, 0.18, 0.85), 1.3 / z)
	if mode == Mode.POLITICAL:
		if z >= 2.0 and AppSettings.gfx_quality() >= 1:
			_draw_sea_routes(z)
		_country_label_rects.clear()
		if z <= 3.6:
			_draw_country_labels(z)
		if z >= PROV_LABEL_Z:
			_draw_province_labels(z)


## Nomes das províncias (LOD tático/regional). Regras do PDF "Relatório de Correção", seção 2:
## - o nome só aparece quando cabe dentro da província (largura interna ao redor do polo de
##   inacessibilidade), com fonte reduzida até um mínimo legível e, se preciso, em duas linhas;
## - capitais e províncias maiores têm prioridade; um nome que colidiria com outro (ou com o nome
##   do país) é omitido até o jogador se aproximar mais;
## - o texto é desenhado em pixels de tela (sem escala do mapa), então fica nítido em qualquer zoom.
const PROV_LABEL_Z := 2.2          # zoom em que os nomes começam a surgir
const PROV_LABEL_PX := 13          # tamanho-alvo do nome, em pixels de tela
const PROV_LABEL_MIN_PX := 9       # abaixo disso o nome some em vez de ficar ilegível
const PROV_LABEL_MAX := 140
var _country_label_rects: Array[Rect2] = []   # retângulos (mundo) dos nomes de país desenhados neste quadro


## Fade suave quando um nome se aproxima da borda da tela, e some se ficaria cortado (ex.: "CIA-NORUEGA").
## Nomes maiores que 90% da tela não entram na regra (senão nunca apareceriam).
func edge_fade(world_rect: Rect2) -> float:
	var vp := get_viewport_rect()
	var sr: Rect2 = get_canvas_transform() * world_rect
	if sr.size.x > vp.size.x * 0.9 or sr.size.y > vp.size.y * 0.9:
		return 1.0
	var m := minf(minf(sr.position.x - vp.position.x, vp.end.x - sr.end.x), minf(sr.position.y - vp.position.y, vp.end.y - sr.end.y))
	return clampf(m / 28.0, 0.0, 1.0)


## Divide um nome longo no espaço mais próximo do meio (duas linhas).
static func label_two_lines(text: String) -> PackedStringArray:
	var mid := text.length() / 2
	var best := -1
	for i in text.length():
		if text[i] == " " and (best < 0 or absi(i - mid) < absi(best - mid)):
			best = i
	if best < 0:
		return PackedStringArray([text])
	return PackedStringArray([text.substr(0, best), text.substr(best + 1)])


## Escolhe linhas e tamanho (px de tela) para um nome caber em fit_px. Retorna {"lines","fs","w"}
## ou um dicionário vazio se nem no tamanho mínimo coubesse.
func fit_label(text: String, fit_px: float, base_px: int, min_px: int) -> Dictionary:
	var lines := PackedStringArray([text])
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, base_px).x
	if w > fit_px:
		var two := label_two_lines(text)
		if two.size() == 2:
			var w2 := maxf(_font.get_string_size(two[0], HORIZONTAL_ALIGNMENT_LEFT, -1, base_px).x,
					_font.get_string_size(two[1], HORIZONTAL_ALIGNMENT_LEFT, -1, base_px).x)
			if w2 < w:
				lines = two
				w = w2
	var fs := base_px
	if w > fit_px:
		fs = int(floor(float(base_px) * fit_px / maxf(w, 1.0)))
	if fs < min_px:
		return {}
	var wf := 0.0
	for ln in lines:
		wf = maxf(wf, _font.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	return {"lines": lines, "fs": fs, "w": wf}


func _draw_province_labels(z: float) -> void:
	var view: Rect2 = get_canvas_transform().affine_inverse() * get_viewport_rect()
	var fade_z := clampf((z - PROV_LABEL_Z) / 0.5, 0.0, 1.0)
	if fade_z <= 0.0:
		return
	var cand: Array = []
	for p in Game.provinces:
		if view.has_point(p.label_pos):
			cand.append(p)
	cand.sort_custom(func(a, b):
		if a.capital_city != b.capital_city:
			return a.capital_city
		return a.label_w > b.label_w)
	var placed: Array[Rect2] = []
	var inv := 1.0 / z
	var n := 0
	var fighting := {}
	for a in Game.armies.values():
		if a.bdays > 0:
			fighting[a.province_id] = true
	for p in cand:
		if fighting.has(p.id) and not p.capital_city:
			continue      # durante a batalha, o nome menor sai da frente
		var fit: Dictionary = fit_label(p.name, p.label_w * z * 0.82, PROV_LABEL_PX, PROV_LABEL_MIN_PX)
		if fit.is_empty():
			continue
		var fs: int = fit["fs"]
		var lines: PackedStringArray = fit["lines"]
		var w_px: float = fit["w"]
		var h_px := float(lines.size()) * float(fs) * 1.15
		var rect := Rect2(p.label_pos + Vector2(-w_px * 0.5, 2.0) * inv, Vector2(w_px, h_px) * inv).grow(2.0 * inv)
		var clash := false
		for r in _country_label_rects:
			if r.intersects(rect):
				clash = true
				break
		if not clash:
			for r in placed:
				if r.intersects(rect):
					clash = true
					break
		if clash:
			continue
		var edge := edge_fade(rect)
		if edge <= 0.01:
			continue
		placed.append(rect)
		var a := edge * fade_z * lerpf(0.55, 1.0, clampf(float(fs - PROV_LABEL_MIN_PX) / 4.0, 0.0, 1.0))
		draw_set_transform(p.label_pos, 0.0, Vector2(inv, inv))
		for i in lines.size():
			var lw := _font.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var pos := Vector2(-lw * 0.5, 2.0 + float(i) * float(fs) * 1.15 + float(fs) * 0.92)
			draw_string_outline(_font, pos, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(2, int(fs * 0.28)), Color(0.02, 0.04, 0.07, 0.75 * a))
			draw_string(_font, pos, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.94 * a))
		n += 1
		if n >= PROV_LABEL_MAX:
			break
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Rotas marítimas tracejadas (mais legíveis que um traço contínuo sobre o mar e a terra).
func _draw_sea_routes(z: float) -> void:
	var col := Color(0.85, 0.92, 1.0, clampf((z - 2.0) / 0.6, 0.0, 1.0) * 0.45)
	if AppSettings.gfx_quality() == 1:
		# Média: um único draw_multiline contínuo (centenas de segmentos tracejados custam caro).
		draw_multiline(_sea_lines, Color(0.85, 0.92, 1.0, col.a * 0.8), -1.0)
		return
	var i := 0
	while i + 1 < _sea_lines.size():
		draw_dashed_line(_sea_lines[i], _sea_lines[i + 1], col, 1.6 / z, 9.0 / z)
		i += 2


const OCEAN_NAMES := [
	["ATLÂNTICO", 0.41, 0.34], ["ATLÂNTICO", 0.47, 0.72],
	["PACÍFICO", 0.115, 0.60], ["PACÍFICO", 0.955, 0.50],
	["ÍNDICO", 0.69, 0.66], ["ÁRTICO", 0.5, 0.03],
]


## Grade de meridianos (30°) e paralelos (30°, projeção Miller), como nos mapas antigos.
func _draw_graticule(z: float) -> void:
	var w := Game.map_size.x
	var h := Game.map_size.y
	var col := Color(0.55, 0.78, 0.88, 0.08)
	for lon in range(-150, 180, 30):
		var x := (float(lon) + 180.0) / 360.0 * w
		draw_line(Vector2(x, 0), Vector2(x, h), col, -1.0)
	var top := _miller(85.0)
	var bot := _miller(-85.0)
	for lat in [-60.0, -30.0, 0.0, 30.0, 60.0]:
		var y := (top - _miller(lat)) / (top - bot) * h
		draw_line(Vector2(0, y), Vector2(w, y), col, -1.0)


static func _miller(lat_deg: float) -> float:
	return 1.25 * log(tan(PI / 4.0 + 0.4 * deg_to_rad(lat_deg)))


func _draw_ocean_labels(z: float) -> void:
	if z > 2.5:
		return
	var fs := clampi(int(22.0 / z), 12, 44)
	for o in OCEAN_NAMES:
		var text: String = o[0]
		var pos := Vector2(float(o[1]) * Game.map_size.x, float(o[2]) * Game.map_size.y)
		var ts := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		draw_string(UIKit.serif(), pos - Vector2(ts.x * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.62, 0.82, 0.92, 0.34))


const LABEL_MAX_PX := 50


## Nomes curvos acompanhando o território. O texto é desenhado em pixels de tela (nítido em
## qualquer zoom); o tamanho é arredondado de 2 em 2 para não inflar o cache de glifos.
## Geometria dos nomes curvos (usada também para afastar os marcadores de exército).
func country_label_geometry() -> Array:
	if _labels_dirty:
		_labels_dirty = false
		_labels = CountryLabels.build(_font)
	return _labels


func _draw_country_labels(z: float) -> void:
	country_label_geometry()
	var view: Rect2 = get_canvas_transform().affine_inverse() * get_viewport_rect()
	var zoom_fade := clampf((3.6 - z) / 0.8, 0.0, 1.0)
	for lb in _labels:
		if not view.intersects(lb["box"]):
			continue
		var px := float(lb["fs"]) * z
		if px < 8.0:
			continue
		var fade := clampf((px - 7.0) / 3.0, 0.0, 1.0) * zoom_fade
		if fade <= 0.01:
			continue
		var letters: Array = lb["letters"]
		var size_w := float(lb["fs"])
		var rects: Array[Rect2] = []
		var clash := false
		for l in letters:
			var side := maxf(float(l[3]), size_w * 0.6)
			var r := Rect2(l[1] - Vector2(side, side) * 0.5, Vector2(side, side))
			for other in _country_label_rects:
				if other.intersects(r):
					clash = true
					break
			if clash:
				break
			rects.append(r)
		if clash:
			continue
		if fade > 0.35:
			_country_label_rects.append_array(rects)
		# a letra tem teto na tela: países enormes ficam espaçados, sem cobrir o mapa
		var fss := clampi(int(px * 0.5) * 2, 8, LABEL_MAX_PX)
		var k := 1.0 / z     # glifo em pixels de tela, posição em unidades do mapa
		var ol := maxi(2, int(fss * 0.14))
		var alpha := fade * 0.95
		for l in letters:
			draw_set_transform(l[1], l[2], Vector2(k, k))
			var half := _font.get_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fss).x * 0.5
			var pos := Vector2(-half, float(fss) * 0.35)
			draw_string_outline(_font, pos, l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fss, ol, Color(0.02, 0.04, 0.07, 0.65 * alpha))
			draw_string(_font, pos, l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fss, Color(1, 0.98, 0.93, alpha))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
