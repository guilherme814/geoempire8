class_name CountryLabels
extends RefCounted
## Nomes de país que acompanham o formato do território (estilo Victoria 3): eixo principal do
## maior bloco contíguo, curva suave e espaçamento entre letras. Só apresentação.
## A geometria é calculada uma vez e refeita apenas quando fronteiras mudam.

const MAX_FS := 70.0        # altura máxima das letras, em unidades do mapa
const MAX_TILT := 1.05      # ~60 graus


static func build(font: Font) -> Array:
	var out: Array = []
	for c in Game.countries:
		if not c.is_alive():
			continue
		var block := _largest_block(c)
		if block.is_empty():
			continue
		var lb := _layout(font, c.name.to_upper(), block)
		if not lb.is_empty():
			out.append(lb)
	# países grandes primeiro: têm prioridade quando dois nomes se cruzam
	out.sort_custom(func(a, b): return float(a["fs"]) > float(b["fs"]))
	return out


static func _largest_block(c) -> Array:
	var seen := {}
	var best: Array = []
	var best_area := 0.0
	for start in c.province_ids:
		var s := int(start)
		if seen.has(s):
			continue
		var stack: Array = [s]
		var block: Array = []
		var total := 0.0
		seen[s] = true
		while not stack.is_empty():
			var p: Province = Game.provinces[int(stack.pop_back())]
			block.append(p)
			total += _area(p)
			for nb in p.edges:
				if nb >= 0 and not seen.has(nb) and Game.provinces[nb].owner_id == c.id:
					seen[nb] = true
					stack.append(nb)
		if total > best_area:
			best_area = total
			best = block
	return best


static func _area(p: Province) -> float:
	var a := 0.0
	var n := p.poly.size()
	for i in n:
		a += p.poly[i].cross(p.poly[(i + 1) % n])
	return maxf(absf(a) * 0.5, 1.0)


static func _layout(font: Font, text: String, block: Array) -> Dictionary:
	var pts: Array[Vector2] = []
	var w: Array[float] = []
	var total := 0.0
	var mean := Vector2.ZERO
	for p in block:
		var a := _area(p)
		pts.append(p.label_pos)
		w.append(a)
		total += a
		mean += p.label_pos * a
	mean /= total
	var cxx := 0.0
	var cyy := 0.0
	var cxy := 0.0
	for i in pts.size():
		var d := pts[i] - mean
		var own := w[i] / 12.0            # espalhamento da própria província
		cxx += w[i] * (d.x * d.x + own)
		cyy += w[i] * (d.y * d.y + own)
		cxy += w[i] * d.x * d.y
	cxx /= total
	cyy /= total
	cxy /= total
	var mid := (cxx + cyy) * 0.5
	var dev := sqrt(pow((cxx - cyy) * 0.5, 2.0) + cxy * cxy)
	var angle := 0.0
	if (mid + dev) > (mid - dev) * 1.5:
		angle = 0.5 * atan2(2.0 * cxy, cxx - cyy)
	if absf(angle) > MAX_TILT:
		angle = 0.0
	var u: Array[float] = []
	var v: Array[float] = []
	var lo := 1e9
	var hi := -1e9
	for i in pts.size():
		var q := (pts[i] - mean).rotated(-angle)
		u.append(q.x)
		v.append(q.y)
		var r := sqrt(w[i]) * 0.5
		lo = minf(lo, q.x - r)
		hi = maxf(hi, q.x + r)
	var span := (hi - lo) * 0.82
	if span < 4.0:
		return {}
	var center := (lo + hi) * 0.5

	var k := _fit_curve(u, v, w, center, span)
	var vv := 0.0
	for i in pts.size():
		var x := u[i] - center
		var res := v[i] - (k.x * x * x + k.y * x + k.z)
		vv += w[i] * (res * res + w[i] / 12.0)
	var thick := 2.6 * sqrt(vv / total)

	var n := text.length()
	var adv: Array[float] = []
	var width100 := 0.0
	for i in n:
		var a100 := font.get_string_size(text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x
		adv.append(a100)
		width100 += a100
	var fs := minf(minf(span / (width100 / 100.0 + 0.12 * float(n - 1)), thick * 0.55), MAX_FS)
	if fs < 2.0:
		return {}
	var width := width100 * fs / 100.0
	var gap := 0.0
	if n > 1:
		gap = clampf((span * 0.92 - width) / float(n - 1), 0.0, fs * 0.75)

	var letters: Array = []
	var cursor := -(width + gap * float(n - 1)) * 0.5
	for i in n:
		var a := adv[i] * fs / 100.0
		var x := cursor + a * 0.5
		cursor += a + gap
		if text[i] == " ":
			continue
		var local := Vector2(center + x, k.x * x * x + k.y * x + k.z)
		letters.append([text[i], mean + local.rotated(angle), angle + atan(2.0 * k.x * x + k.y), a])
	if letters.is_empty():
		return {}
	var box := Rect2(letters[0][1], Vector2.ZERO)
	for l in letters:
		box = box.expand(l[1])
	return {"letters": letters, "fs": fs, "box": box.grow(fs * 0.6)}


## Parábola v = x*x*k.x + x*k.y + k.z pelos mínimos quadrados ponderados, com curvatura limitada.
static func _fit_curve(u: Array[float], v: Array[float], w: Array[float], center: float, span: float) -> Vector3:
	var s := [0.0, 0.0, 0.0, 0.0, 0.0]
	var t := [0.0, 0.0, 0.0]
	for i in u.size():
		var x := (u[i] - center) / span
		var p := 1.0
		for e in 5:
			s[e] += w[i] * p
			if e < 3:
				t[e] += w[i] * p * v[i]
			p *= x
	var flat := Vector3(0.0, 0.0, float(t[0]) / maxf(float(s[0]), 1.0))
	if u.size() < 6:
		return flat
	var m := Basis(Vector3(s[4], s[3], s[2]), Vector3(s[3], s[2], s[1]), Vector3(s[2], s[1], s[0]))
	if absf(m.determinant()) < 1e-9 * pow(float(s[0]), 3.0):
		return flat
	var sol := m.inverse() * Vector3(t[2], t[1], t[0])
	var a := clampf(sol.x, -0.7 * span, 0.7 * span)       # flecha máxima ~18% do comprimento
	var b := clampf(sol.y, -0.35 * span, 0.35 * span)
	return Vector3(a / (span * span), b / span, sol.z)
