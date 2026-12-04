class_name UiLayout
extends RefCounted
## Regras puras de layout adaptativo da HUD (C7): densidade da barra superior, margens seguras mínimas
## e tamanhos de botão por altura de tela. Sem nós nem autoloads, para poder testar.

enum Density { FULL, COMPACT, MICRO }

const MIN_INSET := Vector4(8.0, 0.0, 8.0, 16.0)   # esquerda, topo, direita, base (gestos/cantos)


## Primeiro modo em que a barra cabe; se nenhum couber, o mais compacto.
static func pick_density(needed: Array, avail: float) -> int:
	for i in needed.size():
		if float(needed[i]) <= avail:
			return i
	return maxi(0, needed.size() - 1)


## Margens seguras com um piso mínimo (aparelhos que não informam a área segura).
static func clamp_inset(raw: Vector4) -> Vector4:
	return Vector4(maxf(raw.x, MIN_INSET.x), maxf(raw.y, MIN_INSET.y), maxf(raw.z, MIN_INSET.z), maxf(raw.w, MIN_INSET.w))


## Telas baixas (paisagem de celular) usam botões menores.
static func is_short(viewport_h: float) -> bool:
	return viewport_h < 800.0


static func dock_button_h(viewport_h: float) -> float:
	return 52.0 if is_short(viewport_h) else 60.0


static func side_button_size(viewport_h: float) -> Vector2:
	return Vector2(70, 54) if is_short(viewport_h) else Vector2(78, 62)


## Largura útil do cartão lateral: no máximo 290 e no máximo 38% da tela.
static func side_card_w(viewport_w: float) -> float:
	return minf(290.0, viewport_w * 0.38)
