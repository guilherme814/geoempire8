extends SceneTree
## Auditoria de mão de obra (E-C3a): simula 50 anos sem jogador e mede, em 1/5/10/25/50 anos,
## vagas x trabalhadores, preenchimento, perda de produção por falta de gente, mecanização,
## população, expansão industrial e desemprego. Informativo (não falha o CI).
## godot --headless --path . --script tools/labor_audit.gd

const CHECKPOINTS := [1, 5, 10, 25, 50]
var g: Node
var alerts: Array = []
var base: Dictionary = {}


func _initialize() -> void:
	g = root.get_node("Game")
	if not g.loaded:
		g.load_world()
	base = _measure()
	print("LABOR ano  0 | ", _fmt(base))
	var t0 := Time.get_ticks_msec()
	for year in range(1, 51):
		for i in 365:
			g.step()
		if CHECKPOINTS.has(year):
			var m := _measure()
			print("LABOR ano %2d | %s" % [year, _fmt(m)])
			print("LABOR ano %2d | recursos: %s" % [year, _groups(m)])
			_check(year, m)
			print("LABOR tempo decorrido %.0f s" % [float(Time.get_ticks_msec() - t0) / 1000.0])
	print("--- alertas de mao de obra ---")
	for a in alerts:
		print("LABOR-ALERT ", a)
	print("LABOR-DONE ", alerts.size(), " alertas")
	quit(0)


func _group_of(res: String) -> String:
	if res in Province.MINE_RES:
		return "minerais"
	if res == "timber":
		return "madeira"
	if res in ["grain", "livestock", "fish"]:
		return "alimentos"
	return "plantacoes_e_outros"


func _measure() -> Dictionary:
	var ext_n := 0
	var under100 := 0
	var under50 := 0
	var at_min := 0
	var st_sum := 0
	var jobs_w := 0
	var pool_w := 0
	var out := 0
	var lost := 0
	var mech := 0
	var pop := 0
	var fact_lv := 0
	var ext_lv := 0
	var blds := 0
	var groups := {"minerais": 0, "madeira": 0, "alimentos": 0, "plantacoes_e_outros": 0}
	for p in g.provinces:
		if p.owner_id < 0:
			continue
		pop += p.population
		var lv: Dictionary = p._extraction_levels()
		var labor := int(lv["mine"]) + int(lv["farm"]) + int(lv["logging"]) + int(lv["workshop"])
		fact_lv += p.factory_level
		ext_lv += labor
		for k in Province.EXTRA_KINDS:
			blds += int(p.bld.get(k, 0))
		jobs_w += p.total_jobs() * Province.WORKERS_PER_JOB
		pool_w += p.labor_pool()
		var u: int = p.units() + p.side_timber()
		out += u
		groups[_group_of(p.resource_type)] = int(groups[_group_of(p.resource_type)]) + u
		if labor > 0:
			ext_n += 1
			var st: int = p.staffing_pct()
			st_sum += st
			if st < 100:
				under100 += 1
			if st < 50:
				under50 += 1
			if st <= Province.STAFF_MIN:
				at_min += 1
			if p.rmethod > 0:
				mech += 1
			# produção potencial com gente de sobra (população fictícia enorme; restaura depois)
			var old_pop: int = p.population
			p.population = 2000000000
			var pot: int = p.units() + p.side_timber()
			p.population = old_pop
			lost += maxi(0, pot - u)
	var un: Array = []
	for c in g.countries:
		if c.is_alive():
			un.append(g.unemployment_pct(c))
	un.sort()
	return {"ext_n": ext_n, "under100": under100, "under50": under50, "at_min": at_min,
		"st_avg": st_sum / maxi(1, ext_n), "jobs_w": jobs_w, "pool_w": pool_w, "out": out, "lost": lost,
		"mech": mech, "pop": pop, "fact_lv": fact_lv, "ext_lv": ext_lv, "blds": blds, "groups": groups,
		"un_med": int(un[un.size() / 2]), "un_max": int(un[un.size() - 1]), "n": un.size()}


func _fmt(m: Dictionary) -> String:
	return "paises %d | pop %d | prov. extrativas %d (preench. medio %d%%, <100%%: %d, <50%%: %d, no minimo: %d) | vagas(trab.) %d x pool %d (%d%%) | producao %d, perdida por falta de gente %d (%d%%) | mecanizadas %d | niveis: extracao %d, fabricas %d, outras %d | desemp med %d max %d" % [
		m["n"], m["pop"], m["ext_n"], m["st_avg"], m["under100"], m["under50"], m["at_min"], m["jobs_w"], m["pool_w"],
		int(m["pool_w"]) * 100 / maxi(1, int(m["jobs_w"])), m["out"], m["lost"], int(m["lost"]) * 100 / maxi(1, int(m["out"]) + int(m["lost"])),
		m["mech"], m["ext_lv"], m["fact_lv"], m["blds"], m["un_med"], m["un_max"]]


func _groups(m: Dictionary) -> String:
	var parts: Array = []
	var gk: Array = (m["groups"] as Dictionary).keys()
	gk.sort()
	for k in gk:
		parts.append("%s %d" % [k, m["groups"][k]])
	return ", ".join(parts)


func _check(year: int, m: Dictionary) -> void:
	var lost_pct: int = int(m["lost"]) * 100 / maxi(1, int(m["out"]) + int(m["lost"]))
	if year >= 10 and lost_pct >= 25:
		alerts.append("ano %d: %d%% da producao extrativa perdida por falta de gente" % [year, lost_pct])
	if year >= 10 and int(m["ext_n"]) > 0 and int(m["at_min"]) * 100 / int(m["ext_n"]) >= 20:
		alerts.append("ano %d: %d%% das provincias extrativas no piso de preenchimento" % [year, int(m["at_min"]) * 100 / int(m["ext_n"])])
	if int(m["pop"]) * 100 < int(base["pop"]) * 80:
		alerts.append("ano %d: populacao mundial caiu mais de 20%% (%d -> %d)" % [year, base["pop"], m["pop"]])
	if int(m["out"]) * 100 < int(base["out"]) * 70:
		alerts.append("ano %d: producao extrativa caiu mais de 30%% (%d -> %d)" % [year, base["out"], m["out"]])
	if year >= 25 and int(m["ext_lv"]) <= int(base["ext_lv"]):
		alerts.append("ano %d: nenhuma expansao extrativa em 25 anos (niveis %d -> %d)" % [year, base["ext_lv"], m["ext_lv"]])
	if year >= 25 and int(m["fact_lv"]) <= int(base["fact_lv"]):
		alerts.append("ano %d: nenhuma expansao industrial em 25 anos (fabricas %d -> %d)" % [year, base["fact_lv"], m["fact_lv"]])
	if int(m["un_med"]) >= 18:
		alerts.append("ano %d: desemprego mediano muito alto (%d)" % [year, m["un_med"]])
