extends SceneTree
## Auditoria de mão de obra (E-C3a): simula 50 anos sem jogador e mede, em 1/5/10/25/50 anos,
## vagas x trabalhadores, preenchimento, perda de produção por falta de gente, mecanização,
## população, expansão industrial e desemprego. Informativo (não falha o CI).
## godot --headless --path . --script tools/labor_audit.gd

const CHECKPOINTS := [1, 5, 10, 15, 20, 25, 30, 40, 50]
var g: Node
var alerts: Array = []
var base: Dictionary = {}


func _initialize() -> void:
	g = root.get_node("Game")
	if not g.loaded:
		g.load_world()
	var h0: int = g.state_hash()
	base = _measure()
	print("LABOR pureza da medicao (hash antes/depois igual): ", h0 == g.state_hash())
	print("LABOR ano  0 | ", _fmt(base))
	var t0 := Time.get_ticks_msec()
	var tseg := t0
	for year in range(1, 51):
		PerfMonitor.clear()
		var ty := Time.get_ticks_usec()
		for i in 365:
			g.step()
		var yms: float = float(Time.get_ticks_usec() - ty) / 1000.0
		var stage_sum := 0.0
		var items: Array = []
		for sn in g.STAGE_NAMES:
			var sm: Dictionary = PerfMonitor.summary(sn)
			var tot: float = float(sm["avg"]) * float(sm["n"])
			stage_sum += tot
			items.append([tot, str(sn)])
		items.sort_custom(func(x, y): return x[0] > y[0])
		var top := PackedStringArray()
		for k in mini(4, items.size()):
			top.append("%s %.0f" % [items[k][1], items[k][0]])
		print("LABOR-PERF ano %2d: %.0f ms no ano, %.0f ms em etapas mensais (ms/ano: %s)" % [year, yms, stage_sum, ", ".join(top)])
		if CHECKPOINTS.has(year):
			var m := _measure()
			var hh: int = g.state_hash()
			_measure()
			if hh != g.state_hash():
				alerts.append("ano %d: a medicao alterou o estado (hash mudou)" % year)
			print("LABOR ano %2d | %s" % [year, _fmt(m)])
			print("LABOR ano %2d | recursos: %s" % [year, _groups(m)])
			print("LABOR ano %2d | salarios: provincias com emprego %d, com pressao %d, >=+25%% %d, media %d%%, maximo %d%% | fabricas %d: folha %d%% da receita, %d com prejuizo operacional" % [year, m["w_n"], m["w_press"], m["w_high"], m["w_avg"], m["w_max"], m["f_n"], int(m["f_wages"]) * 100 / maxi(1, int(m["f_rev"])), m["f_loss"]])
			_check(year, m)
			print("LABOR tempo: etapa ate o ano %d = %.0f s, acumulado %.0f s" % [year, float(Time.get_ticks_msec() - tseg) / 1000.0, float(Time.get_ticks_msec() - t0) / 1000.0])
			tseg = Time.get_ticks_msec()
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
	var pot_sum := 0
	var lost_n := 0
	var lost_old := 0
	var w_n := 0
	var w_press := 0
	var w_high := 0
	var w_max := 100
	var w_sum := 0
	var f_rev := 0
	var f_wages := 0
	var f_loss := 0
	var f_n := 0
	var ext_out := 0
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
		if p.total_jobs() > 0:
			var wm: int = p.wage_pressure_pct()
			w_n += 1
			w_sum += wm
			if wm > 100:
				w_press += 1
			if wm >= 125:
				w_high += 1
			w_max = maxi(w_max, wm)
		if p.factory != "" and p.factory_level > 0:
			var rp: Dictionary = p.building_report(p.factory, p.factory_level, 10)
			f_n += 1
			f_rev += int(rp["revenue"])
			f_wages += int(rp["wages"])
			if int(rp["operating"]) < 0:
				f_loss += 1
		pool_w += p.labor_pool()
		var u: int = p.units() + p.side_timber()
		out += u
		groups[_group_of(p.resource_type)] = int(groups[_group_of(p.resource_type)]) + u
		if labor > 0:
			ext_n += 1
			ext_out += u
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
			# Cenário B (puro, nada é alterado): mesmas construções, população e recursos, com o
			# preenchimento fixado em 100%. A diferença para o cenário A é só a falta de trabalhadores.
			var pot: int = p.output_at_staffing(100)
			var old_real: int = p.output_at_staffing(p.staffing_pct(), 0)   # regra anterior (so bonus)
			lost_old += maxi(0, pot - old_real)
			pot_sum += pot
			lost += maxi(0, pot - u)
			if pot > u:
				lost_n += 1
	var un: Array = []
	for c in g.countries:
		if c.is_alive():
			un.append(g.unemployment_pct(c))
	un.sort()
	return {"ext_n": ext_n, "under100": under100, "under50": under50, "at_min": at_min,
		"st_avg": st_sum / maxi(1, ext_n), "jobs_w": jobs_w, "pool_w": pool_w, "out": out, "lost": lost,
		"pot": pot_sum, "lost_n": lost_n, "lost_old": lost_old, "w_n": w_n, "w_press": w_press, "w_high": w_high, "w_max": w_max, "w_avg": w_sum / maxi(1, w_n), "f_n": f_n, "f_rev": f_rev, "f_wages": f_wages, "f_loss": f_loss, "ext_out": ext_out, "mech": mech, "pop": pop, "fact_lv": fact_lv, "ext_lv": ext_lv, "blds": blds, "groups": groups,
		"un_med": int(un[un.size() / 2]), "un_max": int(un[un.size() - 1]), "n": un.size()}


func _fmt(m: Dictionary) -> String:
	return "paises %d | pop %d | prov. extrativas %d (preench. medio %d%%, <100%%: %d, <50%%: %d, no minimo: %d) | vagas(trab.) %d x pool %d (%d%%) | producao das extrativas %d, potencial c/ 100%% %d, perda por falta de trabalhadores %d (%d%%) em %d provincias [so bonus (regra anterior): %d] | mecanizadas %d | niveis: extracao %d, fabricas %d, outras %d | desemp med %d max %d" % [
		m["n"], m["pop"], m["ext_n"], m["st_avg"], m["under100"], m["under50"], m["at_min"], m["jobs_w"], m["pool_w"],
		int(m["pool_w"]) * 100 / maxi(1, int(m["jobs_w"])), m["ext_out"], m["pot"], m["lost"], int(m["lost"]) * 100 / maxi(1, int(m["pot"])), m["lost_n"], m["lost_old"],
		m["mech"], m["ext_lv"], m["fact_lv"], m["blds"], m["un_med"], m["un_max"]]


func _groups(m: Dictionary) -> String:
	var parts: Array = []
	var gk: Array = (m["groups"] as Dictionary).keys()
	gk.sort()
	for k in gk:
		parts.append("%s %d" % [k, m["groups"][k]])
	return ", ".join(parts)


func _check(year: int, m: Dictionary) -> void:
	# Alertas apenas descritivos; os limites abaixo sao marcadores de leitura, nao metas.
	var lost_pct: int = int(m["lost"]) * 100 / maxi(1, int(m["pot"]))
	if year >= 10 and lost_pct >= 15:
		alerts.append("ano %d: %d%% do potencial extrativo perdido por falta de trabalhadores" % [year, lost_pct])
	if year >= 10 and int(m["ext_n"]) > 0 and int(m["at_min"]) * 100 / int(m["ext_n"]) >= 15:
		alerts.append("ano %d: %d%% das provincias extrativas no piso de preenchimento" % [year, int(m["at_min"]) * 100 / int(m["ext_n"])])
	if int(m["pop"]) * 100 < int(base["pop"]) * 80:
		alerts.append("ano %d: populacao mundial caiu mais de 20%%" % year)
	if int(m["out"]) * 100 < int(base["out"]) * 70:
		alerts.append("ano %d: producao extrativa caiu mais de 30%% sobre o ano 0" % year)
