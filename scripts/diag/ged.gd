class_name Ged
extends RefCounted
## GeoEmpire Economic Diagnostic (GED). Funções de LEITURA: não alteram o estado, não usam RNG e não
## dependem de autoloads (o jogo é passado como parâmetro `g`). Ver docs/GED.md.
## Separa violações MATEMÁTICAS (impossíveis ou quebra de regra) de alertas baseados em PARÂMETROS
## ESTIMADOS (que não são verdades econômicas).

const RULE_VERSIONS := {
	"labor": "E-C3a2 (v0.74.0)", "wage_pressure": "E-C3b (v0.75.0)", "factory_report": "building_report (v0.75.0)",
}
const TAX_REF := 10   # imposto de referência nos relatórios de fábrica (igual em todas as medições)

## Indicadores acompanhados com variação: [chave, rótulo, unidade]. "pct" = variação relativa em %,
## "pp" = diferença em pontos percentuais (para indicadores que já são %).
const TRACKED := [
	["pop", "População mundial", "pct"], ["countries", "Países vivos", "abs"],
	["unemployment_med", "Desemprego mediano (%)", "pp"], ["ext_out", "Produção extrativa", "pct"],
	["fact_n", "Fábricas", "pct"], ["fact_levels", "Níveis de fábrica", "pct"],
	["ext_levels", "Níveis de extração", "pct"], ["bld", "Outras construções (níveis)", "pct"],
	["wage_avg", "Salário médio (índice 100 = base)", "pp"], ["wage_press_pct", "Províncias com pressão salarial (%)", "pp"],
	["wage_share_pct", "Folha / receita das fábricas (%)", "pp"], ["fact_loss_pct", "Fábricas com prejuízo (%)", "pp"],
	["shortage_pct", "Províncias extrativas com escassez de trabalhadores (%)", "pp"], ["staff_avg", "Preenchimento médio (%)", "pp"],
	["treasury", "Tesouro total", "pct"], ["income", "Receita mensal dos Estados", "pct"], ["expense", "Despesa mensal dos Estados", "pct"],
]


@warning_ignore("integer_division")
static func world_snapshot(g) -> Dictionary:
	var s := {"countries": 0, "pop": 0, "prov_owned": 0, "prov_jobs": 0, "jobs_workers": 0, "pool": 0,
		"press_n": 0, "wage_sum": 0, "ext_n": 0, "under100": 0, "staff_sum": 0, "ext_out": 0, "labor_loss": 0,
		"fact_n": 0, "fact_rev": 0, "fact_inp": 0, "fact_wag": 0, "fact_op": 0, "fact_loss": 0,
		"fact_levels": 0, "ext_levels": 0, "bld": 0, "treasury": 0, "income": 0, "expense": 0, "debt": 0}
	var un: Array = []
	for c in g.countries:
		if not c.is_alive():
			continue
		s["countries"] += 1
		s["treasury"] += int(c.treasury)
		s["income"] += int(c.last_income)
		s["expense"] += int(c.last_expense)
		s["debt"] += int(c.debt)
		un.append(int(g.unemployment_pct(c)))
	un.sort()
	for p in g.provinces:
		if p.owner_id < 0:
			continue
		s["prov_owned"] += 1
		s["pop"] += int(p.population)
		var lv: Dictionary = p._extraction_levels()
		var ext_l: int = int(lv["mine"]) + int(lv["farm"]) + int(lv["logging"]) + int(lv["workshop"])
		s["ext_levels"] += ext_l
		s["fact_levels"] += int(p.factory_level)
		for k in Province.EXTRA_KINDS:
			s["bld"] += int(p.bld.get(k, 0))
		var jobs: int = p.total_jobs()
		if jobs > 0:
			s["prov_jobs"] += 1
			s["jobs_workers"] += jobs * Province.WORKERS_PER_JOB
			s["pool"] += p.labor_pool_base()
			var wm: int = p.wage_pressure_pct()
			s["wage_sum"] += wm
			if wm > 100:
				s["press_n"] += 1
		if ext_l > 0:
			var out: int = p.units() + p.side_timber()
			s["ext_n"] += 1
			s["ext_out"] += out
			var st: int = p.staffing_pct()
			s["staff_sum"] += st
			if st < 100:
				s["under100"] += 1
			s["labor_loss"] += maxi(0, p.output_at_staffing(100) - out)
		if p.factory != "" and p.factory_level > 0:
			var rp: Dictionary = p.building_report(p.factory, p.factory_level, TAX_REF)
			s["fact_n"] += 1
			s["fact_rev"] += int(rp["revenue"])
			s["fact_inp"] += int(rp["inputs_cost"])
			s["fact_wag"] += int(rp["wages"])
			s["fact_op"] += int(rp["operating"])
			if int(rp["operating"]) < 0:
				s["fact_loss"] += 1
	s["unemployment_med"] = int(un[un.size() / 2]) if un.size() > 0 else 0
	s["unemployment_max"] = int(un[un.size() - 1]) if un.size() > 0 else 0
	s["wage_avg"] = int(s["wage_sum"]) / maxi(1, int(s["prov_jobs"]))
	s["wage_press_pct"] = int(s["press_n"]) * 100 / maxi(1, int(s["prov_jobs"]))
	s["wage_share_pct"] = int(s["fact_wag"]) * 100 / maxi(1, int(s["fact_rev"]))
	s["fact_loss_pct"] = int(s["fact_loss"]) * 100 / maxi(1, int(s["fact_n"]))
	s["shortage_pct"] = int(s["under100"]) * 100 / maxi(1, int(s["ext_n"]))
	s["staff_avg"] = int(s["staff_sum"]) / maxi(1, int(s["ext_n"]))
	return s


## Variações entre dois instantâneos: pct (relativa), pp (pontos percentuais) ou abs.
static func deltas(prev: Dictionary, cur: Dictionary) -> Array:
	var out: Array = []
	for t in TRACKED:
		var k: String = t[0]
		var a: int = int(prev.get(k, 0))
		var b: int = int(cur.get(k, 0))
		var d: float = 0.0
		if t[2] == "pct":
			d = (float(b - a) * 100.0 / float(a)) if a != 0 else 0.0
		else:
			d = float(b - a)
		out.append({"key": k, "label": t[1], "unit": t[2], "prev": a, "cur": b, "delta": snappedf(d, 0.1)})
	return out


## Rastro de uma fábrica: identidade, entradas, regra, modificadores, resultado e a checagem contábil.
static func factory_trace(p, tax_pct: int = TAX_REF) -> Dictionary:
	var rep: Dictionary = p.building_report(p.factory, p.factory_level, tax_pct)
	var wt: Dictionary = p.wage_trace()
	var ident: bool = int(rep["operating"]) == int(rep["revenue"]) - int(rep["inputs_cost"]) - int(rep["wages"])
	return {
		"identidade": {"provincia": int(p.id), "nome": str(p.name), "pais": int(p.owner_id), "construcao": str(p.factory), "nivel": int(p.factory_level)},
		"regra": {"nome": "building_report (fabrica)", "versao": RULE_VERSIONS["factory_report"], "origem": "Province.building_report"},
		"entradas": {"unidades": int(rep["units"]), "produto": str(rep["product"]), "insumos": rep["inputs"],
			"folha_base_pct_da_receita": int(Province.WAGE_PCT.get(p.factory, 0)), "imposto_ref_pct": tax_pct},
		"modificadores": {"metodo_saida_pct": int(p.method_pct("out")), "metodo_insumo_pct": int(p.method_pct("inp")),
			"multiplicador_salarial_pct": int(wt["mult"]), "subsidio": int(rep["subsidy"])},
		"salario": wt,
		"resultado": {"receita": int(rep["revenue"]), "insumos": int(rep["inputs_cost"]), "folha": int(rep["wages"]),
			"outros_custos": 0, "operacional": int(rep["operating"]), "imposto": int(rep["tax"]), "estado": int(rep["state_income"])},
		"outros_custos_modelados": false,
		"identidade_contabil_ok": ident,
	}


## Verificações matemáticas (impossível / quebra de regra / corrupção): agrega por código com exemplos.
static func check_math(g) -> Dictionary:
	var found := {}
	var ncountries: int = g.countries.size()
	for c in g.countries:
		if not c.is_alive():
			continue
		for pid in c.province_ids:
			var q = g.provinces[int(pid)]
			if q.owner_id != c.id:
				_add(found, "dono_inconsistente", "critico", "corrupcao_estado", "pais %d lista a provincia %d, dono %d" % [c.id, int(pid), q.owner_id])
		for k in c.mat_stock.keys():
			if int(c.mat_stock[k]) < 0:
				_add(found, "estoque_negativo", "critico", "valor_impossivel", "pais %d, bem %s = %d" % [c.id, str(k), int(c.mat_stock[k])])
	for p in g.provinces:
		if p.owner_id >= ncountries:
			_add(found, "dono_invalido", "critico", "corrupcao_estado", "provincia %d, dono %d" % [p.id, p.owner_id])
		if p.owner_id < 0:
			continue
		if p.population < 0:
			_add(found, "populacao_negativa", "critico", "valor_impossivel", "provincia %d = %d" % [p.id, p.population])
		if p.factory_level < 0 or p.factory_level > Province.MAX_BUILDING:
			_add(found, "nivel_fabrica_fora_do_intervalo", "critico", "valor_impossivel", "provincia %d nivel %d" % [p.id, p.factory_level])
		for k in Province.EXTRA_KINDS:
			var l: int = int(p.bld.get(k, 0))
			if l < 0 or l > Province.MAX_BUILDING:
				_add(found, "nivel_construcao_fora_do_intervalo", "critico", "valor_impossivel", "provincia %d %s=%d" % [p.id, k, l])
		var st: int = p.staffing_pct()
		if st < Province.STAFF_MIN or st > 100:
			_add(found, "preenchimento_fora_do_intervalo", "critico", "quebra_de_regra", "provincia %d = %d" % [p.id, st])
		var wt: Dictionary = p.wage_trace()
		var m: int = int(wt["mult"])
		if m < 100 or m > Province.WAGE_MAX_PCT:
			_add(found, "salario_fora_do_intervalo", "critico", "quebra_de_regra", "provincia %d mult %d" % [p.id, m])
		if m > 100 and int(wt["use_pct"]) <= Province.WAGE_SLACK_PCT:
			_add(found, "salario_sem_concorrencia", "critico", "quebra_de_regra", "provincia %d mult %d uso %d%%" % [p.id, m, int(wt["use_pct"])])
		if p.factory != "" and p.factory_level > 0:
			var tr: Dictionary = factory_trace(p)
			if not bool(tr["identidade_contabil_ok"]):
				_add(found, "identidade_contabil_fabrica", "critico", "quebra_de_regra", "provincia %d" % p.id)
	return found


static func _add(found: Dictionary, code: String, nivel: String, tipo: String, detail: String) -> void:
	if not found.has(code):
		found[code] = {"nivel": nivel, "tipo": tipo, "base": "matematica", "count": 0, "exemplos": []}
	found[code]["count"] += 1
	if (found[code]["exemplos"] as Array).size() < 5:
		(found[code]["exemplos"] as Array).append(detail)


## Rastros de cálculo: as `n` fábricas com maior prejuízo e as `n` províncias com maior pressão salarial.
static func collect_traces(g, year: int, n: int = 5) -> Dictionary:
	var fl: Array = []
	var wl: Array = []
	for p in g.provinces:
		if p.owner_id < 0:
			continue
		if p.factory != "" and p.factory_level > 0:
			fl.append([int(p.building_report(p.factory, p.factory_level, TAX_REF)["operating"]), p])
		var wt: Dictionary = p.wage_trace()
		if int(wt["mult"]) > 100:
			wl.append([int(wt["mult"]), p])
	fl.sort_custom(func(a, b): return a[0] < b[0])
	wl.sort_custom(func(a, b): return a[0] > b[0])
	var out_f: Array = []
	for i in mini(n, fl.size()):
		out_f.append(factory_trace(fl[i][1]))
	var out_w: Array = []
	for i in mini(n, wl.size()):
		var q = wl[i][1]
		out_w.append({"provincia": int(q.id), "nome": str(q.name), "pais": int(q.owner_id), "salario": q.wage_trace()})
	return {"ano": year, "piores_fabricas": out_f, "maior_pressao_salarial": out_w}
