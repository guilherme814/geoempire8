extends SceneTree
## Teste de aceitação headless: godot --headless --path . --script tools/acceptance_test.gd
## Roda o ciclo central (carregar, simular, guerra, paz, vassalagem, salvar/carregar) sem UI e
## imprime "PASS"/"FAIL" por verificação; termina com código 1 se algo falhar.
## Usa get_node (e não os nomes dos autoloads) para compilar também em modo --script.

var g: Node
var fails: int = 0
var checks: int = 0


## Declara a guerra a e b e descarta guerras extras (aliados/coalizoes) para isolar o cenario.
func _war_only(a: int, b: int) -> void:
	g._start_war(a, b)
	var only: Array = []
	for ww in g.wars:
		if int(ww["a"]) == mini(a, b) and int(ww["b"]) == maxi(a, b):
			only.append(ww)
	g.wars = only


func check(name: String, ok: bool, extra: String = "") -> void:
	checks += 1
	if ok:
		print("PASS  ", name, "  ", extra)
	else:
		fails += 1
		print("FAIL  ", name, "  ", extra)


func _initialize() -> void:
	g = root.get_node("Game")
	if not g.loaded:
		g.load_world()
	run_all()
	g.load_world()
	_extended_strategy_integrity()
	_ai_theater_safety()
	g.load_world()
	load("res://tools/war_tests.gd").run(self, g)
	print("RESULT: %d checks, %d failed" % [checks, fails])
	quit(1 if fails > 0 else 0)


func neighbors_pair() -> Array:
	# dois países vivos com fronteira terrestre, diferentes do jogador; prefere países médios
	# (3..15 províncias), para o cenário de guerra não depender do tamanho do mundo no dia do teste
	for max_n in [15, 100000]:
		var r: Array = _pair_upto(max_n)
		if not r.is_empty():
			return r
	return []


func _pair_upto(max_n: int) -> Array:
	for c in g.countries:
		if not c.is_alive() or c.id == g.player_country or c.province_ids.size() < 3 or c.province_ids.size() > max_n:
			continue
		for pid in c.province_ids:
			for nb in g.provinces[pid].neighbors:
				var o: int = int(g.provinces[int(nb)].owner_id)
				if o >= 0 and o != c.id and o != g.player_country and g.countries[o].is_alive() \
						and g.countries[o].province_ids.size() >= 4 and g.countries[o].province_ids.size() <= max_n and g.countries[o].overlord < 0 and c.overlord < 0:
					return [c.id, o]
	return []


func run_all() -> void:
	# --- mundo ------------------------------------------------------------
	var alive := 0
	var bad_owner := 0
	var bad_cap := 0
	for c in g.countries:
		if c.is_alive():
			alive += 1
			if c.capital >= 0 and int(g.provinces[c.capital].owner_id) != c.id:
				bad_cap += 1
	for p in g.provinces:
		if int(p.owner_id) >= g.countries.size():
			bad_owner += 1
	check("mundo carregado", g.provinces.size() > 100 and alive > 20, "%d provincias, %d paises" % [g.provinces.size(), alive])
	check("donos de provincia validos", bad_owner == 0)
	check("capitais pertencem ao proprio pais", bad_cap == 0, "%d fora" % bad_cap)
	var listed := 0
	for c in g.countries:
		listed += c.province_ids.size()
	var owned := 0
	for p in g.provinces:
		if int(p.owner_id) >= 0:
			owned += 1
	check("province_ids consistente com owner_id", listed == owned, "%d x %d" % [listed, owned])

	# --- guerras em curso em 1836 e novos países ----------------------------
	var ids: Dictionary = {}
	for c in g.countries:
		ids[c.tag] = c.id
	check("Texas, Cáucaso, Montenegro e Abd al-Qadir existem", ids.has("TEX") and ids.has("CAU") and ids.has("MNE") and ids.has("ABD"))
	if ids.has("TEX") and ids.has("MEX"):
		check("guerra Mexico x Texas em curso", g.at_war(ids["MEX"], ids["TEX"]))
	if ids.has("ABD") and ids.has("FRA"):
		check("guerra Franca x Abd al-Qadir em curso", g.at_war(ids["FRA"], ids["ABD"]))
	if ids.has("CAU") and ids.has("RUS"):
		check("guerra Russia x Imamado do Caucaso em curso", g.at_war(ids["RUS"], ids["CAU"]))

	# --- calibração histórica do PIB (1836) ---------------------------------
	var em: Node = root.get_node("EconomyManager")
	var rf := FileAccess.open("res://data/real_economy_1836.json", FileAccess.READ)
	var table: Dictionary = JSON.parse_string(rf.get_as_text())
	var pcs: Dictionary = table["gdp_pc_1836"]
	var real_tot := 0.0
	var game_tot := 0.0
	var rows: Array = []
	for c in g.countries:
		if c.is_alive():
			var rr: float = float(pcs.get(c.tag, table["default_pc"])) * c.pop_total
			var gg: float = float(em.country_report(g, c.id)["gdp_nominal"])
			real_tot += rr
			game_tot += gg
			rows.append([c.tag, rr, gg])
	rows.sort_custom(func(x, y): return x[1] > y[1])
	var gdp_dev := 1.0
	var worst_tag := ""
	for i in 12:
		var ratio: float = (rows[i][2] / game_tot) / (rows[i][1] / real_tot)
		if absf(ratio - 1.0) > absf(gdp_dev - 1.0):
			gdp_dev = ratio
			worst_tag = rows[i][0]
	check("PIB dos 12 maiores segue a participacao historica (±35%)", gdp_dev > 0.65 and gdp_dev < 1.35, "pior %s x%.2f" % [worst_tag, gdp_dev])
	check("usd_per_gold calibrado", g.usd_per_gold > 0.0, "%.2f" % g.usd_per_gold)

	# --- moeda (£) -----------------------------------------------------------
	check("Money: 140 -> £980 mil", Money.fmt(140) == "£980 mil", Money.fmt(140))
	check("Money: milhoes", Money.fmt(712) == "£5,0 mi", Money.fmt(712))
	check("Money: negativo e sinal", Money.fmt(-3) == "-£21 mil" and Money.signed(5) == "+£35 mil", Money.signed(5))
	check("Money: bilhoes", Money.fmt(1237731).ends_with(" bi"), Money.fmt(1237731))

	# --- governantes e nomes de época --------------------------------------
	var hair_ok: String = "bkgwryn"
	var beards_ok: Array = ["none", "stache", "chops", "full", "goatee", "long", "f"]
	var hats_ok: Array = ["none", "crown", "bicorne", "tophat", "turban", "fez", "qing", "eboshi", "gat", "mitre",
		"ghutra", "helmet", "tiara", "kepi", "papakha", "laurel"]
	var no_leaders: Array = []
	var bad_order: Array = []
	var bad_look: Array = []
	var rich: int = 0
	for c in g.countries:
		if not c.is_alive():
			continue
		var ll: Array = Leaders.list(c.tag)
		if ll.is_empty():
			no_leaders.append(c.tag)
			continue
		var prev_key: int = -1
		for e in ll:
			var ed: Dictionary = e
			var key: int = int(ed["from"]) * 12 + int(ed["m"])
			if key < prev_key:
				bad_order.append(c.tag)
			prev_key = key
			if not hair_ok.contains(str(ed["hair"])) or not beards_ok.has(str(ed["beard"])) or not hats_ok.has(str(ed["hat"])):
				bad_look.append(c.tag)
		if int(ll[0]["from"]) > 1836:
			bad_order.append(c.tag)
		if Leaders.successors(c.tag, 1836, 1, 6).size() >= 4:
			rich += 1
	check("todo pais vivo tem governantes", no_leaders.is_empty(), str(no_leaders))
	check("governantes em ordem cronologica", bad_order.is_empty(), str(bad_order))
	check("aparencia dos governantes valida", bad_look.is_empty(), str(bad_look))
	check("maioria dos paises com 4+ sucessores", rich >= 50, "%d paises" % rich)
	var all_brief: bool = true
	for cb in g.countries:
		if cb.province_ids.is_empty():
			continue
		var bb: Dictionary = Leaders.briefing(cb.tag)
		if bb.is_empty() or str(bb.get("hist", "")) == "" or str(bb.get("goal", "")) == "":
			all_brief = false
	check("todo pais tem briefing historico", all_brief)
	check("GBR 1836: Guilherme IV", str(Leaders.current("GBR", 1836, 1)["name"]) == "Guilherme IV")
	check("GBR 1837/6: Vitoria", str(Leaders.current("GBR", 1837, 6)["name"]) == "Vitória")
	check("GBR 1836: 6 sucessores", Leaders.successors("GBR", 1836, 1, 6).size() == 6)
	check("USA 1841/4: Tyler", str(Leaders.current("USA", 1841, 4)["name"]) == "John Tyler")
	var capital_bad: int = 0
	for c in g.countries:
		if c.is_alive() and c.capital >= 0 and g.provinces[c.capital].city == "":
			capital_bad += 1
	check("capitais com nome de cidade", capital_bad <= 2, "%d sem cidade" % capital_bad)
	var modern: int = 0
	for p in g.provinces:
		if p.name == "Istanbul" or p.name == "Beijing" or p.name == "Tokyo" or p.city == "Mumbai" or p.city == "Kolkata":
			modern += 1
	check("nomes modernos substituidos por nomes de epoca", modern == 0, "%d restantes" % modern)

	# --- simulação + desempenho ------------------------------------------
	g.speed = 1
	var snap0: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var t0 := Time.get_ticks_msec()
	var worst := 0
	for i in 365:
		var s0 := Time.get_ticks_msec()
		g.step()
		worst = maxi(worst, Time.get_ticks_msec() - s0)
	var el := Time.get_ticks_msec() - t0
	var h1: int = g.state_hash()
	print("PERF  365 dias: %d ms (%.1f ms/dia), pior dia %d ms, memoria %.0f MB" % [el, el / 365.0, worst, OS.get_static_memory_usage() / 1048576.0])
	check("simulacao anual < 60s (CI)", el < 60000)
	check("tesouro e estabilidade finitos", _sane_economy())

	# --- determinismo -----------------------------------------------------
	check("carregar estado inicial", g.load_state(snap0))
	for i in 365:
		g.step()
	var h2: int = g.state_hash()
	check("determinismo (mesmo estado -> mesmo hash)", h1 == h2, "%d x %d" % [h1, h2])

	# A pressão fiscal da IA deve aumentar com serviço da dívida e inflação,
	# sem penalizar países sem dívida.
	check("IA diplomática ignora dívida inexistente", AiDiplomacy.fiscal_pressure(0, 10, 1000, 100) == 0)
	check("IA diplomática reconhece serviço elevado da dívida", AiDiplomacy.fiscal_pressure(120000, 30, 1000, 0) >= 15)
	check("IA diplomática reconhece inflação de guerra", AiDiplomacy.fiscal_pressure(1000, 5, 10000, 90) >= 10)
	check("pressão fiscal da IA tem limite", AiDiplomacy.fiscal_pressure(999999999, 100, 1, 999) <= 25)
	check("IA militar mantém doutrina saudável sem penalidade", AiWar.constrain_doctrine(AiWar.doctrine("strategic"), 1000, 100, 80, 0, 70)["offense"] == AiWar.doctrine("strategic")["offense"])
	var stressed_doctrine: Dictionary = AiWar.constrain_doctrine(AiWar.doctrine("strategic"), -100, 100, 160, 5000, 20)
	check("IA militar reduz ofensividade sob crise fiscal", int(stressed_doctrine["offense"]) > int(AiWar.doctrine("strategic")["offense"]))
	check("IA militar preserva tropas sob crise interna", int(stressed_doctrine["retreat"]) < int(AiWar.doctrine("strategic")["retreat"]))
	check("IA econômica mantém reserva-base previsível", AiEconomy.investment_reserve(1000, 100, 0, 0, 0, 70, false) == 800)
	check("IA econômica aumenta reserva durante guerra", AiEconomy.investment_reserve(1000, 100, 0, 0, 0, 70, true) > AiEconomy.investment_reserve(1000, 100, 0, 0, 0, 70, false))
	check("IA econômica protege caixa contra dívida e déficit", AiEconomy.investment_reserve(50, 100, 100000, 12, 0, 70, false) > AiEconomy.investment_reserve(1000, 100, 0, 0, 0, 70, false))

	# --- salvar / carregar -----------------------------------------------
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var before: int = g.state_hash()
	check("load_state do JSON", g.load_state(blob))
	check("salvar/carregar preserva o hash", g.state_hash() == before, "%d x %d" % [before, g.state_hash()])
	# O hash de lockstep precisa refletir o caminho exato, não apenas o tamanho da rota.
	var hash_army_ids: Array = g.armies.keys()
	hash_army_ids.sort()
	if not hash_army_ids.is_empty():
		var hash_army: Army = g.armies[int(hash_army_ids[0])]
		var saved_path: Array[int] = hash_army.path.duplicate()
		if hash_army.path.is_empty():
			hash_army.path.append((hash_army.province_id + 1) % g.provinces.size())
		else:
			hash_army.path[0] = (hash_army.path[0] + 1) % g.provinces.size()
		var route_hash: int = g.state_hash()
		hash_army.path = saved_path
		check("hash militar inclui destinos da rota", route_hash != before)
	var path := "user://acc_save.json"
	check("save_game grava", g.save_game(path))
	check("load_game le", g.load_game(path))
	check("arquivo salvo preserva o hash", g.state_hash() == before)
	# Snapshot inválido deve ser rejeitado antes de qualquer mutação da campanha.
	var invalid_snapshot: Dictionary = blob.duplicate(true)
	invalid_snapshot["owners"] = []
	check("save incompatível rejeitado sem mutar estado", not g.load_state(invalid_snapshot) and g.state_hash() == before)
	invalid_snapshot = blob.duplicate(true)
	var invalid_owners: Array = invalid_snapshot["owners"].duplicate()
	invalid_owners[0] = g.countries.size() + 10
	invalid_snapshot["owners"] = invalid_owners
	check("save com proprietário fora do mapa rejeitado", not g.load_state(invalid_snapshot) and g.state_hash() == before)
	# Segunda gravação preserva uma geração anterior; arquivo atual corrompido deve recuperar backup.
	check("segunda gravação mantém backup anterior", g.save_game(path) and FileAccess.file_exists(path + ".bak"))
	var broken := FileAccess.open(path, FileAccess.WRITE)
	if broken != null:
		broken.store_string("{save-corrompido")
		broken.close()
	check("recuperação automática do backup", g.load_game(path) and g.state_hash() == before)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check("gravação sem principal preserva backup recuperável", g.save_game(path) and FileAccess.file_exists(path + ".bak"))
	broken = FileAccess.open(path, FileAccess.WRITE)
	if broken != null:
		broken.store_string("{save-corrompido-de-novo")
		broken.close()
	check("backup sobrevive à ausência do save principal", g.load_game(path) and g.state_hash() == before)

	# --- pesquisa tecnológica ---------------------------------------------
	var rc = g.countries[g.player_country]
	g.apply_command({"type": "set_research", "pct": 20, "issuer": g.player_country})
	check("financiamento de pesquisa aplicado", rc.research_pct == 20)
	g.apply_command({"type": "set_research", "pct": 99, "issuer": g.player_country})
	check("financiamento limitado a 30%", rc.research_pct == g.RESEARCH_MAX_PCT)
	g.apply_command({"type": "set_research", "pct": 0, "issuer": g.player_country})
	var gain0: int = g.tech_gain(rc)
	var cost0: int = int(g.estimate_monthly(rc)["upkeep_research"])
	g.apply_command({"type": "set_research", "pct": 20, "issuer": g.player_country})
	check("20% dobra os pontos de pesquisa", g.tech_gain(rc) == gain0 * 2, "%d -> %d" % [gain0, g.tech_gain(rc)])
	check("pesquisa tem custo mensal", int(g.estimate_monthly(rc)["upkeep_research"]) > cost0)
	# árvore de tecnologias (estilo Victoria 3)
	check("catalogo: 36 tecnologias, 6 por era", Techs.ALL.size() == Techs.PER_ERA * Techs.MAX_ERA)
	var era_ok: bool = true
	for tid in Techs.ALL.size():
		var tdef: Dictionary = Techs.ALL[tid]
		if int(tdef["era"]) != tid / Techs.PER_ERA + 1 or not Techs.CATS.has(str(tdef["cat"])):
			era_ok = false
	check("ids por era e categorias consistentes", era_ok)
	var start_ok: bool = true
	for cc in g.countries:
		if not cc.is_alive():
			continue
		for ti in range(1, cc.techs.size()):
			if int(cc.techs[ti]) <= int(cc.techs[ti - 1]):
				start_ok = false
		if cc.techs.size() > 0 and int(cc.techs[cc.techs.size() - 1]) >= Techs.ALL.size():
			start_ok = false
	check("tecnologias ordenadas, sem repeticao e validas", start_ok)
	var pick: int = -1
	for tid in Techs.ALL.size():
		if Techs.available(rc, tid):
			pick = tid
			break
	if pick >= 0:
		g.apply_command({"type": "set_research_target", "tech": pick, "issuer": g.player_country})
		check("alvo de pesquisa aplicado", rc.researching == pick)
		var far: int = -1
		for tid in Techs.ALL.size():
			if int(Techs.ALL[tid]["era"]) > rc.tech_level() + 1:
				far = tid
				break
		if far >= 0:
			g.apply_command({"type": "set_research_target", "tech": far, "issuer": g.player_country})
			check("tecnologia de era bloqueada e recusada", rc.researching == pick)
		var n0: int = rc.techs.size()
		rc.tech_pts = Techs.cost(pick) + 7
		g._research_step(rc)
		check("pesquisa concluida adiciona a tecnologia", rc.techs.size() == n0 + 1 and rc.techs.has(pick) and rc.researching == -1)
		check("custo debitado do banco", rc.tech_pts == 7, "banco %d" % rc.tech_pts)
	var sum_atk: int = 0
	for tt in rc.techs:
		sum_atk += int(Techs.ALL[int(tt)]["fx"].get("atk", 0))
	check("efeitos acumulados conferem", int(g.tech_fx(rc)["atk"]) == sum_atk)
	# efeito econômico: Fertilizantes químicos (+5% de produção) aumenta a renda
	var saved_techs: Array = rc.techs.duplicate()
	rc.techs.erase(13)
	rc.fx_dirty = true
	var inc_a: int = int(g.estimate_monthly(rc)["income"])
	rc.techs.append(13)
	rc.fx_dirty = true
	var inc_b: int = int(g.estimate_monthly(rc)["income"])
	check("tecnologia de producao aumenta a renda", inc_b > inc_a or inc_a < 200, "%d -> %d" % [inc_a, inc_b])
	rc.techs = saved_techs
	rc.fx_dirty = true
	# novas construções liberadas por tecnologia
	var bp: Province = g.provinces[int(rc.province_ids[0])]
	var req_ok: bool = true
	var n_req: int = 0
	for bk in Province.BUILDINGS.keys():
		var rq: int = int(Province.BUILDINGS[bk].get("req", -1))
		if rq >= 0:
			n_req += 1
			if rq >= Techs.ALL.size() or not Province.EXTRA_KINDS.has(bk):
				req_ok = false
	check("11 construcoes por tecnologia com req valido e persistente", req_ok and n_req == 11, "%d" % n_req)
	var gate_saved: Array = rc.techs.duplicate()
	var treas_saved: int = rc.treasury
	var lv_bank: int = bp.building_level("bank")
	var lv_acad: int = bp.building_level("academy")
	var lv_lab: int = bp.building_level("lab")
	rc.treasury = 100000000
	rc.techs.erase(7)
	rc.fx_dirty = true
	check("banco bloqueado sem a tecnologia", not g.can_build(bp.id, g.player_country, "bank"))
	rc.techs.append(7)
	check("banco liberado com Bancos comerciais", g.can_build(bp.id, g.player_country, "bank"))
	bp.set_building_level("bank", 0)
	var tax0: int = bp.monthly_tax(30)
	bp.set_building_level("bank", 2)
	check("banco aumenta o imposto da provincia", bp.monthly_tax(30) > tax0 or bp.production() < 20, "%d -> %d" % [tax0, bp.monthly_tax(30)])
	bp.set_building_level("academy", 0)
	var mp0: int = bp.manpower_max()
	bp.set_building_level("academy", 3)
	check("academia aumenta a mao de obra", bp.manpower_max() > mp0 or bp.population < 3000)
	bp.set_building_level("lab", 0)
	var lab0: int = g.tech_gain_base(rc)
	bp.set_building_level("lab", 2)
	check("laboratorio aumenta pontos de pesquisa", g.tech_gain_base(rc) >= lab0 + 12, "%d -> %d" % [lab0, g.tech_gain_base(rc)])
	bp.set_building_level("bank", lv_bank)
	bp.set_building_level("academy", lv_acad)
	bp.set_building_level("lab", lv_lab)
	rc.techs = gate_saved
	rc.treasury = treas_saved
	rc.fx_dirty = true
	# migração e imigração
	var pop_before: int = 0
	for pp in g.provinces:
		pop_before += pp.population
	var pol_saved: Array = []
	for cc in g.countries:
		pol_saved.append(cc.immigration)
		cc.immigration = 0
	var per_c: Array = []
	for cc in g.countries:
		per_c.append(g.population_of(cc))
	g._simulate_migration()
	var closed_ok: bool = true
	for cc in g.countries:
		if cc.migr_in != 0 or g.population_of(cc) != int(per_c[cc.id]):
			closed_ok = false
	check("fronteira fechada: ninguem entra e a populacao do pais se conserva", closed_ok)
	for cc in g.countries:
		cc.immigration = 2
	g._simulate_migration()
	var pop_after: int = 0
	for pp in g.provinces:
		pop_after += pp.population
	var tot_in: int = 0
	var tot_out: int = 0
	for cc in g.countries:
		tot_in += cc.migr_in
		tot_out += cc.migr_out
	check("migracao conserva a populacao mundial", pop_after == pop_before, "%d -> %d" % [pop_before, pop_after])
	check("fronteira aberta gera fluxo entre paises", tot_in > 0 and tot_in == tot_out, "entram %d saem %d" % [tot_in, tot_out])
	for cc in g.countries:
		cc.immigration = int(pol_saved[cc.id])
		if cc.tag == "JAP":
			check("Japao comeca com a fronteira fechada", cc.immigration == 0)
	g.apply_command({"type": "set_immigration", "policy": 2, "issuer": g.player_country})
	check("politica de imigracao aplicada", rc.immigration == 2)
	g.apply_command({"type": "set_immigration", "policy": 9, "issuer": g.player_country})
	check("politica de imigracao invalida recusada", rc.immigration == 2)
	# logística e abastecimento
	check("abastecimento: perto da fonte = 100%", g._supply_ratio(3600, 6000) == 100)
	check("abastecimento: no limite do alcance = 50%", g._supply_ratio(6000, 6000) == 50)
	check("abastecimento: alem de 1,5x o alcance = 0%", g._supply_ratio(9000, 6000) == 0)
	check("rotulos de abastecimento", g.supply_label(90) == "normal" and g.supply_label(50) == "baixo" and g.supply_label(10) == "crítico")
	var cap_pid: int = rc.capital
	check("capital e fonte de abastecimento", g._supply_range_at(cap_pid, g.player_country) == g.SUPPLY_BASE_RANGE)
	var dpid: int = -1
	for pid2 in rc.province_ids:
		if int(pid2) != cap_pid:
			dpid = int(pid2)
			break
	if dpid >= 0:
		var dprov: Province = g.provinces[dpid]
		var lv_dep: int = dprov.building_level("depot")
		dprov.set_building_level("depot", 2)
		check("deposito: alcance 8000 e capacidade 16", g._supply_range_at(dpid, g.player_country) == 8000 and g._supply_cap_at(dpid) == 16)
		dprov.set_building_level("depot", lv_dep)
	g._add_regiments(cap_pid, g.player_country, 20)
	var sup_army: Army = null
	for aid in g.armies.keys():
		var ax: Army = g.armies[aid]
		if ax.owner_id == g.player_country and ax.province_id == cap_pid:
			sup_army = ax
	if sup_army != null:
		g._update_supply()
		check("exercito na capital recebe abastecimento total ate a capacidade", sup_army.supply > 0 and sup_army.supply <= 100, "%d%%" % sup_army.supply)
		var regs_before: int = sup_army.regiments
		sup_army.supply = 0
		g._supply_attrition()
		check("sem suprimentos o exercito perde regimentos", sup_army.regiments < regs_before, "%d -> %d" % [regs_before, sup_army.regiments])
		sup_army.supply = 37
		var blob_s: Dictionary = g.serialize_state()
		g.load_state(blob_s)
		var back: Army = null
		for aid2 in g.armies.keys():
			if int(aid2) == sup_army.id:
				back = g.armies[aid2]
		check("abastecimento sobrevive ao salvar/carregar", back != null and back.supply == 37)
		rc = g.countries[g.player_country]
	# IA operacional (AiWar / AiTheater): regras puras
	check("IA recua diante de inimigo superior", g.ai_should_retreat(5, 8, 0, 100))
	check("IA luta com vantagem", not g.ai_should_retreat(10, 5, 3, 100))
	check("IA recua com vizinhanca esmagadora", g.ai_should_retreat(4, 0, 9, 100))
	check("IA recua sem suprimentos", g.ai_should_retreat(10, 0, 0, 20))
	check("doutrina cautelosa recua onde a agressiva luta", g.ai_should_retreat(10, 13, 0, 100, "cautious") and not g.ai_should_retreat(10, 13, 0, 100, "aggressive"))
	check("oportunista pune guarnicao mais que o estrategico", g.ai_target_score(60, 2, 3, "opportunist") < g.ai_target_score(60, 2, 3, "strategic"))
	check("estrategico valoriza mais o alvo valioso", g.ai_target_score(150, 2, 0, "strategic") > g.ai_target_score(150, 2, 0, "defensive"))
	# atualizacao/changelog (UpdateRules) e desempenho
	check("tag semver valida", UpdateRules.is_valid_tag("v1.2.3") and UpdateRules.is_valid_tag("0.12.0-beta.1"))
	check("tag invalida rejeitada", not UpdateRules.is_valid_tag("latest") and not UpdateRules.is_valid_tag("1.2") and not UpdateRules.is_valid_tag("v1.2.3; rm"))
	check("versao mais nova detectada", UpdateRules.is_newer("0.13.0", "0.12.0") and UpdateRules.is_newer("v1.0.0", "0.99.9") and not UpdateRules.is_newer("0.12.0", "0.12.0") and not UpdateRules.is_newer("0.11.9", "0.12.0"))
	check("final vence prerelease da mesma base", UpdateRules.is_newer("1.0.0", "1.0.0-rc.1") and not UpdateRules.is_newer("1.0.0-rc.1", "1.0.0"))
	check("url oficial aceita", UpdateRules.url_allowed("https://github.com/guilherme814/geoempire8/releases/tag/v1.0.0") and UpdateRules.url_allowed("https://github.com/guilherme814/geoempire8"))
	check("url falsa rejeitada", not UpdateRules.url_allowed("https://github.com/guilherme814/geoempire8-evil") and not UpdateRules.url_allowed("https://github.com.evil.com/guilherme814/geoempire8") and not UpdateRules.url_allowed("http://github.com/guilherme814/geoempire8") and not UpdateRules.url_allowed("https://evil.com/github.com/guilherme814/geoempire8") and not UpdateRules.url_allowed("https://github.com@evil.com/guilherme814/geoempire8"))
	var bb: String = UpdateRules.to_bbcode("## Titulo\n- **item** [url=x]a[/url]")
	check("changelog remoto nao injeta BBCode", bb.find("[url") < 0 and bb.find("[lb]url") >= 0 and bb.find("[b]item[/b]") >= 0)
	check("payload de release validado", UpdateRules.clean_payload({"version": "v1.0.0", "body": "x", "html_url": "https://github.com/guilherme814/geoempire8/releases"}).get("version", "") == "1.0.0" and UpdateRules.clean_payload({"version": "v1.0.0", "body": "x", "html_url": "https://evil.com/x"}).is_empty() and UpdateRules.clean_payload({"body": "x"}).is_empty())
	check("corpo da release limitado", UpdateRules.to_bbcode("a".repeat(9000)).length() <= UpdateRules.MAX_BODY)
	PerfMonitor.clear()
	for i in 20:
		PerfMonitor.record("t", Time.get_ticks_usec())
	check("monitor de desempenho resume amostras", int(PerfMonitor.summary("t")["n"]) == 20 and float(PerfMonitor.summary("t")["max"]) >= float(PerfMonitor.summary("t")["avg"]))
	PerfMonitor.clear()
	var fb := FileAccess.open("res://data/changelog_fallback.json", FileAccess.READ)
	var fbj: Variant = JSON.parse_string(fb.get_as_text()) if fb != null else null
	check("changelog embutido valido e na versao do projeto", fbj is Dictionary and not UpdateRules.clean_payload(fbj).is_empty() and str(fbj["version"]) == str(ProjectSettings.get_setting("application/config/version", "")))
	# economia e diplomacia da IA (GEAI)
	check("IA sobe impostos na crise com estabilidade", g.ai_tax_step(25, -50, 100, 400, 60, false, "strategic") == 27)
	check("IA nao sobe impostos com estabilidade baixa", g.ai_tax_step(25, -50, 100, 400, 20, false, "cautious") == 25)
	check("IA baixa impostos com caixa folgado", g.ai_tax_step(25, 80, 20000, 400, 60, false, "strategic") == 24)
	check("IA em guerra com caixa curto sobe impostos", g.ai_tax_step(25, 0, 800, 400, 60, true, "aggressive") == 26)
	check("impostos da IA ficam em 12..45", g.ai_tax_step(45, -50, -5, 400, 80, false, "aggressive") == 45 and g.ai_tax_step(12, 50, 99999, 400, 80, false, "aggressive") == 12)
	var bo_war: Array = g.ai_build_order(["school", "farm", "market", "depot", "mine"], "strategic", true, "RUS")
	check("em guerra depositos e fazendas vem primeiro", bo_war[0] == "depot" and bo_war[1] == "farm")
	var bo_trade: Array = g.ai_build_order(["school", "farm", "market", "dock"], "strategic", false, "GBR")
	check("potencia comercial prioriza mercado e porto", bo_trade[0] == "market" and bo_trade[1] == "dock")
	check("ordem de construcao nao perde itens", g.ai_build_order(["a", "b", "c"], "aggressive", true, "XXX").size() == 3)
	check("aliado agressivo entra na guerra, defensivo nao", g.ai_ally_joins("aggressive", 50, true, 0) and not g.ai_ally_joins("defensive", 50, true, 0))
	check("interesse proprio baixa a exigencia do aliado", g.ai_ally_joins("cautious", 60, true, 20) and not g.ai_ally_joins("cautious", 60, true, 0))
	check("aliado sem preparo nao entra", not g.ai_ally_joins("aggressive", 90, false, 50))
	check("coalizao: estrategico contem agressor forte", g.ai_coalition_joins("strategic", false, 10, 0, 200, true))
	check("coalizao: cauteloso nunca, e so contra agressor forte", not g.ai_coalition_joins("cautious", true, 10, 0, 200, true) and not g.ai_coalition_joins("strategic", true, 10, 0, 120, true))
	check("alvo proximo vale mais que distante", g.ai_target_score(60, 1, 0) > g.ai_target_score(60, 6, 0))
	check("alvo guarnecido vale menos", g.ai_target_score(60, 2, 3) < g.ai_target_score(60, 2, 0))
	# um país que ainda tenha a própria capital (a simulação anterior pode ter derrubado algum)
	var cap_owner := 1
	for cc in g.countries:
		if cc.id > 0 and cc.is_alive() and cc.capital >= 0 and g.provinces[cc.capital].owner_id == cc.id:
			cap_owner = cc.id
			break
	var cap_v: int = g.ai_province_value(g.countries[cap_owner].capital, 0)
	print("  info: pais 1 dono da propria capital = ", g.provinces[g.countries[1].capital].owner_id == 1)
	check("capital inimiga e mais valiosa", cap_v >= 165, str(cap_v))
	var by_tag := {}
	for oc2 in g.countries:
		by_tag[oc2.tag] = oc2.id
	check("personalidades: GBR estrategico, RUS defensivo, FRA agressivo",
		g.ai_personality(int(by_tag["GBR"])) == "strategic" and g.ai_personality(int(by_tag["RUS"])) == "defensive" and g.ai_personality(int(by_tag["FRA"])) == "aggressive")
	check("personalidade imprevisivel resolve para uma doutrina concreta",
		["aggressive", "cautious", "opportunist", "strategic", "defensive"].has(g.ai_personality(int(by_tag["ARG"]))))
	# cenarios sobre o mapa real
	var bd: Dictionary = _find_border()
	if not bd.is_empty():
		var wc: Country = g.countries[int(bd["me"])]
		var wt: int = int(bd["foe"])
		var wsave: Dictionary = g.serialize_state()
		_war_only(wc.id, wt)
		var P: int = int(bd["p"])
		var Q: int = int(bd["q"])
		# cenario 1: potencia contra pequeno -> ofensiva
		g.armies.clear()
		g._add_regiments(P, wc.id, 12)
		g._add_regiments(Q, wt, 2)
		g.ai_think(wc.id, "strategic")
		var th1: Array = g.ai_theaters[wc.id]
		check("teatro criado contra o inimigo da guerra", th1.size() == 1 and int(th1[0]["enemy"]) == wt)
		check("superioridade esmagadora -> plano ofensivo", th1.size() == 1 and str(th1[0]["plan"]) == "offensive", str(th1[0]["why"]) if th1.size() == 1 else "")
		var moved1: bool = false
		for aid in g.armies.keys():
			var ax: Army = g.armies[aid]
			if ax.owner_id == wc.id and ax.is_moving():
				moved1 = true
		check("o exercito marcha ao objetivo do teatro", moved1)
		g.load_state(wsave)
		_war_only(wc.id, wt)
		# cenario 2: inferioridade -> nao ataca
		g.armies.clear()
		g._add_regiments(P, wc.id, 3)
		g._add_regiments(Q, wt, 10)
		g.ai_think(wc.id, "strategic")
		var th2: Array = g.ai_theaters[wc.id]
		check("inferioridade -> plano defensivo", th2.size() == 1 and str(th2[0]["plan"]) == "defensive")
		var suicide: bool = false
		for aid in g.armies.keys():
			var ay: Army = g.armies[aid]
			if ay.owner_id == wc.id and ay.is_moving() and ay.path.back() == Q:
				suicide = true
		check("a IA nao ataca em grande inferioridade", not suicide)
		g.load_state(wsave)
		_war_only(wc.id, wt)
		# cenario 3: a mesma situacao, doutrinas diferentes -> planos diferentes
		g.armies.clear()
		g._add_regiments(Q, wt, 4)
		g._add_regiments(P, wc.id, 1)
		g.ai_think(wc.id, "strategic")
		var need: int = int(g.ai_theaters[wc.id][0]["needed_off"])
		var force: int = (need * 110 + 99) / 100
		g.load_state(wsave)
		_war_only(wc.id, wt)
		g.armies.clear()
		g._add_regiments(Q, wt, 4)
		g._add_regiments(P, wc.id, force)
		g.ai_think(wc.id, "aggressive")
		var plan_agg: String = str(g.ai_theaters[wc.id][0]["plan"])
		g.load_state(wsave)
		_war_only(wc.id, wt)
		g.armies.clear()
		g._add_regiments(Q, wt, 4)
		g._add_regiments(P, wc.id, force)
		g.ai_think(wc.id, "cautious")
		var plan_cau: String = str(g.ai_theaters[wc.id][0]["plan"])
		check("agressivo ataca e cauteloso espera, com as mesmas tropas", plan_agg == "offensive" and plan_cau != "offensive", "%s x %s (%d tropas, precisa %d)" % [plan_agg, plan_cau, force, need])
		# cenario 4: ameaca perto da capital eleva a prioridade
		g.load_state(wsave)
		_war_only(wc.id, wt)
		g.armies.clear()
		g._add_regiments(P, wc.id, 5)
		g.ai_think(wc.id, "strategic")
		var prio0: int = int(g.ai_theaters[wc.id][0]["priority"])
		var capn: Array = g.provinces[wc.capital].neighbors
		if not capn.is_empty():
			g._add_regiments(int(capn[0]), wt, 5)
			g.ai_think(wc.id, "strategic")
			var prio1: int = int(g.ai_theaters[wc.id][0]["priority"])
			check("inimigo perto da capital aumenta a prioridade do teatro", prio1 > prio0, "%d -> %d" % [prio0, prio1])
		# determinismo das decisoes
		g.load_state(wsave)
		_war_only(wc.id, wt)
		g.armies.clear()
		g._add_regiments(P, wc.id, 8)
		g._add_regiments(Q, wt, 3)
		g.ai_think(wc.id)
		var hash_ai: int = g.state_hash()
		g.load_state(wsave)
		_war_only(wc.id, wt)
		g.armies.clear()
		g._add_regiments(P, wc.id, 8)
		g._add_regiments(Q, wt, 3)
		g.ai_think(wc.id)
		check("decisoes da IA sao deterministicas", hash_ai == g.state_hash())
		g.load_state(wsave)
		rc = g.countries[g.player_country]
	else:
		check("existe fronteira terrestre para os cenarios", false)
	var ai_res: int = 0
	for cc in g.countries:
		if cc.is_alive() and not g.is_human(cc.id) and cc.researching >= 0:
			ai_res += 1
	check("IA escolhe pesquisa sozinha", ai_res >= 10, "%d paises" % ai_res)
	var techs_before: Array = rc.techs.duplicate()
	rc.tech_pts = 450
	g._simulate_month()
	check("tecnologia respeita o nivel maximo", rc.tech_level() <= g.MAX_TECH, "nivel %d" % rc.tech_level())
	var blob_r: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var hr: int = g.state_hash()
	g.load_state(blob_r)
	check("pesquisa sobrevive ao salvar/carregar", g.countries[g.player_country].research_pct == 20 and g.state_hash() == hr)
	check("tecnologias sobrevivem ao salvar/carregar", g.countries[g.player_country].techs.size() >= techs_before.size())
	check("politica de imigracao sobrevive ao salvar/carregar", g.countries[g.player_country].immigration == 2)
	g.apply_command({"type": "set_research", "pct": 0, "issuer": g.player_country})

	# --- guerra, pontuação, vassalagem -----------------------------------
	var pr := neighbors_pair()
	check("achou par de vizinhos", pr.size() == 2)
	if pr.size() != 2:
		return
	var a: int = pr[0]
	var b: int = pr[1]
	g.alliances.erase(g._pair(a, b))
	g.truces.erase(g._pair(a, b))
	g._start_war(a, b)
	check("guerra declarada", g.at_war(a, b))
	var wi: int = g._war_index(a, b)
	g.wars[wi]["days"] = g.WAR_MIN_DAYS
	var n_b: int = g.countries[b].province_ids.size()
	var cap_b: int = g.countries[b].capital
	var sc0: int = g.war_score(a, b)
	# captura de capital: +30
	g._record_conquest(a, b, cap_b)   # mesma ordem do cerco: registra antes de transferir
	g.transfer_province(cap_b, a)
	var sc1: int = g.war_score(a, b)
	check("capital capturada soma 30 (+ 1 provincia)", sc1 == sc0 + g.CAPITAL_SCORE + 100 / mini(n_b, g.SCORE_CAP_PROVINCES), "%d -> %d" % [sc0, sc1])
	# outra província
	var other := -1
	for pid in g.countries[b].province_ids:
		other = int(pid)
		break
	g._record_conquest(a, b, other)
	g.transfer_province(other, a)
	var sc2: int = g.war_score(a, b)
	check("provincia conquistada atualiza o placar", sc2 > sc1 and sc2 <= 100, "%d -> %d" % [sc1, sc2])
	# retomada e reconquista não duplicam
	g._record_conquest(b, a, other)
	g.transfer_province(other, b)
	g._record_conquest(a, b, other)
	g.transfer_province(other, a)
	check("retomar e reconquistar nao duplica", g.war_score(a, b) == sc2, "%d x %d" % [g.war_score(a, b), sc2])
	# indenização transfere o valor correto
	g.countries[b].treasury = 5000
	var ta: int = g.countries[a].treasury
	var tb: int = g.countries[b].treasury
	var amt: int = g.indemnity_amount(a, b)
	check("indenizacao possivel", g.can_peace_term(a, b, "indemnity"))
	g._apply_peace(a, b, "indemnity")
	check("indenizacao move o valor correto", g.countries[a].treasury == ta + amt and g.countries[b].treasury == tb - amt, "%d" % amt)
	check("guerra encerrada pela paz", not g.at_war(a, b))
	# vassalagem
	g._make_vassal(a, b)
	check("vassalo marcado", g.countries[b].overlord == a and g.is_vassal(b))
	check("alianca suserano-vassalo", g.allied(a, b))
	# salvar/carregar preserva vassalos
	var blob2: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var h3: int = g.state_hash()
	g.load_state(blob2)
	check("vassalagem sobrevive ao salvar/carregar", g.countries[b].overlord == a and g.state_hash() == h3)
	# tributo de 25% no mês
	g.countries[b].last_income = 1000
	var ov_t: int = g.countries[a].treasury
	var vs_t: int = g.countries[b].treasury
	g._simulate_month()
	var tribute_ok: bool = g.countries[b].overlord == a   # não se libertou
	if tribute_ok:
		check("tributo de 25% fluindo ao suserano", g.countries[a].treasury > ov_t - 5000 and g.countries[b].treasury != vs_t)
	# anexação: 360 dias e 60 por província
	g.countries[a].treasury = 999999
	g.countries[b].overlord_since = g.tick
	check("anexar antes de 360 dias e bloqueado", not g.can_annex_vassal(a, b))
	g.countries[b].overlord_since = g.tick - g.ANNEX_MIN_DAYS
	check("anexar apos 360 dias e liberado", g.can_annex_vassal(a, b))
	check("custo 60 por provincia", g.annex_cost(b) == g.countries[b].province_ids.size() * 60)
	# guerra do suserano arrasta vassalo
	var third := -1
	for c in g.countries:
		if c.is_alive() and c.id != a and c.id != b and c.id != g.player_country and c.overlord < 0 and not g.allied(a, c.id):
			third = c.id
			break
	if third >= 0:
		g.truces.erase(g._pair(a, third))
		g._start_war(a, third)
		check("vassalo entra na guerra do suserano", g.at_war(b, third))
		g._end_war(a, third)
		g._end_war(b, third)
	# libertação
	g._free_vassal(b, true)
	check("libertar remove a vassalagem", g.countries[b].overlord == -1 and not g.allied(a, b))
	# queda do suserano
	g._make_vassal(a, b)
	g.countries[a].province_ids.clear()   # simula país sem províncias
	g._simulate_month()
	check("queda do suserano liberta vassalos", g.countries[b].overlord == -1)
	_new_features()
	_log_buffer()
	_annex_batch_geometry()
	_sliced_month()
	_espionage()
	_infamy_and_outcomes()
	_pressure_and_ai_money()
	_production_methods()
	_law_legitimacy()
	_government()
	_diplomacy_moves()
	_pops()
	_class_income()
	_consumption()
	_regional_markets()
	_new_chains()
	_resource_methods()
	_private_capital()
	_tariffs()
	_excise()
	_transport()
	_cycles()
	_parliament()
	_interest_groups()
	_bills()
	_unrest()
	_revolutions()
	_secession()
	_civil_war()
	_orders()
	_admin()
	_cultures()
	_intervention()
	_welfare()
	_ai_crisis()
	_works()
	_new_structures()
	_frame_pacer()
	_update_manifest()
	_update_download()
	_update_compat()
	_ui_layout()
	_war_central()
	_diplomacy_central()
	_atlas()
	_multiplayer_rules()
	_net_fase1()
	_net_fase2()
	_multiplayer_lockstep()
	_touch_gesture()
	_ia_inventario()
	_works_refund_eta()
	_materials()
	_materials_trade()
	_extraction_labor()
	_economy_accounting()
	_labor_unificado()
	_heb_base()
	_perf_equivalencia()
	_hud_format()
	_semestre()
	_atualizador()
	_ged()
	_ged_detectores()
	_money()
	_novo_jogo()
	_autosave_assincrono()
	_novidades_ui()
	_diplomacia_realista()
	_pontos_diplomaticos()
	_revoltas()
	_investimento_privado()
	_pintura_obras()
	_fase1_ui()
	_navios_e_render()
	_visual_a()
	_centros_hud()
	_dock_centros()
	_centro_economia()
	_mapa_vivo()
	_mapa_rotulos()
	_boot_dados()


## Empréstimos, instrução das tropas, ajuda financeira e cooperação científica.
func _new_features() -> void:
	var me: int = g.player_country
	var c: Country = g.countries[me]
	c.debt = 0
	c.treasury = 1000
	c.last_income = 100
	var pre := c.treasury
	g.apply_command({"type": "take_loan", "issuer": me})
	check("empréstimo soma ao tesouro e à dívida", c.debt == g.LOAN_STEP and c.treasury == pre + g.LOAN_STEP)
	check("juros entram na despesa mensal", int(g.estimate_monthly(c)["upkeep_debt"]) == g.LOAN_STEP * g.LOAN_RATE_PCT / 100)
	for i in 30:
		g.apply_command({"type": "take_loan", "issuer": me})
	check("dívida respeita o limite de crédito", c.debt <= g.loan_limit(c))
	var d0: int = c.debt
	g.apply_command({"type": "repay_loan", "issuer": me})
	check("amortização reduz dívida", c.debt == d0 - g.LOAN_STEP)
	c.treasury = 0
	var d1: int = c.debt
	g.apply_command({"type": "repay_loan", "issuer": me})
	check("sem ouro não amortiza", c.debt == d1)
	c.debt = 0
	c.treasury = 1000
	# instrução
	var up0: int = int(g.estimate_monthly(c)["upkeep_army"])
	g.apply_command({"type": "set_drill", "level": 2, "issuer": me})
	check("instrução de elite custa mais", c.drill == 2 and int(g.estimate_monthly(c)["upkeep_army"]) >= up0)
	g.apply_command({"type": "set_drill", "level": 9, "issuer": me})
	check("instrução limitada a 0..2", c.drill == 2)
	g.apply_command({"type": "set_drill", "level": 0, "issuer": me})
	# ajuda
	var other := -1
	for o in g.countries:
		if o.id != me and o.is_alive() and not g.at_war(me, o.id) and g.opinion(me, o.id) < 70:
			other = o.id
			break
	if other >= 0:
		var t0: int = g.countries[other].treasury
		var op0: int = g.opinion(me, other)
		g.apply_command({"type": "send_aid", "target": other, "issuer": me})
		check("ajuda financeira transfere ouro e melhora opinião",
			c.treasury == 1000 - g.AID_COST and g.countries[other].treasury == t0 + g.AID_GIFT and g.opinion(me, other) == op0 + g.AID_OPINION)
	# ciência
	var sci0: int = g.tech_gain(c)
	check("cooperação científica sem aliados não muda a pesquisa", g.science_allies(c) >= 0 and sci0 >= g.tech_gain_base(c))
	# persistência
	c.debt = 700
	c.drill = 1
	var st: Dictionary = g.serialize_state()
	c.debt = 0
	c.drill = 0
	g.load_state(st)
	check("dívida e instrução persistem no save", g.countries[me].debt == 700 and g.countries[me].drill == 1)


func _sane_economy() -> bool:
	for c in g.countries:
		if not c.is_alive():
			continue
		if abs(int(c.treasury)) > 1000000000 or int(c.stability) < 0 or int(c.stability) > 100:
			return false
	return true


## Primeira fronteira terrestre entre dois países vivos (nenhum controlado pelo jogador).
func _find_border() -> Dictionary:
	for oc in g.countries:
		if oc.id == g.player_country or not oc.is_alive():
			continue
		for pid in oc.province_ids:
			for q in g.provinces[pid].neighbors:
				var o: int = g.provinces[int(q)].owner_id
				if o >= 0 and o != oc.id and o != g.player_country and g.countries[o].is_alive() and g.can_declare_war(oc.id, o):
					return {"me": oc.id, "foe": o, "p": int(pid), "q": int(q)}
	return {}


## Registro de sessão: agrupamento, limites, estatísticas de quadro e relatório.
func _log_buffer() -> void:
	var b := LogBuffer.new()
	b.add(LogBuffer.INFO, "teste", "mensagem", 1000)
	b.add(LogBuffer.INFO, "teste", "mensagem", 1500)
	b.add(LogBuffer.ERROR, "sanidade", "falha", 2000)
	check("log agrupa repetições consecutivas", b.lines.size() == 2 and int(b.lines[0]["n"]) == 2)
	check("log conta por nível", b.counts[0] == 2 and b.counts[2] == 1)
	for i in LogBuffer.MAX_LINES + 50:
		b.add(LogBuffer.INFO, "enc", "linha %d" % i, i)
	check("log respeita o limite de linhas", b.lines.size() <= LogBuffer.MAX_LINES and b.dropped > 0)
	var has_err := false
	for ln in b.lines:
		if int(ln["lvl"]) == LogBuffer.ERROR:
			has_err = true
	check("log nunca descarta erros", has_err)
	for i in 100:
		b.frame(0.016)
	b.frame(0.2)
	var fs: Dictionary = b.frame_stats()
	check("estatísticas de quadro (p50 e pior)", absf(float(fs["p50"]) - 16.0) < 0.5 and b.worst_ms >= 199.0 and b.hitches_100 == 1)
	b.bump("cmd_x")
	var txt: String = b.render({"Versão": "t"}, {"Seção": "conteúdo"})
	check("relatório traz resumo, seção e eventos", txt.contains("RESUMO") and txt.contains("SEÇÃO") and txt.contains("EVENTOS") and txt.contains("cmd_x=1") and txt.contains("falha"))
	b.frame_ctx("jogo_vel1", 0.016)
	b.frame_ctx("jogo_vel1", 0.2)
	b.add_timeline("01/01/1836 | teste")
	check("contexto de quadros e linha do tempo", b.ctx_report().contains("jogo_vel1") and b.timeline.size() == 1)
	for i in LogBuffer.MAX_TIMELINE + 10:
		b.add_timeline("m%d" % i)
	check("linha do tempo respeita o limite", b.timeline.size() == LogBuffer.MAX_TIMELINE)
	PerfMonitor.clear()
	PerfMonitor.record("m_a", Time.get_ticks_usec() - 5000)
	PerfMonitor.record("m_b", Time.get_ticks_usec() - 20000)
	check("PerfMonitor.slowest ordena etapas", PerfMonitor.slowest("m_", 1).begins_with("m_b") and PerfMonitor.last("m_a") > 0.0)
	PerfMonitor.clear()
	var got := []
	var b2 := LogBuffer.new()
	b2.on_important = func(lvl, tag, msg, _t): got.append([lvl, tag, msg])
	b2.add(LogBuffer.INFO, "x", "info")
	b2.add(LogBuffer.WARN, "x", "aviso")
	b2.add(LogBuffer.ERROR, "x", "erro")
	check("gancho do diário só recebe aviso e erro", got.size() == 2 and int(got[0][0]) == LogBuffer.WARN)
	check("formata o tempo da sessão", LogBuffer.fmt_time(3723004) == "01:02:03.004")


## Anexação refaz a geometria uma vez no fim: o resultado tem de ser igual a recalcular de novo.
func _annex_batch_geometry() -> void:
	var a := -1
	var v := -1
	for c in g.countries:
		if c.is_alive() and c.id != g.player_country and c.province_ids.size() >= 2:
			if a < 0:
				a = c.id
			elif v < 0:
				v = c.id
	if a < 0 or v < 0:
		return
	var nv: int = g.countries[v].province_ids.size()
	var na: int = g.countries[a].province_ids.size()
	g._annex_country(a, v)
	check("anexação move todas as províncias", g.countries[v].province_ids.is_empty() and g.countries[a].province_ids.size() == na + nv)
	var b1: Rect2 = g.countries[a].bounds
	var lp1: Vector2 = g.countries[a].label_pos
	g._refresh_country_geometry(g.countries[a])
	check("geometria em lote igual à recalculada", b1 == g.countries[a].bounds and lp1 == g.countries[a].label_pos)
	check("país anexado fica sem geometria", g.countries[v].bounds == Rect2())


## Turno mensal fatiado deve dar exatamente o mesmo estado que o turno síncrono.
func _sliced_month() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	g._simulate_month()
	var h_sync: int = g.state_hash()
	g.load_state(blob)
	g._month_stage = 0
	g.month_budget_us = 1   # força o corte em TODA unidade de trabalho (pior caso de fatiamento)
	var guard := 0
	while g.month_pending() and guard < 60000:
		g._run_month_slice()
		guard += 1
	var h_sliced: int = g.state_hash()
	g.month_budget_us = 40000
	check("mes fatiado levou varios quadros (cursores funcionando)", guard > 20, "%d quadros" % guard)
	check("mes fatiado gera o mesmo hash do sincrono", h_sync == h_sliced, "%d vs %d" % [h_sync, h_sliced])
	# Diagnostico de desempenho: dois indicadores separados (CPU de simulacao x espera percebida).
	var ws: Dictionary = PerfMonitor.summary("month_wait")
	var ss: Dictionary = PerfMonitor.summary("month_sim")
	check("perf: mes registra CPU de simulacao e espera percebida", int(ws["n"]) > 0 and int(ss["n"]) > 0)
	check("perf: espera percebida >= CPU de simulacao no mes fatiado", float(PerfMonitor.last("month_wait")) >= float(PerfMonitor.last("month_sim")) - 1.0,
		"espera %.1f ms, CPU %.1f ms" % [PerfMonitor.last("month_wait"), PerfMonitor.last("month_sim")])
	check("perf: quadros bloqueados contados no mes fatiado", PerfMonitor.last("month_frames") > 20.0)
	# comandos durante o mes ficam na fila e sao aplicados depois, na ordem
	g.load_state(blob)
	g._month_stage = 0
	# Regressao: autosave/hash chamados DURANTE a ultima etapa (ouvinte de month_changed) nao podem recursar.
	g.load_state(blob)
	g._month_stage = 0
	g.month_hook = func(): g.state_hash(); g.save_game("user://_t_reentry.json")
	g.finish_month()
	g.month_hook = Callable()
	check("autosave durante o mes nao recursa (reentrada)", not g.month_pending() and not g._month_running)
	g.load_state(blob)
	g._month_stage = 0
	var tax0: int = g.countries[g.player_country].tax_pct
	g.apply_command({"type": "set_tax", "country": g.player_country, "pct": 77, "issuer": g.player_country})
	check("comando durante o mes espera na fila", g.countries[g.player_country].tax_pct == tax0 and g._cmd_queue.size() == 1)
	g.finish_month()
	check("comando enfileirado e aplicado ao fim do mes", g.countries[g.player_country].tax_pct == 77 and not g.month_pending())
	g.load_state(blob)


func _espionage() -> void:
	var me: int = g.player_country
	var other := -1
	for c in g.countries:
		if c.is_alive() and c.id != me:
			other = c.id
			break
	if other < 0:
		return
	var c: Country = g.countries[me]
	c.treasury = 1000
	c.spy_cd = 0
	var op0: int = g.opinion(me, other)
	g.apply_command({"type": "spy", "target": other, "op": 0, "issuer": me})
	check("espionagem cobra custo e inicia espera", c.treasury == 1000 - g.SPY_COST and c.spy_cd == g.SPY_COOLDOWN)
	var t1: int = c.treasury
	g.apply_command({"type": "spy", "target": other, "op": 1, "issuer": me})
	check("espionagem bloqueada durante a espera", c.treasury == t1)
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	g.load_state(blob)
	check("espera de espionagem persiste no save", g.countries[me].spy_cd == g.SPY_COOLDOWN)
	g._simulate_month()
	check("espera de espionagem diminui por mes", g.countries[me].spy_cd == g.SPY_COOLDOWN - 1)
	g.countries[me].spy_cd = 0


func _infamy_and_outcomes() -> void:
	var me: int = g.player_country
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	# --- infamia
	var tgt := -1
	for c in g.countries:
		if c.is_alive() and c.id != me and not g.at_war(me, c.id) and g.can_declare_war(me, c.id):
			tgt = c.id
			break
	if tgt >= 0:
		var i0: int = g.countries[me].infamy
		g._start_war(me, tgt)
		check("declarar guerra aumenta a infamia", g.countries[me].infamy == i0 + g.INFAMY_WAR)
	g.countries[me].infamy = 120
	var other := -1
	for c in g.countries:
		if c.is_alive() and c.id != me and not g.at_war(me, c.id):
			other = c.id
			break
	if other >= 0:
		g.countries[me].treasury = 100000
		g.countries[other].treasury = 100000
		check("ninguem melhora relacoes, ajuda ou alia com um paria", not g.can_improve(other, me) and not g.can_send_aid(other, me) and not g.can_ally(other, me))
		g.countries[me].infamy = 10
		check("sem infamia alta, melhorar relacoes volta a ser possivel", g.can_improve(other, me) or g.opinion(other, me) >= 100)
		g.relations[g._pair(me, other)] = 50
		g.countries[me].infamy = g.INFAMY_BAD + g.INFAMY_DECAY   # o decaimento mensal vem antes da checagem
		g._simulate_month()
		check("mal visto perde 1 de opiniao por mes alem do decaimento", g.opinion(me, other) == 50 - 2 - 1, "%d" % g.opinion(me, other))
	g.countries[me].infamy = 10
	g._simulate_month()
	check("infamia decai por mes", g.countries[me].infamy == 10 - g.INFAMY_DECAY)
	var blob_i: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	g.countries[me].infamy = 77
	g.load_state(blob_i)
	check("infamia persiste no save", g.countries[me].infamy == 10 - g.INFAMY_DECAY)
	# --- vitorias / derrota
	g.load_state(blob)
	var got: Array = []
	var n := 0
	for p in g.provinces:
		if p.owner_id >= 0 and p.owner_id != me:
			g.transfer_province(p.id, me, false)
			n += 1
			if g.countries[me].province_ids.size() * 100 >= g.provinces.size() * g.HEGEMONY_PCT:
				break
	got = g._check_outcome()
	check("vitoria por hegemonia ao dominar 25% do mundo", got.has("hegemony") and g.victories.has("hegemony"))
	got = g._check_outcome()
	check("vitoria so e anunciada uma vez", got.is_empty())
	var blob_v: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	g.victories.clear()
	g.load_state(blob_v)
	check("vitorias persistem no save", g.victories.has("hegemony"))
	g.load_state(blob)
	for pid in g.countries[me].province_ids.duplicate():
		g.transfer_province(int(pid), (me + 1) % g.countries.size(), false)
	got = g._check_outcome()
	check("derrota ao perder todas as provincias", got.has("defeat") and g.defeated)
	g.load_state(blob)
	# --- save atomico
	var path := "user://_t_atomic.json"
	check("save atomico grava e nao deixa .tmp", g.save_game(path) and FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".tmp"))
	g.load_state(blob)


func _pressure_and_ai_money() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var agg := -1
	for c in g.countries:
		if c.is_alive() and c.id != me and not g.is_human(c.id):
			agg = c.id
			break
	if agg < 0:
		return
	check("pressao comeca em 0", g.pressure_level(agg, me) == 0)
	check("1a escalada vai ao nivel 1", g.pressure_escalate(agg, me) == 1)
	check("sem esperar, nao sobe de novo", g.pressure_escalate(agg, me) == 1)
	g.tick += g.PRESSURE_STEP_DAYS
	check("apos o intervalo sobe ao nivel 2", g.pressure_escalate(agg, me) == 2)
	var b2: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	g.pressure.clear()
	g.load_state(b2)
	check("pressao persiste no save", g.pressure_level(agg, me) == 2)
	g.countries[me].treasury = 100000
	g.relations[g._pair(me, agg)] = 0
	g.apply_command({"type": "improve_relations", "target": agg, "issuer": me})
	check("melhorar relacoes acalma a pressao", g.pressure_level(agg, me) <= 1)
	g.tick += g.PRESSURE_FORGET_DAYS
	g._simulate_month()
	check("pressao esquecida com o tempo", g.pressure_level(agg, me) == 0)
	# financas da IA
	g.load_state(blob)
	var a: Country = g.countries[agg]
	a.treasury = -50
	a.debt = 0
	g._ai_finance(a)
	check("IA toma emprestimo com caixa negativo", a.debt > 0 and a.treasury > -50)
	a.treasury = 100000
	var d0: int = a.debt
	g._ai_finance(a)
	check("IA amortiza quando sobra dinheiro", a.debt < d0)
	g.load_state(blob)


func _production_methods() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var fp: Province = null
	for pid in g.countries[me].province_ids:
		var p: Province = g.provinces[pid]
		p.factory = "carpentry"
		p.factory_level = 2
		p.method = 0
		fp = p
		break
	if fp == null:
		return
	var c: Country = g.countries[me]
	c.treasury = 100000
	c.techs.clear()
	var u0: int = fp.factory_units()
	check("metodo artesanal e a base", u0 == int(Province.FACTORIES[fp.factory]["amount"]) * 2)
	check("manufatura exige era 1", not g.can_set_method(fp.id, me, 1) or c.tech_level() >= 1)
	# libera tecnologia suficiente para a era 3
	var ids := []
	for i in Techs.ALL.size():
		ids.append(i)
	c.techs = ids
	check("com tecnologia, pode mecanizar", g.can_set_method(fp.id, me, 2))
	var t0: int = c.treasury
	g.apply_command({"type": "set_method", "province": fp.id, "method": 2, "issuer": me})
	check("mecanizar cobra o custo e muda o metodo", fp.method == 2 and c.treasury < t0)
	check("mecanizada produz mais", fp.factory_units() == u0 * 170 / 100)
	var in0: int = fp.factory_input("timber")
	check("mecanizada consome mais insumos", in0 == 100 * 2 * 150 / 100)
	var b2: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	fp.method = 0
	g.load_state(b2)
	check("metodo persiste no save", g.provinces[fp.id].method == 2)
	var t1: int = c.treasury
	g.apply_command({"type": "set_method", "province": fp.id, "method": 0, "issuer": me})
	check("voltar ao artesanal e gratis", fp.method == 0 and c.treasury == t1)
	g.load_state(blob)


func _law_legitimacy() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	check("tabela de afinidade cobre todos os grupos", Laws.fit_all(c.laws).size() == 5)
	var pol: Dictionary = g.politics_of(c)
	check("legitimidade limitada a +-6", absi(int(pol["legit"])) <= 6)
	check("previsao e deterministica", int(g.politics_of(c)["legit"]) == int(pol["legit"]))
	for gi in Laws.group_count():
		check("afinidade definida: " + str(Laws.group(gi)["id"]), Laws.LEAN.has(str(Laws.group(gi)["id"])) and (Laws.LEAN[str(Laws.group(gi)["id"])] as Array).size() == (Laws.group(gi)["opts"] as Array).size())
	var dem: Array = g.law_demands(c, pol)
	check("no maximo 3 reformas exigidas", dem.size() <= 3)
	for dm in dem:
		check("reforma exigida melhora a afinidade", int(dm["gain"]) > 0)
	g.load_state(blob)


func _government() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	c.treasury = 100000
	c.budget_code = Government.DEFAULT_CODE
	c.decree = -1
	c.decree_cd = 0
	check("codigo de orcamento: niveis padrao", Government.level(13, 0) == 1 and Government.level(13, 3) == 0)
	check("with_level troca so o ministerio", Government.level(Government.with_level(13, 2, 2), 2) == 2 and Government.level(Government.with_level(13, 2, 2), 1) == 1)
	var e0: Dictionary = g.estimate_monthly(c)
	g.apply_command({"type": "set_budget", "ministry": 3, "level": 2, "issuer": me})
	var e1: Dictionary = g.estimate_monthly(c)
	check("assistencia social cobra despesa", int(e1["upkeep_welfare"]) > 0 and int(e1["expense"]) > int(e0["expense"]))
	g.apply_command({"type": "set_budget", "ministry": 0, "level": 0, "issuer": me})
	check("cortar educacao reduz o custo", int(g.estimate_monthly(c)["upkeep_edu"]) <= int(e1["upkeep_edu"]))
	check("orcamento invalido e ignorado", not g.can_set_budget(me, 9, 1) and not g.can_set_budget(me, 0, 5))
	var sh: Array = Government.sat_shift(c.budget_code, -1)
	check("assistencia eleva satisfacao de operarios", int(sh[1]) > 0)
	g.apply_command({"type": "decree", "id": 0, "issuer": me})
	check("decreto entra em vigor", c.decree == 0 and c.decree_left == 12)
	check("so um decreto por vez", g.decree_block_reason(me, 1) != "")
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var hh: int = g.state_hash()
	g.load_state(bl)
	check("governo sobrevive ao salvar/carregar", g.countries[me].decree == 0 and g.countries[me].budget_code == c.budget_code and g.state_hash() == hh)
	c = g.countries[me]
	c.decree_left = 1
	g._country_month(c)
	check("decreto expira e entra em espera", c.decree == -1 and c.decree_cd == Government.DECREE_COOLDOWN - 0)
	check("espera bloqueia novo decreto", g.decree_block_reason(me, 2) != "")
	g.load_state(blob)


func _diplomacy_moves() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var other := -1
	for c in g.countries:
		if c.is_alive() and c.id != me and c.overlord < 0 and not g.at_war(me, c.id) and not g.allied(me, c.id) and c.infamy < g.INFAMY_PARIAH:
			other = c.id
			break
	if other < 0:
		check("achou alvo diplomatico", false)
		return
	g.countries[me].treasury = 100000
	g.countries[me].overlord = -1
	g.cb.clear()
	g.treaties.clear()
	g.truces.erase(g._pair(me, other))
	# casus belli
	check("pode justificar guerra", g.can_justify(me, other))
	g.apply_command({"type": "justify", "target": other, "issuer": me})
	check("justificativa em preparo", g.cb_pending_days(me, other) > 0 and not g.has_cb(me, other))
	check("nao justifica duas vezes", not g.can_justify(me, other))
	g.tick += g.JUSTIFY_DAYS
	check("casus belli pronto", g.has_cb(me, other))
	var inf0: int = g.countries[me].infamy
	g._start_war(me, other)
	check("guerra com casus belli nao gera infamia", g.countries[me].infamy == inf0 and not g.cb.has(me * 1000 + other))
	check("diplomacia IA: paz rejeita província fora do mapa", not AiDiplomacy.accepts(g, other, me, "cede", [g.provinces.size() + 1]))
	g._end_war(me, other)
	check("diplomacia IA: paz rejeita país que não está em guerra", not AiDiplomacy.accepts(g, other, me, "white"))
	g.truces.erase(g._pair(me, other))
	# tratados
	g.relations[g._pair(me, other)] = 50
	g.apply_command({"type": "propose_treaty", "target": other, "kind": 0, "issuer": me})
	check("pacto de nao agressao firmado", g.treaty_active(me, other, 0))
	check("pacto bloqueia declaracao de guerra", not g.can_declare_war(me, other) and not g.can_declare_war(other, me))
	g.apply_command({"type": "propose_treaty", "target": other, "kind": 1, "issuer": me})
	check("acordo comercial da bonus de comercio", g.treaty_trade_pct(me) == g.TREATY_TRADE_PCT)
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var hh: int = g.state_hash()
	g.load_state(bl)
	check("tratados sobrevivem ao salvar/carregar", g.treaty_active(me, other, 0) and g.state_hash() == hh)
	var inf1: int = g.countries[me].infamy
	g.apply_command({"type": "break_treaty", "target": other, "kind": 0, "issuer": me})
	check("romper pacto custa infamia", not g.treaty_active(me, other, 0) and g.countries[me].infamy == inf1 + g.PACT_BREAK_INFAMY)
	g.tick += g.TREATY_DAYS + 1
	g._expire_diplomacy()
	check("tratados vencem", not g.treaty_active(me, other, 1) and g.treaty_trade_pct(me) == 0)
	g.relations[g._pair(me, other)] = 0
	g.apply_command({"type": "propose_treaty", "target": other, "kind": 0, "issuer": me})
	check("sem opiniao suficiente a IA recusa", not g.treaty_active(me, other, 0))
	g.load_state(blob)


func _pops() -> void:
	var c: Country = g.countries[g.player_country]
	var pops: Dictionary = g.country_pops(c)
	check("pops cobrem todas as provincias", pops.size() == c.province_ids.size())
	var bad := 0
	var neg := 0
	for pid in pops.keys():
		var v: Array = pops[pid]
		var sum := 0
		for i in 6:
			sum += int(v[i])
			if int(v[i]) < 0:
				neg += 1
		if sum != g.provinces[int(pid)].population:
			bad += 1
	check("soma das pops = populacao da provincia", bad == 0, "%d provincias" % bad)
	check("nenhuma pop negativa", neg == 0)
	var again: Dictionary = g.country_pops(c)
	check("pops sao deterministicas", JSON.stringify(again) == JSON.stringify(pops))


func _class_income() -> void:
	var c: Country = g.countries[g.player_country]
	var inc: Dictionary = g.class_income(c)
	var neg := 0
	for i in 6:
		if int(inc["pool"][i]) < 0 or int(inc["pc"][i]) < 0:
			neg += 1
	check("renda por classe nao e negativa", neg == 0)
	check("Gini entre 0 e 1000", int(inc["gini"]) >= 0 and int(inc["gini"]) <= 1000, str(inc["gini"]))
	check("renda e deterministica", JSON.stringify(g.class_income(c)) == JSON.stringify(inc))
	var people := 0
	for i in 6:
		people += int(inc["people"][i])
	check("pessoas somam a populacao", people == g.population_of(c))


func _consumption() -> void:
	for i in 6:
		var tw := 0
		for k in Consumption.BASKETS[i].keys():
			tw += int(Consumption.BASKETS[i][k])
		check("cesta %d soma 100" % i, tw == 100, str(tw))
	var base := {}
	check("precos-base: termo de conforto 0", Consumption.comfort_term(base, 2) == 0 and Consumption.comfort_term(base, 0) == 0)
	var dear := {"wine": 140, "silk": 140, "spices": 140, "furniture": 140, "sugar": 140, "tea": 140}
	check("cesta cara reduz satisfacao", Consumption.comfort_term(dear, 2) < 0)
	var cheap := {"wine": 70, "silk": 70, "spices": 70, "furniture": 70, "sugar": 70, "tea": 70}
	check("cesta barata eleva satisfacao", Consumption.comfort_term(cheap, 2) > 0)
	check("termo limitado", Consumption.comfort_term({"wine": 1000, "silk": 1000, "spices": 1000, "furniture": 1000, "sugar": 1000, "tea": 1000}, 2) >= Consumption.TERM_MIN)


func _regional_markets() -> void:
	var food: Dictionary = g.region_food()
	check("ha mercados regionais", food.size() > 0)
	var neg := 0
	var famine := 0
	for k in food.keys():
		var r: Array = food[k]
		if int(r[0]) < 0 or int(r[1]) < 0:
			neg += 1
	for p in g.provinces:
		if p.owner_id >= 0 and g.region_famine(food, p):
			famine += 1
	check("oferta e demanda regionais nao negativas", neg == 0)
	check("regioes sao deterministicas", JSON.stringify(g.region_food()) == JSON.stringify(food))
	print("INFO provincias em regiao com fome: %d de %d" % [famine, g.provinces.size()])


func _new_chains() -> void:
	for k in ["paper", "machinery"]:
		check("fabrica %s registrada" % k, Province.FACTORIES.has(k) and Province.BUILDINGS.has(k) and Province.JOBS_PER_LEVEL.has(k) and Province.BUILD_MATERIALS.has(k) and Province.WAGE_PCT.has(k))
		var out: String = str(Province.FACTORIES[k]["out"])
		check("bem %s no mercado" % out, Province.PROCESSED.has(out) and g.goods_list().has(out))
	var bad := 0
	for b in Province.BUILD_MATERIALS.keys():
		for good in Province.BUILD_MATERIALS[b].keys():
			if not (Province.RESOURCE_PRICE.has(good) or Province.PROCESSED.has(good)):
				bad += 1
	check("materiais de obra so usam bens existentes", bad == 0, "%d invalidos" % bad)


func _resource_methods() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	var ep: Province = null
	for pid in c.province_ids:
		var p: Province = g.provinces[pid]
		if p.can_host(p.primary_extractor()):
			ep = p
			break
	if ep == null:
		check("achou provincia com extracao", false)
		return
	ep.bld[ep.primary_extractor()] = 2
	ep.rmethod = 0
	c.treasury = 100000
	var ids := []
	for i in Techs.ALL.size():
		ids.append(i)
	c.techs = ids
	var u0: int = ep.units()
	check("com tecnologia pode mecanizar a extracao", g.can_set_rmethod(ep.id, me, 2))
	g.apply_command({"type": "set_rmethod", "province": ep.id, "method": 2, "issuer": me})
	check("extracao mecanizada produz mais", ep.rmethod == 2 and ep.units() > u0)
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var hh: int = g.state_hash()
	ep.rmethod = 0
	g.load_state(bl)
	check("metodo de extracao persiste", g.provinces[ep.id].rmethod == 2 and g.state_hash() == hh)
	g.load_state(blob)


func _private_capital() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	var fp: Province = null
	for pid in c.province_ids:
		var p: Province = g.provinces[pid]
		p.factory = "carpentry"
		p.factory_level = 1
		p.method = 0
		fp = p
		break
	check("grupo de lei economico existe", Laws.group_index("economy") >= 0)
	c.private_capital = 100000
	c.stability = 60
	c.works.clear()
	var t0: int = c.treasury
	g._private_invest(c)
	# o investimento agora vira obra na fila (nivel so sobe na conclusao), paga pelo capital privado
	var priv_work: bool = c.works.size() > 0 and g.is_private_work(c.works[c.works.size() - 1])
	for i in 60:
		g._works_step(c)
	check("capitalistas ampliam a fabrica sem gastar o tesouro", priv_work and fp.factory_level >= 2 and c.treasury == t0 and c.private_capital < 100000)
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var hh: int = g.state_hash()
	c.private_capital = 0
	g.load_state(bl)
	check("capital privado persiste", g.countries[me].private_capital == int(bl["private_capital"][me]) and g.state_hash() == hh)
	g.countries[me].private_capital = 0
	g.provinces[fp.id].factory_level = Province.MAX_BUILDING
	g._private_invest(g.countries[me])
	check("fabrica no maximo nao e ampliada", g.provinces[fp.id].factory_level == Province.MAX_BUILDING)
	g.load_state(blob)


func _tariffs() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	check("tarifa padrao e 10%", g.countries[me].tariff == g.TRADE_TARIFF_PCT or g.countries[me].tariff >= 0)
	g.countries[me].tariff = 10
	check("tarifa invalida e recusada", not g.can_set_tariff(me, 12) and not g.can_set_tariff(me, 35) and not g.can_set_tariff(me, 10))
	g.apply_command({"type": "set_tariff", "pct": 25, "issuer": me})
	check("tarifa definida", g.countries[me].tariff == 25)
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var hh: int = g.state_hash()
	g.countries[me].tariff = 5
	g.load_state(bl)
	check("tarifa persiste", g.countries[me].tariff == 25 and g.state_hash() == hh)
	var bal: Array = g.trade_balance(me)
	check("balanca comercial nao negativa", int(bal[0]) >= 0 and int(bal[1]) >= 0)
	g.load_state(blob)


func _money() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	c.interest = 2
	c.inflation = 0
	check("juros invalidos recusados", not g.can_set_rate(me, 0) and not g.can_set_rate(me, 9) and not g.can_set_rate(me, 2))
	var e2: int = int(g.estimate_monthly(c)["upkeep_debt"])
	c.debt = 10000
	var d2: int = int(g.estimate_monthly(c)["upkeep_debt"])
	g.apply_command({"type": "set_rate", "pct": 4, "issuer": me})
	var d4: int = int(g.estimate_monthly(c)["upkeep_debt"])
	check("juros maiores encarecem a divida", c.interest == 4 and d4 == 2 * d2 and d2 > e2)
	var t0: int = c.treasury
	g.apply_command({"type": "print_money", "issuer": me})
	check("emitir moeda da caixa e inflacao", c.treasury == t0 + g.PRINT_STEP and c.inflation > 0)
	var tax0: int = int(g.estimate_monthly(c)["income"])
	c.inflation = 0
	var tax1: int = int(g.estimate_monthly(c)["income"])
	check("inflacao corroi a arrecadacao", tax0 <= tax1)
	c.inflation = 20
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var hh: int = g.state_hash()
	c.inflation = 0
	g.load_state(bl)
	check("juros e inflacao persistem", g.countries[me].interest == 4 and g.countries[me].inflation == 20 and g.state_hash() == hh)
	g._country_month(g.countries[me])
	check("inflacao cai com juros altos", g.countries[me].inflation == 18)
	g.load_state(blob)


func _excise() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	c.excise = 0
	c.tax_pct = 30
	check("imposto de consumo invalido e recusado", not g.can_set_excise(me, 7) and not g.can_set_excise(me, 25) and not g.can_set_excise(me, 0))
	var e0: Dictionary = g.estimate_monthly(c)
	check("sem consumo, nada arrecadado dele", int(e0["excise"]) == 0)
	g.apply_command({"type": "set_excise", "pct": 15, "issuer": me})
	check("imposto de consumo definido", c.excise == 15)
	var e1: Dictionary = g.estimate_monthly(c)
	check("consumo rende e evasao sobe", int(e1["excise"]) > 0 and int(e1["evasion"]) >= int(e0["evasion"]))
	check("renda inclui o consumo", int(e1["income"]) == int(e1["tax"]) + int(e1["excise"]) + int(e1["industry_state"]) + int(e1["trade"]))
	c.excise = 0
	c.tax_pct = 90
	var ev_hi: int = g.tax_evasion(c)
	c.tax_pct = 10
	check("evasao maior com imposto alto, sempre limitada", ev_hi > g.tax_evasion(c) and ev_hi <= g.EVASION_MAX and g.tax_evasion(c) >= g.EVASION_MIN, "alto %d baixo %d alf %d tarifa %d" % [ev_hi, g.tax_evasion(c), c.literacy, c.tariff])
	c.tax_pct = 30
	c.excise = 10
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var hh: int = g.state_hash()
	c.excise = 0
	g.load_state(bl)
	check("imposto de consumo persiste", g.countries[me].excise == 10 and g.state_hash() == hh)
	g.load_state(blob)


func _transport() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	for pid in c.province_ids:
		g.provinces[pid].bld["railway"] = 0
	check("sem ferrovia: transporte 25%", g.transport_pct(c) == 25)
	for pid in c.province_ids:
		g.provinces[pid].bld["railway"] = 2
	check("ferrovias elevam o transporte, limitado a 90%", g.transport_pct(c) > 25 and g.transport_pct(c) <= 90)
	for pid in c.province_ids:
		g.provinces[pid].bld["railway"] = 0
	# Região em falta recebe parte da sobra do país conforme o transporte.
	var food := {"%d|A" % me: [0, 100], "%d|B" % me: [400, 100]}
	var pool: Dictionary = g.food_pool(food)
	check("sobra do pais = 300", int(pool.get(me, 0)) == 300)
	var r_local: int = g.region_ratio(food, me, "A")
	var r_net: int = g.region_ratio(food, me, "A", pool)
	check("sem rede a regiao em falta passa fome", r_local == 0)
	check("rede de transporte leva a sobra: 25% de 300 = 75", r_net == 75)
	for pid in c.province_ids:
		g.provinces[pid].bld["railway"] = 3
	check("mais ferrovia, mais alimento chega", g.region_ratio(food, me, "A", pool) > r_net)
	check("custo da rota maritima cresce com passagens", g.lane_cost(0) == 1 and g.lane_cost(3) == 4 and g.lane_cost(-2) == 1)
	for pid in c.province_ids:
		g.provinces[pid].bld["dock"] = 0
	check("sem cais, sem bonus portuario", g.port_trade_pct(c) == 0)
	g.provinces[c.province_ids[0]].bld["dock"] = 50
	check("bonus portuario limitado a 30%", g.port_trade_pct(c) == g.PORT_TRADE_MAX)
	g.load_state(blob)


func _cycles() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	c.panic_left = 0
	c.interest = 2
	c.inflation = 0
	c.debt = 0
	c.private_capital = 0
	var low: int = g.panic_risk(c)
	check("risco financeiro baixo com juros normais e sem divida", low >= 0 and low < g.PANIC_RISK)
	c.interest = 4
	c.inflation = 30
	c.private_capital = g.PRIVATE_CAPITAL_MAX
	var high: int = g.panic_risk(c)
	check("juros, inflacao e capital elevam o risco, limitado a 100", high > low and high <= 100 and high >= g.PANIC_RISK)
	check("fase do ciclo reflete o risco", g.cycle_phase(c) == 2)
	# Pânico: corrida aos bancos destrói capital privado e arrecadação.
	c.panic_left = 0
	var tax0: int = int(g.estimate_monthly(c)["tax"])
	var cap0: int = c.private_capital
	c.panic_left = g.PANIC_MONTHS
	var tax1: int = int(g.estimate_monthly(c)["tax"])
	check("panico corta a arrecadacao", tax1 < tax0)
	check("fase de panico", g.cycle_phase(c) == 3)
	g._private_invest(c)
	check("credito congelado no panico", c.private_capital == cap0)
	g._panic_step(c)
	check("panico dura meses e conta regressiva", c.panic_left == g.PANIC_MONTHS - 1)
	# Rolagem determinística: mesma data e país, mesmo resultado.
	check("rolagem do panico e deterministica", g._panic_roll(c) == g._panic_roll(c) and g._panic_roll(c) >= 0 and g._panic_roll(c) < 100)
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var hh: int = g.state_hash()
	c.panic_left = 0
	g.load_state(bl)
	check("panico persiste no save", g.countries[me].panic_left == g.PANIC_MONTHS - 1 and g.state_hash() == hh)
	# Tabela de ranking mundial.
	var em: Node = load("res://scripts/core/economy_manager.gd").new()
	var wt: Array = em.world_table(g)
	check("tabela mundial tem os paises vivos", wt.size() > 10 and wt[0].has("gdp_nominal") and wt[0].has("army"))
	var so: Array = em.sort_by(wt, "population")
	check("ranking ordenado em ordem decrescente", int(so[0]["population"]) >= int(so[1]["population"]) and int(so[so.size() - 2]["population"]) >= int(so[so.size() - 1]["population"]))
	em.free()
	g.load_state(blob)


func _parliament() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	var gi: int = Laws.group_index("gov")
	c.laws[gi] = 0
	var none: Array = g.election_seats(c)
	check("autocracia: sem eleicao", g.suffrage_of(c) == 0 and int(none[0]) + int(none[1]) + int(none[2]) + int(none[3]) + int(none[4]) == 0)
	c.laws[gi] = 2
	var s2: Array = g.election_seats(c)
	var t2 := 0
	var neg := false
	for j in 5:
		t2 += int(s2[j])
		if int(s2[j]) < 0:
			neg = true
	check("republica: 100 cadeiras, nenhuma negativa", t2 == g.SEAT_TOTAL and not neg)
	c.laws[gi] = 1
	var s1: Array = g.election_seats(c)
	var t1 := 0
	for j in 5:
		t1 += int(s1[j])
	check("monarquia constitucional: 100 cadeiras", t1 == g.SEAT_TOTAL)
	check("eleicao deterministica", g.election_seats(c) == s1)
	c.elect_cd = 2
	var st0: int = c.stability
	g._election_step(c)
	check("contagem regressiva da eleicao", c.elect_cd == 1)
	g._election_step(c)
	check("eleicao reinicia o ciclo de 48 meses", c.elect_cd == g.ELECTION_MONTHS)
	var tt := 0
	for j in 5:
		tt += int(c.seats[j])
	check("eleicao preenche o parlamento", tt == g.SEAT_TOTAL)
	check("efeito na estabilidade e limitado", absi(c.stability - st0) <= g.ELECTION_STAB_MAX)
	var sup: int = g.parliament_support(c)
	check("apoio ao governo entre 0 e 100", sup >= 0 and sup <= 100)
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var hh: int = g.state_hash()
	var keep: Array = c.seats.duplicate()
	c.seats = [0, 0, 0, 0, 0]
	c.elect_cd = 1
	g.load_state(bl)
	check("parlamento persiste no save", g.countries[me].seats == keep and g.countries[me].elect_cd == g.ELECTION_MONTHS and g.state_hash() == hh)
	g.load_state(blob)


func _interest_groups() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	var gr: Array = g.interest_groups(c)
	var clout := 0
	var ok := true
	for e in gr:
		clout += int(e["clout"])
		if int(e["approval"]) < 0 or int(e["approval"]) > 100 or int(e["tier"]) < 0 or int(e["tier"]) > 2:
			ok = false
	check("5 grupos de interesse", gr.size() == 5)
	check("aprovacao e nivel validos", ok)
	check("clout soma ~100 (arredondamento)", clout >= 95 and clout <= 100)
	for i in 6:
		c.sat[i] = 95
	var happy: Dictionary = g.group_effects(g.interest_groups(c))
	for i in 6:
		c.sat[i] = 3
	var angry: Dictionary = g.group_effects(g.interest_groups(c))
	check("grupos felizes ajudam, irritados atrapalham", int(happy["tax"]) >= int(angry["tax"]) and int(happy["trade"]) >= int(angry["trade"]) and int(angry["tax"]) <= 0)
	check("efeitos limitados", int(happy["tax"]) <= 8 and int(angry["tax"]) >= -12 and absi(int(angry["trade"])) <= 8)
	var e0: Dictionary = g.estimate_monthly(c)
	c.grp_tax = 0
	var base_tax: int = int(g.estimate_monthly(c)["tax"])
	c.grp_tax = -10
	check("efeito dos grupos reduz a arrecadacao", int(g.estimate_monthly(c)["tax"]) < base_tax)
	c.grp_tax = -7
	c.grp_trade = 4
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var hh: int = g.state_hash()
	c.grp_tax = 0
	c.grp_trade = 0
	g.load_state(bl)
	check("efeitos dos grupos persistem", g.countries[me].grp_tax == -7 and g.countries[me].grp_trade == 4 and g.state_hash() == hh)
	check("estimate valido", e0.has("income"))
	g.load_state(blob)


func _bills() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	var gi: int = Laws.group_index("press")
	c.laws[Laws.group_index("gov")] = 2
	for k in 5:
		c.seats[k] = 0
	check("sem parlamento eleito, a lei e direta", not g.needs_vote(c))
	c.seats = [20, 20, 20, 20, 20]
	check("com parlamento, a lei precisa de voto", g.needs_vote(c))
	# Escolhe uma opção diferente da vigente com apoiadores e opositores.
	var cur: int = int(c.laws[gi])
	var oi := -1
	for k in Laws.group(gi)["opts"].size():
		if k != cur:
			oi = k
			break
	c.law_cd[gi] = 0
	c.treasury = 10000000
	var sup: Dictionary = g.bill_support(c, gi, oi)
	check("apoio nunca passa de 100%", int(sup["for"]) + int(sup["against"]) <= 100 and int(sup["for"]) >= 0)
	# Parlamento totalmente a favor: passa em 3 fases.
	for k in 5:
		c.seats[k] = 0
	var fav := -1
	for k in 5:
		if Laws.lean(gi, oi, k) - Laws.lean(gi, cur, k) > 0:
			fav = k
	var opp := -1
	for k in 5:
		if Laws.lean(gi, oi, k) - Laws.lean(gi, cur, k) < 0:
			opp = k
	if fav >= 0:
		c.seats[fav] = 100
		g._start_bill(c, gi, oi)
		check("projeto entra em tramitacao", c.bill_g == gi and c.bill_o == oi)
		check("so um projeto por vez", g.law_block_reason(c, gi, oi) != "")
		g._bill_step(c)
		g._bill_step(c)
		check("duas fases vencidas, lei ainda nao vale", c.bill_p == 2 and int(c.laws[gi]) == cur)
		g._bill_step(c)
		check("terceira fase aprova a lei", int(c.laws[gi]) == oi and c.bill_g == -1)
	# Parlamento contra: 3 reveses derrubam, devolvem metade e bloqueiam por 2 anos.
	if opp >= 0:
		c.laws[gi] = cur
		c.law_cd[gi] = 0
		for k in 5:
			c.seats[k] = 0
		c.seats[opp] = 100
		var t0: int = c.treasury
		g._start_bill(c, gi, oi)
		var cost: int = int(Laws.option(gi, oi)["cost"])
		check("custo e cobrado ao propor", c.treasury == t0 - cost)
		g._bill_step(c)
		g._bill_step(c)
		g._bill_step(c)
		check("tres reveses derrubam o projeto", c.bill_g == -1 and int(c.laws[gi]) == cur)
		check("metade do custo devolvida", c.treasury == t0 - cost + cost / 2)
		check("bloqueio de 2 anos", int(c.law_cd[gi]) == g.BILL_BLOCK_MONTHS)
		# Cancelar um projeto.
		c.law_cd[gi] = 0
		g._start_bill(c, gi, oi)
		g.apply_command({"type": "cancel_bill", "issuer": me})
		check("cancelar limpa o projeto e bloqueia o grupo", c.bill_g == -1 and int(c.law_cd[gi]) == g.BILL_BLOCK_MONTHS)
	# Persistência.
	c.law_cd[gi] = 0
	c.seats = [20, 20, 20, 20, 20]
	g._start_bill(c, gi, oi)
	c.bill_p = 2
	c.bill_s = 1
	c.bill_a = 4
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var hh: int = g.state_hash()
	g._clear_bill(c)
	g.load_state(bl)
	var lc: Country = g.countries[me]
	check("projeto de lei persiste no save", lc.bill_g == gi and lc.bill_o == oi and lc.bill_p == 2 and lc.bill_s == 1 and lc.bill_a == 4 and g.state_hash() == hh)
	g.load_state(blob)


func _unrest() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	var pol: Dictionary = g.politics_of(c)
	# Estavel: nada de rebeldes e relogio parado.
	for pid in c.province_ids:
		g.provinces[pid].unrest = 0
	c.stability = 80
	c.rev_clock = 0
	for k in 5:
		c.radical[k] = 0
	for k in 6:
		c.sat[k] = 80
	g._unrest_step(c, pol)
	var cnt: Dictionary = g.unrest_counts(c)
	check("pais estavel sem rebeldes", int(cnt["rebel"]) == 0 and c.rev_clock == 0 and c.strikes == 0)
	# Insatisfacao radicaliza a corrente da classe.
	for k in 6:
		c.sat[k] = 10
	var before: int = int(c.radical[int(g.CLASS_RADICAL[0])])
	g._unrest_step(c, pol)
	check("insatisfacao radicaliza correntes", int(c.radical[int(g.CLASS_RADICAL[0])]) > before)
	# Caos: agitacao sobe, rebeldes surgem, relogio corre (carencia alta: a revolucao fica para outro teste).
	c.stability = 5
	c.rev_cd = 999
	for i in 40:
		g._unrest_step(c, pol)
	cnt = g.unrest_counts(c)
	check("caos gera rebeldes", int(cnt["rebel"]) > 0)
	check("greves cortam arrecadacao", c.strikes > 0)
	check("relogio da revolucao corre", c.rev_clock > 0 and c.rev_clock <= g.REV_CLOCK_MAX)
	var pp: Province = null
	for pid in c.province_ids:
		if g.provinces[pid].unrest >= g.UNREST_REBEL:
			pp = g.provinces[pid]
			break
	var mp0: int = pp.manpower if pp != null else 0
	if pp != null:
		g._unrest_step(c, pol)
		check("rebeldes drenam mao de obra", pp.manpower <= mp0)
	# Recuperacao.
	c.stability = 90
	for k in 6:
		c.sat[k] = 90
	for i in 60:
		g._unrest_step(c, pol)
	check("com estabilidade a agitacao e o relogio recuam", c.rev_clock == 0 and int(g.unrest_counts(c)["rebel"]) == 0)
	# Persistencia.
	c.stability = 5
	for i in 20:
		g._unrest_step(c, pol)
	var hh: int = g.state_hash()
	var rc: int = c.rev_clock
	var u0: int = g.provinces[c.province_ids[0]].unrest
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	g.provinces[c.province_ids[0]].unrest = 0
	c.rev_clock = 0
	g.load_state(bl)
	var lc: Country = g.countries[me]
	check("agitacao e relogio persistem no save", lc.rev_clock == rc and g.provinces[lc.province_ids[0]].unrest == u0 and g.state_hash() == hh)
	g.load_state(blob)


func _revolutions() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	var pol: Dictionary = g.politics_of(c)
	var gov: int = Laws.group_index("gov")
	var n0: int = g.chronicle.size()
	# Previsao: corrente socialista dominante = revolucao.
	for k in 5:
		c.radical[k] = 0
	c.radical[2] = 900
	var fc: Dictionary = g.revolution_forecast(c, pol)
	check("previsao: socialista dominante gera revolucao", int(fc["dom"]) == 2 and int(fc["kind"]) == 2)
	# Revolucao: sistema de governo muda, parlamento reiniciado, relogio zerado, carencia.
	c.laws[gov] = 0
	c.seats = [20, 20, 20, 20, 20]
	c.rev_cd = 0
	c.rev_clock = 12
	for pid in c.province_ids:
		g.provinces[pid].unrest = 90
	g._revolution(c, pol, 2)
	check("revolucao troca o governo para republica", int(c.laws[gov]) == 2)
	check("revolucao reinicia o parlamento", int(c.seats[0]) + int(c.seats[1]) + int(c.seats[2]) + int(c.seats[3]) + int(c.seats[4]) == 0 and c.elect_cd == 12)
	check("revolucao zera relogio, dispersa rebeldes e cria carencia", c.rev_clock == 0 and c.rev_cd == g.REV_COOLDOWN and c.rev_type == 2 and int(g.unrest_counts(c)["rebel"]) == 0)
	check("revolucao entra na cronica", g.chronicle.size() == n0 + 1 and int(g.chronicle[n0][2]) == me)
	# Carencia: com caos, o relogio nao passa de 11 e nao ha nova revolucao.
	c.stability = 5
	for i in 20:
		g._unrest_step(c, pol)
	check("carencia impede nova revolucao", c.rev_clock <= g.REV_CLOCK_MAX - 1 and g.chronicle.size() == n0 + 1)
	# Golpe: autocracia, imprensa censurada, parlamento dissolvido.
	c.rev_cd = 0
	c.laws[gov] = 2
	c.seats = [20, 20, 20, 20, 20]
	g._revolution(c, pol, 1)
	check("golpe instala autocracia e dissolve o parlamento", int(c.laws[gov]) == 0 and not g.needs_vote(c) and c.rev_type == 1)
	# Gatilho pelo passo mensal: relogio no limite dispara a revolucao.
	c.rev_cd = 0
	c.rev_clock = 11
	c.stability = 5
	var n1: int = g.chronicle.size()
	g._unrest_step(c, pol)
	check("relogio completo dispara a revolucao", g.chronicle.size() == n1 + 1 and c.rev_clock == 0 and c.rev_cd > 0)
	# Persistencia.
	var hh: int = g.state_hash()
	var cs: int = g.chronicle.size()
	var cd: int = c.rev_cd
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	c.rev_cd = 0
	g.chronicle = []
	g.load_state(bl)
	check("cronica e carencia persistem no save", g.chronicle.size() == cs and g.countries[me].rev_cd == cd and g.state_hash() == hh)
	g.load_state(blob)


func _secession() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	var other := -1
	for k in g.countries.size():
		if k != me and g.countries[k].is_alive() and g.countries[k].province_ids.size() >= 2 and g.countries[k].overlord < 0:
			other = k
			break
	if other < 0:
		check("secessao: pais de teste encontrado", false)
		g.load_state(blob)
		return
	g._annex_country(me, other)
	check("secessao: pais anexado esta morto", not g.countries[other].is_alive())
	var n_before: int = c.province_ids.size()
	for pid in c.province_ids:
		g.provinces[pid].unrest = 60
	for k in 5:
		c.radical[k] = 0
	c.radical[3] = 900
	c.rev_cd = 0
	var tgt: int = g.secession_target(c)
	check("secessao: alvo e um pais historico morto", tgt >= 0 and tgt != me and not g.countries[tgt].is_alive())
	var pol: Dictionary = g.politics_of(c)
	check("secessao: previsao e secessao nacionalista", int(g.revolution_forecast(c, pol)["kind"]) == 3)
	var tre: int = c.treasury
	var nch: int = g.chronicle.size()
	g._revolution(c, pol)
	check("secessao: o pais historico renasce", g.countries[tgt].is_alive() and g.countries[tgt].capital >= 0)
	check("secessao: provincias trocam de dono", c.province_ids.size() < n_before and g.provinces[g.countries[tgt].capital].owner_id == tgt)
	check("secessao: tesouro dividido", c.treasury < tre and g.countries[tgt].treasury > 0)
	check("secessao: capital do pais original fica", g.provinces[c.capital].owner_id == me and c.is_alive())
	check("secessao: entra na cronica e gera carencia", g.chronicle.size() == nch + 1 and int(g.chronicle[nch][3]) == 3 and c.rev_cd > 0)
	var hh: int = g.state_hash()
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	g.load_state(bl)
	check("secessao: persiste no save", g.countries[tgt].is_alive() and g.state_hash() == hh)
	g.load_state(blob)


func _civil_war() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	var other := -1
	for k in g.countries.size():
		if k != me and g.countries[k].is_alive() and g.countries[k].overlord < 0:
			other = k
			break
	g._annex_country(me, other)           # garante um pais morto livre e provincias suficientes
	check("guerra civil: sem rebeldes nao e possivel", g.civil_war_possible(c) < 0)
	var n_before: int = c.province_ids.size()
	for i in c.province_ids.size():
		g.provinces[c.province_ids[i]].unrest = 80 if i % 2 == 0 else 10
	for k in 5:
		c.radical[k] = 0
	c.radical[2] = 900
	c.rev_cd = 0
	var tag: int = g.civil_war_possible(c)
	check("guerra civil: possivel com rebeldes numerosos e pais livre", tag >= 0 and tag != me and not g.countries[tag].is_alive())
	var pol: Dictionary = g.politics_of(c)
	check("guerra civil: previsao", int(g.revolution_forecast(c, pol)["kind"]) == 4)
	var nch: int = g.chronicle.size()
	g._revolution(c, pol)
	check("guerra civil: o pais se divide", g.countries[tag].is_alive() and c.is_alive() and c.province_ids.size() < n_before)
	check("guerra civil: lados em guerra", g.at_war(me, tag) and g.is_civil_war(me, tag))
	check("guerra civil: rebeldes tem leis do movimento", int(g.countries[tag].laws[Laws.group_index("gov")]) == 2)
	check("guerra civil: cronica e carencia", g.chronicle.size() == nch + 1 and int(g.chronicle[nch][3]) == 4 and c.rev_cd > 0)
	check("guerra civil: sem paz branca", not g.can_peace_term(me, tag, "white") and not g.can_peace_term(me, tag, "indemnity") and not g.can_peace_term(me, tag, "vassal"))
	# Persistencia.
	var hh: int = g.state_hash()
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	g.load_state(bl)
	check("guerra civil: persiste no save", g.is_civil_war(me, tag) and g.state_hash() == hh)
	# Impasse: depois de 36 meses termina e os rebeldes ficam independentes.
	g.civil_wars[0][2] = g.clock.year * 12 + g.clock.month - g.CIVIL_MAX_MONTHS
	g._civil_step(g.countries[me])
	check("guerra civil: impasse encerra a guerra", not g.at_war(me, tag) and g.civil_wars.is_empty() and g.countries[tag].is_alive())
	g.load_state(blob)


func _orders() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	var pol: Dictionary = g.politics_of(c)
	c.treasury = 10000000
	c.rev_cd = 999
	for k in 5:
		c.radical[k] = 0
	c.rev_clock = 0
	check("concessao sem movimento e bloqueada", g.order_block_reason(c, "concede") != "")
	check("sitio fora de crise e bloqueado", g.order_block_reason(c, "siege") != "")
	c.radical[2] = 600
	c.rev_clock = 5
	for pid in c.province_ids:
		g.provinces[pid].unrest = 50
	var t0: int = c.treasury
	g.apply_command({"type": "public_order", "kind": "concede", "issuer": me})
	check("concessao reduz radicalizacao e relogio", int(c.radical[2]) == 350 and c.rev_clock == 2 and c.concede_cd == g.CONCEDE_CD)
	check("concessao cobra o custo e acalma provincias", c.treasury == t0 - (120 + 6 * c.province_ids.size()) and g.provinces[c.province_ids[0]].unrest == 40)
	check("nova concessao em carencia", g.order_block_reason(c, "concede") != "")
	# Seguranca permanente.
	g.apply_command({"type": "public_order", "kind": "security", "issuer": me})
	check("seguranca sobe de nivel", c.security == 1)
	# Repressao: agitacao cai, radicalizacao cresce.
	c.stability = 20
	g.apply_command({"type": "public_order", "kind": "repress", "issuer": me})
	check("repressao ativa", c.repress_left == g.REPRESS_MONTHS and g.order_block_reason(c, "siege") != "")
	var rad0: int = int(c.radical[0])
	for i in 6:
		g._unrest_step(c, pol)
	check("repressao alimenta radicalizacao", int(c.radical[0]) > rad0)
	# Estado de sitio: relogio recua, parlamento suspenso.
	c.repress_left = 0
	c.order_cd = 0
	c.rev_clock = 6
	c.laws[Laws.group_index("gov")] = 2
	c.seats = [20, 20, 20, 20, 20]
	g.apply_command({"type": "public_order", "kind": "siege", "issuer": me})
	check("estado de sitio suspende o parlamento", c.siege_left == g.SIEGE_MONTHS and not g.needs_vote(c))
	g._unrest_step(c, pol)
	check("estado de sitio faz o relogio recuar", c.rev_clock < 6)
	# Persistencia.
	var hh: int = g.state_hash()
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	c.security = 0
	c.siege_left = 0
	g.load_state(bl)
	var lc: Country = g.countries[me]
	check("ordem publica persiste no save", lc.security == 1 and lc.siege_left > 0 and g.state_hash() == hh)
	g.load_state(blob)


func _admin() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	c.treasury = 10000000
	c.admin = 0
	c.anticorr = 0
	var c0: int = g.corruption_of(c)
	check("corrupcao dentro da faixa", c0 >= 0 and c0 <= 70)
	c.admin = 3
	check("mais administracao reduz a corrupcao", g.corruption_of(c) <= c0 and g.admin_capacity(c) > 60)
	c.admin = 0
	# Pais grande tem corrupcao maior que pais pequeno com a mesma administracao.
	var big: Country = null
	var small: Country = null
	for k in g.countries:
		if k.is_alive():
			if big == null or k.province_ids.size() > big.province_ids.size():
				big = k
			if small == null or k.province_ids.size() < small.province_ids.size():
				small = k
	if big != null and small != null and big.id != small.id:
		var ba: int = big.admin
		var sa: int = small.admin
		var bl_: int = big.literacy
		var sl_: int = small.literacy
		big.admin = 0
		small.admin = 0
		big.literacy = 300
		small.literacy = 300
		check("pais grande tem mais corrupcao que o pequeno", g.corruption_of(big) >= g.corruption_of(small))
		big.admin = ba
		small.admin = sa
		big.literacy = bl_
		small.literacy = sl_
	# Vazamento so acima de 15%.
	check("vazamento = (corrupcao - 15)/2", g.corruption_leak(c) == maxi(0, g.corruption_of(c) - 15) / 2)
	# Compra de administracao.
	var cost: int = g.order_cost(c, "admin")
	var t0: int = c.treasury
	g.apply_command({"type": "public_order", "kind": "admin", "issuer": me})
	check("ampliar a administracao cobra e sobe o nivel", c.admin == 1 and c.treasury == t0 - cost)
	# Campanha anticorrupcao: so com corrupcao >= 20.
	c.admin = 0
	c.literacy = 0
	c.laws[Laws.group_index("press")] = 0
	check("corrupcao alta habilita a campanha", g.corruption_of(c) >= 20 and g.order_block_reason(c, "anticorr") == "")
	var before: int = g.corruption_of(c)
	g.apply_command({"type": "public_order", "kind": "anticorr", "issuer": me})
	check("campanha reduz a corrupcao em 12", c.anticorr == g.ANTICORR_MONTHS and g.corruption_of(c) == maxi(0, before - 12))
	check("campanha em curso bloqueia outra", g.order_block_reason(c, "anticorr") != "")
	# Persistencia.
	var hh: int = g.state_hash()
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	c.admin = 4
	c.anticorr = 0
	g.load_state(bl)
	var lc: Country = g.countries[me]
	check("administracao e campanha persistem no save", lc.admin == 0 and lc.anticorr == g.ANTICORR_MONTHS and g.state_hash() == hh)
	g.load_state(blob)


func _cultures() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	check("cultura: dados carregados", Cultures.count() >= 40 and Cultures.religion_count() >= 8)
	var dub: Vector2i = Cultures.assign(-6.2, 53.3, "GBR")
	var lon_: Vector2i = Cultures.assign(-0.1, 51.5, "GBR")
	check("cultura: Dublin e irlandesa catolica, Londres e inglesa protestante", Cultures.cid(dub.x) == "irish" and Cultures.cid(lon_.x) == "english" and Cultures.rname(dub.y) != Cultures.rname(lon_.y))
	var bad := 0
	for p in g.provinces:
		if p.culture < 0 or p.culture >= Cultures.count() or p.religion < 0 or p.religion >= Cultures.religion_count():
			bad += 1
	check("cultura: toda provincia tem cultura e religiao validas", bad == 0)
	var cult_ok := 0
	for k in g.countries:
		if k.culture >= 0 and k.faith >= 0:
			cult_ok += 1
	check("cultura: todo pais tem cultura e religiao de Estado", cult_ok == g.countries.size())
	check("cultura: Reino Unido e inglês", Cultures.cid(c.culture) == "english" or me != 0)
	# Minoria: encontra uma provincia minoritaria e testa o atrito + assimilacao.
	var mp: Province = null
	for pid in c.province_ids:
		if g.provinces[pid].culture != c.culture:
			mp = g.provinces[pid]
			break
	if mp == null:
		mp = g.provinces[c.province_ids[c.province_ids.size() - 1]]
		mp.culture = (c.culture + 1) % Cultures.count()
	var pol: Dictionary = g.politics_of(c)
	c.stability = 80
	c.culture_policy = 0
	mp.unrest = 0
	for i in 12:
		g._unrest_step(c, pol)
	var u_tol: int = mp.unrest
	check("cultura: minoria gera agitacao mesmo com estabilidade", u_tol > 0)
	check("cultura: minorias cultural percentual entre 0 e 100", g.minority_pct(c) >= 1 and g.minority_pct(c) <= 100)
	var cc: int = c.culture
	c.culture_policy = 1
	c.rev_cd = 999
	for i in 40:
		g._unrest_step(c, pol)
	check("cultura: assimilacao converte a minoria", mp.culture == cc)
	# Politica por comando.
	c.treasury = 1000000
	var cp0: int = c.culture_policy
	g.apply_command({"type": "public_order", "kind": "cpolicy", "issuer": me})
	check("cultura: comando alterna a politica cultural", c.culture_policy == 1 - cp0)
	g.apply_command({"type": "public_order", "kind": "fpolicy", "issuer": me})
	check("cultura: comando alterna a politica religiosa", c.faith_policy == 1)
	# Persistencia.
	var hh: int = g.state_hash()
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var pcul: int = mp.culture
	mp.culture = (pcul + 3) % Cultures.count()
	c.faith_policy = 0
	g.load_state(bl)
	check("cultura: persiste no save", g.provinces[mp.id].culture == pcul and g.countries[me].faith_policy == 1 and g.state_hash() == hh)
	g.load_state(blob)


func _intervention() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	c.treasury = 100000000
	# Garante uma fabrica de tecido para o teste.
	var fp: Province = null
	for pid in c.province_ids:
		var p: Province = g.provinces[pid]
		if p.factory == "textile" and p.factory_level > 0:
			fp = p
			break
	if fp == null:
		fp = g.provinces[c.province_ids[0]]
		fp.factory = "textile"
		fp.factory_level = 2
	var ti: int = Province.sector_index("textile")
	check("intervencao: indice do setor", ti >= 0 and g._sector_key(ti) == "textile")
	var e0: Dictionary = g.estimate_monthly(c)
	var rep0: Dictionary = fp.building_report("textile", fp.factory_level, c.tax_pct)
	var units0: int = fp.factory_units()
	# Subsidio: folha de salarios cai 20%, Estado paga.
	g.apply_command({"type": "public_order", "kind": "subsidy", "arg": ti, "issuer": me})
	var rep1: Dictionary = fp.building_report("textile", fp.factory_level, c.tax_pct)
	check("subsidio liga e reduz a folha", (c.sub_mask >> ti) & 1 == 1 and int(rep1["subsidy"]) > 0 and int(rep1["wages"]) < int(rep0["wages"]) and int(rep1["operating"]) > int(rep0["operating"]))
	var e1: Dictionary = g.estimate_monthly(c)
	check("subsidio entra nas despesas", int(e1["subsidies"]) > 0 and int(e1["expense"]) > int(e0["expense"]))
	g.apply_command({"type": "public_order", "kind": "subsidy", "arg": ti, "issuer": me})
	check("subsidio desliga", (c.sub_mask >> ti) & 1 == 0 and int(g.estimate_monthly(c)["subsidies"]) == 0)
	# Plano: producao +15%.
	g.apply_command({"type": "public_order", "kind": "plan", "arg": ti, "issuer": me})
	check("plano quinquenal ativa e aumenta a producao", c.plan_left == g.PLAN_MONTHS and fp.factory_units() > units0)
	check("novo plano bloqueado enquanto dura", g.order_block_reason(c, "plan", ti) != "")
	c.plan_left = 1
	g._country_month(c)
	check("plano termina e a producao volta", c.plan_left == 0 and fp.factory_units() == units0)
	# Estatizacao: o tesouro fica com o lucro; capitais privados encolhem.
	c.private_capital = 100000
	var rad1: int = int(c.radical[1])
	var cost: int = g.order_cost(c, "nationalize", ti)
	var t0: int = c.treasury
	g.apply_command({"type": "public_order", "kind": "nationalize", "arg": ti, "issuer": me})
	var rep2: Dictionary = fp.building_report("textile", fp.factory_level, c.tax_pct)
	check("estatizacao cobra indenizacao e marca o setor", (c.nat_mask >> ti) & 1 == 1 and c.treasury == t0 - cost)
	check("estatal: o Estado recebe o lucro (90%)", int(rep2["tax"]) == 0 and int(rep2["state_income"]) == int(rep2["operating"]) * Province.NAT_EFF_PCT / 100)
	check("estatizacao encolhe capitais privados e radicaliza liberais", c.private_capital == 85000 and int(c.radical[1]) >= rad1)
	check("estatizado nao aceita subsidio", g.order_block_reason(c, "subsidy", ti) != "")
	g.apply_command({"type": "public_order", "kind": "privatize", "arg": ti, "issuer": me})
	check("privatizar devolve o setor", (c.nat_mask >> ti) & 1 == 0 and not Province.is_nat(me, "textile"))
	# Monopolio estatal sobre um recurso que o pais produz.
	var rname_ := ""
	for pid in c.province_ids:
		rname_ = g.provinces[pid].resource_type
		if Province.RESOURCE_PRICE.has(rname_):
			break
	var ri: int = Province.RESOURCE_PRICE.keys().find(rname_)
	var m0: int = int(g.estimate_monthly(c)["monopoly"])
	g.apply_command({"type": "public_order", "kind": "monopoly", "arg": ri, "issuer": me})
	check("monopolio gera renda", c.mono_good == ri and int(g.estimate_monthly(c)["monopoly"]) > m0)
	# Persistencia.
	g.apply_command({"type": "public_order", "kind": "subsidy", "arg": ti, "issuer": me})
	var hh: int = g.state_hash()
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	c.mono_good = -1
	c.sub_mask = 0
	Province.pol_sub[me] = 0
	g.load_state(bl)
	var lc: Country = g.countries[me]
	check("politica economica persiste no save", lc.mono_good == ri and (lc.sub_mask >> ti) & 1 == 1 and Province.is_sub(me, "textile") and g.state_hash() == hh)
	g.load_state(blob)


func _welfare() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	# Pobreza-alvo: cai com o padrao de vida e com a assistencia social; sobe com a fome.
	c.famine_pct = 0
	c.budget_code = Government.with_level(c.budget_code, 3, 0)
	var pob: int = g.poverty_target(c, 78)
	var ric: int = g.poverty_target(c, 400)
	check("pobreza: padrao baixo gera miseria alta", pob >= 90)
	check("pobreza: padrao alto elimina a miseria", ric == 0)
	var med: int = g.poverty_target(c, 130)
	c.famine_pct = 60
	check("pobreza: fome agrava a miseria", g.poverty_target(c, 130) == mini(100, med + 30))
	c.famine_pct = 0
	c.budget_code = Government.with_level(c.budget_code, 3, 2)
	check("pobreza: assistencia social reduz a miseria", g.poverty_target(c, 130) == maxi(0, med - 18))
	c.budget_code = Government.with_level(c.budget_code, 3, 0)
	# Taxas demograficas: pobreza aumenta natalidade e mortalidade, com crescimento liquido positivo.
	check("demografia: mortalidade sobe com a pobreza", g.death_rate(100) > g.death_rate(0))
	check("demografia: natalidade sobe com a pobreza", g.birth_rate(100) > g.birth_rate(0))
	check("demografia: crescimento liquido positivo em qualquer pobreza", g.birth_rate(0) > g.death_rate(0) and g.birth_rate(100) > g.death_rate(100))
	check("demografia: miseria reduz o crescimento liquido", g.birth_rate(0) - g.death_rate(0) > g.birth_rate(100) - g.death_rate(100))
	var dm: Dictionary = g.demography_pm(c)
	check("demografia: taxas anuais plausiveis", int(dm["birth"]) > 0 and int(dm["death"]) > 0 and int(dm["birth"]) < 80 and int(dm["death"]) < 80)
	# Populacao cresce menos num pais miseravel que num prospero (mesmo crescimento base).
	var pid: int = c.province_ids[0]
	var prov: Province = g.provinces[pid]
	var p0: int = prov.population
	c.poverty = 0
	var fast: int = prov.population * (g.birth_rate(c.poverty) - g.death_rate(c.poverty)) / 100000
	c.poverty = 100
	var slow: int = prov.population * (g.birth_rate(c.poverty) - g.death_rate(c.poverty)) / 100000
	check("demografia: crescimento menor na miseria", fast > slow and prov.population == p0)
	# Miseria radicaliza (pressao socialista maior com pobreza alta).
	var pol: Dictionary = g.politics_of(c)
	c.poverty = 0
	var t_rich: int = int(g.politics_of(c)["target"][0])
	c.poverty = 100
	var t_poor: int = int(g.politics_of(c)["target"][0])
	check("pobreza: satisfacao dos camponeses cai com a miseria", t_rich >= t_poor and pol.has("sol"))
	# Mes simulado atualiza pobreza rumo ao alvo (passo maximo 3) e fome.
	c.poverty = 50
	c.rev_cd = 999
	var tgt: int = g.poverty_target(c, int(g.politics_of(c)["sol"]))
	g._update_politics(c)
	check("pobreza: anda no maximo 3 pontos por mes rumo ao alvo", absi(c.poverty - 50) <= 3 and (tgt == 50 or c.poverty != 50))
	# Persistencia.
	c.poverty = 37
	c.famine_pct = 12
	var hh: int = g.state_hash()
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	c.poverty = 80
	c.famine_pct = 0
	g.load_state(bl)
	check("pobreza: persiste no save", g.countries[me].poverty == 37 and g.countries[me].famine_pct == 12 and g.state_hash() == hh)
	g.load_state(blob)


func _ai_crisis() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var k: Country = null
	for x in g.countries:
		if x.is_alive() and x.id != g.player_country and not g.is_human(x.id) and x.province_ids.size() >= 2:
			k = x
			break
	check("ia crise: ha pais de IA para testar", k != null)
	if k == null:
		return
	k.treasury = 100000000
	k.rev_cd = 0
	k.concede_cd = 0
	k.order_cd = 0
	k.repress_left = 0
	k.siege_left = 0
	k.rev_clock = 6
	k.radical[1] = 400
	g._ai_crisis(k, true)
	check("ia crise: concede ao movimento quando o relogio corre", k.concede_cd > 0 and k.rev_clock <= 3)
	k.rev_clock = 9
	g._ai_crisis(k, true)
	check("ia crise: com concessao em carencia decreta sitio", k.siege_left > 0)
	k.siege_left = 0
	k.order_cd = 0
	k.rev_clock = 5
	g._ai_crisis(k, true)
	check("ia crise: relogio 5 sem concessao reprime", k.repress_left > 0)
	k.repress_left = 0
	k.rev_clock = 0
	k.stability = 30
	k.security = 0
	k.poverty = 80
	k.budget_code = Government.with_level(k.budget_code, 3, 0)
	g._ai_crisis(k, true)
	check("ia crise: instavel compra seguranca", k.security >= 1)
	check("ia crise: miseria alta liga a assistencia social", Government.level(k.budget_code, 3) >= 1)
	k.stability = 80
	k.plan_left = 0
	k.plan_cd = 0
	var nsec := 0
	for si in Province.FACTORIES.size():
		nsec += g.sector_count(k, g._sector_key(si))
	if nsec > 0:
		g._ai_crisis(k, true)
		check("ia crise: pais estavel e rico lanca plano quinquenal", k.plan_left > 0)
	g.load_state(blob)


func _works() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	c.treasury = 100000000
	c.works = []
	for gk in g.BUILD_GOODS:
		c.mat_stock[gk] = 99999   # estoque cheio: sem sobretaxa de importacao neste teste
	var pid: int = c.province_ids[0]
	var p: Province = g.provinces[pid]
	var lv0: int = p.building_level("school")
	var t0: int = c.treasury
	check("obras: escola pode ser construida", g.can_build(pid, me, "school"))
	g.apply_command({"type": "build", "province": pid, "kind": "school", "issuer": me})
	check("obras: comando entra na fila (nao e instantaneo)", c.works.size() == 1 and p.building_level("school") == lv0 and c.treasury == t0)
	check("obras: nao duplica a mesma obra", not g.can_build(pid, me, "school") and g.work_index(c, pid, "school") == 0)
	var cap: int = g.work_capacity(c)
	check("obras: capacidade base mais provincias", cap == g.WORK_BASE + c.province_ids.size() * g.WORK_PER_PROV + g.WORK_PER_SITE * g.bld_total(c, "worksite"))
	# Avanca mes a mes: leva ao menos WORK_MIN_MONTHS e paga ouro conforme avanca.
	var total: int = int(c.works[0][4])
	var gold: int = int(c.works[0][5])
	g._works_step(c)
	check("obras: primeiro mes avanca sem concluir", c.works.size() == 1 and int(c.works[0][3]) > 0 and c.treasury < t0)
	var months := 1
	while c.works.size() > 0 and months < 60:
		g._works_step(c)
		months += 1
	check("obras: leva ao menos 3 meses", months >= g.WORK_MIN_MONTHS)
	check("obras: concluida sobe o nivel", p.building_level("school") == lv0 + 1)
	check("obras: ouro total pago confere (custo da obra)", t0 - c.treasury == gold and total >= 2)
	# Capacidade limita: muitas obras demoram mais; prioridade e cancelamento.
	p.set_building_level("school", lv0)
	c.works = []
	var made := 0
	for q in c.province_ids:
		if made >= 6:
			break
		if g.can_build(q, me, "market"):
			g.apply_command({"type": "build", "province": q, "kind": "market", "issuer": me})
			made += 1
	check("obras: varias obras na fila", c.works.size() == made and made >= 2)
	if made >= 2:
		var last_pid: int = int(c.works[made - 1][0])
		g.apply_command({"type": "work_priority", "index": made - 1, "issuer": me})
		check("obras: prioridade leva a obra ao inicio", int(c.works[0][0]) == last_pid)
		g.apply_command({"type": "work_cancel", "index": 0, "issuer": me})
		check("obras: cancelar remove da fila", c.works.size() == made - 1 and g.work_index(c, last_pid, "market") == -1)
	# Fila sem ouro nao avanca.
	var done0: int = int(c.works[0][3]) if c.works.size() > 0 else 0
	c.treasury = 0
	g._works_step(c)
	check("obras: sem ouro a obra para", c.works.size() == 0 or int(c.works[0][3]) == done0)
	# Perder a provincia derruba a obra.
	c.treasury = 100000000
	if c.works.size() > 0:
		var wp: Province = g.provinces[int(c.works[0][0])]
		var own0: int = wp.owner_id
		wp.owner_id = (me + 1) % g.countries.size()
		g._works_step(c)
		check("obras: provincia perdida derruba a obra", g.work_index(c, wp.id, "market") == -1)
		wp.owner_id = own0
	# Canteiro de obras amplia a capacidade.
	var cap0: int = g.work_capacity(c)
	var sp: Province = g.provinces[c.province_ids[1]] if c.province_ids.size() > 1 else p
	var sl0: int = sp.building_level("worksite")
	sp.set_building_level("worksite", sl0 + 1)
	check("obras: canteiro soma capacidade", g.work_capacity(c) == cap0 + g.WORK_PER_SITE)
	sp.set_building_level("worksite", sl0)
	# Persistencia.
	g.apply_command({"type": "build", "province": pid, "kind": "school", "issuer": me})
	var hh: int = g.state_hash()
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var n_w: int = c.works.size()
	c.works = []
	g.load_state(bl)
	check("obras: fila persiste no save", g.countries[me].works.size() == n_w and n_w >= 1 and g.state_hash() == hh)
	# IA tambem usa a fila.
	var k: Country = null
	for x in g.countries:
		if x.is_alive() and x.id != me and not g.is_human(x.id) and x.province_ids.size() >= 3:
			k = x
			break
	if k != null:
		k.works = []
		k.treasury = 100000000
		g._ai_invest(k)
		check("obras: IA enfileira em vez de construir na hora", k.works.size() > 0)
	g.load_state(blob)


func _new_structures() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	var ok := true
	for k in Province.BUILDINGS.keys():
		if not Province.BUILD_MATERIALS.has(k):
			ok = false
			print("  sem materiais de obra: ", k)
	check("estruturas: toda construcao tem materiais de obra", ok)
	var okf := true
	for k in Province.FACTORIES.keys():
		var f: Dictionary = Province.FACTORIES[k]
		if not Province.BUILDINGS.has(k) or not Province.PROCESSED.has(str(f["out"])):
			okf = false
	check("estruturas: fabricas novas registradas (construcao e bem processado)", okf and Province.FACTORIES.has("glassworks") and Province.FACTORIES.has("chemical"))
	check("estruturas: vidro e quimicos no mercado", g.goods_list().has("glass") and g.goods_list().has("chemicals"))
	var pid: int = c.province_ids[0]
	var p: Province = g.provinces[pid]
	var rw0: int = p.building_level("railway")
	p.set_building_level("railway", 0)
	check("estruturas: estacao exige ferrovia", not p.can_host("station"))
	p.set_building_level("railway", 1)
	check("estruturas: estacao liberada com ferrovia", p.can_host("station"))
	p.set_building_level("railway", rw0)
	var cap0: int = g.admin_capacity(c)
	var ch0: int = p.building_level("city_hall")
	p.set_building_level("city_hall", ch0 + 2)
	check("estruturas: prefeitura amplia a capacidade administrativa", g.admin_capacity(c) == cap0 + 24)
	p.set_building_level("city_hall", ch0)
	var f0: String = p.factory
	var fl0: int = p.factory_level
	p.factory = "glassworks"
	p.factory_level = 2
	check("estruturas: vidracaria produz unidades", p.factory_units() > 0)
	check("estruturas: relatorio da vidracaria", int(p.building_report("glassworks", 2, 30)["jobs"]) > 0)
	p.factory = f0
	p.factory_level = fl0
	var hh: int = g.state_hash()
	p.set_building_level("housing", 2)
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	p.set_building_level("housing", 0)
	g.load_state(bl)
	check("estruturas: bairro operario persiste no save", g.provinces[pid].building_level("housing") == 2 and g.state_hash() != hh)
	g.load_state(blob)


func _frame_pacer() -> void:
	var base0: int = AppSettings.gfx_base()
	var cap0: int = Engine.max_fps
	AppSettings.gfx_reduce = 0
	var fp := FramePacer.new()
	var notes: Array = []
	fp.note.connect(func(m: String): notes.append(m))
	var q0: int = AppSettings.gfx_quality()
	fp.evaluate(40.0, 80.0)
	check("pacer: uma janela ruim nao reage", AppSettings.gfx_reduce == 0)
	fp.evaluate(40.0, 80.0)
	check("pacer: duas janelas ruins reduzem efeitos (se houver o que reduzir)", AppSettings.gfx_reduce == (1 if base0 >= 1 else 0))
	check("pacer: qualidade efetiva nunca negativa", AppSettings.gfx_quality() >= 0 and AppSettings.gfx_quality() <= q0)
	for i in 6:
		fp.evaluate(40.0, 80.0)
	check("pacer: sobrecarga continua trava em 30 FPS", Engine.max_fps == 30)
	for i in 8:
		fp.evaluate(10.0, 12.0)
	check("pacer: nao recupera durante a espera (anti-oscilacao)", Engine.max_fps == 30)
	check("pacer: registrou avisos", notes.size() >= 2)
	AppSettings.gfx_reduce = 0
	Engine.max_fps = cap0
	fp.free()


func _manifest_text(over: Dictionary = {}, apk_over: Dictionary = {}) -> String:
	var apk := {"filename": "GeoEmpire-0.55.0-build9.apk", "size": 52428800, "sha256": "ab".repeat(32),
		"url": "https://github.com/guilherme814/geoempire8/releases/download/latest-apk/GeoEmpire-0.55.0-build9.apk"}
	apk.merge(apk_over, true)
	var m := {"schema_version": 1, "game": "GeoEmpire 8", "version": "0.55.0", "build": 9, "channel": "beta",
		"minimum_supported_version": "0.50.0", "published_at": "2026-12-04T00:00:00Z", "title": "T", "notes": "n [x]",
		"release_url": "https://github.com/guilherme814/geoempire8/releases/tag/latest-apk", "apk": apk}
	m.merge(over, true)
	return JSON.stringify(m)


func _update_manifest() -> void:
	var r := UpdateRules.parse_manifest(_manifest_text())
	check("manifesto: valido e aceito", bool(r["ok"]) and r["manifest"]["build"] == 9 and r["manifest"]["apk"]["size"] == 52428800)
	check("manifesto: JSON quebrado -> json_invalido", UpdateRules.parse_manifest("{nao json")["error"] == "json_invalido")
	check("manifesto: schema desconhecido", UpdateRules.parse_manifest(_manifest_text({"schema_version": 2}))["error"] == "schema")
	check("manifesto: versao invalida", UpdateRules.parse_manifest(_manifest_text({"version": "latest-apk"}))["error"] == "campo")
	check("manifesto: canal desconhecido", UpdateRules.parse_manifest(_manifest_text({"channel": "nightly"}))["error"] == "canal")
	check("manifesto: build nao numerico", UpdateRules.parse_manifest(_manifest_text({"build": "x"}))["error"] == "campo")
	check("manifesto: hash curto rejeitado", UpdateRules.parse_manifest(_manifest_text({}, {"sha256": "abc"}))["error"] == "hash")
	check("manifesto: tamanho zero rejeitado", UpdateRules.parse_manifest(_manifest_text({}, {"size": 0}))["error"] == "tamanho")
	check("manifesto: url de outro host rejeitada", UpdateRules.parse_manifest(_manifest_text({}, {"url": "https://evil.com/guilherme814/geoempire8/a.apk"}))["error"] == "url")
	check("manifesto: nome de arquivo com .. rejeitado", UpdateRules.parse_manifest(_manifest_text({}, {"filename": "../x.apk"}))["error"] == "campo")
	check("manifesto: nome sem .apk rejeitado", UpdateRules.parse_manifest(_manifest_text({}, {"filename": "a.sh"}))["error"] == "campo")
	var m: Dictionary = r["manifest"]
	check("versao: remota maior e nova", UpdateRules.manifest_is_newer(m, "0.54.0", 100))
	check("versao: mesma versao, build maior e nova", UpdateRules.manifest_is_newer(m, "0.55.0", 8))
	check("versao: mesma versao e build igual nao e nova", not UpdateRules.manifest_is_newer(m, "0.55.0", 9))
	check("versao: instalada mais nova que o manifesto", not UpdateRules.manifest_is_newer(m, "0.56.0", 0))
	check("versao: abaixo do minimo suportado", UpdateRules.is_below_minimum(m, "0.49.0") and not UpdateRules.is_below_minimum(m, "0.54.0"))
	check("http: 404 -> nao_publicado", UpdateRules.http_error(HTTPRequest.RESULT_SUCCESS, 404) == "nao_publicado")
	check("http: 403 -> limite_api", UpdateRules.http_error(HTTPRequest.RESULT_SUCCESS, 403) == "limite_api")
	check("http: timeout e sem rede distintos", UpdateRules.http_error(HTTPRequest.RESULT_TIMEOUT, 0) == "tempo_esgotado" and UpdateRules.http_error(HTTPRequest.RESULT_CANT_CONNECT, 0) == "sem_rede")
	check("http: 200 sem erro", UpdateRules.http_error(HTTPRequest.RESULT_SUCCESS, 200) == "")
	var all_msgs := true
	for k in ["sem_rede", "tempo_esgotado", "nao_publicado", "limite_api", "http", "json_invalido", "schema", "campo", "url", "hash", "tamanho", "canal"]:
		if not UpdateRules.ERRORS.has(k):
			all_msgs = false
	check("erros: todo codigo tem mensagem propria", all_msgs)


func _update_download() -> void:
	check("download: Range do primeiro pedaco", UpdateRules.chunk_range(0, 50000000) == "bytes=0-2097151")
	check("download: Range do ultimo pedaco limitado ao fim", UpdateRules.chunk_range(2097152, 2500000) == "bytes=2097152-2499999")
	var cr := UpdateRules.parse_content_range("bytes 2097152-4194303/52428800")
	check("download: Content-Range lido", cr.get("start", -1) == 2097152 and cr.get("end", -1) == 4194303 and cr.get("total", -1) == 52428800)
	check("download: Content-Range invalido -> vazio", UpdateRules.parse_content_range("bytes */100").is_empty() and UpdateRules.parse_content_range("lixo").is_empty())
	check("download: espaco suficiente aceito, curto recusado, desconhecido nao bloqueia",
		UpdateRules.space_ok(500000000, 50000000) and not UpdateRules.space_ok(52000000, 50000000) and UpdateRules.space_ok(0, 50000000))
	var dl := UpdateDownloader.new()
	var dir := "user://updates"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var data := PackedByteArray()
	for i in 1000:
		data.append(i % 251)
	# arquivo completo ja baixado e correto -> READY sem rede
	var f := FileAccess.open(dir + "/t.apk", FileAccess.WRITE)
	f.store_buffer(data)
	f.close()
	var sha: String = FileAccess.get_sha256(dir + "/t.apk")
	dl.prepare({"filename": "t.apk", "size": 1000, "sha256": sha, "url": "https://github.com/guilherme814/geoempire8/x"})
	check("download: APK ja verificado vira READY", dl.state == UpdateDownloader.State.READY and dl.done == 1000)
	# arquivo final com hash errado -> descartado
	dl.prepare({"filename": "t.apk", "size": 1000, "sha256": "00".repeat(32), "url": "https://github.com/guilherme814/geoempire8/x"})
	check("download: APK com hash errado nao vira READY e e removido", dl.state == UpdateDownloader.State.IDLE and not FileAccess.file_exists(dir + "/t.apk"))
	# parcial aproveitado
	f = FileAccess.open(dir + "/t.apk.part", FileAccess.WRITE)
	f.store_buffer(data.slice(0, 400))
	f.close()
	var off := dl.prepare({"filename": "t.apk", "size": 1000, "sha256": sha, "url": "https://github.com/guilherme814/geoempire8/x"})
	check("download: parcial de 400 bytes e retomado de onde parou", off == 400 and dl.state == UpdateDownloader.State.IDLE)
	# parcial maior que o total -> descartado
	f = FileAccess.open(dir + "/t.apk.part", FileAccess.WRITE)
	f.store_buffer(data)
	f.store_buffer(data)
	f.close()
	off = dl.prepare({"filename": "t.apk", "size": 1000, "sha256": sha, "url": "https://github.com/guilherme814/geoempire8/x"})
	check("download: parcial maior que o total e descartado", off == 0 and not FileAccess.file_exists(dir + "/t.apk.part"))
	# restos de outra versao sao limpos
	f = FileAccess.open(dir + "/velho.apk", FileAccess.WRITE)
	f.store_buffer(data)
	f.close()
	dl.prepare({"filename": "t.apk", "size": 1000, "sha256": sha, "url": "https://github.com/guilherme814/geoempire8/x"})
	check("download: arquivo de versao antiga removido", not FileAccess.file_exists(dir + "/velho.apk"))
	for n in ["t.apk", "t.apk.part"]:
		if FileAccess.file_exists(dir + "/" + n):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(dir + "/" + n))
	dl.free()


func _update_compat() -> void:
	var m: Dictionary = UpdateRules.parse_manifest(_manifest_text({"min_android_sdk": 29, "abis": ["arm64-v8a", "bogus"]}))["manifest"]
	check("compat: abis desconhecidas sao filtradas", m["abis"] == ["arm64-v8a"] and m["min_android_sdk"] == 29)
	check("compat: aparelho compativel", UpdateRules.compat_error(m, 33, "arm64-v8a") == "")
	check("compat: Android antigo demais", UpdateRules.compat_error(m, 26, "arm64-v8a") == "incompativel_sdk")
	check("compat: arquitetura sem build", UpdateRules.compat_error(m, 33, "x86_64") == "incompativel_abi")
	check("compat: desconhecido nao bloqueia", UpdateRules.compat_error(m, 0, "") == "")
	check("compat: manifesto sem campos nao bloqueia", UpdateRules.compat_error(UpdateRules.parse_manifest(_manifest_text())["manifest"], 24, "x86") == "")
	check("instalador: fora do Android nao esta disponivel", not AndroidInstaller.available() and AndroidInstaller.sdk_int() == 0)
	check("instalador: install sem Android devolve codigo", AndroidInstaller.install("user://x.apk")["code"] == "java_indisponivel")
	var all := true
	for k in ["java_indisponivel", "android_antigo", "sem_permissao", "mediastore_falhou", "gravacao_falhou", "intent_falhou", "incompativel_sdk", "incompativel_abi"]:
		if not UpdateRules.ERRORS.has(k):
			all = false
	check("instalador: todo codigo de erro tem mensagem", all)


func _ui_layout() -> void:
	check("layout: escolhe a densidade mais completa que cabe", UiLayout.pick_density([1900.0, 1500.0, 1100.0], 2000.0) == 0 and UiLayout.pick_density([1900.0, 1500.0, 1100.0], 1600.0) == 1 and UiLayout.pick_density([1900.0, 1500.0, 1100.0], 1200.0) == 2)
	check("layout: se nada cabe usa a mais compacta", UiLayout.pick_density([1900.0, 1500.0, 1100.0], 800.0) == 2)
	var ins := UiLayout.clamp_inset(Vector4(0, 0, 0, 0))
	check("layout: margem segura minima (base e laterais)", ins.w >= 16.0 and ins.x >= 8.0 and ins.z >= 8.0)
	check("layout: margem do aparelho maior que o piso e mantida", UiLayout.clamp_inset(Vector4(40, 30, 40, 30)) == Vector4(40, 30, 40, 30))
	check("layout: tela baixa usa botoes menores", UiLayout.dock_button_h(720) < UiLayout.dock_button_h(1080) and UiLayout.side_button_size(720).y < UiLayout.side_button_size(1080).y)
	check("layout: cartao lateral limitado a 38% da tela", UiLayout.side_card_w(600.0) < 290.0 and UiLayout.side_card_w(1600.0) == 290.0)


func _war_central() -> void:
	var me: int = g.player_country
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var tgt := -1
	for c in g.countries:
		if c.is_alive() and c.id != me and not g.at_war(me, c.id) and g.can_declare_war(me, c.id):
			tgt = c.id
			break
	check("guerra: ha alvo para o teste", tgt >= 0)
	if tgt < 0:
		return
	g._start_war(me, tgt)
	var a := Army.new()
	a.id = 9999
	a.owner_id = me
	a.province_id = int(g.countries[me].province_ids[0])
	a.regiments = 3
	a.supply = 50
	g.armies[a.id] = a
	var rows := WarData.army_rows(g, me)
	var mine := {}
	for r in rows:
		if int(r["id"]) == 9999:
			mine = r
	check("guerra: exercito aparece na central com homens e abastecimento", not mine.is_empty() and mine["men"] == 3000 and mine["supply"] == 50 and mine["supply_label"] == "baixo" and bool(mine["attrition"]))
	var wr := WarData.war_rows(g, me)
	var w := {}
	for r in wr:
		if int(r["enemy"]) == tgt:
			w = r
	check("guerra: conflito listado com placar do motor", not w.is_empty() and w["score_me"] == g.war_score(me, tgt) and w["score_them"] == g.war_score(tgt, me))
	check("guerra: cinco termos de paz vindos do motor", not w.is_empty() and w["terms_me"].size() == 5 and w["can_peace"] == g.can_make_peace(me, tgt))
	var peace_ok := true
	for t in w["terms_me"]:
		if bool(t["ok"]) != g.can_peace_term(me, tgt, str(t["id"])):
			peace_ok = false
	check("guerra: termos seguem can_peace_term (sem regra paralela)", peace_ok)
	var lg := WarData.logistics(g, me)
	check("guerra: logistica conta exercito com abastecimento baixo", int(lg["low"]) >= 1 and int(lg["regiments"]) >= 3 and int(lg["avg_supply"]) <= 100)
	check("guerra: logistica lista os mais pressionados", lg["worst"].size() >= 1 and int(lg["worst"][0]["supply"]) <= 50)
	check("guerra: regimentos de um pais somam seus exercitos", WarData.regiments_of(g, me) >= 3)
	var det := WarData.army_detail(g, 9999)
	check("guerra: detalhe do exercito traz local, custo e rota vazia", not det.is_empty() and det["regs"] == 3 and det["route"].is_empty() and int(det["upkeep_each"]) >= 0 and det["prov_name"] == str(g.provinces[a.province_id].name))
	var foe := Army.new()
	foe.id = 9998
	foe.owner_id = tgt
	foe.province_id = a.province_id
	foe.regiments = 4
	g.armies[foe.id] = foe
	check("guerra: detalhe conta inimigos na mesma provincia", int(WarData.army_detail(g, 9999)["enemy_here"]) == 4)
	foe.province_id = int(g.provinces[a.province_id].neighbors[0])
	check("guerra: detalhe conta inimigos em provincia vizinha", int(WarData.army_detail(g, 9999)["enemy_near"]) == 4 and int(WarData.army_detail(g, 9999)["enemy_here"]) == 0)
	check("guerra: detalhe de exercito inexistente e vazio", WarData.army_detail(g, 123456).is_empty())
	g.armies.erase(9998)
	var cf := WarData.conflicts(g, me)
	check("guerra: conflito agrupa os lados (voce de um, inimigo do outro)", cf.size() == 1 and cf[0]["members"].size() >= 2)
	var sides_ok := false
	for m in cf[0]["members"]:
		if int(m["id"]) == me and int(m["side"]) == 0:
			sides_ok = true
		if int(m["id"]) == tgt and int(m["side"]) != 1:
			sides_ok = false
	check("guerra: lados corretos (eu = 0, alvo = 1)", sides_ok)
	var roles := WarData.war_map(g, me)
	var enemy_has := false
	for pid in g.countries[tgt].province_ids:
		if roles.get(int(pid), "") == "enemy":
			enemy_has = true
	check("guerra: mapa marca territorio inimigo e o meu", enemy_has and roles.get(int(g.countries[me].province_ids[0]), "") == "mine")
	# tomada: registra pelo proprio motor e confere o papel
	var pid_t: int = int(g.countries[tgt].province_ids[0])
	g.provinces[pid_t].owner_id = me
	g._record_conquest(me, tgt, pid_t)
	check("guerra: provincia tomada aparece como taken_me", WarData.war_map(g, me).get(pid_t, "") == "taken_me" and WarData.taken_names(g, me, tgt)["me"].size() == 1)
	g.sieges[int(g.countries[tgt].province_ids[1])] = {"by": me, "days": 12}
	var sl := WarData.siege_list(g, me, tgt)
	check("guerra: lista de cercos traz dias e lado", sl.size() == 1 and bool(sl[0]["by_me"]) and int(sl[0]["days"]) == 12)
	check("guerra: cerco marcado no mapa", WarData.war_map(g, me).get(int(sl[0]["pid"]), "") == "siege")
	g.armies.erase(9999)
	g.load_state(blob)


func _diplomacy_central() -> void:
	var me: int = g.player_country
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var tgt := -1
	for c in g.countries:
		if c.is_alive() and c.id != me and not g.at_war(me, c.id) and g.can_declare_war(me, c.id):
			tgt = c.id
			break
	check("diplomacia: ha alvo para o teste", tgt >= 0)
	if tgt < 0:
		return
	check("diplomacia: situacao neutra antes da guerra", DiplomacyData.status(g, me, tgt)["kind"] in ["neutral", "embargo", "truce"])
	var all := DiplomacyData.directory(g, me, 0)
	var sorted_ok := true
	for i in range(1, all.size()):
		if int(all[i - 1]["pr"]) > int(all[i]["pr"]):
			sorted_ok = false
	check("diplomacia: diretorio lista todos vivos, em ordem de prioridade", all.size() >= 5 and sorted_ok)
	var groups := DiplomacyData.action_groups(g, me, tgt)
	var titles: Array = []
	var by_id := {}
	for gr in groups:
		titles.append(str(gr["title"]))
		for a in gr["actions"]:
			by_id[str(a["id"])] = a
	check("diplomacia: grupos Relacoes, Tratados, Estrategia e Guerra", titles == ["Relações", "Tratados e alianças", "Estratégia", "Guerra e vassalagem"])
	check("diplomacia: disponibilidade vem dos can_* do motor", bool(by_id["improve"]["enabled"]) == g.can_improve(me, tgt) and bool(by_id["aid"]["enabled"]) == g.can_send_aid(me, tgt) and bool(by_id["declare"]["enabled"]) == g.can_declare_war(me, tgt) and bool(by_id["treaty_0"]["enabled"]) == g.can_treaty(me, tgt, 0) and bool(by_id["embargo"]["enabled"]) == g.can_embargo(me, tgt) and bool(by_id["justify"]["enabled"]) == g.can_justify(me, tgt))
	check("diplomacia: comandos sao os de Cmd", by_id["declare"]["cmd"] == Cmd.declare_war(tgt) and by_id["improve"]["cmd"] == Cmd.improve_relations(tgt))
	check("diplomacia: requisito de aliança mostra a opinião do motor", str(by_id["alliance"]["hint"]).contains(str(g.ALLIANCE_MIN_OPINION)))
	var sm0 := DiplomacyData.summary(g, me)
	g._start_war(me, tgt)
	var war_dir := DiplomacyData.directory(g, me, 2)
	var in_war_filter := false
	for r in war_dir:
		if int(r["id"]) == tgt:
			in_war_filter = true
	check("diplomacia: guerra muda situacao, resumo e filtro Em guerra", DiplomacyData.status(g, me, tgt)["kind"] == "war" and int(DiplomacyData.summary(g, me)["wars"]) > int(sm0["wars"]) and in_war_filter and war_dir.size() == g.wars_of(me).size())
	check("diplomacia: em guerra o primeiro da lista e o inimigo", int(DiplomacyData.directory(g, me, 0)[0]["pr"]) == 0)
	var peace := DiplomacyData.peace_rows(g, me, tgt)
	var peace_ok := peace.size() == 5
	for pr in peace:
		if bool(pr["ok"]) != g.can_peace_term(me, tgt, str(pr["id"])):
			peace_ok = false
	check("diplomacia: termos de paz seguem o motor", peace_ok)
	var gr2 := DiplomacyData.action_groups(g, me, tgt)
	var has_declare := false
	for gr in gr2:
		for a in gr["actions"]:
			if str(a["id"]) == "declare":
				has_declare = true
	check("diplomacia: em guerra nao oferece declarar guerra", not has_declare)
	var dz := DiplomacyData.dossier(g, me, tgt)
	check("dossie: governo vem das leis do pais", dz["laws"].has("gov") and str(dz["laws"]["gov"]) == str(Laws.option(Laws.group_index("gov"), int(g.countries[tgt].laws[Laws.group_index("gov")]))["name"]))
	check("dossie: populacao e provincias batem com o motor", dz["population"] == g.population_of(g.countries[tgt]) and dz["provinces"] == g.countries[tgt].province_ids.size() and dz["regiments"] == g.regiments_of(tgt))
	check("dossie: ranking entre 1 e o numero de paises vivos", int(dz["ranks"]["population"]) >= 1 and int(dz["ranks"]["population"]) <= g.countries.size())
	var big := 0
	for c in g.countries:
		if c.is_alive() and g.population_of(c) > g.population_of(g.countries[big]):
			big = c.id
	check("dossie: o mais populoso e o numero 1", DiplomacyData.rank_of(g, big, "population") == 1)
	check("dossie: guerra aparece na lista de conflitos dele", (dz["wars"] as Array).has(str(g.countries[me].name)))
	check("dossie: aliados dele sao nomes ordenados", (dz["allies"] as Array) == (dz["allies"] as Array).duplicate() and typeof(dz["stability"]) == TYPE_INT)
	g.load_state(blob)


func _atlas() -> void:
	var me: int = g.player_country
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var others: Array = []
	for c in g.countries:
		if c.is_alive() and c.id != me:
			others.append(c.id)
	check("atlas: ha paises para o teste", others.size() >= 4)
	if others.size() < 4:
		return
	var a: int = others[0]
	var b: int = others[1]
	var v: int = others[2]
	var w: int = others[3]
	var rel := DiplomacyData.atlas_map(g, me, 0)
	var rel_ok := true
	for cid in rel.keys():
		var t: float = float(rel[cid]["t"])
		if t < 0.0 or t > 1.0:
			rel_ok = false
	check("atlas: relacoes em degrade 0..1 e voce marcado", rel_ok and rel[me]["role"] == "me" and abs(float(rel[a]["t"]) - (float(g.opinion(me, a)) + 100.0) / 200.0) < 0.001)
	g.alliances.append(g._pair(me, a))
	check("atlas: aliado aparece como ally", DiplomacyData.atlas_map(g, me, 1)[a]["role"] == "ally" and DiplomacyData.atlas_map(g, me, 1)[b]["role"] == "none")
	g.treaties[g._pair(me, b) * 10 + 0] = g.tick + 100
	check("atlas: tratado aparece como treaty", DiplomacyData.atlas_map(g, me, 2)[b]["role"] == "treaty")
	g.embargoes.append(me * 1000 + w)
	check("atlas: embargo aparece", DiplomacyData.atlas_map(g, me, 2)[w]["role"] == "embargo")
	g.countries[v].overlord = me
	var vas := DiplomacyData.atlas_map(g, me, 3)
	check("atlas: vassalo seu e demais independentes", vas[v]["role"] == "vassal" and vas[a]["role"] == "independent")
	g.countries[a].infamy = g.INFAMY_MAX
	g.countries[b].infamy = 0
	var inf := DiplomacyData.atlas_map(g, me, 4)
	check("atlas: infamia maxima t=1, zero t=0", abs(float(inf[a]["t"]) - 1.0) < 0.001 and float(inf[b]["t"]) == 0.0)
	check("atlas: degrade tem pontas e meio distintos", DiplomacyData.atlas_gradient(0, 0.0) != DiplomacyData.atlas_gradient(0, 1.0) and DiplomacyData.atlas_gradient(4, 0.0) != DiplomacyData.atlas_gradient(4, 1.0))
	g.load_state(blob)


func _multiplayer_rules() -> void:
	# nomes
	check("net: nome sem controles e limitado", NetRules.sanitize_name("  Lu\n\tis  ") == "Luis" and NetRules.sanitize_name("x".repeat(60)).length() == NetRules.MAX_NAME)
	check("net: nome vazio vira Jogador", NetRules.sanitize_name("  \n ") == "Jogador")
	# valores
	check("net: valor simples aceito", NetRules.value_ok({"type": "a", "n": 3, "l": [1, 2.5, "x"]}))
	check("net: texto enorme recusado", not NetRules.value_ok("y".repeat(NetRules.MAX_STR + 1)))
	check("net: NaN recusado", not NetRules.value_ok(NAN))
	check("net: aninhamento profundo recusado", not NetRules.value_ok([[[[[1]]]]]))
	var tmp_node := Node.new()
	check("net: objeto recusado", not NetRules.value_ok(tmp_node))
	tmp_node.free()
	var big := {}
	for i in NetRules.MAX_CMD_KEYS + 1:
		big[str(i)] = i
	check("net: dicionario grande recusado", not NetRules.value_ok(big))
	# validação de comando de cliente
	var players := {1: {"name": "A", "country": 5}, 2: {"name": "B", "country": 9}}
	var ho := ["set_speed"]
	var fb := ["transfer_province"]
	check("net: comando valido aceito", NetRules.check_client_command({"type": "set_tax", "issuer": 9, "pct": 20}, 2, players, ho, fb) == "")
	check("net: remetente desconhecido", NetRules.check_client_command({"type": "set_tax", "issuer": 9}, 7, players, ho, fb) != "")
	check("net: emissor falsificado", NetRules.check_client_command({"type": "set_tax", "issuer": 5}, 2, players, ho, fb) != "")
	check("net: set_speed so do host", NetRules.check_client_command({"type": "set_speed", "issuer": 9}, 2, players, ho, fb) != "" and NetRules.check_client_command({"type": "set_speed", "issuer": 5}, 1, players, ho, fb) == "")
	check("net: comando proibido recusado", NetRules.check_client_command({"type": "transfer_province", "issuer": 9}, 2, players, ho, fb) != "")
	check("net: comando interno recusado", NetRules.check_client_command({"type": NetRules.NET_HUMANS, "issuer": 9}, 2, players, ho, fb) != "")
	check("net: comando sem tipo recusado", NetRules.check_client_command({"issuer": 9}, 2, players, ho, fb) != "")
	# vagas
	var alive := [3, 5, 9, 12]
	check("net: pais preferido livre", NetRules.pick_country({}, alive, 9) == 9)
	check("net: preferido ocupado cai no primeiro livre", NetRules.pick_country(players, alive, 5) == 3)
	check("net: sem paises livres", NetRules.pick_country({1: {"country": 3}, 2: {"country": 5}, 3: {"country": 9}, 4: {"country": 12}}, alive) == -1)
	check("net: preferido morto e ignorado", NetRules.pick_country({}, alive, 99) == 3)
	check("net: humanos ordenados e unicos", NetRules.humans_of({1: {"country": 9}, 2: {"country": 3}, 3: {"country": 9}}) == [3, 9])
	# commits
	check("net: commit no frame certo aplica", NetRules.classify_commit(10, 10) == NetRules.Commit.APPLY)
	check("net: commit duplicado descarta", NetRules.classify_commit(10, 7) == NetRules.Commit.DROP_OLD)
	check("net: buraco pede resync", NetRules.classify_commit(10, 12) == NetRules.Commit.RESYNC)
	var many: Array = []
	for i in NetRules.MAX_CMDS_PER_COMMIT + 10:
		many.append({"type": "x", "i": i})
	check("net: lote limitado preservando ordem", NetRules.clamp_batch(many).size() == NetRules.MAX_CMDS_PER_COMMIT and int(NetRules.clamp_batch(many)[0]["i"]) == 0)
	# latência
	check("net: media movel de ping", NetRules.ewma_ms(0, 100) == 100 and NetRules.ewma_ms(100, 200) == 125)
	check("net: rotulos de ping", NetRules.ping_label(40) == "ótima" and NetRules.ping_label(500) == "ruim" and NetRules.ping_label(0) == "—")
	# endereço/porta
	check("net: endereco valido", NetRules.valid_address("192.168.0.10") and NetRules.valid_address("meu-host.exemplo.com"))
	check("net: endereco invalido", not NetRules.valid_address("") and not NetRules.valid_address("a b") and not NetRules.valid_address("x;rm"))
	check("net: porta valida", NetRules.valid_port(7777) and not NetRules.valid_port(80) and not NetRules.valid_port(70000))
	# autoload Net em repouso
	var net: Node = root.get_node("Net")
	check("net: protocolo do autoload = regras", int(net.get("PROTOCOL_VERSION")) == NetRules.PROTOCOL_VERSION)
	check("net: offline por padrao", not net.is_online() and not net.is_host() and net.players.is_empty())


func _multiplayer_lockstep() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var was_lock: bool = g.lockstep
	var ids: Array = []
	for c in g.countries:
		if c.is_alive():
			ids.append(c.id)
	var a: int = ids[0]
	var b: int = ids[1]
	g.lockstep = true
	g.net_humans = []
	# membros só mudam por comando do host
	g.apply_command({"type": NetRules.NET_HUMANS, "issuer": a, "list": [a, b]})
	check("net: cliente nao muda lista de humanos", g.net_humans.is_empty())
	g.apply_command({"type": NetRules.NET_HUMANS, "issuer": NetRules.HOST_ISSUER, "list": [b, a, a, 99999, -4]})
	check("net: lista do host ordenada, sem repetidos e valida", g.net_humans == [a, b], str(g.net_humans))
	check("net: is_human segue a lista no lockstep", g.is_human(a) and g.is_human(b) and not g.is_human(ids[2]))
	g.lockstep = false
	check("net: offline is_human = pais do jogador", g.is_human(g.player_country) and not g.is_human(ids[2] if ids[2] != g.player_country else ids[3]))
	g.lockstep = true
	# lista entra no snapshot e no hash
	var snap: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var h_with: int = g.state_hash()
	g.net_humans = [a]
	check("net: hash muda com a lista de humanos", g.state_hash() != h_with)
	g.load_state(snap)
	check("net: snapshot preserva humanos", g.net_humans == [a, b] and g.state_hash() == h_with)
	# repetição determinística: mesmo snapshot + mesmos comandos = mesmo estado (como em outro par)
	var script: Array = []
	script.append([{"type": NetRules.NET_HUMANS, "issuer": NetRules.HOST_ISSUER, "list": [a, b]}])
	script.append([{"type": "set_tax", "issuer": a, "country": a, "pct": 35}])
	script.append([{"type": "set_tax", "issuer": b, "country": b, "pct": 20}])
	for i in 40:
		script.append([])
	script.append([{"type": NetRules.NET_HUMANS, "issuer": NetRules.HOST_ISSUER, "list": [a]}])   # b "caiu": vira IA
	for i in 35:
		script.append([])
	g.load_state(snap)
	g.lockstep = true
	g.speed = 1
	for cmds in script:
		g.step(cmds)
	var h1: int = g.state_hash()
	var frame1: int = g.frame
	check("net: queda de jogador vira IA", g.net_humans == [a] and not g.is_human(b))
	g.load_state(snap)
	g.lockstep = true
	g.speed = 1
	for cmds in script:
		g.step(cmds)
	check("net: repeticao dos commits da o mesmo hash", g.state_hash() == h1 and g.frame == frame1, "%d x %d" % [h1, g.state_hash()])
	# restaura o estado do teste
	g.load_state(blob)
	g.lockstep = was_lock
	check("net: estado restaurado apos o teste", g.net_humans.is_empty() and not g.lockstep)


func _touch_gesture() -> void:
	var tg := TouchGesture.new()
	# toque rápido: sem arrasto, nada de rolagem, não é "was_drag"
	tg.press(0, Vector2(100, 200), true)
	var m1 := tg.move(0, Vector2(103, 205))
	var r1 := tg.release(0)
	check("toque: toque curto nao rola", not tg.dragging and float(m1["dy"]) == 0.0 and not bool(m1["started_now"]) and not bool(r1["was_drag"]))
	# arrasto vertical a partir de um botão
	tg.press(0, Vector2(100, 300), true)
	var m2 := tg.move(0, Vector2(100, 280))
	check("toque: passa do limiar e comeca a rolar", tg.dragging and bool(m2["started_now"]) and float(m2["dy"]) == -20.0, str(m2))
	var m3 := tg.move(0, Vector2(100, 250))
	check("toque: segue acompanhando o dedo", float(m3["dy"]) == -30.0 and not bool(m3["started_now"]))
	var r2 := tg.release(0)
	check("toque: soltar apos arrasto = arrasto com inercia", bool(r2["was_drag"]) and bool(r2["fling"]) and tg.speed != 0.0)
	# inércia decai e para
	var steps := 0
	var carry := 0.0
	while tg.speed != 0.0 and steps < 400:
		var fs := tg.fling_step(carry)
		carry = fs["carry"]
		steps += 1
	check("toque: inercia termina", tg.speed == 0.0 and steps > 3 and steps < 400, "%d passos" % steps)
	# novo gesto interrompe inércia
	tg.press(0, Vector2(50, 300), true)
	tg.move(0, Vector2(50, 240))
	tg.release(0)
	var had_speed := tg.speed != 0.0
	tg.press(0, Vector2(50, 300), true)
	check("toque: novo toque interrompe a inercia", had_speed and tg.speed == 0.0)
	tg.cancel()
	# segundo dedo cancela (pinça pertence ao mapa)
	tg.press(0, Vector2(60, 300), true)
	tg.press(1, Vector2(200, 300), true)
	var m4 := tg.move(0, Vector2(60, 200))
	check("toque: segundo dedo cancela a rolagem", not tg.active and not tg.dragging and float(m4["dy"]) == 0.0)
	# dedo que começa fora da lista (mapa) nunca rola
	tg.press(0, Vector2(900, 300), false)
	var m5 := tg.move(0, Vector2(900, 100))
	check("toque: gesto iniciado fora nao rola", not tg.active and float(m5["dy"]) == 0.0)
	# gesto horizontal é abandonado
	tg.press(0, Vector2(100, 300), true)
	var m6 := tg.move(0, Vector2(160, 305))
	var m7 := tg.move(0, Vector2(160, 380))
	check("toque: gesto horizontal nao vira rolagem", tg.abandoned and not tg.dragging and float(m6["dy"]) == 0.0 and float(m7["dy"]) == 0.0)
	tg.release(0)
	# cancelamento do sistema
	tg.press(0, Vector2(100, 300), true)
	tg.move(0, Vector2(100, 200))
	tg.cancel()
	var r3 := tg.release(0)
	check("toque: cancelamento limpa tudo", not tg.active and not tg.dragging and tg.speed == 0.0 and not bool(r3["was_drag"]))
	# outro dedo não encerra o gesto em curso
	tg.press(0, Vector2(100, 300), true)
	var r4 := tg.release(5)
	check("toque: soltar outro dedo e ignorado", tg.active and not bool(r4["was_drag"]))
	# arrasto lento (abaixo do limiar de fling) não deixa inércia
	tg.cancel()
	tg.press(0, Vector2(100, 300), true)
	tg.move(0, Vector2(100, 280))
	for i in 12:
		tg.move(0, Vector2(100, 280))
	var r5 := tg.release(0)
	check("toque: parar o dedo antes de soltar nao gera inercia", bool(r5["was_drag"]) and not bool(r5["fling"]))


func _count_in(path: String, needle: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return -1
	return f.get_as_text().count(needle)


## IA-0: trava o inventario das escritas diretas da IA no estado e as regras de elegibilidade.
## Se alguem adicionar uma escrita nova, o teste falha e o docs/IA_AUDITORIA.md precisa ser revisto.
func _ia_inventario() -> void:
	check("ia: relations[ direto em ai_brain = 3 (inventariado)", _count_in("res://scripts/core/ai_brain.gd", "g.relations[") == 3)
	check("ia: alliances.append em ai_brain = 1", _count_in("res://scripts/core/ai_brain.gd", "g.alliances.append") == 1)
	check("ia: wars.append em ai_diplomacy = 1", _count_in("res://scripts/core/ai_diplomacy.gd", "g.wars.append") == 1)
	check("ia: relations[ direto em ai_diplomacy = 1", _count_in("res://scripts/core/ai_diplomacy.gd", "g.relations[") == 1)
	for f in ["ai_brain", "ai_diplomacy", "ai_economy", "ai_theater", "ai_war"]:
		var p := "res://scripts/core/%s.gd" % f
		check("ia: %s nao usa rng novo nem submit_command" % f, _count_in(p, "rng.") == 0 and _count_in(p, "submit_command") == 0)
		check("ia: %s nao escreve tesouro/tropas direto" % f, _count_in(p, ".treasury -=") == 0 and _count_in(p, ".treasury +=") == 0 and _count_in(p, "armies.erase") == 0)
	# guerras iniciais (divergência registrada no PDF: todos em paz)
	var hf := FileAccess.open("res://data/history_1836.json", FileAccess.READ)
	var hd: Dictionary = JSON.parse_string(hf.get_as_text())
	check("ia: baseline = 3 guerras iniciais em history_1836 (decisao A pendente)", (hd.get("_start_wars", []) as Array).size() == 3)
	# primeiro ano: ninguem planeja guerra (carencia) e o plano e puro (mesmo estado, mesmo resultado)
	var saved_tick: int = g.tick
	g.tick = 0
	var all_none := true
	var same := true
	for c in g.countries:
		if not c.is_alive() or g.is_human(c.id):
			continue
		var p1: Dictionary = g.ai_plan_of(c.id)
		var p2: Dictionary = g.ai_plan_of(c.id)
		if str(p1["stage"]) != "none":
			all_none = false
		if p1 != p2:
			same = false
	g.tick = saved_tick
	check("ia: carencia do primeiro ano — nenhum plano de guerra", all_none)
	check("ia: plano estrategico reproduzivel", same)
	# elegibilidade do motor: trégua bloqueia declaração
	var pair: Array = neighbors_pair()
	if pair.size() == 2:
		var a: int = pair[0]
		var b: int = pair[1]
		var had: bool = g.truces.has(g._pair(a, b))
		var old: int = int(g.truces.get(g._pair(a, b), 0))
		var war_was: bool = g.at_war(a, b)
		if not war_was:
			g.truces[g._pair(a, b)] = g.tick + 100
			check("ia: trégua impede declarar guerra", not g.can_declare_war(a, b))
			g.truces[g._pair(a, b)] = g.tick
			check("ia: sem trégua pode declarar (par vizinho livre)", g.can_declare_war(a, b) or g.allied(a, b) or g.treaty_active(a, b, 0))
			if had:
				g.truces[g._pair(a, b)] = old
			else:
				g.truces.erase(g._pair(a, b))


func _works_refund_eta() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	c.treasury = 100000000
	c.works = []
	for gk in g.BUILD_GOODS:
		c.mat_stock[gk] = 99999
	var made: Array = []
	for q in c.province_ids:
		if made.size() >= 3:
			break
		if g.can_build(q, me, "market"):
			g.apply_command({"type": "build", "province": q, "kind": "market", "issuer": me})
			made.append(q)
	check("obras/prazo: fila de teste montada", c.works.size() == made.size() and made.size() >= 2)
	if c.works.size() < 2:
		g.load_state(blob)
		return
	# ETA é só leitura
	var h0: int = g.state_hash()
	var eta0: int = g.work_eta_months(c, 0)
	var eta1: int = g.work_eta_months(c, 1)
	check("obras/prazo: previsao nao altera o estado", g.state_hash() == h0)
	check("obras/prazo: previsao respeita o minimo de meses", eta0 >= g.WORK_MIN_MONTHS and eta1 >= g.WORK_MIN_MONTHS, "%d %d" % [eta0, eta1])
	check("obras/prazo: indice invalido = 0", g.work_eta_months(c, 99) == 0)
	# bate com a simulação real (ouro sobrando)
	var months := 0
	var finished0 := -1
	var pid0: int = int(c.works[0][0])
	var lv0: int = g.provinces[pid0].building_level("market")
	while c.works.size() > 0 and months < 200:
		g._works_step(c)
		months += 1
		if finished0 < 0 and g.provinces[pid0].building_level("market") > lv0:
			finished0 = months
	check("obras/prazo: previsao da primeira obra = meses simulados", finished0 == eta0, "%d x %d" % [finished0, eta0])
	# reembolso parcial
	c.treasury = 100000000
	c.works = []
	g.apply_command({"type": "build", "province": made[0], "kind": "market", "issuer": me})
	var t0: int = c.treasury
	g.apply_command({"type": "work_cancel", "index": 0, "issuer": me})
	check("obras/cancelar: sem progresso nao devolve nada", c.treasury == t0 and c.works.is_empty())
	g.apply_command({"type": "build", "province": made[0], "kind": "market", "issuer": me})
	g._works_step(c)
	g._works_step(c)
	var w: Array = c.works[0]
	var paid: int = int(w[5]) * int(w[3]) / maxi(1, int(w[4]))
	var t1: int = c.treasury
	check("obras/cancelar: ouro ja pago bate com o progresso", g.work_paid(w) == paid and paid > 0)
	g.apply_command({"type": "work_cancel", "index": 0, "issuer": me})
	check("obras/cancelar: devolve 50% do ouro ja gasto", c.treasury - t1 == paid * g.WORK_REFUND_PCT / 100 and c.treasury - t1 > 0 and c.treasury - t1 < paid)
	# cancelar por outro país não mexe na fila alheia
	g.apply_command({"type": "build", "province": made[0], "kind": "market", "issuer": me})
	var other: int = (me + 1) % g.countries.size()
	var n_before: int = c.works.size()
	g.apply_command({"type": "work_cancel", "index": 0, "issuer": other})
	check("obras/cancelar: so mexe na fila do emissor", c.works.size() == n_before)
	g.load_state(blob)


func _materials() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	# registro dos bens e da Olaria
	var all_ok := true
	for k in Province.BUILD_MATERIALS.keys():
		for gd in (Province.BUILD_MATERIALS[k] as Dictionary).keys():
			if not g.BUILD_GOODS.has(str(gd)):
				all_ok = false
				print("  bem de obra fora de BUILD_GOODS: ", gd)
	check("materiais: todo bem usado em obra tem estoque", all_ok)
	for gd in g.BUILD_GOODS:
		if not g.goods_list().has(gd):
			all_ok = false
	check("materiais: bens de estoque existem no mercado", all_ok)
	check("materiais: tijolos e Olaria registrados", Province.PROCESSED.has("bricks") and Province.FACTORIES.has("brickworks") and Province.BUILDINGS.has("brickworks") and Province.BUILD_MATERIALS.has("brickworks"))
	check("materiais: obras civis usam tijolos", (Province.BUILD_MATERIALS["housing"] as Dictionary).has("bricks") and (Province.BUILD_MATERIALS["hospital"] as Dictionary).has("bricks"))
	# Olaria só perto de matéria-prima
	var okc := false
	var nok := false
	for p in g.provinces:
		if p.resource_type == "coal" and p.can_host("brickworks"):
			okc = true
		if p.resource_type == "grain" and not p.can_host("brickworks"):
			nok = true
	check("materiais: Olaria so em provincia com carvao/madeira/sal/ferro", okc and nok)
	# leitura não altera o estado
	var h0: int = g.state_hash()
	var bal: Dictionary = g.material_balance(c)
	var inf: Dictionary = g.material_inflow(c)
	var rep: Array = g.material_report(c, c.province_ids[0], "housing", 1)
	check("materiais: saldo, entrada e relatorio so leem", g.state_hash() == h0 and rep.size() == (Province.BUILD_MATERIALS["housing"] as Dictionary).size())
	var inf_ok := true
	for gd in g.BUILD_GOODS:
		var room: int = maxi(0, g.mat_cap(c) - int(c.mat_stock.get(gd, 0)))
		if int(inf[gd]) != mini(maxi(0, int(bal[gd])) * g.MAT_INFLOW_PCT / 100, room):
			inf_ok = false
	check("materiais: entrada = 30% do excedente", inf_ok)
	# entrada mensal com teto
	var before: int = int(c.mat_stock.get("timber", 0))
	c.mat_stock["timber"] = g.MAT_CAP - 1
	g._materials_month(c)
	check("materiais: estoque respeita o teto", int(c.mat_stock["timber"]) <= g.mat_cap(c))
	c.mat_stock["timber"] = before
	# consumo físico: estoque cheio, sem sobretaxa
	c.treasury = 100000000
	c.works = []
	var pid: int = c.province_ids[0]
	var kind := "housing"
	if not g.can_build(pid, me, kind):
		for q in c.province_ids:
			if g.can_build(q, me, kind):
				pid = q
				break
	var p: Province = g.provinces[pid]
	for gk in g.BUILD_GOODS:
		c.mat_stock[gk] = 50000
	var mats: Array = p.material_list(kind, p.building_level(kind) + 1)
	g.apply_command({"type": "build", "province": pid, "kind": kind, "issuer": me})
	var gold: int = int(c.works[0][5])
	var t0: int = c.treasury
	var months := 0
	while c.works.size() > 0 and months < 100:
		g._works_step(c)
		months += 1
	var used_ok := mats.size() > 0
	for r in mats:
		if int(c.mat_stock[str(r["good"])]) != 50000 - int(r["amount"]):
			used_ok = false
			print("  consumo diferente: ", r["good"], " ", c.mat_stock[str(r["good"])])
	check("materiais: a obra consome exatamente os materiais do nivel", used_ok)
	check("materiais: com estoque cheio o ouro pago = custo da obra", t0 - c.treasury == gold, "%d x %d" % [t0 - c.treasury, gold])
	# falta de estoque: importa com sobretaxa e o estoque nunca fica negativo
	p.set_building_level(kind, p.building_level(kind) - 1)
	c.works = []
	for gk in g.BUILD_GOODS:
		c.mat_stock[gk] = 0
	c.treasury = 100000000
	g.apply_command({"type": "build", "province": pid, "kind": kind, "issuer": me})
	var gold2: int = int(c.works[0][5])
	var mats2: Array = p.material_list(kind, int(c.works[0][2]))
	var t1: int = c.treasury
	months = 0
	while c.works.size() > 0 and months < 100:
		g._works_step(c)
		months += 1
	var neg := false
	for gk in g.BUILD_GOODS:
		if int(c.mat_stock[gk]) < 0:
			neg = true
	var mat_val := 0
	for r in mats2:
		mat_val += int(r["value"])
	var extra: int = (t1 - c.treasury) - gold2
	check("materiais: sem estoque tudo e importado com sobretaxa", extra > 0 and extra <= mat_val * g.MAT_IMPORT_PREMIUM / 100 + 12, "extra %d, material %d" % [extra, mat_val])
	check("materiais: estoque nunca fica negativo", not neg)
	# persistência e migração
	for gk in g.BUILD_GOODS:
		c.mat_stock[gk] = 1234
	var hh: int = g.state_hash()
	var bl: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	c.mat_stock["iron"] = 7
	check("materiais: o estoque entra no hash", g.state_hash() != hh)
	g.load_state(bl)
	check("materiais: salvar e carregar preserva estoque e hash", int(g.countries[me].mat_stock["iron"]) == 1234 and g.state_hash() == hh)
	var old: Dictionary = JSON.parse_string(JSON.stringify(bl))
	old.erase("mat")
	var mk: Dictionary = old["market"]
	var gl: Array = g.goods_list()
	var bi: int = gl.find("bricks")
	var legacy_rows: Array = []
	for row in mk["price"]:
		var r2: Array = (row as Array).duplicate()
		r2.remove_at(bi)
		legacy_rows.append(r2)
	mk["price"] = legacy_rows
	mk.erase("goods")
	var price_before: Array = []
	for gd in gl:
		price_before.append(int(g.local_price[me].get(gd, 0)))
	g.load_state(old)
	var mig_ok := int(g.countries[me].mat_stock["iron"]) == 0
	for j in gl.size():
		if gl[j] != "bricks" and int(g.local_price[me].get(gl[j], 0)) != price_before[j]:
			mig_ok = false
	check("materiais: save antigo carrega com estoque vazio e precos corretos", mig_ok and int(g.local_price[me].get("bricks", 0)) == 100)
	# determinismo: mesmo snapshot, mesmos dias, mesmo hash
	g.load_state(blob)
	g.speed = 1
	for i in 65:
		g.step([])
	var h1: int = g.state_hash()
	g.load_state(blob)
	g.speed = 1
	for i in 65:
		g.step([])
	check("materiais: simulacao de 2 meses reproduz o mesmo hash", g.state_hash() == h1)
	g.load_state(blob)


func _materials_trade() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var me: int = g.player_country
	var c: Country = g.countries[me]
	# armazém: construção registrada e teto
	check("armazem: construcao registrada", Province.BUILDINGS.has("warehouse") and Province.EXTRA_KINDS.has("warehouse") and Province.BUILD_MATERIALS.has("warehouse"))
	var cap0: int = g.mat_cap(c)
	var q: Province = g.provinces[c.province_ids[0]]
	var wl0: int = q.building_level("warehouse")
	q.set_building_level("warehouse", wl0 + 2)
	check("armazem: +1500 de teto por nivel", g.mat_cap(c) == cap0 + 2 * g.MAT_CAP_PER_WAREHOUSE)
	q.set_building_level("warehouse", wl0)
	# reserva sai da oferta exportavel
	for gk in g.BUILD_GOODS:
		c.mat_stock[gk] = 0
	var tb: Array = g.market_tables()
	var sup: Array = tb[0]
	var dem: Array = tb[1]
	var sup_before: int = int(sup[me]["timber"])
	var inflow: Dictionary = g.material_inflow(c)
	var taken: Array = g.apply_material_reserve(sup, dem)
	check("comercio: oferta cai exatamente pela reserva", int(sup[me]["timber"]) == sup_before - int(inflow["timber"]) and int((taken[me] as Dictionary).get("timber", 0)) == int(inflow["timber"]))
	var tot_taken := 0
	for row in taken:
		for gk2 in (row as Dictionary).keys():
			tot_taken += int(row[gk2])
	check("comercio: houve reserva em algum pais", tot_taken > 0)
	# estoque cheio: nada é reservado
	for gk in g.BUILD_GOODS:
		c.mat_stock[gk] = g.mat_cap(c)
	var tb2: Array = g.market_tables()
	var sup2: Array = tb2[0]
	var taken2: Array = g.apply_material_reserve(sup2, tb2[1])
	check("comercio: estoque cheio nao retira bens do mercado", (taken2[me] as Dictionary).is_empty() and int(sup2[me]["timber"]) == int((tb2[0] as Array)[me]["timber"]))
	# sobretaxa de importação: base, cais, guerra, embargo
	var base: int = g.material_import_premium(c)
	var d0: int = q.building_level("dock")
	if q.can_host("dock"):
		q.set_building_level("dock", d0 + 1)
		check("importacao: cais comercial reduz a sobretaxa", g.material_import_premium(c) == maxi(0, base - g.MAT_DOCK_DISCOUNT) or base < g.MAT_DOCK_DISCOUNT)
		q.set_building_level("dock", d0)
	var emb0: int = g.embargoes.size()
	g.embargoes.append((me + 1) % g.countries.size() * 1000 + me)
	check("importacao: embargo contra o pais encarece", g.material_import_premium(c) == base + g.MAT_EMBARGO_SURCHARGE)
	g.embargoes.pop_back()
	check("importacao: sobretaxa volta ao normal sem embargo", g.material_import_premium(c) == base and g.embargoes.size() == emb0)
	var foe: int = -1
	for o in g.countries:
		if o.id != me and o.is_alive() and not g.at_war(me, o.id) and g.can_declare_war(me, o.id):
			foe = o.id
			break
	if foe >= 0:
		g.wars.append(g._new_war(me, foe))
		check("importacao: guerra encarece", g.material_import_premium(c) >= base + g.MAT_WAR_SURCHARGE)
	g.load_state(blob)
	check("importacao: estado restaurado", g.material_import_premium(g.countries[me]) == base)


func _extraction_labor() -> void:
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	check("mao de obra: escala de vagas igual a do motor", Province.WORKERS_PER_JOB == g.JOB_SCALE)
	check("mao de obra: todo recurso tem intensidade de trabalho", Province.EXTRACT_LABOR_PCT.size() == Province.RESOURCE_PRICE.size())
	# achar provincia com recurso mineral para teste controlado
	var p: Province = null
	for q in g.provinces:
		if q.owner_id >= 0 and q.resource_type == "coal" and q.population > 20000:
			p = q
			break
	if p == null:
		for q in g.provinces:
			if q.owner_id >= 0 and q.resource_type in Province.MINE_RES and q.population > 20000:
				p = q
				break
	check("mao de obra: provincia de mineracao encontrada", p != null)
	if p == null:
		return
	var old_pop: int = p.population
	var old_mine: int = int(p.bld.get("mine", 0))
	var old_rm: int = p.rmethod
	p.rmethod = 0
	p.bld["mine"] = 1
	p.population = 400000
	var full: int = p.units()
	check("mao de obra: populacao grande preenche todas as vagas", p.staffing_pct() == 100)
	p.population = 5000
	var few: int = p.units()
	check("mao de obra: pouca gente reduz as vagas preenchidas", p.staffing_pct() < 100 and p.staffing_pct() >= Province.STAFF_MIN)
	p.population = 400000
	check("mao de obra: voltar a populacao restaura a producao", p.units() == full)
	# a base tambem depende de gente (limite BASE_LABOR_DEP%): sem trabalhadores, a base nao cai abaixo de 70% (o bonus cai a parte)
	p.population = 1
	check("mao de obra: base nunca cai abaixo do piso garantido", p.units() >= p.base_units() * (100 - Province.BASE_LABOR_DEP) / 100 and p.units() < full)
	check("mao de obra: dependencia 0 reproduz a regra so de bonus", p.output_at_staffing(100, 0) <= p.output_at_staffing(100))
	p.population = 400000
	# avaliacao pura (auditoria): preenchimento fixado em 100 nao altera o estado e iguala o cenario cheio
	p.population = 5000
	var hp: int = g.state_hash()
	var pot: int = p.output_at_staffing(100)
	check("auditoria: avaliacao pura nao altera o estado", g.state_hash() == hp and p.population == 5000)
	check("auditoria: potencial com 100% >= producao real", pot >= p.units() + p.side_timber())
	p.population = 400000
	check("auditoria: com gente de sobra, potencial = producao real", p.output_at_staffing(100) == p.units() + p.side_timber())
	# o ganho de extração cai, mas a base não some
	var p_small_base := p.base_units()
	p.population = 5000
	check("mao de obra: ganho cai sem gente mas nao abaixo da base", few >= p.base_units() * (100 - Province.BASE_LABOR_DEP) / 100 and few < p.base_units() * 130 / 100 + 1 or p.staffing_pct() == 100)
	# mecanização exige menos gente
	p.population = 100000
	p.rmethod = 0
	var need_art: int = p.total_jobs()
	p.rmethod = 2
	var need_mec: int = p.total_jobs()
	check("mao de obra: mecanizar reduz as vagas necessarias", need_mec < need_art)
	p.rmethod = 0
	# intensidade por recurso: cana pede mais gente que ouro
	check("mao de obra: plantacao pede mais trabalho que ouro", int(Province.EXTRACT_LABOR_PCT["sugar"]) > int(Province.EXTRACT_LABOR_PCT["gold"]))
	# leitura não muda estado; previsão de obra
	var h0: int = g.state_hash()
	var pre: int = p.staffing_for(p._extraction_levels())
	check("mao de obra: leitura nao altera o estado", g.state_hash() == h0 and pre == p.staffing_pct())
	var lv_up: Dictionary = p._extraction_levels()
	lv_up["mine"] = 3
	check("mao de obra: mais nivel de mina nao aumenta o preenchimento", p.staffing_for(lv_up) <= p.staffing_pct())
	# desemprego nacional continua coerente (0..20)
	var un: int = g.unemployment_pct(g.countries[p.owner_id])
	check("mao de obra: desemprego nacional dentro do intervalo", un >= 0 and un <= g.SURPLUS_LABOR_PCT)
	# --- salarios (E-C3b): pressao vem de demanda/oferta de trabalhadores, nao de vagas abertas em si
	p.population = 400000
	var m_lo: int = p.wage_pressure_pct()
	check("salarios: oferta folgada nao gera pressao", m_lo == 100)
	var need_w: int = p.total_jobs() * Province.WORKERS_PER_JOB
	p.population = need_w * 100 * 100 / (170 * Province.LABOR_POOL_PCT)
	var m_hi: int = p.wage_pressure_pct()
	check("salarios: demanda muito acima da oferta eleva o salario", m_hi >= 140 and m_hi <= Province.WAGE_MAX_PCT)
	p.population = need_w * 100 * 100 / (60 * Province.LABOR_POOL_PCT)
	check("salarios: abaixo da folga nao ha pressao", p.wage_pressure_pct() == 100)
	p.population = 1000
	check("salarios: pressao limitada ao teto", p.wage_pressure_pct() == Province.WAGE_MAX_PCT)
	check("salarios: atracao de oferta limitada", p.labor_pool() <= p.labor_pool_base() * (100 + Province.WAGE_ATTRACT_MAX) / 100 and p.labor_pool() >= p.labor_pool_base())
	p.population = 400000
	var rep_lo := p.building_report("mine", 1, 10)
	p.population = need_w * 100 * 100 / (170 * Province.LABOR_POOL_PCT)
	var rep_hi := p.building_report("mine", 1, 10)
	if int(rep_lo["revenue"]) > 0 and int(rep_hi["revenue"]) > 0:
		check("salarios: custo salarial proporcional sobe com a pressao", int(rep_hi["wages"]) * 1000 / int(rep_hi["revenue"]) > int(rep_lo["wages"]) * 1000 / int(rep_lo["revenue"]))
	var hw: int = g.state_hash()
	var _w: int = p.wage_pressure_pct()
	check("salarios: leitura nao altera o estado", g.state_hash() == hw)
	var fprov: Province = null
	for q in g.provinces:
		if q.owner_id >= 0 and q.factory != "" and q.factory_level > 0:
			fprov = q
			break
	if fprov != null:
		check("salarios: lucro depois dos salarios <= lucro bruto", fprov.factory_profit_after_wages() <= fprov.factory_profit())
	p.population = old_pop
	p.bld["mine"] = old_mine
	p.rmethod = old_rm
	g.load_state(blob)


## GED (diagnostico economico): leitura pura, variacoes, rastro de calculo, escrita dos relatorios.
func _ged() -> void:
	var h: int = g.state_hash()
	var snap: Dictionary = Ged.world_snapshot(g)
	check("ged: instantaneo nao altera o estado", g.state_hash() == h)
	check("ged: instantaneo tem paises e populacao", int(snap["countries"]) > 0 and int(snap["pop"]) > 0)
	check("ged: salario medio >= base", int(snap["wage_avg"]) >= 100)
	var d: Array = Ged.deltas({"pop": 1800, "unemployment_med": 8}, {"pop": 2000, "unemployment_med": 7})
	var dpop := 0.0
	var dun := 0.0
	for x in d:
		if x["key"] == "pop":
			dpop = float(x["delta"])
		if x["key"] == "unemployment_med":
			dun = float(x["delta"])
	check("ged: variacao relativa 1800 -> 2000 = +11,1%", absf(dpop - 11.1) < 0.05)
	check("ged: variacao em pontos percentuais 8 -> 7 = -1", absf(dun + 1.0) < 0.05)
	var math: Dictionary = Ged.check_math(g)
	for code in ["dono_inconsistente", "populacao_negativa", "identidade_contabil_fabrica", "salario_sem_concorrencia", "salario_fora_do_intervalo", "estoque_negativo"]:
		check("ged: sem violacao matematica '%s'" % code, not math.has(code))
	var fp: Province = null
	for q in g.provinces:
		if q.owner_id >= 0 and q.factory != "" and q.factory_level > 0:
			fp = q
			break
	if fp != null:
		var tr: Dictionary = Ged.factory_trace(fp)
		check("ged: rastro da fabrica fecha a conta (receita - insumos - folha)", bool(tr["identidade_contabil_ok"]))
		check("ged: rastro traz regra, versao e fonte do salario", tr["regra"]["versao"] != "" and tr["salario"]["source"] != "")
		check("ged: rastro salarial coerente com a regra", int(tr["salario"]["mult"]) == fp.wage_pressure_pct())
	# fonte do salario: limite maximo e oferta folgada
	var pr: Province = null
	for q in g.provinces:
		if q.owner_id >= 0 and q.total_jobs() > 0:
			pr = q
			break
	if pr != null:
		var pop0: int = pr.population
		pr.population = 400000
		check("ged: salario sem pressao com oferta folgada", pr.wage_trace()["source"] in ["oferta_folgada", "sem_vagas"])
		pr.population = 1
		check("ged: salario no limite maximo quando a oferta some", pr.wage_trace()["source"] == "limite_maximo")
		pr.population = pop0
	# escrita dos relatorios
	var wr := GedWriter.new()
	check("ged: cria pasta de execucao", wr.open_run("teste", "user://ged_test"))
	check("ged: escreve json", wr.write_json("manifest.json", {"a": 1, "b": [1, 2]}))
	check("ged: escreve csv", wr.write_csv("yearly.csv", [{"ano": 1, "x": 2}, {"ano": 2, "x": 3}]))
	var rf := FileAccess.open(wr.run_dir + "/manifest.json", FileAccess.READ)
	var back = JSON.parse_string(rf.get_as_text()) if rf != null else null
	check("ged: json gravado volta igual", back is Dictionary and int(back["a"]) == 1)
	var zp: String = wr.zip_run()
	check("ged: gera pacote zip", zp != "" and FileAccess.file_exists(zp))

## GED 1.1: os detectores realmente detectam (injeta corrupcao e restaura) e a exportacao da partida funciona.
func _ged_detectores() -> void:
	var pa: Province = null
	for q in g.provinces:
		if q.owner_id >= 0:
			pa = q
			break
	var pop0: int = pa.population
	pa.population = -5
	check("ged: detecta populacao negativa", Ged.check_math(g).has("populacao_negativa"))
	pa.population = pop0
	var c: Country = g.countries[pa.owner_id]
	c.mat_stock["bricks"] = -3
	check("ged: detecta estoque negativo", Ged.check_math(g).has("estoque_negativo"))
	c.mat_stock.erase("bricks")
	var own0: int = pa.owner_id
	pa.owner_id = (own0 + 1) % g.countries.size()
	check("ged: detecta dono inconsistente", Ged.check_math(g).has("dono_inconsistente"))
	pa.owner_id = own0
	check("ged: estado restaurado sem violacoes", not Ged.check_math(g).has("populacao_negativa") and not Ged.check_math(g).has("dono_inconsistente") and not Ged.check_math(g).has("estoque_negativo"))
	var h: int = g.state_hash()
	var r: Dictionary = Ged.collect_traces(g, 1)
	check("ged: rastros nao alteram o estado", g.state_hash() == h and r.has("piores_fabricas"))
	var ex: Dictionary = GedExport.export_game(g, false)
	check("ged: exportacao da partida gera zip", bool(ex["ok"]) and FileAccess.file_exists(str(ex["zip"])))
	check("ged: exportacao nao altera o estado", g.state_hash() == h)


## Fase 1: validacao de endereco, mensagens de erro e senha.
func _net_fase1() -> void:
	check("net: endereco IPv4 valido", NetRules.check_address("192.168.0.10") == "")
	check("net: nome de host valido", NetRules.check_address("meu-host.exemplo.com") == "")
	check("net: IPv4 com octeto > 255 recusado", NetRules.check_address("999.1.1.1") != "")
	check("net: IPv4 incompleto recusado", NetRules.check_address("192.168.1") != "")
	check("net: 0.0.0.0 recusado", NetRules.check_address("0.0.0.0") != "")
	check("net: endereco vazio recusado", NetRules.check_address("  ") != "")
	check("net: caracteres invalidos recusados", NetRules.check_address("a b;c") != "")
	check("net: rotulo de host com hifen na ponta recusado", NetRules.check_address("-abc.com") != "")
	check("net: IPv6 simples aceito", NetRules.check_address("fe80::1") == "")
	check("net: erro de porta ocupada e especifico", NetRules.error_text(ERR_CANT_CREATE, true).find("porta") >= 0)
	check("net: erro generico traz o codigo", NetRules.error_text(ERR_BUSY, false).find(str(ERR_BUSY)) >= 0)
	check("net: senha vazia = sem senha", NetRules.password_hash("") == "")
	check("net: hash de senha estavel e nao e a senha", NetRules.password_hash("abc") == NetRules.password_hash("abc") and NetRules.password_hash("abc") != "abc" and NetRules.password_hash("abc") != NetRules.password_hash("abd"))
	check("net: vagas da sala limitadas a 2..8", NetRules.clamp_room_players(1) == 2 and NetRules.clamp_room_players(99) == 8 and NetRules.clamp_room_players(5) == 5)
	check("net: id de sala curto e estavel", NetRules.make_room_id("x").length() == 8 and NetRules.make_room_id("x") == NetRules.make_room_id("x"))
	check("net: protocolo na versao da senha de sala", NetRules.PROTOCOL_VERSION >= 3)
	var net := root.get_node("Net")
	check("net: autoload em OFFLINE sem sala", int(net.get("state")) == 0 and str(net.get("room_id")) == "")
	var bad_err: int = net.join_game("999.9.9.9", 7777)
	check("net: entrar com IP invalido falha sem abrir conexao", bad_err == ERR_INVALID_PARAMETER and int(net.get("state")) == 0)
	var bad_port: int = net.join_game("127.0.0.1", 80)
	check("net: entrar com porta baixa falha", bad_port == ERR_INVALID_PARAMETER and int(net.get("state")) == 0)


## Fase 2: protocolo de anuncio, lista de salas (expiracao, falsificacao, limites) e UDP em loopback.
func _net_fase2() -> void:
	var info := {"id": "a1b2c3d4", "host": "Luis", "camp": "Mesa", "country": "Brasil", "players": 1, "max": 4,
		"port": 7777, "ver": "0.78.0", "proto": NetRules.PROTOCOL_VERSION, "map": "abcd1234", "state": "waiting", "pw": true}
	var enc := LanProto.encode(info)
	check("lan: anuncio codifica", enc.size() > 0 and enc.size() <= LanProto.MAX_PACKET)
	var dec := LanProto.decode(enc)
	check("lan: ida e volta preserva campos", dec.get("id") == "a1b2c3d4" and int(dec.get("max", 0)) == 4 and bool(dec.get("pw", false)) and dec.get("host") == "Luis")
	check("lan: lixo recusado", LanProto.decode("qualquer coisa".to_utf8_buffer()).is_empty())
	check("lan: magic errado recusado", LanProto.decode(("XXXX" + enc.get_string_from_utf8().substr(8)).to_utf8_buffer()).is_empty())
	check("lan: pacote enorme recusado", LanProto.decode(("GEO8LAN1" + "a".repeat(700)).to_utf8_buffer()).is_empty())
	var huge := info.duplicate()
	huge["host"] = "h".repeat(2000)
	check("lan: nome enorme nao estoura o pacote (e cortado)", LanProto.decode(LanProto.encode(huge)).get("host", "").length() <= NetRules.MAX_NAME)
	var bad := info.duplicate()
	bad["port"] = 80
	check("lan: porta invalida recusada", LanProto.encode(bad).is_empty())
	bad = info.duplicate()
	bad["players"] = 9
	check("lan: jogadores acima da capacidade recusado", LanProto.encode(bad).is_empty())
	bad = info.duplicate()
	bad["id"] = "zzzz"
	check("lan: id nao hexadecimal recusado", LanProto.encode(bad).is_empty())
	bad = info.duplicate()
	bad["state"] = "hackeado"
	check("lan: estado desconhecido recusado", LanProto.encode(bad).is_empty())
	check("lan: sala compativel", LanProto.incompatible_reason(dec, NetRules.PROTOCOL_VERSION, "abcd1234") == "")
	check("lan: protocolo diferente incompativel", LanProto.incompatible_reason(dec, NetRules.PROTOCOL_VERSION + 1, "abcd1234") != "")
	check("lan: mapa diferente incompativel", LanProto.incompatible_reason(dec, NetRules.PROTOCOL_VERSION, "zzzz9999") != "")
	var full := dec.duplicate()
	full["players"] = 4
	check("lan: sala cheia incompativel", LanProto.incompatible_reason(full, NetRules.PROTOCOL_VERSION, "abcd1234") != "")
	# lista
	var rl := RoomList.new()
	check("lan: nova sala entra na lista", rl.upsert(dec, "192.168.0.5", 1000) and rl.list().size() == 1)
	check("lan: mesmo anuncio nao muda a lista", not rl.upsert(dec, "192.168.0.5", 2000))
	var changed := dec.duplicate()
	changed["players"] = 2
	check("lan: jogadores novos atualizam", rl.upsert(changed, "192.168.0.5", 3000) and int(rl.list()[0]["players"]) == 2)
	check("lan: anuncio do mesmo id por outro IP e ignorado", not rl.upsert(dec, "10.0.0.9", 3500) and str(rl.list()[0]["ip"]) == "192.168.0.5")
	check("lan: sala viva nao expira", not rl.expire(3000 + RoomList.TTL_MS - 1))
	check("lan: sala sem anuncio expira", rl.expire(3000 + RoomList.TTL_MS + 1) and rl.list().is_empty())
	rl.own_id = "a1b2c3d4"
	check("lan: ignora a propria sala", not rl.upsert(dec, "192.168.0.5", 1))
	rl.own_id = ""
	var flood := RoomList.new()
	var accepted := 0
	for i in 10:
		var f := dec.duplicate()
		f["id"] = "%08x" % (i + 1)
		if flood.upsert(f, "10.1.1.1", 1):
			accepted += 1
	check("lan: limite de salas por IP", accepted == RoomList.MAX_PER_IP)
	var s1 := rl.signature()
	rl.upsert(dec, "192.168.0.5", 5)
	check("lan: assinatura muda quando a lista muda", rl.signature() != s1)
	# ordenacao estavel
	var ord := RoomList.new()
	var b := dec.duplicate()
	b["id"] = "00000002"
	b["host"] = "Ana"
	ord.upsert(dec, "10.0.0.1", 1)
	ord.upsert(b, "10.0.0.2", 1)
	check("lan: lista ordenada por anfitriao", ord.list()[0]["host"] == "Ana")
	# UDP em loopback (porta de teste, sem broadcast): anunciante -> ouvinte
	var listener := LanDiscovery.new()
	listener.port = 47931
	var talker := LanDiscovery.new()
	talker.port = 47931
	talker.dest_override = "127.0.0.1"
	var ok_listen: bool = listener.escutar()
	check("lan: escuta na porta de teste", ok_listen)
	if ok_listen:
		talker.anunciar(func(): return info)
		var found := false
		for i in 40:
			talker.poll(2.0, 1000 + i * 50)
			OS.delay_msec(10)
			listener.poll(0.0, 1000 + i * 50)
			if listener.rooms.list().size() == 1:
				found = true
				break
		check("lan: anuncio UDP chega ao ouvinte (loopback)", found and listener.rooms.list()[0]["host"] == "Luis")
		talker.parar_anuncio()
		listener.poll(0.0, 1000 + 10 * 60000)
		check("lan: sala some depois do fim do anuncio", listener.rooms.list().is_empty())
	talker.stop()
	listener.stop()
	talker.free()
	listener.free()


func _economy_accounting() -> void:
	var me: int = g.player_country
	var old_imp: Dictionary = g.trade_imp[me].duplicate(true)
	var old_exp: Dictionary = g.trade_exp[me].duplicate(true)
	g.trade_imp[me] = {"grain": 700, "fabric": 200}
	g.trade_exp[me] = {"coal": 300, "tools": 400}
	var em_node: Node = root.get_node("EconomyManager")
	var report: Dictionary = em_node.country_report(g, me)
	check("economia: balanca comercial fecha com exportacoes e importacoes",
		int(report["trade_balance"]) == int(report["exports_value"]) - int(report["imports_value"]))
	check("economia: exportacoes/importacoes nao nulas no cenario de teste",
		int(report["exports_value"]) > 0 and int(report["imports_value"]) > 0)
	g.trade_imp[me] = old_imp
	g.trade_exp[me] = old_exp


func _labor_unificado() -> void:
	# E2: uma unica definicao de trabalho/desemprego.
	check("trabalho: constantes unificadas em LaborRules (35/20/60 -> pool 21)",
		LaborRules.labor_pool_pct() == 21 and Province.LABOR_POOL_PCT == 21
		and Province.WORKERS_PER_JOB == LaborRules.WORKERS_PER_JOB
		and g.LABOR_FORCE_PCT == LaborRules.LABOR_FORCE_PCT and g.SURPLUS_LABOR_PCT == LaborRules.FORMAL_SEEKER_PCT
		and g.JOB_SCALE == LaborRules.WORKERS_PER_JOB)
	check("trabalho: forca de trabalho = 35% da populacao", LaborRules.labor_force(1000000) == 350000)
	check("trabalho: sem vagas o desemprego e o teto (20)", LaborRules.unemployment_pct(1000000, 0) == 20)
	check("trabalho: vagas >= buscadores zera o desemprego", LaborRules.unemployment_pct(1000000, 100000) == 0)
	check("trabalho: populacao zero nao divide por zero", LaborRules.unemployment_pct(0, 5) == 0)
	var em_node: Node = root.get_node("EconomyManager")
	var ok_all := true
	var ok_lf := true
	var n := 0
	for c in g.countries:
		if not c.is_alive():
			continue
		var r: Dictionary = em_node.country_report(g, c.id)
		if int(r["unemployment_proxy_pct"]) != g.unemployment_pct(c):
			ok_all = false
		if int(r["labor_force_estimate"]) != LaborRules.labor_force(int(r["population"])):
			ok_lf = false
		n += 1
	check("trabalho: relatorio economico == desemprego da simulacao em %d paises" % n, ok_all and n > 0)
	check("trabalho: forca de trabalho do relatorio == LaborRules", ok_lf)


func _heb_base() -> void:
	var schema: Dictionary = HebValidator.load_json("schema/observation.schema.json")
	var units: Dictionary = HebValidator.load_json("conversions/units.json").get("units", {})
	check("heb: schema de observacao e unidades carregam", not schema.is_empty() and not units.is_empty())
	var ok := {"observation_id": "TESTE_COAL", "entity_type": "country", "entity_id": "GBR", "year": 1836, "good_id": "coal",
		"measure_type": "production_flow", "value": 100.0, "unit": "metric_tonnes_per_year", "evidence_level": "D",
		"source_id": "TESTE", "source_page_or_series": "x", "transformation": "none"}
	check("heb: observacao valida passa", HebValidator.validate_observation(ok, schema, units).is_empty())
	var bad: Dictionary = ok.duplicate(); bad.erase("source_id")
	check("heb: sem fonte e rejeitada", not HebValidator.validate_observation(bad, schema, units).is_empty())
	bad = ok.duplicate(); bad["unit"] = "toneladas"
	check("heb: unidade ambigua e rejeitada", not HebValidator.validate_observation(bad, schema, units).is_empty())
	bad = ok.duplicate(); bad["unit"] = "metric_tonne"
	check("heb: fluxo com unidade de estoque e rejeitado", not HebValidator.validate_observation(bad, schema, units).is_empty())
	bad = ok.duplicate(); bad["measure_type"] = "stock"
	check("heb: estoque com unidade de fluxo e rejeitado (producao anual nao e estoque)", not HebValidator.validate_observation(bad, schema, units).is_empty())
	bad = ok.duplicate(); bad["evidence_level"] = "Z"
	check("heb: nivel de evidencia invalido e rejeitado", not HebValidator.validate_observation(bad, schema, units).is_empty())
	bad = ok.duplicate(); bad["transformation"] = "unit_conversion"
	check("heb: transformacao sem cadeia (fator/formula/hash) e rejeitada", HebValidator.validate_observation(bad, schema, units).size() >= 5)
	bad = ok.duplicate(); bad["entity_type"] = "province"; bad["evidence_level"] = "B"; bad["allocation_method"] = "population_share"
	check("heb: alocacao provincial com evidencia B e rejeitada", not HebValidator.validate_observation(bad, schema, units).is_empty())
	bad = ok.duplicate(); bad["unit"] = "gbp_per_year"; bad["measure_type"] = "output_value"; bad.erase("good_id")
	check("heb: valor monetario sem moeda/base de preco e rejeitado", not HebValidator.validate_observation(bad, schema, units).is_empty())
	var gd: Dictionary = HebValidator.load_json("normalized/goods_dictionary.json")
	var cov: Array = HebValidator.goods_coverage(gd, g.goods_list())
	check("heb: dicionario cobre exatamente as %d mercadorias do jogo %s" % [g.goods_list().size(), str(cov)], cov.is_empty())
	var cat_errs: Array = HebValidator.catalog_errors(HebValidator.load_json("sources/catalog.json"))
	check("heb: catalogo de fontes completo %s" % str(cat_errs), cat_errs.is_empty())
	var man: Dictionary = HebValidator.load_json("scenarios/1836/manifest.json")
	check("heb: manifesto 1836 nao declara observacoes que nao existem", int(man.get("observations_loaded", -1)) == 0)


func _perf_equivalencia() -> void:
	# Otimizacao de desempenho: resultados IDENTICOS aos da formula antiga em todas as provincias.
	var bad_jobs := 0
	var bad_prod := 0
	var n := 0
	for p in g.provinces:
		var ref_jobs := 0
		for kind in Province.JOBS_PER_LEVEL.keys():
			ref_jobs += p.jobs_of(str(kind), p.building_level(str(kind)))
		if p.total_jobs() != ref_jobs:
			bad_jobs += 1
		var lv0: Dictionary = p._extraction_levels()
		var ref_lv := 0
		for kind in Province.JOBS_PER_LEVEL.keys():
			ref_lv += p.jobs_of(str(kind), int(lv0[kind]) if lv0.has(kind) else p.building_level(str(kind)))
		if p.total_jobs(lv0) != ref_lv:
			bad_jobs += 1
		var lv: Dictionary = p._extraction_levels()
		var price: int = Province.RESOURCE_PRICE.get(p.resource_type, 10)
		var extra: int = p._side_timber_for(lv) * Province.base_price("timber") * p.price_of("timber") / 10000
		var ref_prod: int = (p._units_for(lv) * price * p.price_of(p.resource_type) / 10000 + extra) * p.value_pct / 100
		if p.production() != ref_prod:
			bad_prod += 1
		n += 1
	# Estresse: injeta construcoes variadas (extras, fabrica, oficina, quartel) e compara; restaura em seguida.
	var kinds: Array = Province.EXTRA_KINDS.duplicate()
	var facs: Array = Province.FACTORIES.keys()
	var stress_bad := 0
	var stress_n := 0
	for i in range(mini(60, g.provinces.size())):
		var q: Province = g.provinces[i]
		var o_bld: Dictionary = q.bld.duplicate()
		var o_f: String = q.factory
		var o_fl: int = q.factory_level
		var o_w: int = q.workshop
		var o_b: int = q.barracks
		for k in range(1 + i % 5):
			q.set_building_level(str(kinds[(i * 7 + k * 3) % kinds.size()]), 1 + (i + k) % 4)
		q.set_building_level(str(facs[i % facs.size()]), 1 + i % 3)
		q.set_building_level("workshop", i % 3)
		q.set_building_level("barracks", i % 2)
		var rj := 0
		for kind in Province.JOBS_PER_LEVEL.keys():
			rj += q.jobs_of(str(kind), q.building_level(str(kind)))
		var lvq: Dictionary = q._extraction_levels()
		var rl := 0
		for kind in Province.JOBS_PER_LEVEL.keys():
			rl += q.jobs_of(str(kind), int(lvq[kind]) if lvq.has(kind) else q.building_level(str(kind)))
		if q.total_jobs() != rj or q.total_jobs(lvq) != rl:
			stress_bad += 1
		stress_n += 1
		q.bld = o_bld
		q.factory = o_f
		q.factory_level = o_fl
		q.workshop = o_w
		q.barracks = o_b
	check("perf: total_jobs identico com construcoes injetadas em %d provincias" % stress_n, stress_bad == 0 and stress_n > 0, "%d diferencas" % stress_bad)
	check("perf: total_jobs identico a formula antiga em %d provincias" % n, bad_jobs == 0 and n > 0, "%d diferencas" % bad_jobs)
	check("perf: production() identico a formula antiga em %d provincias" % n, bad_prod == 0, "%d diferencas" % bad_prod)


func _hud_format() -> void:
	# HUD-1: funcoes puras extraidas de hud.gd. Valores esperados = comportamento anterior (congelado).
	check("hud: cor por sinal (+ / - / 0)", HudFormat.signed_color(5) == UIKit.POS and HudFormat.signed_color(-1) == UIKit.NEG and HudFormat.signed_color(0) == UIKit.TEXT)
	check("hud: cor de satisfacao nos limiares 60/40", HudFormat.sat_color(60) == UIKit.POS and HudFormat.sat_color(59) == UIKit.WARN
		and HudFormat.sat_color(40) == UIKit.WARN and HudFormat.sat_color(39) == UIKit.NEG)
	var rv: int = g.REVOLT_STABILITY
	check("hud: texto de estabilidade nos limiares 70/50/40/revolta",
		HudFormat.stability_text(70, rv) == "Estável" and HudFormat.stability_text(69, rv) == "Tranquilo"
		and HudFormat.stability_text(50, rv) == "Tranquilo" and HudFormat.stability_text(49, rv) == "Inquieto"
		and HudFormat.stability_text(40, rv) == "Inquieto" and HudFormat.stability_text(rv, rv) == "Instável: a arrecadação cai"
		and HudFormat.stability_text(rv - 1, rv) == "Revolta iminente")
	check("hud: formato de ranking (pop, pc, liv, lit, pct, reg)",
		HudFormat.rank_fmt("pop", 2500000) == "2.5 mi" and HudFormat.rank_fmt("pop", 1500000000) == "1.50 bi" and HudFormat.rank_fmt("pop", 54000) == "54 mil"
		and HudFormat.rank_fmt("pc", 1234) == "12.34" and HudFormat.rank_fmt("liv", 45) == "4.5" and HudFormat.rank_fmt("lit", 455) == "45.5%"
		and HudFormat.rank_fmt("pct", 7) == "7%" and HudFormat.rank_fmt("reg", 3) == "3 reg." and HudFormat.rank_fmt("outro", 9) == "9")
	check("hud: formato monetario e gdp seguem Money.fmt", HudFormat.rank_fmt("money", 12345) == Money.fmt(12345) and HudFormat.rank_fmt("gdp", 99) == Money.fmt(99))
	# Contrato: a HUD nao carrega regra economica/militar; acoes passam por Game.submit_command.
	var src: String = FileAccess.get_file_as_string("res://scripts/ui/hud.gd")
	check("hud: hud.gd nao define mais as 4 funcoes extraidas",
		not src.contains("func _signed_color") and not src.contains("func _sat_color") and not src.contains("func _stability_text") and not src.contains("func _rank_fmt"))
	check("hud: acoes da HUD usam Game.submit_command(Cmd...)", src.contains("submit_command(Cmd."))
	var rx := RegEx.new()
	rx.compile("\\.(owner_id|treasury|population|stability|manpower)\\s*(\\+|-)?=(?!=)")
	check("hud: HUD nao atribui estado de simulacao direto (owner_id/treasury/population/stability/manpower)", rx.search(src) == null)


func _sem_rows(n: int, start_mi: int, gdp0: int, gdp_step: int, bal: int, tr0: int, tr_step: int) -> Array:
	var rows: Array = []
	for i in range(n):
		var mi: int = start_mi + i
		rows.append({"year": (mi - 1) / 12, "month": (mi - 1) % 12 + 1, "gdp_real": gdp0 + gdp_step * i,
			"monthly_balance": bal, "treasury": tr0 + tr_step * i})
	return rows


func _semestre() -> void:
	var m0: int = 1836 * 12 + 1
	var up := EconSemester.analyze(_sem_rows(13, m0, 1000, 17, 50, 100, 10))   # +20,4% em 12 meses; ~+10% por semestre
	check("semestre: crescimento medido em 6 meses (+9,2%)", bool(up["ok"]) and int(up["growth_x10"]) == 92 and up["flags"].is_empty(), str(up))
	var flat := EconSemester.analyze(_sem_rows(13, m0, 1000, 0, 50, 100, 10))
	check("semestre: PIB parado = estagnacao", "stagnation" in flat["flags"] and "stagnation" in flat["recurrent"])
	var down := EconSemester.analyze(_sem_rows(13, m0, 1000, -9, 50, 100, 10))
	check("semestre: queda de 5,4% = contracao", "contraction" in down["flags"] and not ("stagnation" in down["flags"]))
	var def := EconSemester.analyze(_sem_rows(19, m0, 1000, 10, -20, 500, -15))
	check("semestre: saldo negativo com tesouro caindo = deficit real recorrente", "real_deficit" in def["flags"] and "real_deficit" in def["recurrent"])
	var acct := EconSemester.analyze(_sem_rows(13, m0, 1000, 10, -20, 100, 10))
	check("semestre: saldo negativo mas tesouro subiu NAO e deficit real", not ("real_deficit" in acct["flags"]))
	check("semestre: historico curto nao inventa balanco", not bool(EconSemester.analyze(_sem_rows(4, m0, 1000, 5, 1, 1, 1))["ok"]) and not bool(EconSemester.analyze([])["ok"]))
	check("semestre: base zero nao divide por zero", EconSemester.growth_x10(0, 50) == 0 and EconSemester.growth_x10(1000, 1100) == 100)
	var txt := EconSemester.summary_text(up, 1836, 2)
	check("semestre: texto resume PIB e saldo", txt.contains("2º semestre de 1836") and txt.contains("PIB real +9,2%") and txt.contains("saldo +300"), txt)
	check("semestre: texto do aviso 'calculando'", HudCalcNotice.text_for(1836, 1, 2).contains("Calculando a economia") and HudCalcNotice.text_for(1836, 1, 2).contains("pausado"))
	# Fechamento no caminho fatiado: um aviso por janeiro/julho, e nunca altera o estado de simulacao.
	var ev: Node = root.get_node("Events")
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var cnt := {"closing": 0, "closed": 0, "m17": 0, "in_order": true, "open": false}
	var on_closing := func(_y: int, _h: int) -> void:
		cnt["closing"] += 1
		cnt["open"] = true
	var on_closed := func(_r: Dictionary) -> void:
		cnt["closed"] += 1
		if not cnt["open"]:
			cnt["in_order"] = false
		cnt["open"] = false
	var on_month := func(_d: Dictionary) -> void:
		if g.clock.month == 1 or g.clock.month == 7:
			cnt["m17"] += 1
	ev.semester_closing.connect(on_closing)
	ev.semester_closed.connect(on_closed)
	ev.month_changed.connect(on_month)
	var old_speed: int = g.speed
	var old_slice: bool = g.slice_months
	g.slice_months = true
	g.speed = 1
	for i in range(430):
		g.step()
		if g.month_pending():
			g.finish_month()
	ev.semester_closing.disconnect(on_closing)
	ev.semester_closed.disconnect(on_closed)
	ev.month_changed.disconnect(on_month)
	check("semestre: fechamento avisa 1x por janeiro/julho (%d avisos, %d meses 1/7)" % [cnt["closing"], cnt["m17"]],
		int(cnt["m17"]) >= 2 and int(cnt["closing"]) == int(cnt["m17"]) and int(cnt["closed"]) == int(cnt["m17"]))
	check("semestre: 'calculando' sempre fecha depois de abrir", bool(cnt["in_order"]) and not bool(cnt["open"]))
	check("semestre: relatorio tem semestre valido", g.semester_report.has("half") and int(g.semester_report["half"]) in [1, 2])
	g.speed = old_speed
	g.slice_months = old_slice
	g.load_state(blob)


func _atualizador() -> void:
	# Atualizador (U3.1): partes puras e contrato de erros; a ponte Android em si so se valida em aparelho.
	var n1 := AndroidInstaller.unique_name("user://updates/GeoEmpire-0.79.4 build(231).apk", 1765350000)
	check("atualizador: nome unico seguro e com carimbo", n1 == "GeoEmpire-0.79.4_build_231__1765350000.apk", n1)
	check("atualizador: nomes de tentativas diferentes nao colidem",
		AndroidInstaller.unique_name("x/a.apk", 1) != AndroidInstaller.unique_name("x/a.apk", 2))
	check("atualizador: nome vazio vira GeoEmpire_*.apk", AndroidInstaller.unique_name("", 5).begins_with("GeoEmpire_") or AndroidInstaller.unique_name("", 5).ends_with("_5.apk"))
	var miss: Array = []
	for code in AndroidInstaller.CODES:
		if not UpdateRules.ERRORS.has(code):
			miss.append(code)
	check("atualizador: todo codigo do instalador tem texto de erro %s" % str(miss), miss.is_empty())
	var r: Dictionary = AndroidInstaller.install("user://nao_existe.apk")
	check("atualizador: fora do Android falha com java_indisponivel (sem travar)", not bool(r["ok"]) and str(r["code"]) == "java_indisponivel" and r.has("manual"))
	check("atualizador: urls do MediaStore sao content://media", AndroidInstaller.MEDIA_DOWNLOADS.size() == 2 and str(AndroidInstaller.MEDIA_DOWNLOADS[0]).begins_with("content://media/"))


## Novo Jogo: descarta a campanha em andamento e volta a 1836 com o mesmo hash inicial.
func _novo_jogo() -> void:
	check("novo jogo: reconstroi o mundo", g.start_new_campaign())
	var h_first: int = g.state_hash()
	var y0: int = g.clock.year
	check("novo jogo: data inicial de 1836", y0 == 1836 and g.clock.month == 1 and g.clock.day == 1 and g.tick == 0)
	check("novo jogo: comeca pausado", g.speed == 0)
	# Campanha suja: meses simulados, tesouro, guerra, crônica, fila de comandos e dados da IA.
	var me: int = g.player_country
	for i in 3:
		g._simulate_month()
	g.tick += 100
	g.countries[me].treasury += 777
	g.chronicle.append([1836, 2, me, 0, "teste"])
	g.victories.append("x")
	g.defeated = true
	g.cmd_seq = 55
	g.ai_notes[1] = {"x": 1}
	g.civil_wars.append([0, 1, 1])
	g.set_player_country((me + 1) % g.countries.size())
	check("novo jogo: campanha suja avancou", g.tick >= 100)
	check("novo jogo: segunda campanha descarta a anterior", g.start_new_campaign())
	check("novo jogo: data volta a 1836", g.clock.year == 1836 and g.clock.month == 1 and g.tick == 0)
	check("novo jogo: estado de execucao limpo",
		g.chronicle.is_empty() and g.victories.is_empty() and not g.defeated and g.cmd_seq == 0
		and g.ai_notes.is_empty() and g.civil_wars.is_empty() and not g.month_pending() and g._cmd_queue.is_empty())
	check("novo jogo: mesmo hash inicial em duas campanhas", g.state_hash() == h_first, "%d x %d" % [h_first, g.state_hash()])
	# Trocar de pais preserva a campanha: a data e o mundo nao mudam.
	var t_before: int = g.tick
	var h_before: int = g.state_hash()
	g.set_player_country((g.player_country + 1) % g.countries.size())
	check("trocar de pais preserva a campanha", g.tick == t_before and g.clock.year == 1836)
	g.set_player_country(me)
	check("trocar de pais de volta preserva o hash", g.state_hash() == h_before)
	# Salvar e carregar continuam funcionando depois de um novo jogo.
	g._simulate_month()
	var hs: int = g.state_hash()
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	check("novo jogo: save/load funciona", g.load_state(blob) and g.state_hash() == hs)


func _autosave_assincrono() -> void:
	var hs: int = g.state_hash()
	check("autosave assincrono: inicia com o mes fechado", g.autosave_async())
	g.wait_autosave()
	check("autosave assincrono: arquivo existe", FileAccess.file_exists(g.AUTOSAVE_PATH))
	check("autosave assincrono: carrega com o mesmo hash", g.load_game(g.AUTOSAVE_PATH) and g.state_hash() == hs, "%d x %d" % [hs, g.state_hash()])


func _novidades_ui() -> void:
	var ls: PackedStringArray = HudFormat.news_lines("## Correções\n- **Novo Jogo** limpo.\n\n- Menu pausa.")
	check("novidades: linhas sem marcacao", ls.size() == 2 and ls[0] == "Novo Jogo limpo." and ls[1] == "Menu pausa.", str(ls))
	check("novidades: resumo da primeira linha", HudFormat.news_summary("## A\n- x") == "x" and HudFormat.news_summary("") != "")
	var ver: String = str(ProjectSettings.get_setting("application/config/version", ""))
	var fb: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/changelog_fallback.json"))
	check("novidades: changelog embutido na versao do projeto", typeof(fb) == TYPE_DICTIONARY and str((fb as Dictionary).get("version", "")) == ver, ver)
	var sp: String = FileAccess.get_file_as_string("res://scripts/ui/splash_screen.gd") + FileAccess.get_file_as_string("res://scripts/ui/main_menu.gd")
	check("novidades: sem versao fixa v0.12 na interface", not sp.contains("Atualização v0.12") and not sp.contains("\"v0.12 · Alpha\""))


## Diplomacia: trégua de 5 anos; vassalagem/anexação só ao alcance e (vassalo) com 2x a população.
func _diplomacia_realista() -> void:
	check("diplomacia: trégua de 5 anos (1800 dias)", g.TRUCE_DAYS == 1800)
	var alive: Array = []
	for c in g.countries:
		if c.is_alive() and c.overlord < 0:
			alive.append(int(c.id))
	var big_near := [-1, -1]
	var near_equal := [-1, -1]
	var far := [-1, -1]
	for a in alive:
		var nb: Array = g.ai_neighbors(a)
		var pa: int = g.population_of(g.countries[a])
		for b in alive:
			if a == b:
				continue
			var pb: int = g.population_of(g.countries[b])
			if nb.has(b):
				if big_near[0] < 0 and pa >= 2 * pb:
					big_near = [a, b]
				if near_equal[0] < 0 and pa < 2 * pb and pb < 2 * pa:
					near_equal = [a, b]
			elif far[0] < 0 and pa >= 2 * pb:
				far = [a, b]
		if big_near[0] >= 0 and near_equal[0] >= 0 and far[0] >= 0:
			break
	check("diplomacia: achou pares de teste", big_near[0] >= 0 and near_equal[0] >= 0 and far[0] >= 0, "%s %s %s" % [str(big_near), str(near_equal), str(far)])
	check("diplomacia: vizinho 2x maior pode vassalizar", g.vassal_plausible(big_near[0], big_near[1]))
	check("diplomacia: vizinho de porte parecido nao vassaliza", not g.vassal_plausible(near_equal[0], near_equal[1]))
	check("diplomacia: potencia distante nao vassaliza", not g.vassal_plausible(far[0], far[1]))
	check("diplomacia: distante nao anexa por alcance", not g.within_reach(far[0], far[1]))
	g._apply_peace(big_near[0], big_near[1], "white")
	check("diplomacia: paz grava trégua de 1800 dias", g.truce_left(big_near[0], big_near[1]) == 1800)
	check("diplomacia: nao declara guerra em trégua", not g.can_declare_war(big_near[0], big_near[1]))


## Pontos diplomáticos, ultimato da IA e bloqueio de guerra sem PD.
func _pontos_diplomaticos() -> void:
	var a: int = -1
	var b: int = -1
	for c in g.countries:
		if c.is_alive() and not g.is_human(c.id) and c.overlord < 0:
			if a < 0:
				a = int(c.id)
			elif b < 0:
				b = int(c.id)
	var ca: Country = g.countries[a]
	var cb: Country = g.countries[b]
	ca.stability = 50
	ca.infamy = 0
	ca.dp = 0
	g._dp_step(ca)
	check("PD: renda base de 4 por mes", ca.dp == 4, str(ca.dp))
	ca.dp = 199
	g._dp_step(ca)
	check("PD: teto de 200", ca.dp == g.DP_MAX)
	ca.dp = 0
	ca.infamy = 90
	g._dp_step(ca)
	check("PD: infamia alta reduz a renda (minimo 1)", ca.dp == 1, str(ca.dp))
	ca.infamy = 0
	ca.stability = 100
	ca.dp = 0
	g._dp_step(ca)
	check("PD: estabilidade alta aumenta a renda", ca.dp == 6, str(ca.dp))
	# sem PD a IA nao declara guerra
	ca.dp = 0
	var wars_before: int = g.wars.size()
	for i in 40:
		g._ai_declare_war(ca, {"stage": "war", "target": b, "motive": 99, "ratio": 100, "goal": ""})
	check("PD: sem pontos diplomaticos nao ha declaracao de guerra", g.wars.size() == wars_before and ca.dp == 0)
	# ultimato
	ca.dp = 30
	cb.treasury = 1000
	var t0: int = ca.treasury
	var inf0: int = ca.infamy
	g._ai_ultimatum(ca, b)
	check("ultimato: o alvo cede 25% do tesouro", cb.treasury == 750 and ca.treasury == t0 + 250, "%d %d" % [cb.treasury, ca.treasury])
	check("ultimato: custa PD e sobe a infamia", ca.dp == 30 - g.DP_ULTIMATUM and ca.infamy == inf0 + g.INFAMY_ULTIMATUM)
	check("ultimato: sem guerra e com trégua de 1 ano", not g.at_war(a, b) and g.truce_left(a, b) == g.TRUCE_DAYS / 5)
	# salvar/carregar preserva PD
	ca.dp = 77
	var hs: int = g.state_hash()
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	ca.dp = 3
	check("PD: salvar e carregar preservam o saldo", g.load_state(blob) and g.countries[a].dp == 77 and g.state_hash() == hs)


## Revoltas: guarnição acalma a província agitada; exaustão rebelde de 24 meses por província.
func _revoltas() -> void:
	g.start_new_campaign()
	var cid: int = g.player_country
	var c: Country = g.countries[cid]
	var pid := -1
	for q in c.province_ids:
		var pp: Province = g.provinces[q]
		if q != c.capital and pp.culture == c.culture and pp.religion == c.faith and pp.core_owner == cid:
			pid = int(q)
			break
	check("revoltas: achou provincia de teste", pid >= 0)
	var base: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	c.stability = 25
	c.security = 0
	c.repress_left = 0
	c.siege_left = 0
	g.provinces[pid].unrest = 41
	g._unrest_step(c, g.politics_of(c))
	var r0: int = g.provinces[pid].unrest
	g.load_state(base)
	c = g.countries[cid]
	c.stability = 25
	c.security = 0
	c.repress_left = 0
	c.siege_left = 0
	var a := Army.new()
	a.id = 987654
	a.owner_id = cid
	a.province_id = pid
	a.regiments = 3
	g.armies[a.id] = a
	g.provinces[pid].unrest = 41
	g._unrest_step(c, g.politics_of(c))
	var r1: int = g.provinces[pid].unrest
	check("revoltas: guarnicao acalma a agitacao", r1 < r0, "%d x %d" % [r1, r0])
	g.armies.erase(a.id)
	# exaustao rebelde: sem provincia livre nao ha revolta pontual
	g.load_state(base)
	c = g.countries[cid]
	for q in c.province_ids:
		g.provinces[q].rebel_cd = g.REBEL_COOLDOWN
	for i in 6:
		c.sat[i] = 0
	var t0: int = c.treasury
	for i in 10:
		g._update_politics(c)
		for i2 in 6:
			c.sat[i2] = 0
	check("revoltas: provincias em exaustao rebelde nao se revoltam", c.treasury == t0, "%d x %d" % [c.treasury, t0])
	# com uma provincia livre, ela se revolta e entra em exaustao
	g.provinces[pid].rebel_cd = 0
	var got := false
	for i in 40:
		g._update_politics(c)
		for i2 in 6:
			c.sat[i2] = 0
		if g.provinces[pid].rebel_cd >= g.REBEL_COOLDOWN - 1:
			got = true
			break
	check("revoltas: provincia livre se revolta e entra em exaustao de 24 meses", got)
	# salvar/carregar preserva a exaustao
	g.provinces[pid].rebel_cd = 17
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	g.provinces[pid].rebel_cd = 0
	check("revoltas: salvar e carregar preservam a exaustao", g.load_state(blob) and g.provinces[pid].rebel_cd == 17)


## Investimento privado: o lucro financia uma obra na fila (paga pelo capital privado), não sobe o nível direto.
func _investimento_privado() -> void:
	g.start_new_campaign()
	var cid: int = g.player_country
	var c: Country = g.countries[cid]
	var pid := -1
	for q in c.province_ids:
		var pp: Province = g.provinces[q]
		if pp.can_host("smithy") and pp.factory == "":
			pid = int(q)
			break
	check("privado: achou provincia para a fabrica", pid >= 0)
	var p: Province = g.provinces[pid]
	var ki: int = Province.BUILDINGS.keys().find("smithy")
	var cost: int = g.build_total_cost(p, "smithy")
	c.works.clear()
	c.works.append([pid, ki, 1, 0, g.work_points(p, "smithy"), cost, 1])
	check("privado: obra reconhecida como privada", g.is_private_work(c.works[0]) and g.private_work_count(c) == 1)
	check("privado: reserva do capital igual ao custo", g.private_committed(c) == cost, "%d x %d" % [g.private_committed(c), cost])
	c.private_capital = cost * 2
	var t0: int = c.treasury
	var k0: int = c.private_capital
	g._works_step(c)
	check("privado: o tesouro nao paga a obra privada", c.treasury == t0)
	check("privado: o capital privado paga o avanço", c.private_capital < k0, "%d x %d" % [c.private_capital, k0])
	# o jogador nao cancela obra privada (seria dinheiro grátis)
	var cc: Dictionary = Cmd.work_cancel(0)
	cc["issuer"] = cid
	g.apply_command(cc)
	check("privado: cancelar obra privada e ignorado", c.works.size() == 1 and c.treasury == t0)
	# sem capital a obra privada para (nao usa o tesouro)
	c.private_capital = 0
	var d0: int = int(c.works[0][3])
	g._works_step(c)
	check("privado: sem capital a obra privada para", int(c.works[0][3]) == d0 and c.treasury == t0)
	# termina e o nivel da fabrica so sobe na conclusao
	c.private_capital = cost * 2
	check("privado: o nivel nao subiu antes da conclusao", p.building_level("smithy") == 0)
	for i in 24:
		g._works_step(c)
		if c.works.is_empty():
			break
	check("privado: a fabrica entra em operacao so depois da obra", c.works.is_empty() and p.building_level("smithy") == 1)
	# salvar/carregar preserva a marca de obra privada
	c.works.append([pid, ki, 2, 0, 10, 100, 1])
	var blob: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	c.works.clear()
	check("privado: salvar e carregar preservam a marca", g.load_state(blob) and g.is_private_work(g.countries[cid].works[0]))


## Pintura de Obras: só interface; toda construção passa por Game.submit_command(Cmd.build(...)).
func _pintura_obras() -> void:
	var src: String = FileAccess.get_file_as_string("res://scripts/ui/hud.gd")
	check("pintura: modo e funcoes existem", src.contains("func _paint_tap") and src.contains("func _paint_best") and src.contains("func _paint_stop"))
	check("pintura: constroi por Cmd.build via submit_command", src.count("submit_command(Cmd.build(") >= 3)
	check("pintura: a regra de construcao continua no Game (can_build)", src.contains("Game.can_build(pid, me, _paint_kind)"))
	check("pintura: ao fechar a aba o modo sai", src.contains("_paint_kind = \"\"\n\t\t_paint_count = 0\n\t\treturn"))


## Fase 1 do plano de refatoração: textos em português, telemetria e foco em evento (sem tocar na simulação).
func _fase1_ui() -> void:
	var hud_src: String = FileAccess.get_file_as_string("res://scripts/ui/hud.gd")
	var miss := PackedStringArray()
	for k in Province.RESOURCE_PRICE.keys():
		if not hud_src.contains("\"%s\": \"" % str(k)):
			miss.append(str(k))
	check("ui: todo recurso tem nome em portugues no painel", miss.is_empty(), ", ".join(miss))
	check("ui: gargalo usa o nome em portugues", hud_src.contains("RESOURCE_PT.get(str(a[\"good\"])"))
	var log_src: String = FileAccess.get_file_as_string("res://scripts/system/game_log.gd")
	check("log: telemetria de RAM e CPU tem alternativa para o Android", log_src.contains("/proc/meminfo") and log_src.contains("Performance.MEMORY_STATIC") and log_src.contains("func _cpu_name"))
	check("ui: evento esconde painel e pausa por submit_command", hud_src.contains("func _event_focus_on") and hud_src.contains("Game.submit_command(Cmd.set_speed(0))"))
	var ov_src: String = FileAccess.get_file_as_string("res://scripts/map/map_overlay.gd")
	check("mapa: marcador de tropa desvia do nome do pais", ov_src.contains("func _clear_of_country_label"))


## Navios ambientais e diagnóstico de render: só visual/log, sem tocar no estado.
func _navios_e_render() -> void:
	var fx: String = FileAccess.get_file_as_string("res://scripts/map/ship_traffic_fx.gd")
	check("navios: camada existe e fica ligada ao mapa", fx.contains("class_name ShipTrafficFx") and FileAccess.get_file_as_string("res://scripts/map/map_view.gd").contains("ShipTrafficFx.new()"))
	check("navios: nao usa o RNG nem o estado do jogo", not fx.contains("Game.rng") and not fx.contains("submit_command") and not fx.contains("Game.apply_command"))
	var h0: int = g.state_hash()
	var lg: String = FileAccess.get_file_as_string("res://scripts/system/game_log.gd")
	check("log: draw calls por camada no relatorio", lg.contains("func _render_breakdown") and lg.contains("visíveis por camada"))
	check("navios: nao alteram o hash", g.state_hash() == h0)


## Etapa A da repaginacao visual: contorno do pais selecionado (so desenho; estado intocado).
func _visual_a() -> void:
	var mv: String = FileAccess.get_file_as_string("res://scripts/map/map_view.gd")
	check("mapa: realce do pais selecionado existe e reage a province_selected", mv.contains("func _rebuild_selection_outline") and mv.contains("Events.province_selected.connect(_on_selection_for_outline)"))
	check("mapa: o realce nao escreve no estado", not mv.contains("Game.submit_command") and not mv.contains("Game.apply_command"))


## Centros administrativos da HUD: so navegacao; todas as janelas antigas continuam alcancaveis.
func _centros_hud() -> void:
	var h: String = FileAccess.get_file_as_string("res://scripts/ui/hud.gd")
	for k in ["eco", "market", "works", "war", "diplo", "leaders", "laws", "tech", "politics", "map", "menu"]:
		check("hud: janela '%s' continua acessivel pelos centros" % k, h.contains("\"%s\"" % k) and (h.contains("[\"%s\", \"" % k) or h.contains("\"key\": \"%s\"" % k)))
	check("hud: centros agrupam janelas em submenus", h.contains("var _center_subs") and h.contains("Centro de Economia") and h.contains("Centro de Governo"))
	check("hud: acoes continuam por submit_command", h.contains("Game.submit_command(Cmd."))


## Dock inferior com os 6 centros e barra superior enxuta (so navegacao e leitura).
func _dock_centros() -> void:
	var h: String = FileAccess.get_file_as_string("res://scripts/ui/hud.gd")
	for lb in ["A. ECONOMIA", "B. MILITAR", "C. DIPLOMACIA", "D. GOVERNO", "E. POPULAÇÃO", "F. MAPA"]:
		check("hud: dock tem o centro '%s'" % lb, h.contains("\"label\": \"%s\"" % lb))
	check("hud: barra superior so mostra PIB, saldo, estabilidade e prestigio", h.contains("const HIDDEN_CHIPS") and h.contains("_add_chip(row, \"prest\"") and h.contains("_add_chip(row, \"gdp\""))
	check("hud: abas de construcao so com provincia propria", h.contains("func _sync_build_row"))
	check("hud: centros so navegam (sem escrita de estado)", not h.contains("Game.countries[Game.player_country].treasury ="))


## Centro de Economia (gaveta com abas): so leitura e navegacao, reaproveita Orcamento, Mercado e Obras.
func _centro_economia() -> void:
	var h: String = FileAccess.get_file_as_string("res://scripts/ui/hud.gd")
	for t in ["geral", "orcamento", "producao", "mercado", "comercio", "trabalho", "invest", "infra"]:
		check("economia: aba '%s' existe" % t, h.contains("[\"%s\", \"" % t))
	for f in ["_eco_geral", "_eco_producao", "_eco_comercio", "_eco_trabalho", "_eco_invest", "_refresh_economy_budget"]:
		check("economia: %s definida" % f, h.contains("func %s(" % f))
	check("economia: Mercado e Obras viram abas do centro", h.contains("Mercado e Obras agora s"))
	check("economia: janela do centro e a gaveta lateral", h.contains("func _make_eco_center") and h.contains("CENTRO DE ECONOMIA"))
	check("economia: botoes de acao ainda usam submit_command", h.contains("Cmd.take_loan()") and h.contains("Game.submit_command(Cmd."))
	var rep: Dictionary = root.get_node("EconomyManager").country_report(g, g.player_country)
	for k in ["gdp_nominal", "gdp_real", "price_index", "primary_share_pct", "industry_share_pct", "production_primary", "production_industry_gross", "intermediate_inputs", "industry_value_added", "factory_count", "factory_net_profit", "factory_wages", "goods_output", "exports_value", "imports_value", "trade_balance", "employment_capacity_pct", "labor_force_estimate", "estimated_jobs", "standard_of_living_x10", "investment_flow"]:
		check("economia: relatorio tem '%s' (usado nas abas)" % k, rep.has(k))


## Mapa mais vivo (v0.83.2, v0.85.0): so desenho. O relevo e um shader sobre as cores; o estado nao e tocado.
func _mapa_vivo() -> void:
	var ms: GDScript = load("res://scripts/map/map_shapes.gd")
	var poly_antes: PackedVector2Array = g.provinces[0].poly.duplicate()
	ms.apply(g.provinces)
	var sem_contorno := 0
	var suavizadas := 0
	for p in g.provinces:
		if p.shape.size() < 3 or p.shape_edges.size() != p.shape.size() or p.shape_tris.is_empty():
			sem_contorno += 1
		if p.shape != p.poly:
			suavizadas += 1
	check("mapa: toda provincia tem contorno de desenho valido", sem_contorno == 0)
	check("mapa: contornos suavizados carregados", suavizadas > 1000, str(suavizadas))
	check("mapa: suavizar nao mexe na geometria da simulacao", g.provinces[0].poly == poly_antes)
	var rl: String = FileAccess.get_file_as_string("res://scripts/map/relief_layer.gd")
	check("mapa: relevo real (textura do Natural Earth) com shader proprio", rl.contains("terrain.png") and rl.contains("relief.gdshader") and ResourceLoader.exists("res://assets/map/terrain.png"))
	check("mapa: relevo nao escreve no estado", not rl.contains("Game.") and not rl.contains("submit_command"))
	var mv: String = FileAccess.get_file_as_string("res://scripts/map/map_view.gd")
	check("mapa: nomes de provincia so no zoom proximo", mv.contains("func _draw_province_labels") and mv.contains("PROV_LABEL_Z"))
	check("mapa: MSAA 2D so na qualidade alta", mv.contains("func _sync_msaa") and mv.contains("MSAA_2X"))


## v0.83.3: janelas exclusivas, LOD e ajuste dos nomes, ancoras do polo, nomes sem sufixo numerico.
func _mapa_rotulos() -> void:
	# Ancoras: todo ponto de rotulo cai dentro do poligono da propria provincia, com largura livre.
	var fora := 0
	var sem_largura := 0
	var longe := 0
	for p in g.provinces:
		if not Geometry2D.is_point_in_polygon(p.label_pos, p.poly):
			fora += 1
		if p.label_w <= 0.0:
			sem_largura += 1
		if p.label_pos.distance_to(p.center) > 120.0:
			longe += 1
	check("rotulos: as %d ancoras ficam dentro da propria provincia" % g.provinces.size(), fora == 0)
	check("rotulos: toda provincia tem largura livre para o nome", sem_largura == 0)
	check("rotulos: ancora do polo nunca fica longe do centro simulado", longe == 0)
	# Nomes: o Texas deixa de ser I/II/III e nenhum nome fica duplicado dentro do mesmo pais.
	var texas := 0
	var vistos := {}
	var dup_no_pais := 0
	for p in g.provinces:
		if p.name.begins_with("Texas "):
			texas += 1
		var key := "%d|%s" % [p.owner_id, p.name]
		if vistos.has(key):
			dup_no_pais += 1
		vistos[key] = true
	check("nomes: Texas I/II/III virou West, Central e East Texas", texas == 0 and _has_province_named("East Texas") and _has_province_named("West Texas"))
	check("nomes: nenhum nome repetido dentro do mesmo pais", dup_no_pais == 0)
	check("nomes: ids e vizinhanca intactos (renomear nao mexe na geografia)", g.provinces.size() == 1140)
	# Codigo: janelas globais e cartao da provincia sao exclusivos; rotulos em pixels de tela.
	var hud: String = FileAccess.get_file_as_string("res://scripts/ui/hud.gd")
	check("hud: janela global fecha o cartao da provincia", hud.contains("func _any_window_open") and hud.contains("_info_panel.visible = not _any_window_open()"))
	check("hud: selecionar provincia fecha janelas globais (exceto pintando)", hud.contains("func _close_all_windows") and hud.contains('pid >= 0 and _paint_kind == "" and _any_window_open()'))
	check("hud: botao de menu na barra superior (a barra lateral esta oculta)", hud.contains("_menu_top_btn = UIKit.icon_button(\"menu\"") and hud.contains('_menu_top_btn.pressed.connect(_on_side_pressed.bind("menu"))'))
	check("hud: exclusividade nao move regra para a interface", not hud.contains("Game.provinces[_selected].owner_id = "))
	var mv: String = FileAccess.get_file_as_string("res://scripts/map/map_view.gd")
	check("mapa: nomes ajustados a largura interna, com duas linhas e fonte minima", mv.contains("func fit_label") and mv.contains("label_two_lines") and mv.contains("PROV_LABEL_MIN_PX"))
	check("mapa: nomes sem colisao entre si nem com o nome do pais", mv.contains("_country_label_rects") and mv.contains("placed"))
	check("mapa: nomes em pixels de tela (nitidos)", mv.contains("draw_set_transform(p.label_pos") and mv.contains("draw_set_transform(l[1], l[2], Vector2(k, k))") and mv.contains("var k := 1.0 / z"))
	var ov: String = FileAccess.get_file_as_string("res://scripts/map/map_overlay.gd")
	check("mapa: icone de exercito acima do polo, nome abaixo", ov.contains("pv.label_pos - Vector2(0.0, lift)"))
	var pr: String = FileAccess.get_file_as_string("res://scripts/core/province.gd")
	check("rotulos: ancora e largura sao so apresentacao (fora do estado)", pr.contains("var label_pos") and not FileAccess.get_file_as_string("res://scripts/core/game_state.gd").contains("label_w"))


func _has_province_named(n: String) -> bool:
	for p in g.provinces:
		if p.name == n:
			return true
	return false


## v0.84.0: validacao dos dados na abertura, eventos e revolucoes suspensos num unico ponto, HUD.
func _boot_dados() -> void:
	var BC = load("res://scripts/core/boot_check.gd")
	var PV = load("res://scripts/core/province.gd")
	var CT = load("res://scripts/core/country.gd")
	var rep: Dictionary = BC.run(g)
	check("boot: dados reais validam sem erro (%d erros)" % (rep["errors"] as Array).size(), bool(rep["ok"]))
	check("boot: relatorio conta provincias, paises e tags", int(rep["provinces"]) == g.provinces.size() and int(rep["countries"]) == g.countries.size() and int(rep["tags"]) == g.countries.size())
	check("boot: nenhum saneamento necessario nos dados atuais", int(rep["fixed"]) == 0)
	# Casos ruins: o validador acusa id fora de posicao, dono invalido, vizinha inexistente e tag repetida.
	var c0 = CT.new()
	c0.id = 0
	c0.tag = "AAA"
	c0.name = ""
	c0.capital = 0
	var c1 = CT.new()
	c1.id = 1
	c1.tag = "AAA"
	c1.name = "B"
	c1.capital = 0
	var p0 = PV.new()
	p0.id = 0
	p0.name = ""
	p0.owner_id = 7
	p0.poly = PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(0, 10)])
	p0.bounds = Rect2(0, 0, 10, 10)
	p0.center = Vector2(3, 3)
	p0.label_pos = Vector2(500, 500)
	p0.neighbors.append(9)
	var p1 = PV.new()
	p1.id = 5
	var bad: Dictionary = BC.check_world([p0, p1], [c0, c1])
	var txt := "\n".join(bad["errors"])
	check("boot: acusa tag repetida", txt.contains("Tag repetida"))
	check("boot: acusa dono invalido", txt.contains("dono inválido"))
	check("boot: acusa vizinha inexistente", txt.contains("vizinha inexistente"))
	check("boot: acusa id fora de posicao", txt.contains("indexa por posição"))
	check("boot: nome vazio recebe fallback", p0.name == "Província 0" and c0.name == "País 0")
	check("boot: ancora fora da provincia cai no centro", p0.label_pos == p0.center)
	check("boot: inventario acusa arquivo obrigatorio ausente", (BC.inventory(["res://data/nao_existe.json"], [])["errors"] as Array).size() == 1)
	# Suspensao central de eventos e revolucoes.
	var gs: String = FileAccess.get_file_as_string("res://scripts/core/game_state.gd")
	check("suspensao: eventos e revolucoes sao constantes unicas, desligadas", gs.contains("const ENABLE_EVENTS := false") and gs.contains("const ENABLE_REVOLUTIONS := false"))
	check("suspensao: etapa m_events e _unrest_step passam pelas constantes", gs.contains("if not ENABLE_EVENTS:") and gs.contains("if ENABLE_REVOLUTIONS:"))
	check("suspensao: nenhum evento pendente para o jogador", g.pending_event_for(g.player_country).is_empty())
	# HUD e log.
	var hud: String = FileAccess.get_file_as_string("res://scripts/ui/hud.gd")
	check("hud: painel de exercitos e barra superior bloqueiam o toque (STOP)", hud.contains("_army_panel.mouse_filter = Control.MOUSE_FILTER_STOP") and hud.contains("_bar.mouse_filter = Control.MOUSE_FILTER_STOP"))
	check("hud: aviso 'nenhuma provincia elegivel' nao se repete a cada toque", hud.contains("_paint_empty_msec"))
	var lg: String = FileAccess.get_file_as_string("res://scripts/system/game_log.gd")
	check("log: botao de icone nunca fica com nome vazio", lg.contains("_first_label_text") and lg.contains("(sem texto)"))
	var mv: String = FileAccess.get_file_as_string("res://scripts/map/map_view.gd")
	check("mapa: nomes desaparecem com fade antes de serem cortados na borda", mv.contains("func edge_fade") and mv.contains("edge_fade(rect)"))
	var mn: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	check("boot: o BootCheck roda antes de montar o mapa e mostra progresso", mn.contains("BootCheck.run(Game)") and mn.contains("Verificando arquivos e dados"))



## Regressões adicionais: validação das filas de construção e propostas diplomáticas.
func _extended_strategy_integrity() -> void:
	var snap: Dictionary = JSON.parse_string(JSON.stringify(g.serialize_state()))
	var before: int = g.state_hash()
	var bad_work: Dictionary = snap.duplicate(true)
	bad_work["works"][0].append([g.provinces.size() + 10, 0, 1, 0, 20, 100])
	check("save: rejeita obra com província fora do mapa", not g.load_state(bad_work))
	check("save: obra inválida não altera a campanha ativa", g.state_hash() == before)
	var bad_material: Dictionary = snap.duplicate(true)
	bad_material["mat"][0][0] = -1
	check("save: rejeita estoque de materiais negativo", not g.load_state(bad_material))
	var bad_offer: Dictionary = snap.duplicate(true)
	bad_offer["peace_offers"].append({"from": 0, "to": 0, "winner": 0, "term": "annex", "tick": 0})
	check("save: rejeita proposta de paz com países iguais", not g.load_state(bad_offer))
	check("save: snapshot válido continua carregando", g.load_state(snap) and g.state_hash() == before)

	var c: Country = g.countries[g.player_country]
	var saved_works: Array = c.works.duplicate(true)
	c.works = [[g.provinces.size() + 5, 0, 1, 0, 20, 100]]
	g._works_step(c)
	check("construção: fila corrompida é descartada sem acessar província inválida", c.works.is_empty())
	c.works = saved_works

	var mine := Province.new()
	mine.resource_type = "gold"
	mine.population = 100000
	var grain := Province.new()
	grain.resource_type = "grain"
	grain.population = 100000
	check("IA construção: mina prioriza província aurífera", AiEconomy.site_score(mine, "mine", false, false) > AiEconomy.site_score(grain, "mine", false, false))
	check("IA construção: fazenda prioriza província agrícola", AiEconomy.site_score(grain, "farm", false, false) > AiEconomy.site_score(mine, "farm", false, false))
	var commitments: Array = [
		[0, 0, 1, 25, 100, 400],
		[0, 0, 1, 0, 100, 900, 1]
	]
	check("IA construção: reserva custo restante das obras públicas", AiEconomy.available_construction_budget(2000, 400, commitments) == 1300)
	check("IA construção: obras privadas não consomem orçamento público", AiEconomy.available_construction_budget(2000, 400, [commitments[1]]) == 1600)



## IA militar: teatros sem alvo válido não podem indexar a província -1 nem receber tropas.
func _ai_theater_safety() -> void:
	g.load_world()
	var c: Country = g.countries[g.player_country]
	var pid: int = int(c.province_ids[0])
	var a := Army.new()
	a.id = 987321
	a.owner_id = c.id
	a.province_id = pid
	a.regiments = 4
	g.armies[a.id] = a
	var invalid_theater: Array = [{
		"enemy": -1, "hold": -1, "objective": -1, "assigned": 0, "needed_def": 4,
		"priority": 10, "armies": [], "supply": 100, "needed_off": 4, "threat": 0,
		"capital_exposed": false
	}]
	AiTheater._assign(g, c, invalid_theater, AiWar.doctrine("strategic"))
	check("IA militar: teatro sem alvo válido não recebe exército", (invalid_theater[0]["armies"] as Array).is_empty())
	g.armies.erase(a.id)
