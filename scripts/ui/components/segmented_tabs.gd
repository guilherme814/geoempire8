class_name SegmentedTabs
extends HBoxContainer
## Abas segmentadas (componente compartilhado das centrais Guerra/Diplomacia): uma linha de botões
## de alternância; só um fica ativo. Emite `selected(index)` e guarda a aba atual.

signal selected(index: int)

var current := 0
var _buttons: Array[Button] = []


func setup(labels: Array, start: int = 0) -> SegmentedTabs:
	add_theme_constant_override("separation", 6)
	var group := ButtonGroup.new()
	current = clampi(start, 0, maxi(0, labels.size() - 1))
	for i in labels.size():
		var b := UIKit.button(str(labels[i]), Vector2(0, 44))
		b.toggle_mode = true
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.button_pressed = i == current
		b.pressed.connect(_on_pressed.bind(i))
		add_child(b)
		_buttons.append(b)
	return self


func set_label(i: int, text: String) -> void:
	if i >= 0 and i < _buttons.size():
		_buttons[i].text = text


func _on_pressed(i: int) -> void:
	current = i
	selected.emit(i)
