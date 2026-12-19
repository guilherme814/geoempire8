class_name EconomicRules
extends RefCounted
## Regras puras compartilhadas pelo motor econômico, relatórios e IA. Sem dependências de cena/autoload.

## Caixa disponível dividido pela queima líquida mensal; 99 indica ausência de déficit operacional.
@warning_ignore("integer_division")
static func cash_runway_months(treasury: int, expense: int, income: int) -> int:
	if treasury < 0:
		return -1
	var monthly_burn: int = maxi(0, expense - income)
	if monthly_burn <= 0:
		return 99 # sem déficit operacional: não há esgotamento projetado do caixa
	return mini(99, treasury / monthly_burn)

@warning_ignore("integer_division")
static func crisis_level(treasury: int, income: int, expense: int, debt: int, interest: int, inflation: int, panic_left: int) -> int:
	var runway: int = cash_runway_months(treasury, expense, income)
	var debt_service: int = maxi(0, debt) * maxi(0, interest) / 100
	if panic_left > 0 or inflation >= 90:
		return 3
	if treasury < 0 and (income <= 0 or debt_service * 2 >= maxi(1, income) or inflation >= 65):
		return 3
	if treasury < 0 or runway < 1 or inflation >= 65 or debt_service * 2 >= maxi(1, income):
		return 2
	if runway < 4 or debt_service * 4 >= maxi(1, income) or inflation >= 40:
		return 1
	return 0

## Deflator implícito: PIB a preços correntes dividido pelo PIB a preços-base.
@warning_ignore("integer_division")
static func gdp_deflator(nominal_gdp: int, real_gdp: int) -> int:
	if real_gdp <= 0:
		return 100
	return clampi(maxi(0, nominal_gdp) * 100 / real_gdp, 50, 250)

## Ajusta ministérios de forma anticíclica, preservando serviços essenciais e solvência.
static func review_budget(c, crisis: int, at_war: bool) -> bool:
	var before: int = int(c.budget_code)
	var runway: int = cash_runway_months(int(c.treasury), int(c.last_expense), int(c.last_income))
	var code: int = before
	var army: int = Government.level(code, 1)
	var education: int = Government.level(code, 0)
	var admin: int = Government.level(code, 2)
	var welfare: int = Government.level(code, 3)
	if at_war:
		army = maxi(1, army)
	if crisis >= 2:
		if not at_war and runway < 4:
			army = 0
		if runway < 1:
			education = 0
	elif crisis == 1 and not at_war and runway < 4:
		army = 0
	if int(c.poverty) >= 85 and runway >= 8 and crisis <= 1:
		welfare = 2
	elif int(c.poverty) >= 70 and (runway >= 3 or int(c.stability) < 45):
		welfare = maxi(welfare, 1)
	elif int(c.poverty) < 25 and crisis >= 1:
		welfare = 0
	if crisis == 0 and runway >= 18 and int(c.stability) >= 60 and int(c.inflation) < 25:
		admin = 2
		if int(c.literacy) < 700:
			education = 2
		if int(c.poverty) >= 35:
			welfare = maxi(welfare, 1)
	code = Government.with_level(code, 0, education)
	code = Government.with_level(code, 1, army)
	code = Government.with_level(code, 2, admin)
	code = Government.with_level(code, 3, welfare)
	c.budget_code = code
	return code != before

static func constrain_tax_step(current_tax: int, proposed_tax: int, inflation: int, poverty: int, strikes: int, panic_left: int, tax_min: int, tax_max: int) -> int:
	var next_tax: int = proposed_tax
	if next_tax > current_tax and (inflation >= 40 or poverty >= 65 or strikes >= 25 or panic_left > 0):
		next_tax = current_tax
	elif inflation >= 65 and next_tax >= current_tax:
		next_tax = maxi(tax_min, current_tax - 1)
	return clampi(next_tax, tax_min, tax_max)

@warning_ignore("integer_division")
static func market_pressure_score(supply: int, demand: int) -> int:
	if demand <= 0:
		return -100 if supply > 0 else 0
	var shortage: int = maxi(0, demand - supply) * 100 / maxi(1, demand)
	var surplus: int = maxi(0, supply - demand) * 100 / maxi(1, supply)
	return shortage * 2 - surplus
