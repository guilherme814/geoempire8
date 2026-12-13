class_name WarData
extends RefCounted
## Dados da Central de Guerra, lidos do motor (nada é recalculado aqui): o estado vem de `g` (Game),
## passado como parâmetro para a lógica ser testável sem a interface. Só leitura.


## Exércitos do país, ordenados pelo id: linhas prontas para exibir.
static func army_rows(g: Object, me: int) -> Array:
	var out: Array = []
	var ids: Array = g.armies.keys()
	ids.sort()
	for id in ids:
		var a: Army = g.armies[id]
		if a.owner_id != me:
			continue
		out.append({
			"id": a.id, "regs": a.regiments, "men": a.men(), "prov": a.province_id,
			"prov_name": str(g.provinces[a.province_id].name),
			"moving": a.is_moving(),
			"dest_name": str(g.provinces[a.path.back()].name) if a.is_moving() else "",
			"eta": int(g.eta_days(a)) if a.is_moving() else 0,
			"supply": a.supply, "supply_label": str(g.supply_label(a.supply)),
			"attrition": a.supply < 75,
		})
	return out


## Guerras do país: uma linha por inimigo, com placar do motor (war_score) e termos de paz (peace_options).
static func war_rows(g: Object, me: int) -> Array:
	var out: Array = []
	for eid in g.wars_of(me):
		var e: int = int(eid)
		var sieges_by_me := 0
		var sieges_vs_me := 0
		for pid in g.sieges.keys():
			var owner: int = g.provinces[int(pid)].owner_id
			var by: int = int(g.sieges[pid]["by"])
			if by == me and owner == e:
				sieges_by_me += 1
			elif by == e and owner == me:
				sieges_vs_me += 1
		var goal := -1
		var att := -1
		var wi: int = g._war_index(me, e)
		if wi >= 0:
			goal = int(g.wars[wi].get("goal", -1))
			att = int(g.wars[wi].get("att", -1))
		out.append({
			"goal_name": str(g.provinces[goal].name) if goal >= 0 else "", "goal_mine": att == me,
			"exh_me": WarRules.exhaustion(g, me, e), "exh_them": WarRules.exhaustion(g, e, me),
			"enemy": e, "name": str(g.countries[e].name), "days": int(g.war_days(me, e)),
			"score_me": int(g.war_score(me, e)), "score_them": int(g.war_score(e, me)),
			"can_peace": bool(g.can_make_peace(me, e)),
			"civil": bool(g.is_civil_war(me, e)),
			"terms_me": g.peace_options(me, e), "terms_them": g.peace_options(e, me),
			"sieges_by_me": sieges_by_me, "sieges_vs_me": sieges_vs_me,
			"enemy_regs": regiments_of(g, e), "my_regs": regiments_of(g, me),
		})
	out.sort_custom(func(a, b): return int(a["days"]) > int(b["days"]))
	return out


static func regiments_of(g: Object, cid: int) -> int:
	var n := 0
	for a in g.armies.values():
		if (a as Army).owner_id == cid:
			n += (a as Army).regiments
	return n


static func ships_of(g: Object, cid: int) -> int:
	var n := 0
	for f in g.fleets.values():
		if (f as Fleet).owner_id == cid:
			n += (f as Fleet).ships
	return n


## Resumo logístico: abastecimento por faixa e depósitos (níveis do edifício "depot").
static func logistics(g: Object, me: int) -> Dictionary:
	var rows := army_rows(g, me)
	var ok := 0
	var low := 0
	var crit := 0
	var weighted := 0
	var regs := 0
	for r in rows:
		var n: int = int(r["regs"])
		regs += n
		weighted += int(r["supply"]) * n
		match str(r["supply_label"]):
			"normal":
				ok += 1
			"baixo":
				low += 1
			_:
				crit += 1
	var depots := 0
	for pid in g.countries[me].province_ids:
		depots += int(g.provinces[int(pid)].building_level("depot"))
	var worst: Array = rows.duplicate()
	worst.sort_custom(func(a, b): return int(a["supply"]) < int(b["supply"]))
	return {
		"armies": rows.size(), "regiments": regs, "ok": ok, "low": low, "crit": crit,
		"avg_supply": (weighted / regs) if regs > 0 else 100,
		"depots": depots, "worst": worst.slice(0, 5),
	}


## Detalhe de um exército (só leitura): rota, vizinhança hostil, cerco e custo médio por regimento.
static func army_detail(g: Object, aid: int) -> Dictionary:
	var a: Army = g.armies.get(aid)
	if a == null:
		return {}
	var me: int = a.owner_id
	var p: Province = g.provinces[a.province_id]
	var route: Array = []
	for pid in a.path:
		route.append(str(g.provinces[int(pid)].name))
	var enemy_here := 0
	var enemy_near := 0
	for o in g.armies.values():
		var oa: Army = o
		if oa.owner_id == me or not g.at_war(me, oa.owner_id):
			continue
		if oa.province_id == a.province_id:
			enemy_here += oa.regiments
		elif p.neighbors.has(oa.province_id):
			enemy_near += oa.regiments
	var siege: Dictionary = {}
	if g.sieges.has(a.province_id):
		var sg: Dictionary = g.sieges[a.province_id]
		siege = {"by": int(sg["by"]), "days": int(sg.get("days", 0)), "by_name": str(g.countries[int(sg["by"])].name)}
	var e: Dictionary = g.estimate_monthly(g.countries[me])
	var regs_total: int = maxi(1, regiments_of(g, me))
	var hostile_border := false
	for qi in p.neighbors:
		var q: Province = g.provinces[int(qi)]
		if q.owner_id >= 0 and q.owner_id != me and g.at_war(me, q.owner_id):
			hostile_border = true
	return {
		"id": aid, "regs": a.regiments, "men": a.men(), "prov_name": str(p.name),
		"prov_owner": str(g.countries[p.owner_id].name) if p.owner_id >= 0 else "sem dono",
		"own_land": p.owner_id == me, "manpower": int(p.manpower),
		"route": route, "eta": int(g.eta_days(a)) if a.is_moving() else 0,
		"enemy_here": enemy_here, "enemy_near": enemy_near, "siege": siege,
		"hostile_border": hostile_border,
		"upkeep_each": int(e["upkeep_army"]) / regs_total,
		"order": str(g.ai_notes.get(aid, "")) if g.countries[me].auto_front else "",
		"supply": a.supply, "supply_label": str(g.supply_label(a.supply)),
	}


## Províncias tomadas na guerra x–y: id -> quem as tomou (registro do motor, `held`).
static func war_held(g: Object, x: int, y: int) -> Dictionary:
	for w in g.wars:
		var a: int = int(w["a"])
		var b: int = int(w["b"])
		if (a == x and b == y) or (a == y and b == x):
			return (w.get("held", {}) as Dictionary).duplicate()
	return {}


## Conflitos em que o país está: componentes conectados das guerras, com os dois lados (2 cores a
## partir do jogador). Cada membro: id, nome, lado (0 = nosso), regimentos, navios, aliado/suserano.
static func conflicts(g: Object, me: int) -> Array:
	var side := {me: 0}
	var queue: Array = [me]
	var members: Array = [me]
	while not queue.is_empty():
		var x: int = int(queue.pop_front())
		for e in g.wars_of(x):
			var ei: int = int(e)
			if not side.has(ei):
				side[ei] = 1 - int(side[x])
				queue.append(ei)
				members.append(ei)
	if members.size() < 2:
		return []
	var out_members: Array = []
	for m in members:
		var c = g.countries[int(m)]
		out_members.append({
			"id": int(m), "name": str(c.name), "tag": str(c.tag), "side": int(side[m]),
			"regs": regiments_of(g, int(m)), "ships": ships_of(g, int(m)),
			"ally_of_me": bool(g.allied(me, int(m))), "overlord": int(c.overlord),
		})
	return [{"members": out_members, "fronts": war_rows(g, me)}]


## Papel de cada província no mapa de guerra do jogador: "siege", "taken_me", "taken_foe",
## "enemy", "mine", "ally". Só lê o estado; províncias neutras ficam de fora.
static func war_map(g: Object, me: int) -> Dictionary:
	var roles := {}
	var foes: Array = g.wars_of(me)
	if foes.is_empty():
		return roles
	var friends: Array = [me]
	for al in g.allies_of(me):
		friends.append(int(al))
	for p in g.provinces:
		if p.owner_id < 0:
			continue
		if foes.has(p.owner_id):
			roles[p.id] = "enemy"
		elif p.owner_id == me:
			roles[p.id] = "mine"
		elif friends.has(p.owner_id):
			roles[p.id] = "ally"
	for e in foes:
		var held := war_held(g, me, int(e))
		for pid in held.keys():
			var by: int = int(held[pid])
			var owner: int = g.provinces[int(pid)].owner_id
			if by == me and owner == me:
				roles[int(pid)] = "taken_me"
			elif by == int(e) and owner == int(e):
				roles[int(pid)] = "taken_foe"
	for pid in g.sieges.keys():
		var owner2: int = g.provinces[int(pid)].owner_id
		var by2: int = int(g.sieges[pid]["by"])
		if (by2 == me and foes.has(owner2)) or (foes.has(by2) and (owner2 == me or friends.has(owner2))):
			roles[int(pid)] = "siege"
	return roles


## Lista de cercos de uma guerra: [{pid, name, by_me, days, regs}] com regimentos do sitiante ali.
static func siege_list(g: Object, me: int, e: int) -> Array:
	var out: Array = []
	for pid in g.sieges.keys():
		var owner: int = g.provinces[int(pid)].owner_id
		var by: int = int(g.sieges[pid]["by"])
		var mine := by == me and owner == e
		var theirs := by == e and owner == me
		if not (mine or theirs):
			continue
		var regs := 0
		for a in g.armies.values():
			if (a as Army).owner_id == by and (a as Army).province_id == int(pid):
				regs += (a as Army).regiments
		out.append({"pid": int(pid), "name": str(g.provinces[int(pid)].name), "by_me": mine, "days": int(g.sieges[pid]["days"]), "regs": regs})
	out.sort_custom(func(a, b): return int(a["days"]) > int(b["days"]))
	return out


## Nomes das províncias tomadas nesta guerra por cada lado (somente as que ainda estão com quem tomou).
static func taken_names(g: Object, me: int, e: int) -> Dictionary:
	var held := war_held(g, me, e)
	var mine: Array = []
	var foes: Array = []
	for pid in held.keys():
		var owner: int = g.provinces[int(pid)].owner_id
		var by: int = int(held[pid])
		var nm: String = str(g.provinces[int(pid)].name)
		if by == me and owner == me:
			mine.append(nm)
		elif by == e and owner == e:
			foes.append(nm)
	mine.sort()
	foes.sort()
	return {"me": mine, "foe": foes}
