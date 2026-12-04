class_name FramePacer
extends Node
## Regulador de taxa de quadros (C8). Mede o tempo de quadro a cada janela de 2 s e, se o aparelho
## não aguenta, reduz a qualidade efetiva dos efeitos (AppSettings.gfx_reduce), espaça os timers de
## animação e trava em 30 FPS para o ritmo ficar uniforme. Só recupera depois de um tempo estável,
## com espera crescente, para não ficar oscilando. Não toca na simulação (lockstep intacto).

signal note(msg: String)

const WINDOW := 2.0
const BAD_MS := 24.0          # média acima disso (~<42 FPS) = sobrecarga
const GOOD_MS := 18.5         # média abaixo disso = folga
const MAX_REDUCE := 2
const HOLD_BASE := 30.0       # s de espera mínima antes de tentar subir de novo

var _acc := 0.0
var _frames := 0
var _worst := 0.0
var _bad_streak := 0
var _good_streak := 0
var _hold := 0.0
var _backoff := 1.0
var _cap30 := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	AppSettings.gfx_reduce = 0
	Engine.max_fps = 60


func _exit_tree() -> void:
	AppSettings.gfx_reduce = 0
	Engine.max_fps = 0


func _process(dt: float) -> void:
	_acc += dt
	_frames += 1
	_worst = maxf(_worst, dt)
	_hold = maxf(0.0, _hold - dt)
	if _acc < WINDOW:
		return
	var avg_ms: float = _acc / float(maxi(1, _frames)) * 1000.0
	var worst_ms: float = _worst * 1000.0
	_acc = 0.0
	_frames = 0
	_worst = 0.0
	if not get_window().has_focus():
		return
	evaluate(avg_ms, worst_ms)


## Decide com base na média da janela (separado para poder testar sem o laço de quadros).
func evaluate(avg_ms: float, worst_ms: float) -> void:
	PerfMonitor.record("quadro", Time.get_ticks_usec() - int(avg_ms * 1000.0))
	if avg_ms > BAD_MS:
		_bad_streak += 1
		_good_streak = 0
	elif avg_ms < GOOD_MS:
		_good_streak += 1
		_bad_streak = 0
	else:
		_bad_streak = 0
		_good_streak = 0
	if _bad_streak >= 2:
		_bad_streak = 0
		if AppSettings.gfx_reduce < mini(MAX_REDUCE, AppSettings.gfx_base()):
			_set_reduce(AppSettings.gfx_reduce + 1, avg_ms, worst_ms)
		elif not _cap30:
			_cap30 = true
			Engine.max_fps = 30
			note.emit("Trava em 30 FPS (media %.1f ms, pior %.0f ms)" % [avg_ms, worst_ms])
		_hold = HOLD_BASE * _backoff
		_backoff = minf(_backoff * 2.0, 8.0)
	elif _good_streak >= 5 and _hold <= 0.0:
		_good_streak = 0
		if _cap30:
			_cap30 = false
			Engine.max_fps = 60
			note.emit("Libera 60 FPS (media %.1f ms)" % avg_ms)
			_hold = HOLD_BASE * _backoff
		elif AppSettings.gfx_reduce > 0:
			_set_reduce(AppSettings.gfx_reduce - 1, avg_ms, worst_ms)
			_hold = HOLD_BASE * _backoff


func _set_reduce(v: int, avg_ms: float, worst_ms: float) -> void:
	AppSettings.gfx_reduce = v
	if is_inside_tree():
		apply_timer_scale(get_tree(), 1.0 + float(v))
	note.emit("Efeitos do mapa: nivel -%d (media %.1f ms, pior %.0f ms, qualidade efetiva %s)" % [v, avg_ms, worst_ms, AppSettings.GFX_NAMES[AppSettings.gfx_quality()]])
	if is_inside_tree():
		for n in get_tree().get_nodes_in_group("fx_layers"):
			if n is CanvasItem:
				(n as CanvasItem).queue_redraw()


## Espaça os timers de animação das camadas (grupo "fx_timers"; o tempo base fica no meta "base").
static func apply_timer_scale(tree: SceneTree, scale: float) -> void:
	for t in tree.get_nodes_in_group("fx_timers"):
		if t is Timer and t.has_meta("base"):
			(t as Timer).wait_time = float(t.get_meta("base")) * scale


## Registra o timer de uma camada para o regulador poder espaçá-lo.
static func register_timer(t: Timer, base: float) -> void:
	t.wait_time = base
	t.set_meta("base", base)
	t.add_to_group("fx_timers")
