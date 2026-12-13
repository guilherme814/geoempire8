class_name MapShapes
extends RefCounted
## Contornos suavizados (data/map_shapes.json, gerado por tools/data_gen/smooth_shapes.py).
## Só desenho e toque: a simulação, o hash e o save continuam usando Province.poly.

const PATH := "res://data/map_shapes.json"

static var _cache: Array = []


## Preenche shape/shape_edges/shape_tris das províncias. Pode ser chamada várias vezes.
static func apply(provinces: Array) -> void:
	if provinces.is_empty() or provinces[0].shape_ready:
		return
	if _cache.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f != null:
			var data: Variant = JSON.parse_string(f.get_as_text())
			if data is Array:
				_cache = data
	for p in provinces:
		p.shape_ready = true
		if _cache.size() != provinces.size():
			continue   # arquivo ausente ou de outro mapa: fica o contorno original
		var raw: Array = _cache[p.id]["p"]
		var pts := PackedVector2Array()
		for i in range(0, raw.size(), 2):
			pts.append(Vector2(float(raw[i]), float(raw[i + 1])))
		var tris := Geometry2D.triangulate_polygon(pts)
		if tris.is_empty():
			continue
		var edges := PackedInt32Array()
		for e in _cache[p.id]["e"]:
			edges.append(int(e))
		p.shape = pts
		p.shape_tris = tris
		p.shape_edges = edges
