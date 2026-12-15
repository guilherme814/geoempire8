class_name WarRules
extends RefCounted
## Regras de guerra (Arquitetura Militar v2): ocupação x soberania, anexação na paz, integração,
## combate em fases, posturas, composição, comandantes, cercos, objetivo, exaustão e mobilização.
## Só inteiros e ids em ordem: determinístico no P2P. `g` é o Game.

const OCC_START := 20            # controle militar ao ocupar (%)
const OCC_SUPPLY := 40           # controle mínimo para servir de corredor de suprimento
const OCC_EXTRACT := 35          # % da renda que o ocupante extrai (com controle 100%)
const INTEG_START := 25          # integração logo após a anexação (%)
const INTEG_STEP := 3            # ganho mensal
const CONTROL_DAYS := 5

const POSTURE_NAMES := ["Normal", "Avanço rápido", "Entrincheirar", "Cerco", "Reconhecimento"]
const P_NORMAL := 0
const P_ADVANCE := 1
const P_ENTRENCH := 2
const P_SIEGE := 3
const P_RECON := 4
const DUG_MAX := 10

const PHASE_NAMES := ["Aproximação e artilharia", "Choque de linha", "Perseguição"]
const PHASE_DMG := [80, 120, 100]   # média 100: mantém o ritmo das batalhas
const TERRAIN_DEF := {"plains": 100, "steppe": 100, "desert": 95, "forest": 115, "jungle": 120, "hills": 120, "mountain": 140, "mountains": 140, "tundra": 105, "marsh": 115}
const RETREAT_MORALE := 25
# largura de frente: regimentos de cada lado que lutam ao mesmo tempo
const WIDTH := {"plains": 12, "steppe": 12, "desert": 12, "tundra": 10, "forest": 8, "hills": 7, "jungle": 7, "marsh": 7, "mountain": 5, "mountains": 5}
const CUT_STEP := 25             # suprimento perdido por ciclo de cerco
const F_BALANCED := "Equilíbrio Tático"
const F_ENCIRCLED := "Cerco e Isolamento Logístico"
const F_STARVED := "Atacante Sem Suprimentos"
const F_TERRAIN := "Terreno Defensivo Favorável"
const F_FLANK := "Ataque em Pinça / Flanqueamento"


static func width_at(terrain: String) -> int:
	return int(WIDTH.get(terrain, 12))


static func is_defending(g: Node, a) -> bool:
	var h: int = g.provinces[a.province_id].holder()
	return h == a.owner_id or friendly(g, a.owner_id, h)


## Pinça: quem ataca vindo de 2+ direções ganha bônus. Direções = vizinhas de onde o lado veio ou
## onde tem tropas paradas. Devolve {id do exército: %} só para as batalhas do dia.
static func flanks(g: Node, by_prov: Dictionary, pids: Array) -> Dictionary:
	var out := {}
	for pid in pids:
		var list: Array = by_prov[pid]
		if list.size() < 2:
			continue
		var p: Province = g.provinces[int(pid)]
		for a in list:
			if is_defending(g, a):
				continue
			var dirs := {}
			for o in list:
				if friendly(g, a.owner_id, o.owner_id) and o.prev >= 0 and p.neighbors.has(o.prev):
					dirs[o.prev] = true
			for q in p.neighbors:
				for o in by_prov.get(int(q), []):
					if not o.is_moving() and friendly(g, a.owner_id, o.owner_id):
						dirs[int(q)] = true
						break
			if dirs.size() >= 2:
				out[a.id] = 30 if dirs.size() >= 3 else 20
	return out


## Por que a batalha pende para um lado (mostrado no cartão de batalha).
static func decisive_factor(g: Node, atk, defender) -> String:
	if defender.cut > 0 or atk.cut > 0:
		return F_ENCIRCLED
	if atk.supply < 55:
		return F_STARVED
	if int(TERRAIN_DEF.get(g.provinces[defender.province_id].terrain, 100)) >= 120:
		return F_TERRAIN
	if int(g.flank_now.get(atk.id, 0)) >= 20:
		return F_FLANK
	return F_BALANCED

const TRAITS := ["Ofensivo", "Cauteloso", "Mestre de Cerco", "Logístico"]

const ARM_REG := 0
const ARM_CAV := 1
const ARM_ART := 2
const ARM_NAMES := ["Infantaria", "Cavalaria", "Artilharia"]
const ARM_EXTRA_COST := [0, 40, 80]   # % a mais sobre o recrutamento


# ------------------------------------------------------------------ ocupação
static func set_control(g: Node, pid: int, by: int, control: int = OCC_START) -> void:
	var p: Province = g.provinces[pid]
	if by < 0 or by == p.owner_id:
		p.ctrl = -1
		p.occ = 0
		g.occupied.erase(pid)
	else:
		p.ctrl = by
		p.occ = clampi(control, 1, 100)
		g.occupied[pid] = true
	_events(g).province_changed.emit(pid)


static func occupied_ids(g: Node) -> Array:
	var out: Array = g.occupied.keys()
	out.sort()
	return out


static func occupied_by(g: Node, cid: int) -> Array:
	var out: Array = []
	for pid in occupied_ids(g):
		if g.provinces[pid].ctrl == cid:
			out.append(pid)
	return out


static func friendly(g: Node, a: int, b: int) -> bool:
	return a == b or g.allied(a, b) or (a >= 0 and g.countries[a].overlord == b) or (b >= 0 and g.countries[b].overlord == a)


## Fim da guerra x-y: toda ocupação entre os dois lados volta ao dono legal.
static func revert_between(g: Node, x: int, y: int) -> void:
	for pid in occupied_ids(g):
		var p: Province = g.provinces[pid]
		if (p.ctrl == x and p.owner_id == y) or (p.ctrl == y and p.owner_id == x) or not g.at_war(p.ctrl, p.owner_id):
			set_control(g, pid, -1)


## Sobe o controle com guarnição ou suprimento por perto; isolada, a resistência corrói.
static func control_step(g: Node, regs: Dictionary) -> void:
	for pid in occupied_ids(g):
		var p: Province = g.provinces[pid]
		var held := int(regs.get(p.ctrl * 100000 + pid, 0)) > 0
		var near := held
		var linked := false
		for q in p.neighbors:
			var n: Province = g.provinces[int(q)]
			if int(regs.get(p.ctrl * 100000 + int(q), 0)) > 0:
				near = true
			if n.holder() == p.ctrl:
				linked = true
		var step := 0
		if held:
			step = 6
		elif near or linked:
			step = 3
		else:
			step = -4
		if p.unrest >= 60:
			step -= 2
		p.occ = mini(100, p.occ + step)
		if p.occ <= 0:
			set_control(g, pid, -1)


# ------------------------------------------------------------------ anexação
## Custo (em pontos de guerra) de `winner` anexar a província `pid` de `loser`.
static func avg_population(g: Node, cid: int) -> int:
	return maxi(1, g.population_of(g.countries[cid]) / maxi(1, g.countries[cid].province_ids.size()))


static func cede_cost(g: Node, winner: int, loser: int, pid: int, avg: int = 0) -> int:
	var p: Province = g.provinces[pid]
	var n: int = maxi(1, g.countries[loser].province_ids.size())
	if avg <= 0:
		avg = avg_population(g, loser)
	var cost: int = maxi(1, 100 / mini(n, g.SCORE_CAP_PROVINCES))
	cost = cost * clampi(p.population * 100 / avg, 60, 125) / 100
	cost = cost * (100 + 5 * int(p.bld.get("railway", 0)) + 5 * int(p.bld.get("depot", 0)) + 5 * p.barracks) / 100
	if p.core_owner == winner:
		cost = cost * 50 / 100
	if p.ctrl >= 0 and friendly(g, p.ctrl, winner):
		cost = cost * 80 / 100       # já ocupada: desconto
	else:
		cost = cost * 250 / 100      # não ocupada: muito mais caro
	if g.countries[loser].capital == pid:
		cost = cost * 150 / 100
	return maxi(1, cost)


## Orçamento de anexação = pontuação de guerra.
static func cede_budget(g: Node, winner: int, loser: int) -> int:
	return g.war_score(winner, loser)


## Escolha automática: ocupadas pelo lado vencedor, reivindicadas primeiro, depois as mais baratas.
static func cede_auto(g: Node, winner: int, loser: int) -> Array:
	var cands: Array = []
	var avg := 0
	for pid in g.countries[loser].province_ids:
		var p: Province = g.provinces[int(pid)]
		if p.ctrl >= 0 and friendly(g, p.ctrl, winner):
			if avg == 0:
				avg = avg_population(g, loser)
			cands.append([0 if p.core_owner == winner else 1, cede_cost(g, winner, loser, int(pid), avg), int(pid)])
	if cands.is_empty():
		return []
	cands.sort()
	var left := cede_budget(g, winner, loser)
	var out: Array = []
	for c in cands:
		if int(c[1]) <= left:
			left -= int(c[1])
			out.append(int(c[2]))
	if out.size() >= g.countries[loser].province_ids.size():
		out.pop_back()   # país inteiro só pelo termo "anexar"
	return out


static func cede_valid(g: Node, winner: int, loser: int, pids: Array) -> bool:
	if pids.is_empty() or pids.size() >= g.countries[loser].province_ids.size():
		return false
	var total := 0
	var seen := {}
	var avg := avg_population(g, loser)
	for v in pids:
		var pid := int(v)
		if pid < 0 or pid >= g.provinces.size() or seen.has(pid) or g.provinces[pid].owner_id != loser:
			return false
		seen[pid] = true
		total += cede_cost(g, winner, loser, pid, avg)
	return total <= cede_budget(g, winner, loser)


static func apply_cede(g: Node, winner: int, loser: int, pids: Array) -> void:
	for v in pids:
		var pid := int(v)
		g.transfer_province(pid, winner)
		set_control(g, pid, -1)
		g.provinces[pid].integ = 100 if g.provinces[pid].core_owner == winner else INTEG_START
		g._add_infamy(winner, 3)


static func integration_month(g: Node, c) -> void:
	var pending := 0
	for pid in c.province_ids:
		var p: Province = g.provinces[int(pid)]
		if p.integ < 100:
			p.integ = mini(100, p.integ + INTEG_STEP)
			pending += 1
	if pending > 0:
		c.stability = maxi(0, c.stability - 1)


# ------------------------------------------------------------------ combate
## Comandante do exército: traço fixo, derivado do país e do id (não precisa de save).
static func trait_of(a) -> int:
	return int((((a.owner_id + 3) * 73856093) ^ ((a.id + 7) * 19349663)) & 0x7fffffff) % TRAITS.size()


static func phase_of(a) -> int:
	return a.bdays % 3


## Multiplicadores do exército atacando `foe` (todos em %, 100 = neutro).
static func breakdown(g: Node, a, foe) -> Dictionary:
	var p: Province = g.provinces[a.province_id]
	var defending: bool = p.holder() == a.owner_id or friendly(g, a.owner_id, p.holder())
	var morale: int = 40 + 60 * a.morale / 100
	var terrain: int = int(TERRAIN_DEF.get(p.terrain, 100)) if defending else 100
	var t := trait_of(a)
	var general := 100
	if t == 0 and not defending:
		general = 110
	elif t == 1 and defending:
		general = 110
	var posture := 100
	if a.posture == P_ADVANCE:
		posture = 90
	elif a.posture == P_ENTRENCH and defending:
		posture = 100 + 3 * mini(DUG_MAX, a.dug)
	elif a.posture == P_SIEGE:
		posture = 90
	var regs: int = maxi(1, a.regiments)
	var phase := phase_of(a)
	var arms := 100
	if phase == 0:
		arms += 40 * a.art / regs
	elif phase == 2:
		arms += 40 * a.cav / regs + (15 if foe.morale < 50 else 0) * signi(a.cav)
	else:
		arms += 10 * (a.cav + a.art) / regs
	if not defending:
		arms += 15 * a.art / regs if (foe.posture == P_ENTRENCH and foe.dug > 0) else 0
	var flank: int = 100 + int(g.flank_now.get(a.id, 0))
	return {"morale": morale, "terrain": terrain, "general": general, "posture": posture, "arms": arms, "flank": flank, "phase": phase, "defending": defending}


## Fator (%) aplicado às perdas de `x` causadas por `y`.
static func loss_factor(g: Node, x, y) -> int:
	var bx := breakdown(g, x, y)
	var by_ := breakdown(g, y, x)
	var atk: int = int(by_["morale"]) * int(by_["general"]) / 100 * int(by_["arms"]) / 100 * int(by_["flank"]) / 100
	var deff: int = int(bx["terrain"]) * int(bx["general"]) / 100 * int(bx["posture"]) / 100
	var f: int = atk * 100 / maxi(1, deff) * int(PHASE_DMG[phase_of(x)]) / 100
	return clampi(f, 30, 220)


static func apply_losses(a, loss: int) -> void:
	if loss <= 0:
		return
	var before: int = a.regiments
	a.regiments = maxi(0, before - loss)
	a.morale = maxi(0, a.morale - (4 + 60 * mini(loss, before) / maxi(1, before)))
	clamp_arms(a)


static func clamp_arms(a) -> void:
	a.art = mini(a.art, a.regiments)
	a.cav = mini(a.cav, a.regiments - a.art)


static func log_battle(g: Node, x, y, loss_x: int, loss_y: int) -> void:
	g.battle_log.append({"tick": g.tick, "pid": x.province_id, "x": x.owner_id, "y": y.owner_id, "rx": x.regiments, "ry": y.regiments,
		"lx": loss_x, "ly": loss_y, "mx": x.morale, "my": y.morale, "sx": x.supply, "sy": y.supply, "bx": breakdown(g, x, y), "by": breakdown(g, y, x)})
	if g.battle_log.size() > 60:
		g.battle_log.remove_at(0)


## Cercado: toda saída por terra está em mãos inimigas e não há saída por mar livre.
static func encircled(g: Node, a) -> bool:
	var p: Province = g.provinces[a.province_id]
	if p.neighbors.is_empty():
		return false
	for q in p.neighbors:
		var h: int = g.provinces[int(q)].holder()
		if h < 0 or not g.at_war(a.owner_id, h):
			return false
	if not p.sea_links.is_empty() and not g.is_blockaded(a.owner_id):
		return false
	return true


## Para onde um exército quebrado foge: vizinha em mãos amigas e sem inimigo.
static func retreat_target(g: Node, a, enemy_at: Dictionary) -> int:
	var p: Province = g.provinces[a.province_id]
	var best := -1
	for q in p.neighbors:
		var pid := int(q)
		var h: int = g.provinces[pid].holder()
		if h < 0 or not friendly(g, a.owner_id, h):
			continue
		var foe := false
		for o in enemy_at.get(pid, []):
			if g.at_war(a.owner_id, o.owner_id):
				foe = true
		if not foe and (best < 0 or pid < best):
			best = pid
	return best


## Fim do dia de combate: fuga, rendição por cerco e recuperação de moral.
static func after_battles(g: Node, fought: Dictionary, by_prov: Dictionary) -> void:
	var ids: Array = g.armies.keys()
	ids.sort()
	for id in ids:
		var a = g.armies[id]
		var in_fight: bool = fought.has(a.id)
		if g.tick % 60 == 0:
			a.osc = maxi(0, a.osc - 1)
		a.bdays = a.bdays + 1 if in_fight else 0
		if not a.is_moving() and not in_fight:
			a.dug = mini(DUG_MAX, a.dug + 1) if a.posture == P_ENTRENCH else 0
		var check: bool = g.tick % CONTROL_DAYS == 0
		var surrounded: bool = check and not g.wars.is_empty() and encircled(g, a)
		if check and not surrounded:
			a.cut = 0
		if surrounded:
			a.morale = maxi(0, a.morale - 10)
			a.cut = mini(4, a.cut + 1)
			a.supply = mini(a.supply, maxi(0, 100 - CUT_STEP * a.cut))
			if a.morale <= 0:
				if a.owner_id == g.player_country:
					_events(g).notice.emit("Exército #%d, cercado, rendeu-se." % a.id)
				g.add_exhaustion(a.owner_id, a.regiments)
				g.armies.erase(id)
				_events(g).army_removed.emit(id)
				continue
		if in_fight and a.morale < RETREAT_MORALE and not a.is_moving():
			var to := retreat_target(g, a, by_prov)
			if to >= 0:
				g._order_move(a, to, 3)
		elif not in_fight and a.supply >= 35 and not surrounded:
			a.morale = mini(100, a.morale + 3)


# ------------------------------------------------------------------ guerra: objetivo, exaustão
## Objetivo do atacante: a província vizinha mais valiosa do defensor (reivindicada primeiro).
static func pick_goal(g: Node, att: int, def: int) -> int:
	var best := -1
	var best_v := -1
	var near := {}
	for pid in g.countries[att].province_ids:
		for q in g.provinces[int(pid)].neighbors:
			near[int(q)] = true
	for pid in g.countries[def].province_ids:
		var p: Province = g.provinces[int(pid)]
		var v: int = p.population / 100000 + (500 if p.core_owner == att else 0) + (1000 if near.has(int(pid)) else 0)
		if v > best_v:
			best_v = v
			best = int(pid)
	return best


## Todo dia: segurar o objetivo rende pontos; o tempo de guerra cansa os dois lados.
static func war_day(g: Node) -> void:
	for w in g.wars:
		var days := int(w["days"])
		var goal := int(w.get("goal", -1))
		var att := int(w.get("att", -1))
		if goal >= 0 and att >= 0 and days % 10 == 0:
			var h: int = g.provinces[goal].holder()
			if h >= 0 and friendly(g, h, att):
				w["gpts"] = mini(25, int(w.get("gpts", 0)) + 1)
		if days % 30 == 0:
			w["exa"] = mini(200, int(w.get("exa", 0)) + 3)
			w["exb"] = mini(200, int(w.get("exb", 0)) + 3)


static func exhaustion(g: Node, x: int, y: int) -> int:
	var i: int = g._war_index(x, y)
	if i < 0:
		return 0
	var w: Dictionary = g.wars[i]
	return int(w.get("exa" if x == int(w["a"]) else "exb", 0))


# ------------------------------------------------------------------ mobilização
static func mobilize_size(g: Node, cid: int) -> int:
	var c = g.countries[cid]
	var mp := 0
	for pid in c.province_ids:
		mp += g.provinces[int(pid)].manpower / g.REGIMENT_SIZE
	return mini(mp, maxi(2, c.province_ids.size() / 2))


static func set_mobilized(g: Node, cid: int, on: bool) -> void:
	var c = g.countries[cid]
	if on == (c.mob > 0):
		return
	var home: int = c.capital
	if home < 0 or g.provinces[home].holder() != cid:
		return
	if on:
		var want := mobilize_size(g, cid)
		var got := 0
		for pid in c.province_ids:
			var p: Province = g.provinces[int(pid)]
			while got < want and p.manpower >= g.REGIMENT_SIZE and p.ctrl < 0:
				p.manpower -= g.REGIMENT_SIZE
				got += 1
		if got > 0:
			c.mob = got
			g._add_regiments(home, cid, got)
	else:
		var left: int = c.mob
		var ids: Array = g.armies.keys()
		ids.sort()
		for id in ids:
			var a = g.armies[id]
			if a.owner_id != cid or left <= 0:
				continue
			var n: int = mini(left, a.regiments)
			a.regiments -= n
			left -= n
			clamp_arms(a)
			if a.regiments <= 0:
				g.armies.erase(id)
				_events(g).army_removed.emit(id)
			else:
				_events(g).army_changed.emit(id)
		var h: Province = g.provinces[home]
		h.manpower = mini(h.manpower_max(), h.manpower + (c.mob - left) * g.REGIMENT_SIZE)
		c.mob = 0
	_events(g).treasury_changed.emit(cid)


## Sem citar o autoload pelo nome: este arquivo também compila no teste headless (--script).
static func _events(g: Node) -> Node:
	return g.get_parent().get_node("Events")   # caminho relativo: no teste a árvore ainda não está ativa
