class_name TouchScroll
extends ScrollContainer
## ScrollContainer com rolagem por toque estilo celular: arrastar em QUALQUER lugar do conteúdo
## (inclusive sobre botões e cartões) rola, com inércia; um toque rápido ainda aciona o botão.
##
## Entrada: no celular usa InputEventScreenTouch/ScreenDrag (um dedo por vez, como o MapCamera);
## o mouse "emulado a partir do toque" é ignorado aqui (evita contar o mesmo gesto duas vezes),
## e o mouse real do PC continua funcionando. Ao arrastar, o evento é consumido: o mapa não se mexe.
## A lógica do gesto fica em TouchGesture (testada sem interface).

const MOUSE_ID := -100

var _g := TouchGesture.new()
var _carry := 0.0


func _ready() -> void:
	set_process(false)
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	follow_focus = false
	visibility_changed.connect(_on_visibility)


func _exit_tree() -> void:
	_stop_all()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_stop_all()


func _on_visibility() -> void:
	if not is_visible_in_tree():
		_stop_all()


func _stop_all() -> void:
	_g.cancel()
	_carry = 0.0
	set_process(false)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.canceled:
			_stop_all()
		elif st.pressed:
			_on_press(st.index, st.position)
		else:
			_on_release(st.index)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_on_move(sd.index, sd.position, sd)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_on_press(MOUSE_ID, mb.position)
		else:
			_on_release(MOUSE_ID)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
			if _g.active and _g.index == MOUSE_ID:
				_g.cancel()
			return
		_on_move(MOUSE_ID, mm.position, mm)


func _on_press(i: int, pos: Vector2) -> void:
	set_process(false)
	_carry = 0.0
	_g.press(i, pos, get_global_rect().has_point(pos))


func _on_move(i: int, pos: Vector2, ev: InputEvent) -> void:
	var r := _g.move(i, pos)
	if bool(r["started_now"]):
		_cancel_pressed_buttons(self)
	var dy: float = r["dy"]
	if _g.dragging:
		scroll_vertical -= int(dy)
		get_viewport().set_input_as_handled()   # o mapa não recebe este arrasto


func _on_release(i: int) -> void:
	var r := _g.release(i)
	if bool(r["was_drag"]):
		get_viewport().set_input_as_handled()
	if bool(r["fling"]):
		set_process(true)


func _process(_delta: float) -> void:
	var r := _g.fling_step(_carry)
	_carry = r["carry"]
	scroll_vertical -= int(r["step"])
	if _g.speed == 0.0:
		set_process(false)


## Ao começar a arrastar, cancela o "pressionado" do botão sob o dedo (para não disparar ao soltar).
func _cancel_pressed_buttons(n: Node) -> void:
	for ch in n.get_children():
		if ch is BaseButton:
			var b := ch as BaseButton
			var mode := b.get_draw_mode()
			if mode == BaseButton.DRAW_PRESSED or mode == BaseButton.DRAW_HOVER_PRESSED:
				var was_disabled := b.disabled
				b.disabled = true
				b.set_deferred("disabled", was_disabled)
		_cancel_pressed_buttons(ch)
