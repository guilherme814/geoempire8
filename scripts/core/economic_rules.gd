class_name EconomicRules
extends RefCounted
## Regras puras compartilhadas pelo motor econômico, relatórios e IA. Sem dependências de cena/autoload.

@warning_ignore("integer_division")
static func cash_runway_months(treasury: int, expense: int) -> int:
	if treasury < 0:
		return -1
	return treasury / maxi(1, expense)

@warning_ignore("integer_division")
static func crisis_level(treasury: int, income: int, expense: int, debt: int, interest: int, inflation: int, panic_left: int) -> int:
	var runway: int = cash_runway_months(treasury, expense)
	var debt_service: int = maxi(0, debt) * maxi(0, interest) / 100
	if panic_left > 0 or inflation >= 90:
		return 3
	if treasury < 0 and (income <= 0 or debt_service * 2 >= maxi(1, income) or inflation >= 65):
		return 3
	if treasury < 0 or runway < 1 or inflation >= 65:
		return 2
	if runway < 4 or (income < expense and debt_service * 4 >= maxi(1, income)) or inflation >= 40:
		return 1
	return 0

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
