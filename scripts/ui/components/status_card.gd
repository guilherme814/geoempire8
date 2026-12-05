class_name StatusCard
extends RefCounted
## Blocos visuais reaproveitados pelas centrais: cartão com título, "pílula" de indicador e
## cor semântica por faixa. Só apresentação; nenhum cálculo de regra.


static func color_for_ratio(pct: int) -> Color:
	if pct >= 75:
		return UIKit.POS
	if pct >= 35:
		return UIKit.GOLD
	return UIKit.NEG


## Cartão (CardPanel) com cabeçalho; devolve a coluna interna para receber o conteúdo.
static func card(parent: Control, title: String, icon_kind: String = "") -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.theme_type_variation = "CardPanel"
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(pc)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	pc.add_child(col)
	if title != "":
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		if icon_kind != "":
			h.add_child(UiIcon.make(icon_kind, 22, UIKit.GOLD))
		h.add_child(UIKit.serif_label(title, 19, UIKit.GOLD))
		col.add_child(h)
	return col


## Indicador compacto: valor grande + legenda pequena.
static func stat(value: String, caption: String, color: Color = UIKit.TEXT) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UIKit.label(value, 24, color))
	v.add_child(UIKit.label(caption, 13, UIKit.TEXT_DIM))
	return v


static func note(text: String, color: Color = UIKit.TEXT_DIM, size: int = 15) -> Label:
	var l := UIKit.label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
