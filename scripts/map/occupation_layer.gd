class_name OccupationLayer
extends Node2D
## Províncias ocupadas: hachura e borda interna na cor do ocupante. A cor de baixo continua sendo a
## do dono legal. A intensidade acompanha o controle militar. Só apresentação.

const SPACING_PX := 11.0

var _mesh: MeshInstance2D
var _rings: Array = []          # [pontos, cor]
var _zoom := 1.0
var _sig := -1


func _ready() -> void:
	show_behind_parent = true
	_mesh = MeshInstance2D.new()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/hatch.gdshader")
	_mesh.material = mat
	_mesh.show_behind_parent = true
	add_child(_mesh)
	Events.province_changed.connect(_later)
	Events.state_loaded.connect(rebuild)
	Events.day_changed.connect(_on_day)
	set_zoom(_zoom)
	rebuild()


var _pending := false


func _later(_pid: int = -1) -> void:
	if _pending:
		return
	_pending = true
	_flush.call_deferred()


func _flush() -> void:
	_pending = false
	rebuild()


## O controle muda aos poucos (sem evento): redesenha só quando a assinatura mudar.
func _on_day(_d: Dictionary) -> void:
	if _signature() != _sig:
		rebuild()


func _signature() -> int:
	var h := 17
	for pid in WarRules.occupied_ids(Game):
		var p: Province = Game.provinces[pid]
		h = (h * 31 + pid * 1000 + p.ctrl * 10 + p.occ / 20) & 0x7fffffff
	return h


func set_zoom(z: float) -> void:
	_zoom = maxf(z, 0.05)
	if _mesh != null:
		(_mesh.material as ShaderMaterial).set_shader_parameter("spacing", SPACING_PX / _zoom)
	queue_redraw()


func rebuild() -> void:
	_rings.clear()
	_mesh.mesh = null
	_sig = _signature()
	var verts := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for pid in WarRules.occupied_ids(Game):
		var p: Province = Game.provinces[pid]
		if p.ctrl < 0 or p.ctrl >= Game.countries.size() or p.shape.size() < 3:
			continue
		var col: Color = Game.countries[p.ctrl].color
		var a := 0.55 + 0.40 * float(p.occ) / 100.0
		var base := verts.size()
		verts.append_array(p.shape)
		for i in p.shape.size():
			colors.append(Color(col.r, col.g, col.b, a))
		for t in p.shape_tris:
			indices.append(base + t)
		var ring: PackedVector2Array = p.shape.duplicate()
		ring.append(p.shape[0])
		_rings.append([ring, col])
	if not indices.is_empty():
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_mesh.mesh = am
	queue_redraw()


func _draw() -> void:
	for r in _rings:
		var col: Color = r[1]
		draw_polyline(r[0], Color(0.05, 0.03, 0.02, 0.55), 3.4 / _zoom)
		draw_polyline(r[0], col.lightened(0.2), 1.8 / _zoom)


func count() -> int:
	return _rings.size()
