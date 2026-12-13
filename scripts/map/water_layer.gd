class_name WaterLayer
extends Node2D
## Rios e lagos reais (data/rivers.json). Os rios aparecem por importância conforme o zoom.
## Só apresentação: a simulação não lê este arquivo.

const PATH := "res://data/rivers.json"
const RIVER_COLOR := Color(0.33, 0.57, 0.70, 0.92)
const LAKE_COLOR := Color(0.31, 0.53, 0.66)
const RANK_GROUPS := [3, 5, 7]           # scalerank máximo de cada grupo
const GROUP_MIN_ZOOM := [0.0, 1.1, 2.2]  # zoom a partir do qual o grupo aparece
const GROUP_WIDTH := [1.9, 1.35, 1.0]    # largura na tela (px) no zoom 1

var _lines: Array[PackedVector2Array] = []
var _shores := PackedVector2Array()
var _zoom := 1.0


func _ready() -> void:
	show_behind_parent = true
	for i in RANK_GROUPS.size():
		_lines.append(PackedVector2Array())
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		return
	var data: Variant = JSON.parse_string(f.get_as_text())
	if not data is Dictionary:
		return
	for r in data.get("rivers", []):
		var g := 0
		while g < RANK_GROUPS.size() - 1 and int(r["r"]) > int(RANK_GROUPS[g]):
			g += 1
		var p: Array = r["p"]
		for i in range(0, p.size() - 3, 2):
			_lines[g].append(Vector2(p[i], p[i + 1]))
			_lines[g].append(Vector2(p[i + 2], p[i + 3]))
	_build_lakes(data.get("lakes", []))
	queue_redraw()


func _build_lakes(lakes: Array) -> void:
	var verts := PackedVector2Array()
	var indices := PackedInt32Array()
	for l in lakes:
		var p: Array = l["p"]
		var poly := PackedVector2Array()
		for i in range(0, p.size() - 1, 2):
			poly.append(Vector2(p[i], p[i + 1]))
		var tris := Geometry2D.triangulate_polygon(poly)
		if tris.is_empty():
			continue
		var base := verts.size()
		verts.append_array(poly)
		for t in tris:
			indices.append(base + t)
		for i in poly.size():
			_shores.append(poly[i])
			_shores.append(poly[(i + 1) % poly.size()])
	if indices.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var node := MeshInstance2D.new()
	node.mesh = mesh
	node.modulate = LAKE_COLOR
	node.show_behind_parent = true
	add_child(node)


func set_zoom(z: float) -> void:
	_zoom = z
	queue_redraw()


func _draw() -> void:
	var z := maxf(_zoom, 0.05)
	for g in _lines.size():
		if z < float(GROUP_MIN_ZOOM[g]) or _lines[g].is_empty():
			continue
		# cresce com o zoom, mais devagar que o mapa
		var w := float(GROUP_WIDTH[g]) * clampf(sqrt(z), 0.7, 2.4) / z
		draw_multiline(_lines[g], RIVER_COLOR, w)
	if z >= 1.0:
		draw_multiline(_shores, Color(0.08, 0.20, 0.30, 0.55), 1.0 / z)
