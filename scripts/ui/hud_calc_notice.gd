class_name HudCalcNotice
extends PanelContainer
## Aviso "calculando" no canto inferior direito durante o fechamento semestral (HUD-2, modulo separado).
## So apresentacao: mostra/esconde por sinais; nao le nem escreve estado de simulacao.
var _label: Label
var _dots: int = 0
var _t: float = 0.0


func _init() -> void:
	theme_type_variation = "BannerPanel"
	anchor_left = 1.0
	anchor_right = 1.0
	anchor_top = 1.0
	anchor_bottom = 1.0
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_right = -12.0
	offset_bottom = -12.0
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 50
	_label = UIKit.label("", 17, UIKit.TEXT)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size = Vector2(250, 0)
	add_child(_label)
	set_process(false)


static func text_for(year: int, half: int, dots: int) -> String:
	return "Calculando a economia\n%dº semestre de %d%s\nO jogo está pausado." % [half, year, ".".repeat(clampi(dots, 0, 3))]


func begin(year: int, half: int) -> void:
	_dots = 0
	_t = 0.0
	_year = year
	_half = half
	_label.text = text_for(year, half, 0)
	visible = true
	set_process(true)


func finish(_report: Dictionary = {}) -> void:
	visible = false
	set_process(false)


var _year: int = 0
var _half: int = 0


func _process(delta: float) -> void:
	_t += delta
	if _t >= 0.4:
		_t = 0.0
		_dots = (_dots + 1) % 4
		_label.text = text_for(_year, _half, _dots)
