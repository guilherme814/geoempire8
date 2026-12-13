class_name BorderBand
extends MeshInstance2D
## Faixa de cor por dentro das fronteiras de cada país (leitura de mapa estilo AoH3/Victoria 3):
## forte junto à linha e sumindo para o interior. Malha única, refeita só quando o mapa recolore.

const WIDTH := 6.5   # unidades do mapa


func _ready() -> void:
	show_behind_parent = true


## `enabled` falso limpa a faixa (modos de mapa que não são o político).
func rebuild(enabled: bool) -> void:
	mesh = null
	if not enabled:
		return
	var verts := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for p in Game.provinces:
		var n := p.shape.size()
		if p.owner_id < 0 or p.owner_id >= Game.countries.size() or p.shape_edges.size() != n:
			continue
		var border: Array[bool] = []
		var any := false
		for i in n:
			var nb: int = p.shape_edges[i]
			var b := nb >= 0 and Game.provinces[nb].owner_id != p.owner_id
			border.append(b)
			any = any or b
		if not any:
			continue
		# normal para dentro de cada aresta, pelo sentido do polígono
		var area2 := 0.0
		for i in n:
			area2 += p.shape[i].cross(p.shape[(i + 1) % n])
		var side := 1.0 if area2 > 0.0 else -1.0
		var normals: Array[Vector2] = []
		for i in n:
			var d := (p.shape[(i + 1) % n] - p.shape[i]).normalized()
			normals.append(Vector2(-d.y, d.x) * side)
		# não deixa a faixa engolir províncias pequenas
		var width := minf(WIDTH, maxf(1.2, minf(p.bounds.size.x, p.bounds.size.y) * 0.3))
		var col: Color = Game.countries[p.owner_id].color
		col = Color.from_hsv(col.h, minf(col.s * 1.35 + 0.08, 1.0), col.v * 0.62)
		for i in n:
			if not border[i]:
				continue
			var j := (i + 1) % n
			var na := _miter(normals[i], normals[(i - 1 + n) % n], border[(i - 1 + n) % n])
			var nb2 := _miter(normals[i], normals[j], border[j])
			var base := verts.size()
			verts.append(p.shape[i])
			verts.append(p.shape[j])
			verts.append(p.shape[j] + nb2 * width)
			verts.append(p.shape[i] + na * width)
			colors.append(Color(col, 0.92))
			colors.append(Color(col, 0.92))
			colors.append(Color(col, 0.0))
			colors.append(Color(col, 0.0))
			for t in [0, 1, 2, 0, 2, 3]:
				indices.append(base + t)
	if indices.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = am


## Junta duas arestas de fronteira seguidas sem fresta; limitada em cantos muito agudos.
static func _miter(own: Vector2, other: Vector2, other_is_border: bool) -> Vector2:
	if not other_is_border:
		return own
	var m := own + other
	if m.length_squared() < 0.04:
		return own
	m = m.normalized()
	return m / maxf(m.dot(own), 0.5)
