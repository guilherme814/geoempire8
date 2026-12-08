class_name LaborRules
extends RefCounted
## E2 — definicao UNICA de trabalho e desemprego (sem autoload; testavel no headless).
## Game, Province e EconomyManager usam estas constantes. Valores = os que a simulacao ja usava
## (nenhuma mudanca de balanco). ESTIMATIVAS de jogo (nivel D), sem fonte historica numerica.
## Cadeia: populacao -> forca de trabalho (35%) -> procura emprego formal (20% dela) | subsistencia (80%).
## Pool de contratacao das provincias = forca de trabalho x parcela fora da subsistencia domestica.
const LABOR_FORCE_PCT := 35        # forca de trabalho (% da populacao)
const FORMAL_SEEKER_PCT := 20      # % da forca de trabalho que busca emprego formal (resto: subsistencia)
const OUTSIDE_SUBSISTENCE_PCT := 60 # % da forca de trabalho disponivel a oficios formais de extracao
const WORKERS_PER_JOB := 60        # trabalhadores por vaga declarada em JOBS_PER_LEVEL


@warning_ignore("integer_division")
static func labor_force(population: int) -> int:
	return maxi(0, population) * LABOR_FORCE_PCT / 100


@warning_ignore("integer_division")
static func formal_seekers(population: int) -> int:
	return labor_force(population) * FORMAL_SEEKER_PCT / 100


## Pool de contratacao (% da populacao) = 35% x 60% = 21%.
@warning_ignore("integer_division")
static func labor_pool_pct() -> int:
	return LABOR_FORCE_PCT * OUTSIDE_SUBSISTENCE_PCT / 100


## vagas = JOBS_PER_LEVEL somados (nao trabalhadores). Retorna desemprego em % da forca de trabalho (0..FORMAL_SEEKER_PCT).
@warning_ignore("integer_division")
static func unemployment_pct(population: int, job_slots: int) -> int:
	var surplus: int = formal_seekers(population)
	if surplus <= 0:
		return 0
	var jobs: int = maxi(0, job_slots) * WORKERS_PER_JOB
	return FORMAL_SEEKER_PCT * maxi(0, surplus - jobs) / surplus


## % de quem procura emprego formal que o encontra (100 - desemprego relativo).
@warning_ignore("integer_division")
static func formal_employment_pct(population: int, job_slots: int) -> int:
	var surplus: int = formal_seekers(population)
	if surplus <= 0:
		return 100
	return mini(100, maxi(0, job_slots) * WORKERS_PER_JOB * 100 / surplus)
