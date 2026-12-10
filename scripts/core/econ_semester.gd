class_name EconSemester
extends RefCounted
## Balanco semestral da economia (somente leitura; sem autoload; nao altera a simulacao nem entra no hash).
## Le linhas do historico analitico do EconomyManager (gdp_real, monthly_balance, treasury) e responde:
## o PIB real cresceu em 6 meses? o saldo acumulado foi negativo de verdade (tesouro caiu)? isso se repete?
## Obs.: o historico dos paises controlados pela IA e gravado em rodizio de 6 meses; para eles o saldo da janela
## e o do ultimo mes (aproximado). Para o jogador o historico e mensal.
## Limiares sao ESTIMATIVAS de jogo (nao ha fonte historica): estagnacao = variacao dentro de +-1,0%.
const STAGNATION_X10 := 10       # |crescimento| <= 1,0% em 6 meses
const CONTRACTION_X10 := -30     # queda >= 3,0% em 6 meses


static func _mi(row: Dictionary) -> int:
	return int(row.get("year", 0)) * 12 + int(row.get("month", 0))


## Crescimento percentual x10 (inteiro): (b - a) * 1000 / a. Sem base valida -> 0.
static func growth_x10(a: int, b: int) -> int:
	if a <= 0:
		return 0
	return (b - a) * 1000 / a


## Analisa a janela de 6 meses que termina na ultima linha. `rows` = historico (mais antigo primeiro).
## Retorna {ok, growth_x10, net_6m, treasury_delta, flags[], recurrent[], year, month}.
static func analyze(rows: Array) -> Dictionary:
	var out := {"ok": false, "growth_x10": 0, "net_6m": 0, "treasury_delta": 0, "flags": [], "recurrent": [], "year": 0, "month": 0}
	if rows.size() < 2:
		return out
	var last: Dictionary = rows[rows.size() - 1]
	var li := _mi(last)
	var base: Dictionary = {}
	for r in rows:
		if _mi(r) == li - 6:
			base = r
			break
	if base.is_empty():
		return out
	out["ok"] = true
	out["year"] = int(last.get("year", 0))
	out["month"] = int(last.get("month", 0))
	out["growth_x10"] = growth_x10(int(base.get("gdp_real", 0)), int(last.get("gdp_real", 0)))
	out["treasury_delta"] = int(last.get("treasury", 0)) - int(base.get("treasury", 0))
	var net := 0
	for r in rows:
		var m := _mi(r)
		if m > li - 6 and m <= li:
			net += int(r.get("monthly_balance", 0))
	out["net_6m"] = net
	var flags: Array = []
	var g: int = int(out["growth_x10"])
	if g <= CONTRACTION_X10:
		flags.append("contraction")
	elif absi(g) <= STAGNATION_X10:
		flags.append("stagnation")
	# deficit "real": o saldo contabil foi negativo E o tesouro de fato caiu (nao so contabilidade).
	if net < 0 and int(out["treasury_delta"]) < 0:
		flags.append("real_deficit")
	out["flags"] = flags
	# Recorrencia: o semestre anterior (janela que termina 6 meses antes) tinha o mesmo sinal?
	var prev_rows: Array = []
	for r in rows:
		if _mi(r) <= li - 6:
			prev_rows.append(r)
	if prev_rows.size() >= 2:
		var pa: Dictionary = analyze_core(prev_rows)
		var rec: Array = []
		for f in flags:
			if f in pa.get("flags", []):
				rec.append(f)
		out["recurrent"] = rec
	return out


## Nucleo sem recorrencia (so as flags de uma janela): usado para o semestre anterior.
static func analyze_core(rows: Array) -> Dictionary:
	var out := {"flags": []}
	if rows.size() < 2:
		return out
	var last: Dictionary = rows[rows.size() - 1]
	var li := _mi(last)
	var base: Dictionary = {}
	for r in rows:
		if _mi(r) == li - 6:
			base = r
			break
	if base.is_empty():
		return out
	var g := growth_x10(int(base.get("gdp_real", 0)), int(last.get("gdp_real", 0)))
	var net := 0
	for r in rows:
		var m := _mi(r)
		if m > li - 6 and m <= li:
			net += int(r.get("monthly_balance", 0))
	var td := int(last.get("treasury", 0)) - int(base.get("treasury", 0))
	var flags: Array = []
	if g <= CONTRACTION_X10:
		flags.append("contraction")
	elif absi(g) <= STAGNATION_X10:
		flags.append("stagnation")
	if net < 0 and td < 0:
		flags.append("real_deficit")
	out["flags"] = flags
	return out


static func flag_text(f: String) -> String:
	match f:
		"stagnation": return "estagnação"
		"contraction": return "contração"
		"real_deficit": return "déficit real"
	return f


## Texto curto para o jogador (aviso e log). `half` = 1 ou 2; `year` do semestre encerrado.
static func summary_text(a: Dictionary, year: int, half: int) -> String:
	if not bool(a.get("ok", false)):
		return "Balanço do %dº semestre de %d: histórico insuficiente." % [half, year]
	var g: int = int(a["growth_x10"])
	var s := "Balanço do %dº semestre de %d: PIB real %s%d,%d%%" % [half, year, "+" if g >= 0 else "-", absi(g) / 10, absi(g) % 10]
	s += " · saldo %+d" % int(a["net_6m"])
	var fl: Array = a["flags"]
	if not fl.is_empty():
		var names: Array = []
		for f in fl:
			names.append(flag_text(str(f)) + (" recorrente" if f in a["recurrent"] else ""))
		s += " · " + ", ".join(names)
	return s
