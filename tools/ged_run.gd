extends SceneTree
## GED — execução diagnóstica. Simula N anos sem jogador e grava uma pasta de relatórios:
##   manifest.json, yearly.csv, economic_summary.json, anomalies.json, traces.json, perf.csv (+ .zip)
## godot --headless --path . --script tools/ged_run.gd -- [on|off] [years=50] ; saída em $GED_OUT
## `off` desativa a pressão salarial (execução A/B declarada no manifest). Informativo: não falha o CI.

const CHECKPOINTS := [1, 5, 10, 15, 20, 25, 30, 40, 50]
var g: Node
var w := GedWriter.new()
var rows: Array = []
var perf_rows: Array = []
var summary: Array = []
var anomalies := {"matematicas": {}, "alertas_parametro_estimado": [], "informativos": [], "desempenho": []}
var traces: Array = []
var prev_snap: Dictionary = {}
var first_snap: Dictionary = {}
var loss_streak := 0
var floor_years := {}   # provincia -> anos seguidos no piso de preenchimento


func _initialize() -> void:
	g = root.get_node("Game")
	var mode := "on"
	var years := 50
	var offset_days := 0   # passos extras antes de medir: perturbacao deterministica para estimar ruido de trajetoria
	for a in OS.get_cmdline_user_args():
		if a == "off":
			mode = "off"
		elif str(a).begins_with("years="):
			years = clampi(int(str(a).substr(6)), 1, 100)
		elif str(a).begins_with("offset="):
			offset_days = clampi(int(str(a).substr(7)), 0, 365)
	Province.wage_pressure_on = (mode == "on")
	if not g.loaded:
		g.load_world()
	if not w.open_run(mode + ("_o%d" % offset_days if offset_days > 0 else "")):
		print("GED-ERROR nao foi possivel criar a pasta de saida")
		quit(0)
		return
	var h0: int = g.state_hash()
	for _i in offset_days:
		g.step()
	first_snap = Ged.world_snapshot(g)
	prev_snap = first_snap
	_manifest(mode, years, h0, offset_days)
	print("GED-RUN ", w.run_name, " modo=", mode, " anos=", years, " hash_inicial=", h0)
	var t0 := Time.get_ticks_msec()
	var prev_year_snap: Dictionary = first_snap
	for year in range(1, years + 1):
		PerfMonitor.clear()
		var ty := Time.get_ticks_usec()
		for i in 365:
			g.step()
		var yms: float = float(Time.get_ticks_usec() - ty) / 1000.0
		var ts := Time.get_ticks_usec()
		var snap: Dictionary = Ged.world_snapshot(g)
		snap["ano"] = year
		rows.append(snap)
		var snap_ms: float = float(Time.get_ticks_usec() - ts) / 1000.0
		perf_rows.append({"ano": year, "ms_simulacao": int(yms), "ms_instantaneo_ged": int(snap_ms),
			"ms_por_1000_provincias": int(yms * 1000.0 / maxf(1.0, float(snap["prov_owned"]))),
			"memoria_mb": int(OS.get_static_memory_usage() / 1048576), "entidades_paises": snap["countries"],
			"entidades_provincias": snap["prov_owned"], "fabricas": snap["fact_n"]})
		_year_alerts(year, snap, prev_year_snap)
		prev_year_snap = snap
		if CHECKPOINTS.has(year):
			var hh: int = g.state_hash()
			var math: Dictionary = Ged.check_math(g)
			if hh != g.state_hash():
				_merge_math({"leitura_alterou_estado": {"nivel": "critico", "tipo": "quebra_de_regra", "base": "matematica", "count": 1, "exemplos": ["ano %d" % year]}})
			_merge_math(math)
			summary.append({"ano": year, "indicadores": snap, "variacao_vs_ano_anterior_registrado": Ged.deltas(prev_snap, snap),
				"variacao_vs_inicio": Ged.deltas(first_snap, snap)})
			prev_snap = snap
			if year == 10 or year == 25 or year == years:
				_traces(year)
			print("GED ano %2d | pop %d paises %d desemp %d%% fabricas %d (prejuizo %d%%) folha/receita %d%% pressao %d%% escassez %d%% | %.0f s" % [
				year, snap["pop"], snap["countries"], snap["unemployment_med"], snap["fact_n"], snap["fact_loss_pct"],
				snap["wage_share_pct"], snap["wage_press_pct"], snap["shortage_pct"], float(Time.get_ticks_msec() - t0) / 1000.0])
	_finish(years, t0)
	quit(0)


func _manifest(mode: String, years: int, h0: int, offset_days: int) -> void:
	w.write_json("manifest.json", {
		"formato": 1, "execucao": w.run_name, "modo": mode, "anos": years,
		"versao_jogo": str(ProjectSettings.get_setting("application/config/version", "?")),
		"commit": OS.get_environment("GITHUB_SHA"), "godot": Engine.get_version_info().get("string", "?"),
		"data_utc": Time.get_datetime_string_from_system(true),
		"condicoes_iniciais": {"hash_estado": h0, "offset_dias": offset_days, "paises_vivos": first_snap["countries"], "populacao": first_snap["pop"], "provincias": first_snap["prov_owned"], "sem_jogador": true, "passos_por_ano": 365},
		"configuracao": {"pressao_salarial_ativa": Province.wage_pressure_on, "WORKERS_PER_JOB": Province.WORKERS_PER_JOB,
			"LABOR_POOL_PCT": Province.LABOR_POOL_PCT, "STAFF_MIN": Province.STAFF_MIN, "BASE_LABOR_DEP": Province.BASE_LABOR_DEP,
			"WAGE_SLACK_PCT": Province.WAGE_SLACK_PCT, "WAGE_SLOPE": Province.WAGE_SLOPE, "WAGE_MAX_PCT": Province.WAGE_MAX_PCT,
			"WAGE_ATTRACT_PCT": Province.WAGE_ATTRACT_PCT, "WAGE_ATTRACT_MAX": Province.WAGE_ATTRACT_MAX},
		"versoes_das_regras": Ged.RULE_VERSIONS,
		"parametros_estimados": ["LABOR_POOL_PCT", "STAFF_MIN", "EXTRACT_LABOR_PCT", "BASE_LABOR_DEP", "WAGE_*"],
	})


func _merge_math(found: Dictionary) -> void:
	var dst: Dictionary = anomalies["matematicas"]
	for k in found.keys():
		if not dst.has(k):
			dst[k] = found[k]
		else:
			dst[k]["count"] += int(found[k]["count"])


## Alertas BASEADOS EM PARÂMETROS ESTIMADOS (não são verdades econômicas) e informativos.
func _year_alerts(year: int, s: Dictionary, p: Dictionary) -> void:
	var al: Array = anomalies["alertas_parametro_estimado"]
	var inf: Array = anomalies["informativos"]
	if int(s["fact_n"]) >= 20 and int(s["fact_loss_pct"]) >= 50:
		loss_streak += 1
		if loss_streak == 5:
			al.append({"ano": year, "codigo": "prejuizo_persistente", "detalhe": "5 anos seguidos com >=50%% das fabricas em prejuizo operacional (%d%%)" % int(s["fact_loss_pct"])})
	else:
		loss_streak = 0
	if int(s["pop"]) > int(p["pop"]) * 108 / 100 or int(s["pop"]) < int(p["pop"]) * 95 / 100:
		inf.append({"ano": year, "codigo": "salto_populacional", "detalhe": "populacao mundial %d -> %d em um ano" % [int(p["pop"]), int(s["pop"])]})
	if int(s["ext_out"]) > int(p["ext_out"]) * 125 / 100 or int(s["ext_out"]) < int(p["ext_out"]) * 85 / 100:
		inf.append({"ano": year, "codigo": "salto_de_producao", "detalhe": "producao extrativa %d -> %d em um ano" % [int(p["ext_out"]), int(s["ext_out"])]})
	if year % 5 == 0:
		var n_floor := 0
		for q in g.provinces:
			if q.owner_id < 0:
				continue
			var lv: Dictionary = q._extraction_levels()
			if int(lv["mine"]) + int(lv["farm"]) + int(lv["logging"]) + int(lv["workshop"]) > 0 and q.staffing_pct() <= Province.STAFF_MIN:
				floor_years[q.id] = int(floor_years.get(q.id, 0)) + 5
				if int(floor_years[q.id]) >= 20:
					n_floor += 1
			else:
				floor_years.erase(q.id)
		if n_floor > 0:
			al.append({"ano": year, "codigo": "construcao_sem_mao_de_obra_ha_decadas", "detalhe": "%d provincias extrativas no piso de preenchimento ha >=20 anos" % n_floor})


func _traces(year: int) -> void:
	traces.append(Ged.collect_traces(g, year))


func _finish(years: int, t0: int) -> void:
	var total_s: float = float(Time.get_ticks_msec() - t0) / 1000.0
	w.write_csv("yearly.csv", rows)
	w.write_csv("perf.csv", perf_rows)
	w.write_json("economic_summary.json", summary)
	w.write_json("traces.json", traces)
	var crit := 0
	for k in (anomalies["matematicas"] as Dictionary).keys():
		crit += int(anomalies["matematicas"][k]["count"])
	anomalies["resumo"] = {"violacoes_matematicas": crit, "alertas_parametro_estimado": (anomalies["alertas_parametro_estimado"] as Array).size(),
		"informativos": (anomalies["informativos"] as Array).size(), "tempo_total_s": int(total_s), "anos": years}
	w.write_json("anomalies.json", anomalies)
	var zp: String = w.zip_run()
	print("GED-DONE violacoes_matematicas=", crit, " alertas=", (anomalies["alertas_parametro_estimado"] as Array).size(), " informativos=", (anomalies["informativos"] as Array).size(), " tempo=", int(total_s), "s zip=", zp)
	for k in (anomalies["matematicas"] as Dictionary).keys():
		print("GED-VIOLACAO ", k, " ", JSON.stringify(anomalies["matematicas"][k]))
	for a in anomalies["alertas_parametro_estimado"]:
		print("GED-ALERTA (parametro estimado) ", JSON.stringify(a))
	for a in anomalies["informativos"]:
		print("GED-INFO ", JSON.stringify(a))
	print("GED-PERF anos mais lentos: ", _slowest_years())


func _slowest_years() -> String:
	var items: Array = perf_rows.duplicate()
	items.sort_custom(func(a, b): return int(a["ms_simulacao"]) > int(b["ms_simulacao"]))
	var parts := PackedStringArray()
	for i in mini(3, items.size()):
		parts.append("ano %d %d ms" % [int(items[i]["ano"]), int(items[i]["ms_simulacao"])])
	return ", ".join(parts)
