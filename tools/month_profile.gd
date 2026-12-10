extends SceneTree
## Perfil do turno mensal (informativo): simula N meses sem jogador e mostra o custo de CPU por etapa
## e por sistema diario. So mede; nao falha o CI. Valores do CI != aparelho; vale a PROPORCAO.
## godot --headless --path . --script tools/month_profile.gd -- months=24
const DAILY := ["ai", "war", "armies", "supply", "day"]


func _initialize() -> void:
	var g: Node = root.get_node("Game")
	var months := 24
	for a in OS.get_cmdline_user_args():
		if str(a).begins_with("months="):
			months = clampi(int(str(a).substr(7)), 1, 120)
	if not g.loaded:
		g.load_world()
	g.slice_months = true   # etapas medidas uma a uma (finish_month conclui cada mes na hora)
	g.speed = 1
	PerfMonitor.clear()
	var done := 0
	var guard := 0
	while done < months and guard < months * 40:
		guard += 1
		g.step()
		if g.month_pending():
			g.finish_month()
			done += 1
	var total := 0.0
	var rows: Array = []
	for n in g.STAGE_NAMES:
		var s: Dictionary = PerfMonitor.summary(str(n))
		rows.append([str(n), float(s["avg"]), float(s["p95"]), float(s["max"])])
		total += float(s["avg"])
	rows.sort_custom(func(a, b): return a[1] > b[1])
	var ms: Dictionary = PerfMonitor.summary("month_sim")
	print("MPROF meses=%d | CPU do mes: media %.0f ms p95 %.0f ms | soma das etapas (media) %.0f ms" % [done, ms["avg"], ms["p95"], total])
	for r in rows:
		print("MPROF etapa %-11s media %7.1f ms  p95 %7.1f  max %7.1f  (%2d%% do mes)" % [r[0], r[1], r[2], r[3], int(float(r[1]) * 100.0 / maxf(1.0, total))])
	var day_total := 0.0
	for d in DAILY:
		var s: Dictionary = PerfMonitor.summary(d)
		print("MPROF dia   %-8s n=%5d media %6.2f ms  p95 %6.2f  max %6.1f" % [d, s["n"], s["avg"], s["p95"], s["max"]])
	for h in ["hot_estimate", "hot_politics", "est_loop_total", "est_production", "est_fprofit", "est_report", "est_tail"]:
		var t: Dictionary = PerfMonitor.summary(h + "_ms")
		var n: Dictionary = PerfMonitor.summary(h + "_n")
		print("MPROF quente %-13s %6.1f ms/mes (%2d%% do mes) | %5.0f chamadas/mes | %.2f ms/chamada" % [h, t["avg"], int(float(t["avg"]) * 100.0 / maxf(1.0, float(ms["avg"]))), n["avg"], float(t["avg"]) / maxf(1.0, float(n["avg"]))])
	print("MPROF paises vivos=%d provincias=%d guerras=%d" % [g.countries.filter(func(c): return c.is_alive()).size(), g.provinces.size(), g.wars.size()])
	quit(0)
