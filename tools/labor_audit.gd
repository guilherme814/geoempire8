extends SceneTree
## Auditoria de mão de obra (E-C3a): simula 50 anos sem jogador e mede, em 1/5/10/25/50 anos,
## vagas x trabalhadores, preenchimento, perda de produção por falta de gente, mecanização,
## população, expansão industrial e desemprego. Informativo (não falha o CI).
## godot --headless --path . --script tools/labor_audit.gd

const CHECKPOINTS := [1, 5, 10, 15, 20, 25, 30, 40, 50]
var g: Node
var alerts: Array = []
var mode := "on"   # on = pressao salarial ativa; off = desativada (A/B sistemico; argumento '-- off')
var base: Dictionary = {}


func _initialize() -> void:
	g = root.get_node("Game")
	if OS.get_cmdline_user_args().has("off"):
		mode = "off"
		Province.wage_pressure_on = false
	print("LABOR-MODE pressao salarial: ", mode)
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
		if year % 5 == 0 or year == 1:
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
			_counterfactual(year)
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


const TAX_REF := 10   # imposto de referencia para relatorios das fabricas (igual em todas as medicoes)


## Teste 1 (contrafactual controlado): MESMO estado, calcula o resultado com e sem pressao salarial,
## sem alterar nada (a chave e restaurada). Mede o efeito direto; o efeito sistemico vem de comparar
## as duas execucoes longas (`-- off`). Os dois testes nao se misturam.
func _counterfactual(year: int) -> void:
	var orig: bool = Province.wage_pressure_on
	var h: int = g.state_hash()
	var res := {}
	for flag in [true, false]:
		Province.wage_pressure_on = flag
		var r := {"ext_out": 0, "ext_n": 0, "st_sum": 0, "bill": 0, "jobs_w": 0, "inv": 0, "sectors": {}}
		for p in g.provinces:
			if p.owner_id < 0:
				continue
			var lv: Dictionary = p._extraction_levels()
			if int(lv["mine"]) + int(lv["farm"]) + int(lv["logging"]) + int(lv["workshop"]) > 0:
				r["ext_out"] += p.units() + p.side_timber()
				r["ext_n"] += 1
				r["st_sum"] += p.staffing_pct()
			for kind in Province.WAGE_PCT.keys():
				var level: int = p.building_level(str(kind))
				if level > 0:
					r["bill"] += int(p.building_report(str(kind), level, TAX_REF)["wages"])
					r["jobs_w"] += p.jobs_of(str(kind), level) * Province.WORKERS_PER_JOB
			if p.factory != "" and p.factory_level > 0:
				var rp: Dictionary = p.building_report(p.factory, p.factory_level, TAX_REF)
				var s: Dictionary = r["sectors"]
				if not s.has(p.factory):
					s[p.factory] = {"n": 0, "rev": 0, "inp": 0, "wag": 0, "op": 0, "tax": 0, "state": 0, "loss": 0, "inv": 0}
				var x: Dictionary = s[p.factory]
				x["n"] += 1
				x["rev"] += int(rp["revenue"])
				x["inp"] += int(rp["inputs_cost"])
				x["wag"] += int(rp["wages"])
				x["op"] += int(rp["operating"])
				x["tax"] += int(rp["tax"])
				x["state"] += int(rp["state_income"])
				if int(rp["operating"]) < 0:
					x["loss"] += 1
				x["inv"] += maxi(0, p.factory_profit_after_wages())
				r["inv"] += maxi(0, p.factory_profit_after_wages())
		res[flag] = r
	# causa dos prejuizos: classificar cada fabrica deficitaria COM pressao
	var cat_a := 0   # receita < insumos: deficit mesmo sem salario
	var cat_b := 0   # receita >= insumos, mas a folha base ja gera deficit
	var cat_c := 0   # deficit so por causa da pressao salarial
	for p in g.provinces:
		if p.owner_id < 0 or p.factory == "" or p.factory_level <= 0:
			continue
		Province.wage_pressure_on = true
		var on: Dictionary = p.building_report(p.factory, p.factory_level, TAX_REF)
		if int(on["operating"]) >= 0:
			continue
		Province.wage_pressure_on = false
		var off: Dictionary = p.building_report(p.factory, p.factory_level, TAX_REF)
		if int(on["revenue"]) < int(on["inputs_cost"]):
			cat_a += 1
		elif int(off["operating"]) < 0:
			cat_b += 1
		else:
			cat_c += 1
	Province.wage_pressure_on = orig
	if h != g.state_hash():
		alerts.append("ano %d: o contrafactual alterou o estado" % year)
	var a: Dictionary = res[true]
	var b: Dictionary = res[false]
	print("LABOR-CF ano %2d | extracao: producao com %d x sem %d (dif %d) | preench. medio com %d%% x sem %d%%" % [year, a["ext_out"], b["ext_out"], int(a["ext_out"]) - int(b["ext_out"]), int(a["st_sum"]) / maxi(1, int(a["ext_n"])), int(b["st_sum"]) / maxi(1, int(b["ext_n"]))])
	print("LABOR-CF ano %2d | folha total com %d x sem %d (+%d%%) | folha por vaga-trabalhador (milesimos) com %d x sem %d | investimento privado potencial com %d x sem %d" % [year, a["bill"], b["bill"], (int(a["bill"]) - int(b["bill"])) * 100 / maxi(1, int(b["bill"])), int(a["bill"]) * 1000 / maxi(1, int(a["jobs_w"])), int(b["bill"]) * 1000 / maxi(1, int(b["jobs_w"])), a["inv"], b["inv"]])
	print("LABOR-CF ano %2d | prejuizos com pressao por causa: receita<insumos %d, folha base %d, so pressao %d" % [year, cat_a, cat_b, cat_c])
	if year == 10 or year == 25 or year == 50:
		var names: Array = (a["sectors"] as Dictionary).keys()
		names.sort()
		for k in names:
			var xa: Dictionary = a["sectors"][k]
			var xb: Dictionary = b["sectors"].get(k, xa)
			print("LABOR-SETOR ano %2d %-10s n=%3d | receita %d insumos %d folha %d (sem pressao %d) | operacional %d (sem %d) | prejuizo %d (sem %d) | imposto ao Estado %d (sem %d)" % [year, k, xa["n"], xa["rev"], xa["inp"], xa["wag"], xb["wag"], xa["op"], xb["op"], xa["loss"], xb["loss"], xa["state"], xb["state"]])
