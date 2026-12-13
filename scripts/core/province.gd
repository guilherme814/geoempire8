class_name Province
extends RefCounted
## Província: unidade básica do mapa (gerada por tools/generate_world_1836.py a partir
## do Natural Earth). Polígonos podem ser côncavos, por isso são triangulados uma vez
## aqui e o mapa usa uma única malha. População em pessoas (inteiro) para manter a
## simulação determinística.

const MAX_BUILDING := 3
const FLAT_TAX := 2   # imposto fixo por província (mantém países minúsculos viáveis)

# Multiplicadores inteiros (permil) para evitar float na economia.
const TERRAIN_MULT := {
	"plains": 1000, "hills": 900, "mountains": 600, "forest": 800,
	"desert": 500, "jungle": 700, "tundra": 400,
}
## Custo de movimento por terreno de destino (permil).
const MOVE_MULT := {
	"plains": 1000, "hills": 1300, "mountains": 1800, "forest": 1400,
	"desert": 1500, "jungle": 1700, "tundra": 1300,
}
## Preço-base do recurso (décimos de ouro por unidade).
const RESOURCE_PRICE := {
	"grain": 10, "livestock": 11, "fish": 9, "timber": 10, "furs": 16, "wool": 13,
	"cotton": 14, "coal": 15, "iron": 16, "salt": 14, "wine": 17, "sugar": 18,
	"tobacco": 18, "coffee": 19, "tea": 22, "silk": 24, "spices": 28, "opium": 26,
	"gold": 45,
}

## Bens processados (preço-base em décimos de ouro por unidade).
const PROCESSED := {"fabric": 30, "tools": 36, "furniture": 28, "steel": 42, "paper": 26, "machines": 60, "glass": 26, "chemicals": 32, "bricks": 22}
## Demanda-base por habitante (escala do mercado) dos bens processados; padrão 3000.
const PROCESSED_DEM := {"paper": 1500, "machines": 1200, "glass": 900, "chemicals": 700, "bricks": 1000}
## Fábricas: por nível produzem `amount` unidades de `out` por mês e consomem `inputs` do mercado.
const FACTORIES := {
	"textile": {"out": "fabric", "amount": 100, "inputs": {"cotton": 60, "wool": 60}},
	"smithy": {"out": "tools", "amount": 100, "inputs": {"iron": 80, "timber": 40}},
	"carpentry": {"out": "furniture", "amount": 100, "inputs": {"timber": 100}},
	"steel": {"out": "steel", "amount": 100, "inputs": {"iron": 100, "coal": 100}},
	"paper": {"out": "paper", "amount": 100, "inputs": {"timber": 100}},
	"machinery": {"out": "machines", "amount": 100, "inputs": {"steel": 60, "tools": 60}},
	"glassworks": {"out": "glass", "amount": 100, "inputs": {"salt": 40, "coal": 60}},
	"chemical": {"out": "chemicals", "amount": 100, "inputs": {"coal": 60, "salt": 80}},
	"brickworks": {"out": "bricks", "amount": 100, "inputs": {"coal": 40, "timber": 40}},
}

## Métodos de produção das fábricas (estilo Victoria 3): trocam trabalho por produtividade.
## out/inp/jobs em % do método artesanal; `tech` = era mínima do país; `cost` = ouro por nível da fábrica.
const METHODS := [
	{"name": "Artesanal", "out": 100, "inp": 100, "jobs": 130, "tech": 0, "cost": 0},
	{"name": "Manufatura", "out": 130, "inp": 120, "jobs": 100, "tech": 1, "cost": 150},
	{"name": "Mecanizada", "out": 170, "inp": 150, "jobs": 70, "tech": 3, "cost": 320},
]
var method: int = 0   # método de produção da fábrica (índice em METHODS)
var rmethod: int = 0  # método de extração (fazenda, mina ou madeireira) — índice em METHODS


## Construção de extração principal da província ("mine", "farm" ou "logging"), "" se não houver.
func primary_extractor() -> String:
	if resource_type in MINE_RES:
		return "mine"
	if resource_type == "timber":
		return "logging"
	return "farm"


func extractor_level() -> int:
	return int(bld.get(primary_extractor(), 0))


func rmethod_pct(field: String) -> int:
	return int((METHODS[clampi(rmethod, 0, METHODS.size() - 1)] as Dictionary)[field])


func method_pct(field: String) -> int:
	return int((METHODS[clampi(method, 0, METHODS.size() - 1)] as Dictionary)[field])


## Unidades produzidas por mês pela fábrica (nível x quantidade-base x método).
@warning_ignore("integer_division")
func factory_units() -> int:
	if factory == "" or factory_level <= 0:
		return 0
	var pb: int = PLAN_OUT_PCT if is_plan(owner_id, factory) else 0
	return int(FACTORIES[factory]["amount"]) * factory_level * (method_pct("out") + pb) / 100


## Insumo consumido por mês (unidades do bem `good`) pela fábrica, no método atual.
@warning_ignore("integer_division")
func factory_input(good: String) -> int:
	if factory == "" or factory_level <= 0:
		return 0
	return int((FACTORIES[factory]["inputs"] as Dictionary).get(good, 0)) * factory_level * method_pct("inp") / 100


## Construções por aba: tab (gov/res/ind), nome, custo-base (x nível+1), tecnologia exigida, efeito.
const BUILDINGS := {
	"school": {"tab": "gov", "name": "Escola", "cost": 120, "tech": 0, "desc": "Alfabetização"},
	"university": {"tab": "gov", "name": "Universidade", "cost": 320, "tech": 1, "desc": "Alfabetização e pesquisa"},
	"barracks": {"tab": "gov", "name": "Quartel", "cost": 100, "tech": 0, "desc": "Mão de obra militar +1%"},
	"mine": {"tab": "res", "name": "Mina", "cost": 140, "tech": 0, "desc": "+30% carvão, ferro, sal, ouro"},
	"farm": {"tab": "res", "name": "Fazenda", "cost": 110, "tech": 0, "desc": "+30% produção agrícola"},
	"logging": {"tab": "res", "name": "Madeireira", "cost": 110, "tech": 0, "desc": "+30% madeira (ou madeira extra em florestas)"},
	"workshop": {"tab": "res", "name": "Oficina", "cost": 120, "tech": 0, "desc": "+25% produção do recurso"},
	"textile": {"tab": "ind", "name": "Tecelagem", "cost": 150, "tech": 0, "desc": "Algodão + lã -> tecido"},
	"paper": {"tab": "ind", "name": "Fábrica de papel", "cost": 170, "tech": 2, "desc": "Madeira -> papel (escolas, bibliotecas, bancos)"},
	"machinery": {"tab": "ind", "name": "Fábrica de máquinas", "cost": 340, "tech": 4, "desc": "Aço + ferramentas -> máquinas (usinas, laboratórios)"},
	"carpentry": {"tab": "ind", "name": "Marcenaria", "cost": 130, "tech": 0, "desc": "Madeira -> móveis"},
	"smithy": {"tab": "ind", "name": "Ferraria", "cost": 180, "tech": 1, "desc": "Ferro + madeira -> ferramentas"},
	"steel": {"tab": "ind", "name": "Siderúrgica", "cost": 260, "tech": 3, "desc": "Ferro + carvão -> aço"},
	"hospital": {"tab": "gov", "name": "Hospital", "cost": 180, "tech": 1, "desc": "Crescimento populacional +0,03%/mês por nível"},
	"market": {"tab": "inf", "name": "Mercado", "cost": 160, "tech": 0, "desc": "+8% de imposto da província por nível"},
	"railway": {"tab": "inf", "name": "Ferrovia", "cost": 220, "tech": 2, "desc": "+12% de produção do recurso por nível"},
	"dock": {"tab": "inf", "name": "Cais comercial", "cost": 200, "tech": 1, "desc": "+60 de comércio marítimo (só litoral)"},
	# Construções liberadas por uma tecnologia específica ("req" = id em Techs.ALL).
	"library": {"tab": "gov", "name": "Biblioteca pública", "cost": 130, "tech": 0, "req": 4, "desc": "Conta como +1 escola na alfabetização"},
	"sanitation": {"tab": "gov", "name": "Esgoto e água encanada", "cost": 200, "tech": 0, "req": 11, "desc": "Crescimento populacional +0,04%/mês por nível"},
	"academy": {"tab": "gov", "name": "Academia militar", "cost": 190, "tech": 0, "req": 3, "desc": "Mão de obra militar +0,3% da população por nível"},
	"arsenal": {"tab": "gov", "name": "Arsenal nacional", "cost": 260, "tech": 0, "req": 14, "desc": "Manutenção do exército -2% por nível (máx. -20%)"},
	"lab": {"tab": "gov", "name": "Laboratório de pesquisa", "cost": 340, "tech": 0, "req": 22, "desc": "+6 pontos de pesquisa por mês por nível"},
	"irrigation": {"tab": "res", "name": "Irrigação", "cost": 150, "tech": 0, "req": 13, "desc": "+25% produção agrícola por nível"},
	"power_plant": {"tab": "ind", "name": "Usina elétrica", "cost": 380, "tech": 0, "req": 30, "desc": "+20% produção de recursos por nível"},
	"bank": {"tab": "inf", "name": "Banco", "cost": 240, "tech": 0, "req": 7, "desc": "+6% de imposto da província por nível"},
	"shipyard": {"tab": "inf", "name": "Estaleiro naval", "cost": 280, "tech": 0, "req": 15, "desc": "Manutenção da frota -10% por nível (só litoral)"},
	"depot": {"tab": "inf", "name": "Depósito de suprimentos", "cost": 220, "tech": 0, "req": 9, "desc": "Fonte de abastecimento do exército: alcance +2000 e +8 regimentos atendidos por nível"},
	"glassworks": {"tab": "ind", "name": "Vidraçaria", "cost": 140, "tech": 1, "desc": "Sal + carvão -> vidro (hospitais, mercados, urbanismo)"},
	"brickworks": {"tab": "ind", "name": "Olaria", "cost": 130, "tech": 0, "desc": "Carvão + madeira -> tijolos (obras civis). Só perto de matéria-prima: carvão, madeira, sal ou ferro"},
	"chemical": {"tab": "ind", "name": "Indústria química", "cost": 300, "tech": 3, "desc": "Carvão + sal -> químicos (adubos, saneamento, laboratórios)"},
	"housing": {"tab": "inf", "name": "Bairro operário", "cost": 140, "tech": 1, "desc": "Moradia digna: -5 de agitação local por nível"},
	"city_hall": {"tab": "gov", "name": "Prefeitura", "cost": 200, "tech": 1, "desc": "+12 de capacidade administrativa nacional por nível"},
	"station": {"tab": "inf", "name": "Estação ferroviária", "cost": 240, "tech": 2, "desc": "Exige ferrovia na província: +4% de comércio nacional por nível (máx. +30%)"},
	"warehouse": {"tab": "inf", "name": "Armazém de obras", "cost": 170, "tech": 0, "desc": "+1500 de capacidade de estoque de cada material de obra por nível"},
	"worksite": {"tab": "inf", "name": "Canteiro de obras", "cost": 150, "tech": 0, "desc": "+20 pontos de obra por mês por nível (setor de obras)"},
	"telegraph": {"tab": "inf", "name": "Central telegráfica", "cost": 220, "tech": 0, "req": 19, "desc": "+5% de comércio nacional por nível (máx. +30%)"},
}
const EXTRA_KINDS := ["school", "university", "mine", "farm", "logging", "hospital", "market", "railway", "dock",
	"library", "sanitation", "academy", "arsenal", "lab", "irrigation", "power_plant", "bank", "shipyard", "telegraph", "depot", "worksite", "warehouse", "housing", "city_hall", "station"]
const MINE_RES := ["coal", "iron", "salt", "gold"]
const BRICK_RES := ["coal", "timber", "salt", "iron"]   # recursos que habilitam a Olaria

## ECONOMIA DOS EDIFÍCIOS (salários, impostos e materiais de obra).
## Se true, as fábricas são empresas privadas: pagam salários à população e o Estado
## recebe só o imposto (taxa nacional sobre o lucro operacional). Se false, a fábrica é
## estatal: o tesouro recebe o lucro operacional (receita - insumos - salários).
const FACTORIES_PRIVATE := true
## Salário pago por edifício produtivo, em % da receita que ele gera.
const WAGE_PCT := {
	"mine": 35, "farm": 28, "logging": 30, "workshop": 25,
	"textile": 30, "carpentry": 28, "smithy": 32, "steel": 38, "railway": 28, "paper": 28, "machinery": 36,
	"irrigation": 26, "power_plant": 30, "glassworks": 30, "chemical": 34, "brickworks": 26,
}
## Custo mensal fixo por nível dos edifícios de governo (escola e universidade já eram
## SCHOOL_UPKEEP / UNIVERSITY_UPKEEP do game_state; o quartel passa a ter soldo de instrutores).
const GOV_UPKEEP := {"school": 2, "university": 5, "barracks": 3, "hospital": 3, "market": 2, "dock": 3,
	"library": 1, "sanitation": 3, "academy": 4, "arsenal": 4, "lab": 6, "bank": 3, "shipyard": 4, "telegraph": 3, "depot": 3, "worksite": 2, "warehouse": 2, "housing": 2, "city_hall": 4, "station": 3}
## Empregos criados por nível (informativo: aparece na interface).
const JOBS_PER_LEVEL := {
	"school": 12, "university": 30, "barracks": 20, "mine": 300, "farm": 220, "logging": 180,
	"workshop": 120, "textile": 260, "carpentry": 140, "smithy": 160, "steel": 340, "paper": 150, "machinery": 280,
	"hospital": 40, "market": 90, "railway": 200, "dock": 150,
	"library": 10, "sanitation": 50, "academy": 25, "arsenal": 60, "lab": 35, "irrigation": 120,
	"power_plant": 150, "bank": 60, "shipyard": 180, "telegraph": 40, "depot": 60, "worksite": 80, "warehouse": 70, "glassworks": 180, "chemical": 220, "brickworks": 160, "housing": 30, "city_hall": 40, "station": 90,
}
## Materiais de obra por nível construído (unidades de bens). São pagos em ouro, ao preço
## de mercado do país, junto com o custo base (não há estoque no jogo).
const BUILD_MATERIALS := {
	"school": {"timber": 100, "bricks": 80, "paper": 40},
	"university": {"timber": 300, "tools": 80, "paper": 60},
	"barracks": {"timber": 200, "iron": 60},
	"mine": {"timber": 200, "tools": 60},
	"farm": {"timber": 150, "tools": 40},
	"logging": {"tools": 60, "iron": 60},
	"workshop": {"timber": 150, "tools": 60},
	"textile": {"timber": 250, "tools": 80},
	"carpentry": {"timber": 200, "tools": 50},
	"smithy": {"iron": 200, "timber": 150},
	"steel": {"iron": 300, "coal": 200, "tools": 80, "machines": 30},
	"paper": {"timber": 200, "tools": 60},
	"machinery": {"iron": 300, "timber": 150, "tools": 100},
	"hospital": {"timber": 120, "bricks": 120, "tools": 40},
	"market": {"timber": 120, "bricks": 100, "tools": 30},
	"railway": {"iron": 250, "timber": 150, "tools": 60},
	"dock": {"timber": 250, "iron": 80, "tools": 40},
	"library": {"timber": 120, "paper": 60},
	"sanitation": {"bricks": 150, "iron": 120, "tools": 40},
	"academy": {"timber": 200, "iron": 60},
	"arsenal": {"iron": 250, "timber": 150, "tools": 60},
	"lab": {"timber": 200, "tools": 120, "iron": 40, "machines": 30},
	"irrigation": {"timber": 100, "tools": 60},
	"power_plant": {"iron": 300, "coal": 200, "tools": 100, "machines": 60},
	"bank": {"timber": 150, "tools": 30, "paper": 40},
	"shipyard": {"timber": 350, "iron": 150, "tools": 60},
	"telegraph": {"iron": 120, "tools": 60},
	"depot": {"timber": 200, "iron": 60, "tools": 20},
	"worksite": {"timber": 120, "tools": 40},
	"warehouse": {"timber": 150, "bricks": 100, "tools": 30},
	"glassworks": {"timber": 200, "tools": 50},
	"chemical": {"iron": 250, "timber": 120, "tools": 80},
	"brickworks": {"timber": 150, "tools": 50},
	"housing": {"timber": 120, "bricks": 150, "tools": 30},
	"city_hall": {"timber": 100, "bricks": 150, "iron": 40, "paper": 50},
	"station": {"iron": 200, "timber": 100, "bricks": 120, "tools": 50},
}

var id: int = 0
var name: String = ""
var port: int = -1                                 # célula marítima do porto (-1 = sem porto)
var factory: String = ""                            # "" ou chave de FACTORIES
var factory_level: int = 0
var city: String = ""                               # cidade-sede (município principal)
var capital_city: bool = false                      # sede é capital nacional
var poly: PackedVector2Array = PackedVector2Array()
var tris: PackedInt32Array = PackedInt32Array()     # triângulos (índices em poly)
var edges: PackedInt32Array = PackedInt32Array()    # edges[i] = vizinha do lado i -> i+1 (-1 = mar)
var neighbors: Array[int] = []
var sea_links: Array[int] = []                      # estreitos / travessias marítimas
var terrain: String = "plains"
var resource_type: String = "grain"
var coastal: bool = false
var population: int = 0
var ctrl: int = -1            # ocupante militar (-1 = o próprio dono)
var occ: int = 0              # controle do ocupante 0..100
var integ: int = 100          # integração após anexação 0..100
var core_owner: int = -1                          # dono no início (para marcar território conquistado)
var culture: int = 0                              # cultura da população (índice em Cultures) (B22)
var religion: int = 0                             # religião da população (B22)
var assim: int = 0                                # progresso de assimilação cultural 0..100 (B22)
var conv: int = 0                                 # progresso de conversão religiosa 0..100 (B22)
var unrest: int = 0                                # agitação local 0..100 (B18): >=40 protestos, >=70 rebeldes
var rebel_cd: int = 0                              # meses de "exaustão rebelde": sem nova revolta pontual nesta província
var region: String = ""                           # província histórica (data/regions.json)
var owner_id: int = -1                              # -1 = terra sem dono
var lon: float = 0.0
var lat: float = 0.0
var area: float = 0.0

# Estado econômico/militar (entra no snapshot de rede)
var workshop: int = 0
var barracks: int = 0
var bld: Dictionary = {}                            # escola, universidade, mina, fazenda, madeireira
var manpower: int = 0

# Derivados
var center: Vector2 = Vector2.ZERO   # ponto garantidamente dentro da província
var label_pos: Vector2 = Vector2.ZERO  # polo de inacessibilidade: onde o nome e o ícone cabem melhor (só apresentação)
var label_w: float = 0.0               # largura horizontal livre em label_pos, em unidades do mapa (só apresentação)
var bounds: Rect2 = Rect2()
# Contorno só para desenho e toque (MapShapes); começa igual ao da simulação.
var shape: PackedVector2Array = PackedVector2Array()
var shape_edges: PackedInt32Array = PackedInt32Array()
var shape_tris: PackedInt32Array = PackedInt32Array()
var shape_ready: bool = false


static func from_dict(d: Dictionary) -> Province:
	var p := Province.new()
	p.id = int(d["id"])
	p.name = str(d["name"])

	var raw: Array = d["poly"]
	var pts := PackedVector2Array()
	for i in range(0, raw.size(), 2):
		pts.append(Vector2(float(raw[i]), float(raw[i + 1])))

	var raw_edges: Array = d["edges"]
	for e in raw_edges:
		p.edges.append(int(e))

	var raw_nb: Array = d.get("neighbors", [])
	for n in raw_nb:
		p.neighbors.append(int(n))
	var raw_sea: Array = d.get("sea", [])
	for s in raw_sea:
		p.sea_links.append(int(s))

	p.terrain = str(d["terrain"])
	p.resource_type = str(d["resource"])
	p.coastal = bool(d["coastal"])
	p.population = int(d["pop"])
	p.port = int(d.get("port", -1))
	p.city = str(d.get("city", ""))
	p.capital_city = bool(d.get("capital_city", false))
	p.owner_id = int(d["owner"])
	p.core_owner = p.owner_id
	p.lon = float(d.get("lon", 0.0))
	p.lat = float(d.get("lat", 0.0))
	p.area = float(d.get("area", 0.0))

	var c: Array = d["center"]
	p.center = Vector2(float(c[0]), float(c[1]))
	var lb: Array = d.get("label", c)
	p.label_pos = Vector2(float(lb[0]), float(lb[1]))
	p.label_w = float(d.get("lw", 0.0))

	var tr: PackedInt32Array = Geometry2D.triangulate_polygon(pts)
	if tr.is_empty():
		# Raro: polígono degenerado. Cai para o casco convexo (e o desenho de bordas ignora a província).
		push_warning("GeoEmpire: triangulação falhou em '%s'; usando casco convexo" % p.name)
		var hull: PackedVector2Array = Geometry2D.convex_hull(pts)
		if hull.size() > 1 and hull[0] == hull[hull.size() - 1]:
			hull.remove_at(hull.size() - 1)
		pts = hull
		tr = Geometry2D.triangulate_polygon(pts)
	p.poly = pts
	p.tris = tr
	p.shape = pts
	p.shape_tris = tr
	p.shape_edges = p.edges

	var mn: Vector2 = pts[0]
	var mx: Vector2 = pts[0]
	for v in pts:
		mn = Vector2(minf(mn.x, v.x), minf(mn.y, v.y))
		mx = Vector2(maxf(mx.x, v.x), maxf(mx.y, v.y))
	p.bounds = Rect2(mn, mx - mn)
	if p.label_w <= 0.0:
		p.label_w = p.bounds.size.x * 0.6
	p.manpower = p.manpower_max()
	return p


## Preços locais (% do preço-base) de cada país, indexados pelo id do dono; preenchido pelo Game.
static var country_prices: Array = []
## Política econômica por país (B23): máscaras de setores (bit = posição em FACTORIES) e setor em plano.
static var pol_nat: Array = []        # setores estatizados
static var pol_sub: Array = []        # setores subsidiados
static var pol_plan: Array = []       # índice do setor em plano quinquenal (-1 = nenhum)
const SUBSIDY_PCT := 20               # % da folha de salários paga pelo Estado
const PLAN_OUT_PCT := 15              # bônus de produção do setor em plano
const NAT_EFF_PCT := 90               # eficiência da gestão estatal (lucro que o tesouro recebe)


static func sector_index(kind: String) -> int:
	return FACTORIES.keys().find(kind)


static func is_nat(owner: int, kind: String) -> bool:
	var i := sector_index(kind)
	return i >= 0 and owner >= 0 and owner < pol_nat.size() and (int(pol_nat[owner]) >> i) & 1 == 1


static func is_sub(owner: int, kind: String) -> bool:
	var i := sector_index(kind)
	return i >= 0 and owner >= 0 and owner < pol_sub.size() and (int(pol_sub[owner]) >> i) & 1 == 1


static func is_plan(owner: int, kind: String) -> bool:
	var i := sector_index(kind)
	return i >= 0 and owner >= 0 and owner < pol_plan.size() and int(pol_plan[owner]) == i


## Preço de mercado de um bem no país dono desta província.
func price_of(good: String) -> int:
	if owner_id >= 0 and owner_id < country_prices.size():
		return int(country_prices[owner_id].get(good, 100))
	return 100


## Quem controla o terreno agora (o dono legal continua em owner_id).
func holder() -> int:
	return ctrl if ctrl >= 0 else owner_id


## Unidades do recurso produzidas por mês: população x terreno, com bônus de oficina.
@warning_ignore("integer_division")
func base_units() -> int:
	var tm: int = TERRAIN_MULT.get(terrain, 1000)
	return population * tm / 1500000


## Níveis atuais dos edifícios que mexem na produção do recurso.
func _extraction_levels() -> Dictionary:
	return {
		"workshop": workshop, "mine": int(bld.get("mine", 0)),
		"farm": int(bld.get("farm", 0)), "logging": int(bld.get("logging", 0)),
		"railway": int(bld.get("railway", 0)), "irrigation": int(bld.get("irrigation", 0)),
		"power_plant": int(bld.get("power_plant", 0)),
	}


## Parcela da produção-base que depende do preenchimento das vagas (E-C3a2). 0 = só o bônus de extração.
const BASE_LABOR_DEP := 30
const EXTRACT_BOOST := 30      # % por nível de mina/fazenda/madeireira (era 35; B25)

## Mão de obra (E-C3a). Cada vaga de JOBS_PER_LEVEL equivale a WORKERS_PER_JOB trabalhadores. A província
## só consegue contratar LABOR_POOL_PCT% da população (35% é força de trabalho; ~60% dela fora da
## subsistência doméstica). Com menos gente que vagas, o ganho de minas, fazendas, madeireiras e
## oficinas cai na mesma proporção (mínimo STAFF_MIN%). Mecanização exige menos gente (método).
const WORKERS_PER_JOB := LaborRules.WORKERS_PER_JOB
const LABOR_POOL_PCT := LaborRules.LABOR_FORCE_PCT * LaborRules.OUTSIDE_SUBSISTENCE_PCT / 100
const STAFF_MIN := 20
## Intensidade de trabalho por recurso (% da base). ESTIMATIVA QUALITATIVA, ainda sem fonte numérica
## confirmada: culturas de plantação e colheita manual empregavam mais gente por unidade que
## pecuária, caça e mineração de ouro de pequena escala.
const EXTRACT_LABOR_PCT := {
	"grain": 100, "livestock": 60, "fish": 80, "timber": 100, "furs": 50, "wool": 60,
	"cotton": 130, "coal": 110, "iron": 100, "salt": 70, "wine": 120, "sugar": 140,
	"tobacco": 130, "coffee": 130, "tea": 150, "silk": 140, "spices": 120, "opium": 120, "gold": 70,
}


## Vagas (JOBS_PER_LEVEL) que `kind` no nível `lv` abre nesta província, já com método e recurso.
@warning_ignore("integer_division")
func jobs_of(kind: String, lv: int) -> int:
	var j: int = int(JOBS_PER_LEVEL.get(kind, 0)) * maxi(0, lv)
	if j <= 0:
		return 0
	if FACTORIES.has(kind):
		if factory == kind:
			j = j * method_pct("jobs") / 100
	elif kind == primary_extractor():
		j = j * rmethod_pct("jobs") / 100 * int(EXTRACT_LABOR_PCT.get(resource_type, 100)) / 100
	return j


## Total de vagas da província; `lv` (opcional) troca os níveis de extração (para prever obras).
func total_jobs(lv: Dictionary = {}) -> int:
	# Equivalente ao laco sobre todo JOBS_PER_LEVEL (nivel 0 => 0 vagas), mas visita so o que pode ter nivel > 0:
	# os niveis forcados em `lv`, as construcoes extras em `bld`, a fabrica atual, oficina e quartel.
	# Mesma precedencia de building_level/set_building_level (fabrica > extra > oficina > quartel; classes disjuntas).
	var n := 0
	for kind in lv:
		n += jobs_of(kind, int(lv[kind]))
	for kind in bld:
		if not lv.has(kind) and EXTRA_KINDS.has(kind):
			n += jobs_of(kind, int(bld[kind]))
	if factory != "" and FACTORIES.has(factory) and not lv.has(factory):
		n += jobs_of(factory, factory_level)
	if not lv.has("workshop"):
		n += jobs_of("workshop", workshop)
	if not lv.has("barracks"):
		n += jobs_of("barracks", barracks)
	return n


## Salários (E-C3b). A pressão salarial vem da disputa por gente: demanda efetiva (vagas das construções
## existentes x WORKERS_PER_JOB) contra a oferta (população x LABOR_POOL_PCT). Abaixo de WAGE_SLACK_PCT% de
## uso da oferta não há pressão; acima, o salário sobe WAGE_SLOPE% por ponto, até WAGE_MAX_PCT. Não depende de
## vagas "abertas" em si, só da relação demanda/oferta. Salário maior atrai participação (até +WAGE_ATTRACT_MAX%
## na oferta, sem migração). Todos os valores são ESTIMATIVAS de projeto, sem fonte histórica.
## Chave só para auditoria/testes (A/B): false desativa a pressão salarial e a atração derivada dela.
## Não é estado de jogo: nunca salvar nem alterar durante uma partida.
static var wage_pressure_on: bool = true
const WAGE_SLACK_PCT := 70
const WAGE_SLOPE := 50
const WAGE_MAX_PCT := 150
const WAGE_ATTRACT_PCT := 30
const WAGE_ATTRACT_MAX := 15


## Oferta básica de trabalhadores (sem efeito de salário).
@warning_ignore("integer_division")
func labor_pool_base() -> int:
	return population * LABOR_POOL_PCT / 100


## Multiplicador salarial (100..WAGE_MAX_PCT) para uma demanda de `need` trabalhadores.
@warning_ignore("integer_division")
func _wage_mult_for(need: int) -> int:
	if not wage_pressure_on or need <= 0:
		return 100
	var r: int = need * 100 / maxi(1, labor_pool_base())
	if r <= WAGE_SLACK_PCT:
		return 100
	return clampi(100 + (r - WAGE_SLACK_PCT) * WAGE_SLOPE / 100, 100, WAGE_MAX_PCT)


## Oferta efetiva: a básica mais a participação atraída por salário alto.
@warning_ignore("integer_division")
func _pool_for(need: int) -> int:
	var attract: int = mini(WAGE_ATTRACT_MAX, (_wage_mult_for(need) - 100) * WAGE_ATTRACT_PCT / 100)
	return labor_pool_base() * (100 + attract) / 100


## Rastro do cálculo salarial (GED módulo B): de onde veio o multiplicador. Só leitura.
@warning_ignore("integer_division")
func wage_trace() -> Dictionary:
	var need: int = total_jobs(_extraction_levels()) * WORKERS_PER_JOB
	var base_pool: int = labor_pool_base()
	var ratio: int = need * 100 / maxi(1, base_pool) if need > 0 else 0
	var raw: int = 100 + (ratio - WAGE_SLACK_PCT) * WAGE_SLOPE / 100 if ratio > WAGE_SLACK_PCT else 100
	var mult: int = _wage_mult_for(need)
	var src := "demanda_contra_oferta"
	if not wage_pressure_on:
		src = "desativada"
	elif need <= 0:
		src = "sem_vagas"
	elif ratio <= WAGE_SLACK_PCT:
		src = "oferta_folgada"
	elif raw >= WAGE_MAX_PCT:
		src = "limite_maximo"
	return {"need_workers": need, "base_pool": base_pool, "use_pct": ratio, "slack_pct": WAGE_SLACK_PCT,
		"slope": WAGE_SLOPE, "raw_mult": raw, "cap": WAGE_MAX_PCT, "mult": mult, "source": src,
		"attract_pct": mini(WAGE_ATTRACT_MAX, (mult - 100) * WAGE_ATTRACT_PCT / 100),
		"pool_effective": _pool_for(need), "staffing_pct": staffing_pct()}


func wage_pressure_pct() -> int:
	return _wage_mult_for(total_jobs(_extraction_levels()) * WORKERS_PER_JOB)


## Trabalhadores que a província consegue contratar.
func labor_pool() -> int:
	return _pool_for(total_jobs(_extraction_levels()) * WORKERS_PER_JOB)


## % das vagas que a mão de obra local preenche (STAFF_MIN..100).
@warning_ignore("integer_division")
func staffing_for(lv: Dictionary) -> int:
	var need: int = total_jobs(lv) * WORKERS_PER_JOB
	if need <= 0:
		return 100
	return clampi(_pool_for(need) * 100 / need, STAFF_MIN, 100)


func staffing_pct() -> int:
	return staffing_for(_extraction_levels())


@warning_ignore("integer_division")
func _units_for(lv: Dictionary, staff: int = -1, dep: int = -1) -> int:
	var st: int = staffing_for(lv) if staff < 0 else staff   # calculado uma vez (resultado identico)
	var labor_boost: int = 25 * int(lv["workshop"]) + EXTRACT_BOOST * (int(lv["mine"]) + int(lv["farm"]))
	if resource_type == "timber":
		labor_boost += EXTRACT_BOOST * int(lv["logging"])
	if labor_boost > 0:
		labor_boost = labor_boost * st / 100   # sem gente, o ganho de extração cai
	var boost: int = labor_boost + 12 * int(lv["railway"])
	if resource_type != "timber" and not (resource_type in MINE_RES):
		boost += 25 * int(lv["irrigation"])
	boost += 20 * int(lv["power_plant"])
	var ext_pct: int = rmethod_pct("out") if extractor_level() > 0 else 100
	# Parte da produção-base depende de gente (BASE_LABOR_DEP%): sem trabalhadores ela cai até o piso.
	var d: int = BASE_LABOR_DEP if dep < 0 else dep
	var base: int = base_units() * (100 - d + d * st / 100) / 100
	return base * (100 + boost) / 100 * ext_pct / 100


@warning_ignore("integer_division")
func _side_timber_for(lv: Dictionary, staff: int = -1) -> int:
	if resource_type == "timber":
		return 0
	if int(lv["logging"]) <= 0:
		return 0
	return base_units() * 60 * int(lv["logging"]) / 100 * (staffing_for(lv) if staff < 0 else staff) / 100


@warning_ignore("integer_division")
## Produtividade histórica da província (% do valor), definida no carregamento do mundo a partir do
## PIB per capita de 1836 do país de origem (data/real_economy_1836.json). Dado estático: não entra
## no estado salvo e vale igual para todos os jogadores. Afeta o valor (imposto, PIB), não as unidades.
var value_pct: int = 100


func _production_for(lv: Dictionary) -> int:
	var price: int = RESOURCE_PRICE.get(resource_type, 10)
	var pct: int = price_of(resource_type)
	var st: int = staffing_for(lv)   # uma vez so; repassado (mesmo valor que cada chamada recalculava)
	var extra: int = _side_timber_for(lv, st) * base_price("timber") * price_of("timber") / 10000
	return (_units_for(lv, st) * price * pct / 10000 + extra) * value_pct / 100


func units() -> int:
	return _units_for(_extraction_levels())


## Avaliação pura (não altera nada): produção extrativa (unidades + madeira lateral) com o
## preenchimento de vagas fixado em `staff`% (100 = potencial com gente suficiente). Auditoria.
## `dep` troca a dependência da base (0 reproduz a regra anterior, só com o bônus).
func output_at_staffing(staff: int, dep: int = -1) -> int:
	var lv := _extraction_levels()
	return _units_for(lv, staff, dep) + _side_timber_for(lv, staff)


## Madeira extra da madeireira em província cujo recurso principal não é madeira.
func side_timber() -> int:
	return _side_timber_for(_extraction_levels())


## Esta província pode receber a construção?
func can_host(kind: String) -> bool:
	if kind == "station":
		return int(bld.get("railway", 0)) > 0
	if kind == "mine":
		return resource_type in MINE_RES
	if kind == "farm":
		return resource_type != "timber" and not (resource_type in MINE_RES)
	if kind == "logging":
		return resource_type == "timber" or terrain == "forest" or terrain == "jungle"
	if kind == "brickworks":
		return resource_type in BRICK_RES      # olaria: perto de matéria-prima
	if kind == "dock" or kind == "shipyard":
		return port >= 0
	if kind == "irrigation":
		return resource_type != "timber" and not (resource_type in MINE_RES)
	return BUILDINGS.has(kind)


## Produção mensal em ouro (antes de impostos) = unidades x preço-base x preço de mercado.
func production() -> int:
	return _production_for(_extraction_levels())


## Imposto mensal que o dono recebe.
@warning_ignore("integer_division")
func monthly_tax(tax_pct: int) -> int:
	var base_tax: int = production() * tax_pct / 100
	return FLAT_TAX + base_tax * (100 + 8 * int(bld.get("market", 0)) + 6 * int(bld.get("bank", 0))) / 100


## Mão de obra máxima: 2% da população (+1% por nível de quartel).
@warning_ignore("integer_division")
func manpower_max() -> int:
	return population * (200 + 100 * barracks + 30 * int(bld.get("academy", 0))) / 10000


static func base_price(good: String) -> int:
	return int(RESOURCE_PRICE.get(good, PROCESSED.get(good, 10)))


## Lucro mensal da fábrica: receita dos produtos - custo dos insumos (a preço de mercado).
@warning_ignore("integer_division")
func factory_profit() -> int:
	if factory == "" or factory_level <= 0:
		return 0
	var f: Dictionary = FACTORIES[factory]
	var out: String = f["out"]
	var revenue: int = factory_units() * base_price(out) * price_of(out) / 10000
	var cost := 0
	var ins: Dictionary = f["inputs"]
	for g in ins.keys():
		cost += factory_input(str(g)) * base_price(g) * price_of(g) / 10000
	return revenue - cost


## Lucro da fábrica depois dos salários (com pressão salarial): base do investimento privado.
@warning_ignore("integer_division")
func factory_profit_after_wages() -> int:
	if factory == "" or factory_level <= 0:
		return 0
	var f: Dictionary = FACTORIES[factory]
	var out: String = f["out"]
	var revenue: int = factory_units() * base_price(out) * price_of(out) / 10000
	return factory_profit() - revenue * int(WAGE_PCT.get(factory, 0)) / 100 * wage_pressure_pct() / 100


## Relatório mensal de um edifício no nível `level` (a preço de mercado do país).
## Edifícios de extração (mina, fazenda, madeireira, oficina): a receita é o ganho de produção
## que o edifício acrescenta; o imposto dela já é cobrado em monthly_tax, então `state_income` = 0.
## Fábricas: receita das vendas - insumos - salários; o Estado recebe o imposto (ver FACTORIES_PRIVATE).
## Governo (escola, universidade, quartel): só custo mensal (salários).
## Chaves: units, product, revenue, inputs [{good, amount, value}], inputs_cost, wages,
## operating, tax, net (lucro líquido do edifício), state_income, jobs.
@warning_ignore("integer_division")
func building_report(kind: String, level: int, tax_pct: int) -> Dictionary:
	var r := {
		"units": 0, "product": "", "revenue": 0, "inputs": [], "inputs_cost": 0, "wages": 0,
		"operating": 0, "tax": 0, "net": 0, "state_income": 0, "subsidy": 0,
		"jobs": int(JOBS_PER_LEVEL.get(kind, 0)) * maxi(0, level),
	}
	if kind == primary_extractor() and level > 0:
		r["jobs"] = jobs_of(kind, level)
	if level <= 0 or not BUILDINGS.has(kind):
		return r
	var is_factory := FACTORIES.has(kind)
	if is_factory:
		var f: Dictionary = FACTORIES[kind]
		var out: String = f["out"]
		r["product"] = out
		var o_pct := 100
		var i_pct := 100
		if factory == kind:
			o_pct = method_pct("out")
			i_pct = method_pct("inp")
			r["jobs"] = int(r["jobs"]) * method_pct("jobs") / 100
		if is_plan(owner_id, kind):
			o_pct += PLAN_OUT_PCT
		r["units"] = int(f["amount"]) * level * o_pct / 100
		r["revenue"] = int(r["units"]) * base_price(out) * price_of(out) / 10000
		var ins: Dictionary = f["inputs"]
		var cost := 0
		for g in ins.keys():
			var n: int = int(ins[g]) * level * i_pct / 100
			var v: int = n * base_price(g) * price_of(g) / 10000
			(r["inputs"] as Array).append({"good": g, "amount": n, "value": v})
			cost += v
		r["inputs_cost"] = cost
	elif WAGE_PCT.has(kind):
		var with_lv := _extraction_levels()
		var without_lv := with_lv.duplicate()
		with_lv[kind] = level
		without_lv[kind] = 0
		r["revenue"] = _production_for(with_lv) - _production_for(without_lv)
		r["units"] = (_units_for(with_lv) + _side_timber_for(with_lv)) - (_units_for(without_lv) + _side_timber_for(without_lv))
		r["product"] = "timber" if (kind == "logging" and resource_type != "timber") else resource_type
	if WAGE_PCT.has(kind):
		r["wages"] = int(r["revenue"]) * int(WAGE_PCT[kind]) / 100 * wage_pressure_pct() / 100
		var nat: bool = is_factory and is_nat(owner_id, kind)
		if is_factory and not nat and is_sub(owner_id, kind):
			var sb: int = int(r["wages"]) * SUBSIDY_PCT / 100
			r["wages"] = int(r["wages"]) - sb
			r["subsidy"] = sb
		var op: int = int(r["revenue"]) - int(r["inputs_cost"]) - int(r["wages"])
		r["operating"] = op
		if nat:
			r["net"] = op * NAT_EFF_PCT / 100
			r["state_income"] = op * NAT_EFF_PCT / 100
		elif is_factory and not FACTORIES_PRIVATE:
			r["net"] = op
			r["state_income"] = op
		else:
			var tx: int = maxi(0, op) * tax_pct / 100
			r["tax"] = tx
			r["net"] = op - tx
			r["state_income"] = tx if is_factory else 0
	else:
		var w: int = int(GOV_UPKEEP.get(kind, 0)) * level
		r["wages"] = w
		r["operating"] = -w
		r["net"] = -w
		if kind == "market" or kind == "bank":
			r["revenue"] = production() * tax_pct / 100 * (8 if kind == "market" else 6) * level / 100
			r["net"] = int(r["revenue"]) - w
	return r


## O que o tesouro recebe por mês da fábrica desta província.
func factory_state_income(tax_pct: int) -> int:
	if factory == "" or factory_level <= 0:
		return 0
	return int(building_report(factory, factory_level, tax_pct)["state_income"])


## Materiais de obra para construir o nível `level`: [{good, amount, value}] (value em ouro).
@warning_ignore("integer_division")
func material_list(kind: String, level: int) -> Array:
	var out: Array = []
	var m: Dictionary = BUILD_MATERIALS.get(kind, {})
	for g in m.keys():
		var n: int = int(m[g]) * level
		out.append({"good": g, "amount": n, "value": n * base_price(g) * price_of(g) / 10000})
	return out


func material_cost(kind: String, level: int) -> int:
	var t := 0
	for row in material_list(kind, level):
		t += int(row["value"])
	return t


## Soma dos níveis de construções (desenvolvimento urbano/industrial); base da migração interna.
func development() -> int:
	var n: int = workshop + factory_level
	for k in EXTRA_KINDS:
		n += int(bld.get(k, 0))
	return n


## Atração local para a migração interna: desenvolvimento, capital e porto.
func pull() -> int:
	return 15 * mini(6, development()) + (30 if capital_city else 0) + (15 if port >= 0 else 0)


func building_level(kind: String) -> int:
	if FACTORIES.has(kind):
		return factory_level if factory == kind else 0
	if EXTRA_KINDS.has(kind):
		return int(bld.get(kind, 0))
	if kind == "workshop":
		return workshop
	if kind == "barracks":
		return barracks
	return 0


func set_building_level(kind: String, level: int) -> void:
	if FACTORIES.has(kind):
		factory = kind
		factory_level = level
	elif EXTRA_KINDS.has(kind):
		bld[kind] = level
	elif kind == "workshop":
		workshop = level
	elif kind == "barracks":
		barracks = level
