class_name HudFormat
extends RefCounted
## Apresentacao pura da HUD (HUD-1): cor/texto a partir de um valor. Sem estado, sem nos, sem autoload,
## sem regra de jogo: o que depende de regra (ex.: limiar de revolta) entra por parametro.
## Extraido de hud.gd sem mudanca de comportamento; coberto por testes no acceptance_test.


static func signed_color(v: int) -> Color:
	return UIKit.POS if v > 0 else (UIKit.NEG if v < 0 else UIKit.TEXT)


static func sat_color(v: int) -> Color:
	if v >= 60:
		return UIKit.POS
	if v >= 40:
		return UIKit.WARN
	return UIKit.NEG


## `revolt_threshold` = Game.REVOLT_STABILITY (regra do jogo; a HUD so repassa).
static func stability_text(v: int, revolt_threshold: int) -> String:
	if v >= 70:
		return "Estável"
	if v >= 50:
		return "Tranquilo"
	if v >= 40:
		return "Inquieto"
	if v >= revolt_threshold:
		return "Instável: a arrecadação cai"
	return "Revolta iminente"


@warning_ignore("integer_division")
static func rank_fmt(kind: String, v: int) -> String:
	match kind:
		"pc": return "%.2f" % (float(v) / 100.0)
		"pop":
			if v >= 1000000000:
				return "%.2f bi" % (float(v) / 1000000000.0)
			if v >= 1000000:
				return "%.1f mi" % (float(v) / 1000000.0)
			return "%d mil" % (v / 1000)
		"money": return Money.fmt(v)
		"reg": return "%d reg." % v
		"liv": return "%.1f" % (float(v) / 10.0)
		"lit": return "%.1f%%" % (float(v) / 10.0)
		"pct": return "%d%%" % v
	return Money.fmt(v) if kind == "gdp" else str(v)


## Linhas de conteúdo do changelog (sem marcação), para o cartão e a tela de novidades.
static func news_lines(body: String) -> PackedStringArray:
	var out := PackedStringArray()
	for raw in body.split("\n"):
		var t := raw.strip_edges()
		if t.begins_with("## ") or t == "":
			continue
		out.append(t.trim_prefix("- ").replace("**", ""))
	return out


static func news_summary(body: String) -> String:
	var ls := news_lines(body)
	return ls[0] if ls.size() > 0 else "Veja as novidades desta versão."
