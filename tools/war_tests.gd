extends RefCounted
## Verificações da Arquitetura Militar v2 (ocupação, anexação, combate, mobilização, replay).
## Chamado por tools/acceptance_test.gd, num mundo recém-carregado.


static func _clear_armies(g: Node, cid: int) -> void:
	for id in g.armies.keys():
		if g.armies[id].owner_id == cid:
			g.armies.erase(id)


static func _army(g: Node, pid: int, cid: int, regs: int):
	g._add_regiments(pid, cid, regs)
	for a in g.armies.values():
		if a.owner_id == cid and a.province_id == pid and not a.is_moving():
			return a
	return null


static func _siege(g: Node, pid: int) -> void:
	for i in g.SIEGE_DAYS + 1:
		if g.provinces[pid].ctrl >= 0:
			return
		g._advance_war()


static func _border(g: Node, a: int, b: int) -> int:
	for pid in g.countries[b].province_ids:
		if int(pid) == g.countries[b].capital:
			continue
		for nb in g.provinces[int(pid)].neighbors:
			if g.provinces[int(nb)].owner_id == a:
				return int(pid)
	return -1


static func run(t: SceneTree, g: Node) -> void:
	var pair: Array = t.neighbors_pair()
	var a: int = pair[0]
	var b: int = pair[1]
	var Q := _border(g, a, b)
	if Q < 0:
		var sw := a
		a = b
		b = sw
		Q = _border(g, a, b)
	t.check("guerra v2: cenario com fronteira", Q >= 0)
	t._war_only(a, b)
	_clear_armies(g, a)
	_clear_armies(g, b)
	g.truces.clear()
	var p = g.provinces[Q]
	var income_before: int = int(g._estimate_monthly_calc(g.countries[b])["income"])
	var mine = _army(g, Q, a, 8)
	g.tick = 1      # fora do dia de revisão do controle
	_siege(g, Q)
	t.check("ocupacao: dono legal continua o mesmo", p.owner_id == b)
	t.check("ocupacao: controle militar do atacante comeca em 20", p.ctrl == a and p.occ == WarRules.OCC_START, "%d/%d" % [p.ctrl, p.occ])
	t.check("ocupacao: conta na pontuacao de guerra", g.war_score(a, b) > 0)
	t.check("ocupacao: dono perde renda", int(g._estimate_monthly_calc(g.countries[b])["income"]) < income_before)
	t.check("ocupacao: dono nao recruta em terra ocupada", not g.can_recruit(Q, b))
	var occ0: int = p.occ
	WarRules.control_step(g, {a * 100000 + Q: 8})
	t.check("ocupacao: controle sobe com guarnicao", p.occ > occ0)
	mine.posture = WarRules.P_ENTRENCH

	# persistência
	var h: int = g.state_hash()
	var snap: Dictionary = g.serialize_state()
	g.load_state(snap.duplicate(true))
	p = g.provinces[Q]
	t.check("ocupacao: save e load preservam hash e controle", g.state_hash() == h and p.ctrl == a and g.occupied.has(Q))

	# libertação
	_clear_armies(g, a)
	_army(g, Q, b, 5)
	g._advance_war()
	t.check("libertacao imediata por tropas do dono", p.ctrl == -1 and p.owner_id == b)
	_clear_armies(g, b)

	# paz branca devolve
	_army(g, Q, a, 8)
	_siege(g, Q)
	g._apply_peace(a, b, "white")
	t.check("paz branca devolve a ocupacao", p.ctrl == -1 and p.owner_id == b and g.occupied.is_empty())

	# cessão na mesa de paz
	g.truces.clear()
	t._war_only(a, b)
	_clear_armies(g, a)
	_clear_armies(g, b)
	_army(g, Q, a, 8)
	_siege(g, Q)
	var far := -1
	for pid in g.countries[b].province_ids:
		if int(pid) != Q and g.provinces[int(pid)].ctrl < 0 and int(pid) != g.countries[b].capital:
			far = int(pid)
			break
	t.check("anexacao: provincia nao ocupada custa bem mais", far >= 0 and WarRules.cede_cost(g, a, b, far) > WarRules.cede_cost(g, a, b, Q) or p.population > g.provinces[far].population * 2)
	g.wars[g._war_index(a, b)]["days"] = g.WAR_MIN_DAYS + 1
	var cost := WarRules.cede_cost(g, a, b, Q)
	t.check("anexacao: ocupada cabe no orcamento", cost <= WarRules.cede_budget(g, a, b), "%d de %d" % [cost, WarRules.cede_budget(g, a, b)])
	t.check("anexacao: pedido acima do orcamento e recusado", not WarRules.cede_valid(g, a, b, g.countries[b].province_ids.duplicate()))
	g.apply_command({"type": "make_peace", "issuer": a, "target": b, "term": "cede", "pids": [Q]})
	t.check("anexacao: tratado transfere o dono", p.owner_id == a and p.ctrl == -1 and not g.at_war(a, b))
	t.check("anexacao: integracao comeca baixa", p.integ == (100 if p.core_owner == a else WarRules.INTEG_START))
	var integ0: int = p.integ
	WarRules.integration_month(g, g.countries[a])
	t.check("anexacao: integracao avanca por mes", p.integ == mini(100, integ0 + WarRules.INTEG_STEP))

	# combate
	g.load_world()
	pair = t.neighbors_pair()
	a = pair[0]
	b = pair[1]
	Q = _border(g, a, b)
	if Q < 0:
		var sw2 := a
		a = b
		b = sw2
		Q = _border(g, a, b)
	t._war_only(a, b)
	_clear_armies(g, a)
	_clear_armies(g, b)
	p = g.provinces[Q]
	p.terrain = "mountain"
	var def = _army(g, Q, b, 10)
	var atk = _army(g, Q, a, 24)
	var bd := WarRules.breakdown(g, def, atk)
	t.check("combate: montanha protege o defensor", int(bd["terrain"]) == 140 and WarRules.loss_factor(g, def, atk) < WarRules.loss_factor(g, atk, def))
	def.posture = WarRules.P_ENTRENCH
	def.dug = 5
	t.check("combate: entrincheiramento soma defesa", int(WarRules.breakdown(g, def, atk)["posture"]) == 115)
	atk.art = 5
	atk.bdays = 0
	t.check("combate: artilharia pesa na aproximacao", int(WarRules.breakdown(g, atk, def)["arms"]) > 100)
	g._advance_war()
	t.check("combate: baixas derrubam a moral", def.morale < 100 and atk.morale < 100, "%d %d" % [def.morale, atk.morale])
	t.check("combate: inspetor registra os multiplicadores", not g.battle_log.is_empty())

	# posturas e marcha
	var days_n: int = g._hop_days(atk, Q, int(p.neighbors[0]))
	atk.posture = WarRules.P_ADVANCE
	t.check("postura: avanco rapido marcha mais depressa", g._hop_days(atk, Q, int(p.neighbors[0])) <= days_n)
	g.apply_command({"type": "set_posture", "issuer": a, "army": atk.id, "posture": WarRules.P_SIEGE})
	t.check("postura: comando aplica", atk.posture == WarRules.P_SIEGE)

	# artilharia e mobilização
	var ca: Country = g.countries[a]
	t.check("composicao: artilharia custa mais", g.recruit_cost(WarRules.ARM_ART) > g.recruit_cost(0) and g.recruit_cost(0) == g.RECRUIT_COST)
	var total := func() -> int:
		var n := 0
		for x in g.armies.values():
			if x.owner_id == a:
				n += x.regiments
		return n
	var before: int = total.call()
	g.apply_command({"type": "mobilize", "issuer": a, "on": true})
	t.check("mobilizacao: reservas viram regimentos", ca.mob > 0 and total.call() == before + ca.mob, "+%d" % ca.mob)
	var hm: int = g.state_hash()
	g.load_state(g.serialize_state())
	t.check("mobilizacao: persiste no save", g.countries[a].mob > 0 and g.state_hash() == hm)
	g.apply_command({"type": "mobilize", "issuer": a, "on": false})
	t.check("mobilizacao: desmobiliza", g.countries[a].mob == 0 and total.call() == before)

	# cerco (bolsão)
	g.load_world()
	var pocket := -1
	for pr in g.provinces:
		if pr.owner_id >= 0 and not pr.neighbors.is_empty() and pr.sea_links.is_empty():
			var same := true
			for q in pr.neighbors:
				if g.provinces[int(q)].owner_id != g.provinces[int(pr.neighbors[0])].owner_id:
					same = false
			var o: int = g.provinces[int(pr.neighbors[0])].owner_id
			if same and o >= 0 and o != pr.owner_id:
				pocket = pr.id
				break
	var enemy := -1
	var own := -1
	if pocket >= 0:
		own = g.provinces[pocket].owner_id
		enemy = g.provinces[int(g.provinces[pocket].neighbors[0])].owner_id
	else:
		pair = t.neighbors_pair()
		own = pair[0]
		enemy = pair[1]
		for pr in g.provinces:
			if pr.owner_id == own and pr.sea_links.is_empty() and not pr.neighbors.is_empty():
				pocket = pr.id
				break
		for q in g.provinces[pocket].neighbors:
			g.provinces[int(q)].owner_id = enemy
	t._war_only(own, enemy)
	_clear_armies(g, own)
	var trapped = _army(g, pocket, own, 4)
	t.check("cerco: exercito sem saida e detectado", WarRules.encircled(g, trapped))
	g.tick = WarRules.CONTROL_DAYS * 40
	trapped.supply = 100
	WarRules.after_battles(g, {}, {})
	var s1: int = trapped.supply
	trapped.supply = 100
	g.tick += WarRules.CONTROL_DAYS
	WarRules.after_battles(g, {}, {})
	t.check("cerco: suprimento cai 25% por ciclo", s1 == 75 and trapped.supply == 50, "%d %d" % [s1, trapped.supply])
	trapped.morale = 5
	g.tick = WarRules.CONTROL_DAYS * 100
	var tid: int = trapped.id
	WarRules.after_battles(g, {}, {})
	t.check("cerco: moral zerada rende o exercito", not g.armies.has(tid))

	# objetivo e exaustão
	g.load_world()
	pair = t.neighbors_pair()
	g.truces.clear()
	g._start_war(pair[0], pair[1])
	var w: Dictionary = g.wars[g._war_index(pair[0], pair[1])]
	t.check("guerra: objetivo definido no defensor", int(w["goal"]) >= 0 and g.provinces[int(w["goal"])].owner_id == pair[1])
	for i in 60:
		w["days"] = int(w["days"]) + 1
		WarRules.war_day(g)
	t.check("guerra: exaustao cresce com o tempo", WarRules.exhaustion(g, pair[0], pair[1]) > 0)

	# potência grande: poucas províncias já rendem paz parcial
	g.load_world()
	var big := 0
	for c in g.countries:
		if c.province_ids.size() > g.countries[big].province_ids.size():
			big = c.id
	var small: int = 0 if big != 0 else 1
	g.truces.clear()
	g._start_war(small, big)
	var got: Array = []
	for pid in g.countries[big].province_ids:
		if got.size() < 4 and int(pid) != g.countries[big].capital:
			got.append(int(pid))
	for pid in got:
		g.apply_command(Cmd.dev("occupy", {"a": small, "province": pid}))
	g.wars[g._war_index(small, big)]["days"] = g.WAR_MIN_DAYS + 1
	t.check("imperio: 4 provincias ja pontuam", g.war_score(small, big) >= 10, "%d (%d provincias)" % [g.war_score(small, big), g.countries[big].province_ids.size()])
	t.check("imperio: da para assinar paz parcial com as ocupadas", WarRules.cede_auto(g, small, big).size() >= 3)
	t.check("imperio: anexar o pais inteiro continua exigindo o placar cheio", not g.can_peace_term(small, big, "annex"))

	# vai-e-vem: depois de voltar uma vez, a IA não volta de novo sem recuo
	g.load_world()
	pair = t.neighbors_pair()
	var w_own: int = pair[0]
	_clear_armies(g, w_own)
	var home := -1
	var next := -1
	for pid in g.countries[w_own].province_ids:
		for q in g.provinces[int(pid)].neighbors:
			if g.provinces[int(q)].owner_id == w_own:
				home = int(pid)
				next = int(q)
				break
		if home >= 0:
			break
	if home >= 0:
		var walker = _army(g, home, w_own, 3)
		walker.prev = next
		walker.osc = 1
		AiWar._go(g, walker, next, "avançando")
		t.check("ia: nao repete o vai-e-vem", not walker.is_moving())
		AiWar._go(g, walker, next, "Recuando: inimigo superior")
		t.check("ia: recuo continua permitido", walker.is_moving())

	# IA militar 0.87.0: recuo por suprimento com histerese
	g.load_world()
	pair = t.neighbors_pair()
	a = pair[0]
	b = pair[1]
	Q = _border(g, a, b)
	if Q < 0:
		var sw3 := a
		a = b
		b = sw3
		Q = _border(g, a, b)
	t._war_only(a, b)
	_clear_armies(g, a)
	_clear_armies(g, b)
	var hungry = _army(g, Q, a, 4)
	hungry.supply = 20
	AiWar.think(g, g.countries[a])
	t.check("ia: sem suprimento recua para area abastecida", hungry.resupply and hungry.is_moving() and g.provinces[hungry.path.back()].holder() == a, str(g.ai_notes.get(hungry.id, "")))
	var haven_pid: int = hungry.path.back() if hungry.is_moving() else hungry.province_id
	t.check("ia: destino do recuo abastece", int(g.supply_map(a).get(haven_pid, 0)) >= AiWar.SUPPLY_RESUME)
	hungry.path.clear()
	hungry.province_id = haven_pid
	hungry.supply = 40
	AiWar.think(g, g.countries[a])
	t.check("ia: so volta a frente depois de reabastecer", hungry.resupply and not hungry.is_moving(), str(g.ai_notes.get(hungry.id, "")))
	hungry.supply = 100
	AiWar.think(g, g.countries[a])
	t.check("ia: abastecido, volta a operar", not hungry.resupply)

	# comando de recuo do jogador, cancelado por uma ordem manual
	hungry.path.clear()
	hungry.province_id = Q
	hungry.supply = 30
	var hr: int = g.state_hash()
	g.apply_command({"type": "resupply", "issuer": a, "army": hungry.id})
	t.check("comando: recuar para suprimentos", hungry.resupply and hungry.is_moving() and g.state_hash() != hr)
	var rs_hash: int = g.state_hash()
	g.load_state(g.serialize_state())
	hungry = g.armies[hungry.id]
	t.check("reabastecimento persiste no save", hungry.resupply and g.state_hash() == rs_hash)
	g.apply_command({"type": "move_army", "issuer": a, "army": hungry.id, "to": Q})
	t.check("comando: marcha manual cancela o recuo", not hungry.resupply)

	# vantagem mínima e limite por alvo
	_clear_armies(g, a)
	_clear_armies(g, b)
	p = g.provinces[Q]
	p.terrain = "mountain"
	var from := -1
	for q in p.neighbors:
		if g.provinces[int(q)].owner_id == a:
			from = int(q)
			break
	var weak = _army(g, from, a, 8)
	_army(g, Q, b, 8)
	t.check("ia: nao ataca montanha sem vantagem", AiWar.advantage(g, weak, Q, [b]) < AiWar.MIN_ADVANTAGE and not AiWar.can_attack(g, weak, Q, [b]))
	weak.regiments = 30
	t.check("ia: ataca com vantagem clara", AiWar.can_attack(g, weak, Q, [b]))
	for i in AiWar.MAX_PER_TARGET:
		var extra := Army.new()
		extra.id = 9000 + i
		extra.owner_id = a
		extra.province_id = from
		extra.regiments = 5
		extra.path.append(Q)
		g.armies[extra.id] = extra
	t.check("ia: no maximo 2 exercitos por alvo", not AiWar.can_attack(g, weak, Q, [b]))

	# largura de frente, fator decisivo, pinça e cerco
	_clear_armies(g, a)
	_clear_armies(g, b)
	t.check("largura: montanha estreita, planicie larga", WarRules.width_at("mountains") == 5 and WarRules.width_at("plains") == 12)
	var wd = _army(g, Q, b, 100)
	var wa = _army(g, Q, a, 100)
	g._advance_war()
	t.check("largura: so a linha de frente causa baixas", 100 - wd.regiments <= 4 and 100 - wa.regiments <= 4, "%d %d" % [100 - wd.regiments, 100 - wa.regiments])
	wa.supply = 100
	g.flank_now = {}
	wa.cut = 0
	wd.cut = 0
	t.check("fator: terreno", WarRules.decisive_factor(g, wa, wd) == WarRules.F_TERRAIN)
	wa.supply = 30
	t.check("fator: atacante sem suprimentos", WarRules.decisive_factor(g, wa, wd) == WarRules.F_STARVED)
	wd.cut = 1
	t.check("fator: cerco", WarRules.decisive_factor(g, wa, wd) == WarRules.F_ENCIRCLED)
	var sides: Array = BattleCard.sides_at(g, Q)
	t.check("cartao de batalha: separa os dois lados", sides.size() == 2 and not sides[0].is_empty() and not sides[1].is_empty())
	wa.prev = from
	var side_ids := [wa, wd]
	var other := -1
	for q in p.neighbors:
		if int(q) != from:
			other = int(q)
			break
	if other >= 0:
		var wing = _army(g, other, a, 3)
		var by_prov := {Q: side_ids, other: [wing]}
		t.check("pinca: duas direcoes dao bonus", int(WarRules.flanks(g, by_prov, [Q]).get(wa.id, 0)) >= 20)

	# sandbox e replay determinístico
	g.load_world()
	g.lockstep = false
	g.speed = 1
	pair = t.neighbors_pair()
	for i in 10:
		g.step()
		g.finish_month()
	var snapshot: Dictionary = g.serialize_state()
	g.dev_recording.clear()
	g.dev_is_recording = true
	g.submit_command(Cmd.dev("war", {"a": g.player_country, "b": pair[0]}))
	g.submit_command(Cmd.dev("army", {"a": g.player_country, "province": g.countries[g.player_country].capital, "n": 6}))
	for i in 20:
		g.step()
		g.finish_month()
		if i == 8:
			g.submit_command(Cmd.mobilize(true))
	g.dev_is_recording = false
	var end_frame: int = g.frame
	var end_hash: int = g.state_hash()
	t.check("sandbox: declara guerra entre dois paises", g.at_war(g.player_country, pair[0]))
	var cmds: Array = g.dev_recording.duplicate(true)
	t.check("replay: mesma seed e comandos dao o mesmo hash", DevPanel.replay(snapshot, cmds, end_frame) == end_hash, "%d comandos" % cmds.size())
	var foe_pid: int = int(g.countries[pair[0]].province_ids[0])
	g.apply_command(Cmd.dev("occupy", {"a": g.player_country, "province": foe_pid}))
	t.check("sandbox: ocupacao instantanea vale pontos", g.provinces[foe_pid].ctrl == g.player_country and g.war_score(g.player_country, pair[0]) > 0)
	g.apply_command(Cmd.dev("occupy", {"a": -1, "province": foe_pid}))
