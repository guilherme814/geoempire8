class_name FrontFx
extends MeshInstance2D
## Linhas de frente animadas entre países em guerra. A animação é toda no shader; a malha só é
## refeita quando as fronteiras mudam ou o zoom muda de faixa.

const WIDTH_PX := 9.0

var _lines := PackedVector2Array()
var _zoom := 1.0


func _ready() -> void:
	show_behind_parent = true
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/front.gdshader")
	material = mat


func set_lines(l: PackedVector2Array) -> void:
	_lines = l.duplicate()
	_rebuild()


func set_zoom(z: float) -> void:
	_zoom = z
	(material as ShaderMaterial).set_shader_parameter("dash", 22.0 / maxf(z, 0.05))
	_rebuild()


func _rebuild() -> void:
	mesh = null
	if _lines.is_empty():
		return
	var verts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var half := WIDTH_PX * 0.5 / maxf(_zoom, 0.05)
	var run := 0.0
	for k in range(0, _lines.size() - 1, 2):
		var a := _lines[k]
		var b := _lines[k + 1]
		var d := b - a
		var seg := d.length()
		if seg < 0.001:
			continue
		d /= seg
		var nr := Vector2(-d.y, d.x) * half
		var ext := d * half * 0.5
		var base := verts.size()
		verts.append_array(PackedVector2Array([a - ext + nr, b + ext + nr, b + ext - nr, a - ext - nr]))
		uvs.append_array(PackedVector2Array([Vector2(run, 0), Vector2(run + seg, 0), Vector2(run + seg, 1), Vector2(run, 1)]))
		run += seg
		for t in [0, 1, 2, 0, 2, 3]:
			indices.append(base + t)
	if indices.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = am
