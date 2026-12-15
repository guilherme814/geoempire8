extends SceneTree
## Simulador de campanhas sem tela: godot --headless --path . --script tools/war_sim.gd -- days=1460 seeds=2
## A IA joga sozinha; mede guerras, ocupações, anexações, baixas e tempo de CPU, e procura anomalias
## (exército em vaivém, morrendo sem suprimento, ocupação órfã). Imprime CSV; sai com 1 se houver erro grave.

var g: Node

const AI_BUDGET_MS_MONTH := 80


func _initialize() -> void:
	g = root.get_node("Game")
	var days := 1460
	var seeds := 2
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("days="):
			days = int(arg.substr(5))
		elif arg.begins_with("seeds="):
			seeds = int(arg.substr(6))
	var serious := 0
	print("CSV;seed;dias;guerras;ocupacoes;anexadas;libertadas;rendidos_ou_mortos;sem_suprimento;vaivem;orfas;war_p95_ms;ai_p95_ms;supply_p95_ms;atrito_reg;aipeace_p95_ms;aipeace_max_ms")
	for s in seeds:
		g.load_world()
		g.rng.seed = 1000 + s
		PerfMonitor.clear()
		g.attrition_lost = 0
		g.attrition_why = {}
		var seen_wars := {}
		var prev_occ := {}
		var owners: Array = []
		for p in g.provinces:
			owners.append(p.owner_id)
		var trail := {}
		var last_supply := {}
		var occupations := 0
		var liberated := 0
		var died := 0
		var starved := 0
		var loops := 0
		var orphan := 0
		var changed := 0
		for d in days:
			g.step()
			g.finish_month()
			for w in g.wars:
				seen_wars["%d-%d" % [int(w["a"]), int(w["b"])]] = true
			var now := {}
			for pid in WarRules.occupied_ids(g):
				var p = g.provinces[pid]
				now[pid] = p.ctrl
				if not prev_occ.has(pid):
					occupations += 1
				if not g.at_war(p.ctrl, p.owner_id):
					orphan += 1
			for pid in prev_occ.keys():
				if not now.has(pid) and g.provinces[pid].owner_id == owners[pid]:
					liberated += 1
			prev_occ = now
			for p in g.provinces:
				if p.owner_id != owners[p.id]:
					changed += 1
					owners[p.id] = p.owner_id
			for id in last_supply.keys():
				if not g.armies.has(id):
					died += 1
					if int(last_supply[id]) < 20:
						starved += 1
					last_supply.erase(id)
					trail.erase(id)
			for id in g.armies.keys():
				var a = g.armies[id]
				last_supply[id] = a.supply
				var t: Array = trail.get(id, [])
				if t.is_empty() or int(t.back()) != a.province_id:
					t.append(a.province_id)
					if t.size() > 6:
						t.pop_front()
					# A B A B A B: o exército está oscilando entre duas províncias
					if t.size() == 6 and t[0] == t[2] and t[2] == t[4] and t[1] == t[3] and t[3] == t[5]:
						loops += 1
						t = [a.province_id]
				trail[id] = t
		print("CSV;%d;%d;%d;%d;%d;%d;%d;%d;%d;%d;%.1f;%.1f;%.1f;%d;%.1f;%.1f" % [1000 + s, days, seen_wars.size(), occupations, changed, liberated, died, starved, loops, orphan,
			PerfMonitor.summary("war")["p95"], PerfMonitor.summary("ai")["p95"], PerfMonitor.summary("supply")["p95"], g.attrition_lost, PerfMonitor.summary("ai_peace")["p95"], PerfMonitor.summary("ai_peace")["max"]])
		print("ATR;%d;%s" % [1000 + s, str(g.attrition_why)])
		if orphan > 0:
			print("SIM ERRO: ocupacao sem guerra (seed %d)" % (1000 + s))
			serious += 1
		# orçamento de CPU da IA: ela roda a cada 5 dias (6 vezes por mês de jogo)
		var ai: Dictionary = PerfMonitor.summary("ai")
		if float(ai["avg"]) * 6.0 > AI_BUDGET_MS_MONTH:
			print("::warning::SIM ALERTA CPU: IA gastou %.0f ms/mes (orcamento %d) na seed %d" % [float(ai["avg"]) * 6.0, AI_BUDGET_MS_MONTH, 1000 + s])
		if loops > 20:
			print("SIM AVISO: exercitos em vaivem (seed %d): %d" % [1000 + s, loops])
	quit(1 if serious > 0 else 0)
