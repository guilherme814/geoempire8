class_name TouchGesture
extends RefCounted
## Máquina de estados PURA do gesto de rolagem (sem nós/autoloads; testada no teste headless).
## Um único dedo rola; um segundo dedo, cancelamento do sistema ou perda de foco encerram o gesto.

const DRAG_START_PX := 12.0
const HORIZONTAL_BIAS := 1.5     # arrasto mais horizontal que vertical não é rolagem vertical
const FRICTION := 0.92
const MIN_SPEED := 0.6
const FLING_MIN := MIN_SPEED * 3.0

var active: bool = false         # dedo apoiado dentro da área
var dragging: bool = false       # passou do limiar: é rolagem (e não um toque)
var abandoned: bool = false      # gesto horizontal: deixa passar para quem quiser
var index: int = -1
var speed: float = 0.0
var _press := Vector2.ZERO
var _last := Vector2.ZERO


func press(i: int, pos: Vector2, inside: bool) -> void:
	speed = 0.0                   # novo gesto interrompe a inércia
	if active and i != index:
		cancel()                  # segundo dedo: não é rolagem de lista
		return
	if not inside:
		cancel()
		return
	active = true
	dragging = false
	abandoned = false
	index = i
	_press = pos
	_last = pos


## Devolve o deslocamento vertical (px) a aplicar agora; 0 se ainda não é rolagem.
## `started_now` fica true no quadro em que o arrasto começa (para cancelar o botão sob o dedo).
func move(i: int, pos: Vector2) -> Dictionary:
	var out := {"dy": 0.0, "started_now": false}
	if not active or i != index or abandoned:
		return out
	if not dragging:
		var d := pos - _press
		if absf(d.x) > DRAG_START_PX and absf(d.x) > absf(d.y) * HORIZONTAL_BIAS:
			abandoned = true
			return out
		if absf(d.y) <= DRAG_START_PX:
			return out
		dragging = true
		out["started_now"] = true
	var dy := pos.y - _last.y
	_last = pos
	speed = lerpf(speed, dy, 0.5)
	out["dy"] = dy
	return out


## Fim do gesto. Devolve {"was_drag", "fling"}: se foi arrasto e se há inércia a continuar.
func release(i: int) -> Dictionary:
	var out := {"was_drag": false, "fling": false}
	if not active or i != index:
		return out
	out["was_drag"] = dragging
	out["fling"] = dragging and absf(speed) > FLING_MIN
	active = false
	dragging = false
	abandoned = false
	index = -1
	if not out["fling"]:
		speed = 0.0
	return out


## Interrupção (toque cancelado, foco perdido, painel fechado): sem inércia nem arrasto pendente.
func cancel() -> void:
	active = false
	dragging = false
	abandoned = false
	index = -1
	speed = 0.0


## Um passo da inércia: devolve o deslocamento inteiro e atualiza a velocidade; speed 0 = parou.
func fling_step(carry: float) -> Dictionary:
	var c := carry + speed
	var step := int(c)
	c -= step
	speed *= FRICTION
	if absf(speed) < MIN_SPEED:
		speed = 0.0
	return {"step": step, "carry": c}
