class_name AiEconomy
extends RefCounted
## Inteligência econômica da IA (GEAI): política fiscal e prioridades de investimento moldadas
## pela personalidade do país e pelo estado de guerra. Só lê o estado do jogo (sem rng).
##   - Impostos: sobem na crise (ou na guerra com caixa curto) enquanto a estabilidade aguenta, e
##     descem com folga de caixa para a população e a economia respirarem.
##   - Investimento: a ordem de construção muda com a personalidade (comerciantes priorizam
##     mercados/portos/bancos; estratégicos, educação; agressivos, minas e telégrafos) e, em
##     guerra, suprimentos (depósitos), fazendas, minas e madeira vêm primeiro.

const TAX_MIN := 12
const TAX_MAX := 45
const TRADE_TAGS := ["GBR", "NED", "POR", "DEN", "SWE", "USA", "BEL", "HAW", "OMA"]

const PRIORITY := {
	"aggressive": ["mine", "telegraph", "farm"],
	"cautious": ["farm", "hospital", "market"],
	"defensive": ["farm", "hospital", "depot"],
	"opportunist": ["market", "bank", "dock"],
	"strategic": ["school", "university", "library"],
}
const WAR_FIRST := ["depot", "farm", "mine", "logging"]
const TRADE_FIRST := ["market", "dock", "bank"]


## Estabilidade mínima para a IA ainda subir impostos, por personalidade.
static func _stab_floor(pers: String) -> int:
	match pers:
		"aggressive", "opportunist":
			return 35
		"cautious", "defensive":
			return 48
	return 42


## Pura: nova alíquota (±1/±2 por mês). `months` = tesouro em meses de despesa.
@warning_ignore("integer_division")
static func tax_step(tax: int, net: int, treasury: int, expense: int, stability: int, at_war: bool, pers: String) -> int:
	var months: int = treasury / maxi(1, expense)
	var floor_: int = _stab_floor(pers)
	var want := tax
	var crisis: bool = treasury < 0 or (net < 0 and months < 3)
	if crisis:
		if stability >= floor_:
			want = tax + 2
	elif at_war and months < 6 and net <= 0:
		if stability >= floor_:
			want = tax + 1
	elif months > 24 or (months > 14 and net > 0 and stability < 70):
		want = tax - 1
	return clampi(want, TAX_MIN, TAX_MAX)


## Meses de caixa disponíveis. Valor negativo significa insolvência corrente.
@warning_ignore("integer_division")
static func cash_runway_months(treasury: int, expense: int, income: int) -> int:
	return EconomicRules.cash_runway_months(treasury, expense, income)

## Classificação determinística da tensão financeira: 0 normal, 1 atenção, 2 crise, 3 pânico.
@warning_ignore("integer_division")
static func crisis_level(treasury: int, income: int, expense: int, debt: int, interest: int, inflation: int, panic_left: int) -> int:
	return EconomicRules.crisis_level(treasury, income, expense, debt, interest, inflation, panic_left)

## Delegação para regras fiscais compartilhadas, sem duplicar a política.
static func review_budget(c, crisis: int, at_war: bool) -> bool:
	return EconomicRules.review_budget(c, crisis, at_war)

## Ordem de construção: kinds preferidos primeiro (só os que já estão na ordem base).
static func build_order(base: Array, pers: String, at_war: bool, tag: String) -> Array:
	var front: Array = []
	if at_war:
		front.append_array(WAR_FIRST)
	if TRADE_TAGS.has(tag):
		front.append_array(TRADE_FIRST)
	front.append_array(PRIORITY.get(pers, []))
	var out: Array = []
	for k in front:
		if base.has(k) and not out.has(k):
			out.append(k)
	for k in base:
		if not out.has(k):
			out.append(k)
	return out


## Pressão relativa de um bem: positivo = escassez, negativo = excedente.
@warning_ignore("integer_division")
static func market_pressure_score(supply: int, demand: int) -> int:
	return EconomicRules.market_pressure_score(supply, demand)

## Reordena investimentos pela pressão real do mercado nacional, sem RNG.
## Prioriza bens com déficit e evita expandir setores já saturados ou sem insumos.
@warning_ignore("integer_division")
static func build_order_for_country(g: Node, country, base: Array, pers: String, at_war: bool) -> Array:
	var tables: Array = g.market_tables_cached()
	if tables.size() < 2 or country.id >= tables[0].size():
		return build_order(base, pers, at_war, country.tag)
	var supply: Dictionary = tables[0][country.id]
	var demand: Dictionary = tables[1][country.id]
	var rows: Array = []
	var unemployment: int = g.unemployment_pct(country)
	for kind in base:
		var score := 0
		var output_goods: Array = []
		if kind == "mine" or kind == "farm" or kind == "workshop":
			for pid in country.province_ids:
				var p = g.provinces[int(pid)]
				if p.ctrl >= 0:
					continue
				if p.can_host(kind) and p.resource_type != "" and not output_goods.has(p.resource_type):
					output_goods.append(p.resource_type)
		elif kind == "logging":
			if g.goods_list().has("timber"):
				output_goods.append("timber")
		elif Province.FACTORIES.has(kind):
			output_goods.append(str(Province.FACTORIES[kind]["out"]))
		if not output_goods.is_empty():
			var best_output := -100
			for good in output_goods:
				var s: int = int(supply.get(good, 0))
				var d: int = int(demand.get(good, 0))
				best_output = maxi(best_output, market_pressure_score(s, d))
			score += best_output
		if Province.FACTORIES.has(kind):
			var inputs: Dictionary = Province.FACTORIES[kind]["inputs"]
			for good in inputs.keys():
				var s: int = int(supply.get(str(good), 0))
				var d: int = int(demand.get(str(good), 0))
				var input_shortage: int = maxi(0, d - s) * 100 / maxi(1, d)
				score -= input_shortage / 2
		if PRIORITY.get(pers, []).has(kind):
			score += 18
		if at_war and WAR_FIRST.has(kind):
			score += 28
		if TRADE_TAGS.has(country.tag) and TRADE_FIRST.has(kind):
			score += 8
		if unemployment >= 10 and (kind == "farm" or kind == "mine" or kind == "logging" or Province.FACTORIES.has(kind)):
			score += mini(24, (unemployment - 8) * 2)
		if int(country.poverty) >= 70 and (kind == "farm" or kind == "logging"):
			score += 10
		# Não expande uma cadeia já excedentária apenas porque sobrou tesouro.
		# Edifícios públicos sem produto de mercado continuam elegíveis.
		if not output_goods.is_empty() and score <= 0:
			continue
		rows.append({"kind": kind, "score": score, "order": base.find(kind)})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["score"]) == int(b["score"]):
			return int(a["order"]) < int(b["order"])
		return int(a["score"]) > int(b["score"])
	)
	var result: Array = []
	for row in rows:
		result.append(str(row["kind"]))
	return result


## Limita aumentos tributarios que agravariam uma crise de preços ou de renda.
static func constrain_tax_step(current_tax: int, proposed_tax: int, inflation: int, poverty: int, strikes: int, panic_left: int) -> int:
	return EconomicRules.constrain_tax_step(current_tax, proposed_tax, inflation, poverty, strikes, panic_left, TAX_MIN, TAX_MAX)

## Revisão mensal: ajusta a alíquota do país (IA).
static func review_taxes(g: Node, c) -> void:
	var pers := AiWar.personality_key(g, c)
	var net: int = int(c.last_income) - int(c.last_expense)
	var next_tax: int = tax_step(int(c.tax_pct), net, int(c.treasury), int(c.last_expense), int(c.stability), not g.wars_of(c.id).is_empty(), pers)
	c.tax_pct = constrain_tax_step(int(c.tax_pct), next_tax, int(c.inflation), int(c.poverty), int(c.strikes), int(c.panic_left))
