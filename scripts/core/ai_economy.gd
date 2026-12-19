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
const WAR_FIRST := ["depot", "arsenal", "barracks", "farm", "mine", "logging", "shipyard"]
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


## Reserva prudencial antes de investir: aumenta o caixa protegido durante guerra,
## déficit, serviço da dívida, inflação alta e instabilidade. Cálculo inteiro/determinístico.
@warning_ignore("integer_division")
static func investment_reserve(income: int, expense: int, debt: int, interest_pct: int, inflation: int, stability: int, at_war: bool, base_months: int = 8) -> int:
	var monthly_expense: int = maxi(1, expense)
	var months: int = maxi(4, base_months) + (4 if at_war else 0)
	if stability < 35:
		months += 2
	if inflation >= 50:
		months += 2
	var reserve: int = maxi(400, monthly_expense * months)
	var deficit: int = maxi(0, expense - income)
	reserve += deficit * 2
	var debt_service: int = maxi(0, debt) * clampi(interest_pct, 0, 100) / 1200
	reserve += debt_service * 6
	return reserve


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


## Pontuação determinística de local: favorece especialização produtiva e concentração urbana.
## Não altera o estado e usa apenas dados já carregados.
static func site_score(p, kind: String, at_war: bool, is_capital: bool) -> int:
	var score := 0
	var pop: int = maxi(0, int(p.population))
	score += mini(80, pop / 50000)
	var resource: String = str(p.resource_type)
	if kind == "farm" or kind == "mine" or kind == "logging":
		if str(p.primary_extractor()) == kind:
			score += 180
		if kind == "mine" and resource == "gold":
			score += 45
	elif kind == "workshop":
		score += int(Province.RESOURCE_PRICE.get(resource, 0)) * 2
	elif Province.FACTORIES.has(kind):
		var recipe: Dictionary = Province.FACTORIES[kind]
		var inputs: Dictionary = recipe.get("inputs", {})
		if inputs.has(resource):
			score += 75
		score += mini(60, pop / 60000)
	elif kind == "railway":
		score += int(p.extractor_level()) * 35
		score += int(Province.RESOURCE_PRICE.get(resource, 0))
	elif kind in ["school", "university", "hospital", "sanitation", "housing", "library", "lab"]:
		score += mini(100, pop / 30000)
	elif kind in ["market", "bank", "city_hall", "telegraph"]:
		score += mini(70, pop / 45000)
		if is_capital:
			score += 45
	elif kind in ["dock", "shipyard"]:
		if int(p.port) >= 0:
			score += 180
	elif kind in ["barracks", "arsenal", "academy"]:
		score += 100 if at_war else 25
		score += mini(50, pop / 70000)
	elif kind == "depot":
		score += 100 if at_war else 10
	elif kind == "worksite":
		score += 35
	elif kind == "warehouse":
		score += 25
	return score


## Ajuste de prioridade do local conforme escassez/excedente do mercado nacional.
## Bens com procura não atendida recebem prioridade; fábricas com insumos escassos
## perdem atratividade para evitar investimentos estruturalmente inviáveis.
static func market_site_adjustment(p, kind: String, supply: Dictionary, demand: Dictionary) -> int:
	var output_good := ""
	if Province.FACTORIES.has(kind):
		output_good = str(Province.FACTORIES[kind].get("out", ""))
	elif kind in ["farm", "mine", "logging"] and str(p.primary_extractor()) == kind:
		output_good = str(p.resource_type)
	elif kind == "logging" and str(p.resource_type) != "timber":
		output_good = "timber"
	if output_good == "":
		return 0
	var output_supply: int = maxi(0, int(supply.get(output_good, 0)))
	var output_demand: int = maxi(0, int(demand.get(output_good, 0)))
	var gap_pct: int = 0
	if output_demand > 0:
		gap_pct = clampi((output_demand - output_supply) * 100 / output_demand, -100, 100)
	var score: int = gap_pct * 2
	if Province.FACTORIES.has(kind):
		var recipe: Dictionary = Province.FACTORIES[kind]
		var inputs: Dictionary = recipe.get("inputs", {})
		for raw_good in inputs.keys():
			var good: String = str(raw_good)
			var input_supply: int = maxi(0, int(supply.get(good, 0)))
			var input_demand: int = maxi(0, int(demand.get(good, 0)))
			if input_supply > input_demand:
				score += 12
			elif input_demand > 0:
				score -= 18
	return clampi(score, -220, 220)


## Caixa livre após reservar o custo ainda não pago das obras públicas.
## Obras privadas usam capital privado e não comprometem o tesouro nacional.
@warning_ignore("integer_division")
static func available_construction_budget(treasury: int, reserve: int, works: Array) -> int:
	var available: int = maxi(0, treasury - reserve)
	for w in works:
		if not (w is Array) or w.size() < 6 or w.size() > 7:
			continue
		if w.size() > 6 and int(w[6]) == 1:
			continue
		var total: int = maxi(1, int(w[4]))
		var done: int = clampi(int(w[3]), 0, total)
		var cost: int = maxi(0, int(w[5]))
		available -= maxi(0, cost - cost * done / total)
	return maxi(0, available)


## Revisão mensal: ajusta a alíquota do país (IA).
static func review_taxes(g: Node, c) -> void:
	var pers := AiWar.personality_key(g, c)
	var net: int = int(c.last_income) - int(c.last_expense)
	c.tax_pct = tax_step(int(c.tax_pct), net, int(c.treasury), int(c.last_expense), int(c.stability), not g.wars_of(c.id).is_empty(), pers)
