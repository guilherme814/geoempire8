class_name ShipTrafficFx
extends Node2D
## Navios passando pelo mar quando o zoom aproxima (só visual: não entra no estado, no hash nem no save,
## e não usa o RNG do jogo). As rotas saem dos portos (doca/estaleiro) e, na falta deles, de pares de
## células de mar; os navios vão e voltam por elas. Veleiros até 1850, depois vapores com fumaça.

const MIN_ZOOM := 1.7
const MAX_LANES := 22
const LANES_PER_TICK := 1
const SPEED_CELLS := 0.55          # células do mar por segundo
const SEED := 0x5EA

var _timer: Timer
var _lanes: Array = []             # {pts: PackedVector2Array, cum: PackedFloat32Array, total: float, phase: float, n: int}
var _building: bool = false
var _pending: Array = []           # [from_cell, to_cell]
var _t: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	z_index = 5
	add_to_group("fx_layers")
	_timer = Timer.new()
	FramePacer.register_timer(_timer, 0.07)
	_timer.timeout.connect(_tick)
	add_child(_timer)
	_timer.start()
	Events.state_loaded.connect(_reset)
	Events.month_changed.connect(_on_month)
	_reset()


func _reset() -> void:
	_lanes.clear()
	_pending.clear()
	_rng.seed = SEED


func _on_month(_d: Dictionary = {}) -> void:
	if Game.loaded and Game.sea_w > 0 and _lanes.size() < MAX_LANES and _pending.is_empty():
		_plan()


## Âncoras no mar: células de mar perto de províncias com doca ou estaleiro.
func _anchors() -> Array:
	var out: Array = []
	var seen := {}
	for p in Game.provinces:
		if p.owner_id < 0:
			continue
		if int(p.bld.get("dock", 0)) + int(p.bld.get("shipyard", 0)) <= 0:
			continue
		var c0: int = Game.cell_at(p.center)
		if c0 < 0:
			continue
		var found := -1
		for r in range(0, 6):
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					if maxi(absi(dx), absi(dy)) != r:
						continue
					var cc: int = c0 + dy * Game.sea_w + dx
					if cc >= 0 and Game.is_sea_cell(cc):
						found = cc
						break
				if found >= 0:
					break
			if found >= 0:
				break
		if found >= 0 and not seen.has(found):
			seen[found] = true
			out.append(found)
	return out


func _plan() -> void:
	if Game.sea_w <= 0 or Game.sea_h <= 0:
		return
	var anchors := _anchors()
	var want := MAX_LANES - _lanes.size()
	var tries := 0
	while _pending.size() < want and tries < want * 6:
		tries += 1
		var a := -1
		var b := -1
		if anchors.size() >= 2 and _rng.randf() < 0.75:
			a = int(anchors[_rng.randi() % anchors.size()])
			b = int(anchors[_rng.randi() % anchors.size()])
		else:
			a = _rng.randi() % (Game.sea_w * Game.sea_h)
			b = _rng.randi() % (Game.sea_w * Game.sea_h)
		if a == b or not Game.is_sea_cell(a) or not Game.is_sea_cell(b):
			continue
		var ca: Vector2 = Game.cell_center(a)
		var cb: Vector2 = Game.cell_center(b)
		var d: float = ca.distance_to(cb) / float(Game.sea_cell)
		if d < 8.0 or d > 45.0:
			continue
		_pending.append([a, b])


func _make_lane(a: int, b: int) -> void:
	var path: Array[int] = Game.find_sea_path(a, b)
	if path.size() < 6:
		return
	var pts := PackedVector2Array()
	pts.append(Game.cell_center(a))
	for c in path:
		pts.append(Game.cell_center(int(c)))
	var cum := PackedFloat32Array()
	var acc := 0.0
	cum.append(0.0)
	for i in range(1, pts.size()):
		acc += pts[i].distance_to(pts[i - 1])
		cum.append(acc)
	_lanes.append({"pts": pts, "cum": cum, "total": acc, "phase": _rng.randf(), "n": 1 + (_rng.randi() % 2)})


func _tick() -> void:
	if not Game.loaded:
		return
	var mv := get_parent() as MapView
	if mv == null or not is_visible_in_tree() or AppSettings.gfx_quality() < 2:
		return
	if _lanes.is_empty() and _pending.is_empty():
		_plan()
	# Monta as rotas aos poucos, uma por tique, para não travar o quadro.
	for i in LANES_PER_TICK:
		if _pending.is_empty():
			break
		var pr: Array = _pending.pop_back()
		_make_lane(int(pr[0]), int(pr[1]))
	if mv.zoom_level >= MIN_ZOOM:
		_t = float(Time.get_ticks_msec()) * 0.001
		queue_redraw()


func _draw() -> void:
	var t0 := PerfMonitor.begin()
	_paint()
	PerfMonitor.record("fx_ships", t0)


func _paint() -> void:
	if not Game.loaded or _lanes.is_empty():
		return
	var mv := get_parent() as MapView
	if mv == null or mv.zoom_level < MIN_ZOOM or AppSettings.gfx_quality() < 2:
		return
	if mv.mode != MapView.Mode.POLITICAL and mv.mode != MapView.Mode.TERRAIN:
		return
	var z: float = mv.zoom_level
	var view: Rect2 = get_canvas_transform().affine_inverse() * get_viewport_rect()
	view = view.grow(40.0 / z)
	var steam: bool = Game.clock.year >= 1850
	var s: float = 7.0 / z
	var speed: float = float(Game.sea_cell) * SPEED_CELLS
	var cap: int = 14 if AppSettings.gfx_quality() < 3 else 34
	var drawn := 0
	for lane in _lanes:
		var total: float = lane["total"]
		if total <= 1.0:
			continue
		var pts: PackedVector2Array = lane["pts"]
		var cum: PackedFloat32Array = lane["cum"]
		for k in int(lane["n"]):
			var x: float = _t * speed + (float(lane["phase"]) + float(k) * 0.5) * total * 2.0
			var u: float = fposmod(x, total * 2.0)
			var fwd: bool = u < total
			var d: float = u if fwd else total * 2.0 - u
			var i: int = 1
			while i < cum.size() - 1 and cum[i] < d:
				i += 1
			var seg: float = maxf(cum[i] - cum[i - 1], 0.001)
			var f: float = clampf((d - cum[i - 1]) / seg, 0.0, 1.0)
			var pos: Vector2 = pts[i - 1].lerp(pts[i], f)
			if not view.has_point(pos):
				continue
			var dir: Vector2 = (pts[i] - pts[i - 1]).normalized()
			if not fwd:
				dir = -dir
			_ship(pos, dir, s, steam, int(lane["phase"] * 997.0) + k)
			drawn += 1
			if drawn >= cap:
				return


func _ship(p: Vector2, dir: Vector2, s: float, steam: bool, seed_i: int) -> void:
	var nrm := Vector2(-dir.y, dir.x)
	# Esteira
	draw_polyline(PackedVector2Array([p - dir * s * 3.4, p - dir * s * 1.2]), Color(1, 1, 1, 0.28), maxf(s * 0.25, 0.4))
	var hull := PackedVector2Array([
		p + dir * s * 1.6, p + dir * s * 0.9 + nrm * s * 0.55, p - dir * s * 1.3 + nrm * s * 0.5,
		p - dir * s * 1.5 - nrm * s * 0.5, p + dir * s * 0.9 - nrm * s * 0.55])
	draw_colored_polygon(hull, Color(0.28, 0.20, 0.14) if not steam else Color(0.18, 0.18, 0.2))
	if steam:
		draw_rect(Rect2(p - Vector2(s * 0.25, s * 0.25), Vector2(s * 0.5, s * 0.5)), Color(0.85, 0.8, 0.7))
		var ph: float = fposmod(_t * 0.8 + float(seed_i % 7) * 0.3, 1.0)
		draw_circle(p - dir * s * (0.8 + ph * 2.2) - Vector2(0, s * (0.4 + ph)), s * (0.35 + ph * 0.5), Color(0.8, 0.8, 0.8, 0.45 * (1.0 - ph)))
	else:
		var sail := PackedVector2Array([p + nrm * s * 0.1 + dir * s * 0.7, p + nrm * s * 0.1 - dir * s * 0.9, p + nrm * s * 0.1 - dir * s * 0.1 + Vector2(0, -s * 1.5)])
		draw_colored_polygon(sail, Color(0.96, 0.94, 0.86))
