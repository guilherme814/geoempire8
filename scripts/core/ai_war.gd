class_name AiWar
extends RefCounted
## Camada OPERACIONAL da IA em guerra (utility AI), subordinada aos TEATROS (AiTheater).
## Cada exército pesa, nesta ordem:
##   0. Suprimento      - abaixo de 55% recua até uma província abastecida e só volta com 80%.
##   1. Autopreservação - recua diante de força superior ou de vizinhança esmagadora (para um
##                        aliado forte ou para a retaguarda).
##   Apoio              - reforça batalha aliada vizinha.
##   Ataque             - só com vantagem efetiva >= 115% (tropas, moral, suprimento, terreno e
##                        trincheira); no máximo 2 exércitos por alvo; capital e ferrovia pesam mais.
##   2. Concentração    - exércitos pequenos se juntam a um maior próximo.
##   3. Defesa          - expulsa invasores da própria terra quando tem vantagem.
##   4. Missão do teatro- ofensiva ao objetivo do teatro, ou defesa do ponto de contenção,
##                        ou manutenção de posição, conforme o plano do teatro.
## A DOUTRINA do comandante (personalidade militar) altera limiares, pesos de alvo e plano.
## Sem estado próprio e sem rng: determinístico no P2P. O motivo da ordem fica em
## Game.ai_notes (só exibição; fora do save e do hash).

const SUPPLY_RETREAT := 55       # abaixo disto recua para se abastecer
const SUPPLY_RESUME := 80        # só volta à frente com isto (ou o melhor que o país oferece)
const SUPPLY_ADVANCE := 65       # não avança para onde o suprimento cai abaixo disto
const SUPPLY_COMFORT := 75       # linha do desgaste: exército ocioso abaixo disto volta para abastecer
const MIN_ADVANTAGE := 115       # força efetiva necessária para atacar (%)
const MAX_PER_TARGET := 2
const HAVEN_SEARCH := 150        # províncias examinadas procurando abastecimento
const HOP_COST := 8
const CONCENTRATE_HOPS := 3

## Doutrinas: retreat/ring (% do meu exército que o inimigo precisa ter para eu recuar),
## supply (suprimento mínimo), below (exércitos menores que isto se juntam a outro),
## attack (% mínimo do inimigo que aceito enfrentar), garrison (guarnição máxima aceita num alvo,
## % do meu exército), offense (% das tropas necessárias para o teatro ir à ofensiva),
## gc (custo por regimento de guarnição na pontuação do alvo), vm (peso do valor do alvo, %),
## weak (bônus por inimigo fragilizado), stand (defesa teimosa: não abandona o ponto de contenção).
const PERSONALITIES := {
	"aggressive": {"label": "agressivo", "retreat": 200, "ring": 260, "supply": 25, "below": 2, "attack": 60, "garrison": 180, "offense": 80, "gc": 25, "vm": 100, "weak": 0, "stand": false},
	"cautious": {"label": "cauteloso", "retreat": 120, "ring": 160, "supply": 45, "below": 6, "attack": 100, "garrison": 100, "offense": 140, "gc": 45, "vm": 100, "weak": 0, "stand": false},
	"defensive": {"label": "defensivo", "retreat": 140, "ring": 180, "supply": 40, "below": 5, "attack": 70, "garrison": 110, "offense": 170, "gc": 40, "vm": 80, "weak": 0, "stand": true},
	"opportunist": {"label": "oportunista", "retreat": 150, "ring": 200, "supply": 35, "below": 3, "attack": 80, "garrison": 130, "offense": 100, "gc": 70, "vm": 100, "weak": 40, "stand": false},
	"strategic": {"label": "estratégico", "retreat": 140, "ring": 190, "supply": 40, "below": 5, "attack": 85, "garrison": 120, "offense": 115, "gc": 35, "vm": 150, "weak": 10, "stand": false},
}
const CHAOS_POOL := ["aggressive", "cautious", "opportunist", "strategic", "defensive"]


## Chave da personalidade EFETIVA do comandante. "unpredictable" muda de tempos em tempos
## (determinístico por país e semestre): sorteia uma das outras a cada ~6 meses.
@warning_ignore("integer_division")
static func personality_key(g: Node, c) -> String:
	var pr := AiBrain.profile_of(c)
	var k: String = str(pr.get("doctrine", ""))
	if k == "":
		var b: int = int(pr["boldness"])
		if b < 35:
			k = "cautious"
		elif b > 65:
			k = "aggressive"
		else:
			k = ["strategic", "opportunist", "defensive"][c.id % 3]
	if k == "unpredictable":
		var semester: int = int(g.clock.year) * 2 + int(g.clock.month) / 7
		var h: int = ((c.id + 1) * 73856093) ^ (semester * 19349663)
		k = CHAOS_POOL[(h & 0x7fffffff) % CHAOS_POOL.size()]
	return k


static func doctrine(key: String) -> Dictionary:
	var d: Dictionary = PERSONALITIES.get(key, PERSONALITIES["strategic"])
	var out := d.duplicate()
	out["key"] = key
	return out


## A doutrina é modulada pela capacidade real do Estado: países insolventes ou
## politicamente instáveis evitam ofensivas longas e preservam melhor as tropas.
static func constrain_doctrine(base: Dictionary, treasury: int, income: int, expense: int, debt: int, stability: int) -> Dictionary:
	var out: Dictionary = base.duplicate(true)
	var fiscal_stress := treasury < 0 or (debt > maxi(100, income * 18) and expense > income)
	if fiscal_stress:
		out["offense"] = int(out["offense"]) + 15
		out["supply"] = mini(60, int(out["supply"]) + 5)
		out["retreat"] = maxi(90, int(out["retreat"]) - 10)
	if stability < 30:
		out["offense"] = int(out["offense"]) + 10
		out["retreat"] = maxi(80, int(out["retreat"]) - 5)
	out["offense"] = mini(240, int(out["offense"]))
	return out


static func doctrine_of(g: Node, c) -> Dictionary:
	return constrain_doctrine(doctrine(personality_key(g, c)), int(c.treasury), int(c.last_income), int(c.last_expense), int(c.debt), int(c.stability))


## Pura: o exército deve recuar? (inimigo na própria província e na vizinhança).
static func should_retreat(mine: int, enemy_here: int, enemy_ring: int, supply: int, doc: Dictionary = {}) -> bool:
	var d: Dictionary = doc if not doc.is_empty() else doctrine("strategic")
	if supply < int(d["supply"]):
		return true
	if enemy_here > 0 and enemy_here * 100 >= mine * int(d["retreat"]):
		return true
	return enemy_ring > 0 and enemy_ring * 100 >= mine * int(d["ring"])


## Pura: pontuação de um alvo ofensivo segundo a doutrina.
static func target_score(value: int, hops: int, garrison: int, doc: Dictionary = {}) -> int:
	var d: Dictionary = doc if not doc.is_empty() else doctrine("strategic")
	return value * int(d["vm"]) / 100 - hops * HOP_COST - garrison * int(d["gc"])


## Valor estratégico de uma província para o comandante `c` (inimiga ou própria).
static func province_value(g: Node, p, c) -> int:
	var v := 20
	if int(p.core_owner) == c.id:
		v += 50
	if p.owner_id >= 0 and g.countries[p.owner_id].capital == p.id:
		v += 90
	if int(p.port) >= 0:
		v += 30
	if AiBrain.RARE.has(str(p.resource_type)):
		v += 25
	if p.owner_id >= 0 and g.countries[p.owner_id].capital == p.id:
		v = v * 150 / 100
	elif int(p.bld.get("railway", 0)) > 0:
		v = v * 125 / 100
	return v


# ------------------------------------------------------------------ força e vantagem
## Força efetiva: regimentos ponderados por moral e suprimento; quem defende soma terreno e trincheira.
static func power(g: Node, a, pid: int, defending: bool) -> int:
	var v: int = a.regiments * (40 + 60 * a.morale / 100) * (50 + a.supply / 2) / 100
	if defending:
		v = v * int(WarRules.TERRAIN_DEF.get(g.provinces[pid].terrain, 100)) / 100
		if a.posture == WarRules.P_ENTRENCH:
			v = v * (100 + 3 * mini(WarRules.DUG_MAX, a.dug)) / 100
	return v


## Vantagem (%) de `a`, somado aos aliados já lá ou a caminho, contra quem está em `pid`.
static func advantage(g: Node, a, pid: int, enemies: Array) -> int:
	var mine := power(g, a, pid, false)
	var theirs := 0
	var h: int = g.provinces[pid].holder()
	for id in g.armies:   # só soma: a ordem não muda o resultado
		var o = g.armies[id]
		if o.id == a.id:
			continue
		var at: int = o.path.back() if o.is_moving() else o.province_id
		if enemies.has(o.owner_id):
			if o.province_id == pid:
				theirs += power(g, o, pid, h == o.owner_id or WarRules.friendly(g, o.owner_id, h))
		elif at == pid and WarRules.friendly(g, a.owner_id, o.owner_id):
			mine += power(g, o, pid, false)
	if theirs <= 0:
		return 9999
	return mini(9999, mine * 100 / theirs)


## Exércitos do país parados em `pid` ou marchando para lá.
static func committed(g: Node, cid: int, pid: int, skip: int) -> int:
	var n := 0
	for o in g.armies.values():
		if o.owner_id == cid and o.id != skip and (o.path.back() if o.is_moving() else o.province_id) == pid:
			n += 1
	return n


static func can_attack(g: Node, a, pid: int, enemies: Array) -> bool:
	return committed(g, a.owner_id, pid, a.id) < MAX_PER_TARGET and advantage(g, a, pid, enemies) >= MIN_ADVANTAGE


# ------------------------------------------------------------------ suprimento
## Retrato logístico do país: abastecimento por província, a fonte de cada uma e a demanda atual.
static func logistics(g: Node, cid: int) -> Dictionary:
	var src := {}
	var ratio: Dictionary = g.supply_map(cid, src)
	var demand := {}
	for o in g.armies.values():
		var at: int = o.path.back() if o.is_moving() else o.province_id
		if o.owner_id == cid and src.has(at):
			demand[src[at]] = int(demand.get(src[at], 0)) + o.regiments
	return {"ratio": ratio, "src": src, "demand": demand}


## Abastecimento que `a` teria em `pid`, já dividindo a capacidade da fonte.
static func supply_at(g: Node, a, pid: int, lg: Dictionary) -> int:
	var r: int = int(lg["ratio"].get(pid, 0))
	if r <= 0:
		return 0
	var s: int = int(lg["src"][pid])
	var dem: int = int(lg["demand"].get(s, 0))
	if int(lg["src"].get(a.province_id, -1)) != s:
		dem += a.regiments
	var cp: int = g._supply_cap_at(s)
	if dem > cp and dem > 0:
		r = r * cp / dem
	if WarRules.trait_of(a) == 3:
		r = mini(100, r + 15)
	return r


## Província amiga e sem inimigo mais próxima que abastece (>= 80%); senão, a melhor alcançável.
## Devolve {"pid", "supply"}.
static func haven(g: Node, a, lg: Dictionary, enemy_regs: Dictionary) -> Dictionary:
	var best := -1
	var best_s := 0
	var queue: Array = [a.province_id]
	var seen := {a.province_id: true}
	var i := 0
	while i < queue.size() and i < HAVEN_SEARCH:
		var pid: int = queue[i]
		i += 1
		var h: int = g.provinces[pid].holder()
		if h >= 0 and WarRules.friendly(g, a.owner_id, h) and int(enemy_regs.get(pid, 0)) == 0:
			var s := supply_at(g, a, pid, lg)
			if s >= SUPPLY_RESUME:
				return {"pid": pid, "supply": s}
			if s > best_s:
				best_s = s
				best = pid
		for q in g.provinces[pid].neighbors:
			if not seen.has(int(q)):
				seen[int(q)] = true
				queue.append(int(q))
	# nada bom por perto (fundo em território alheio): a capital, se abastecer melhor
	var cap: int = g.countries[a.owner_id].capital
	if best_s < SUPPLY_RETREAT and cap >= 0 and g.provinces[cap].holder() == a.owner_id and supply_at(g, a, cap, lg) > best_s:
		return {"pid": cap, "supply": supply_at(g, a, cap, lg)}
	return {"pid": best, "supply": best_s}


## Destino do comando "Recuar p/ suprimentos" (-1 se não houver).
static func resupply_haven(g: Node, a) -> int:
	var h := haven(g, a, logistics(g, a.owner_id), regs_by_province(g, g.wars_of(a.owner_id)))
	if int(h["pid"]) >= 0:
		return int(h["pid"])
	return int(g.countries[a.owner_id].capital)


## Recuo com histerese. Devolve true se o exército está ocupado se abastecendo.
static func _logistics_step(g: Node, a, c, lg: Dictionary, enemy_regs: Dictionary) -> bool:
	if a.supply >= SUPPLY_RESUME:
		a.resupply = false
	elif a.supply < SUPPLY_RETREAT:
		a.resupply = true
	if not a.resupply:
		return false
	var h := haven(g, a, lg, enemy_regs)
	var dest := int(h["pid"])
	if dest >= 0 and dest != a.province_id and int(h["supply"]) > a.supply:
		_go(g, a, dest, "Recuando para suprimento (%d%%)" % a.supply, lg)
		if a.is_moving():
			return true
	# já no melhor lugar possível: se o país não oferece 80%, aceita o que há e não trava para sempre
	if a.supply >= SUPPLY_RETREAT and a.supply >= int(h["supply"]) - 5:
		a.resupply = false
		return false
	g.ai_notes[a.id] = "Reabastecendo (%d%%)" % a.supply
	if a.posture != WarRules.P_ENTRENCH:
		a.posture = WarRules.P_ENTRENCH
		a.dug = 0
	return true


## Batalha aliada numa vizinha em que vale a pena entrar.
static func _battle_to_support(g: Node, a, enemies: Array, enemy_regs: Dictionary, own_regs: Dictionary) -> int:
	var cands: Array = g.provinces[a.province_id].neighbors.duplicate()
	cands.sort()
	for q in cands:
		var pid := int(q)
		if int(enemy_regs.get(pid, 0)) > 0 and int(own_regs.get(pid, 0)) > 0 \
				and committed(g, a.owner_id, pid, a.id) < MAX_PER_TARGET and advantage(g, a, pid, enemies) >= 100:
			return pid
	return -1


static func regs_by_province(g: Node, owners: Array) -> Dictionary:
	var out := {}
	var ids: Array = g.armies.keys()
	ids.sort()
	for id in ids:
		var e = g.armies[id]
		if owners.has(e.owner_id):
			out[e.province_id] = int(out.get(e.province_id, 0)) + e.regiments
	return out


static func ring_threat(g: Node, pid: int, regs: Dictionary) -> int:
	var n := 0
	for q in g.provinces[pid].neighbors:
		n += int(regs.get(int(q), 0))
	return n


static func path_len(g: Node, from_id: int, to_id: int) -> int:
	if from_id == to_id:
		return 0
	var path: Array = g.find_path(from_id, to_id)
	return path.size() - 1 if not path.is_empty() else -1


static func _fallback(g: Node, a, c, own_regs: Dictionary, enemy_regs: Dictionary) -> int:
	var origin: Vector2 = g.provinces[a.province_id].center
	var best := -1
	var best_d := INF
	for pid in own_regs.keys():
		if int(pid) == a.province_id or int(own_regs[pid]) < a.regiments:
			continue
		if int(enemy_regs.get(int(pid), 0)) > 0:
			continue
		var d: float = origin.distance_squared_to(g.provinces[int(pid)].center)
		if d < best_d:
			best_d = d
			best = int(pid)
	if best >= 0:
		return best
	for pid in c.province_ids:
		if g._supply_range_at(int(pid), c.id) <= 0 or int(pid) == a.province_id:
			continue
		if int(enemy_regs.get(int(pid), 0)) > 0:
			continue
		var d2: float = origin.distance_squared_to(g.provinces[int(pid)].center)
		if d2 < best_d:
			best_d = d2
			best = int(pid)
	return best


const AI_MAX_HOPS := 30


static func _go(g: Node, a, dest: int, why: String, lg: Dictionary = {}) -> void:
	if dest < 0 or dest == a.province_id:
		return
	var retreating := why.begins_with("Recuando")
	if not retreating and not lg.is_empty() and supply_at(g, a, dest, lg) < SUPPLY_ADVANCE:
		g.ai_notes[a.id] = "Sem linha de suprimento até %s" % g.provinces[dest].name
		return
	# vai-e-vem: já voltou uma vez para a anterior; só recuando é que volta de novo
	if a.osc >= 1 and a.prev >= 0 and not why.begins_with("Recuando"):
		var path: Array = g.find_path(a.province_id, dest)
		if path.size() > 1 and int(path[1]) == a.prev:
			g.ai_notes[a.id] = "Mantendo posição (evitando vai-e-vem)"
			return
	# recuo não tem limite de distância: melhor uma marcha longa do que definhar parado
	g._order_move(a, dest, 0 if retreating else AI_MAX_HOPS)
	g.ai_notes[a.id] = why
	if a.is_moving() and not lg.is_empty():
		var old: int = int(lg["src"].get(a.province_id, -1))
		var now: int = int(lg["src"].get(dest, -1))
		if old >= 0:
			lg["demand"][old] = int(lg["demand"].get(old, 0)) - a.regiments
		if now >= 0:
			lg["demand"][now] = int(lg["demand"].get(now, 0)) + a.regiments


## Decide as ordens de todos os exércitos parados de `c` (ids crescentes).
## `force_doc` (opcional, testes) força uma doutrina.
static func think(g: Node, c, force_doc: String = "") -> void:
	var enemies: Array = g.wars_of(c.id)
	var doc := doctrine(force_doc) if force_doc != "" else doctrine_of(g, c)
	var enemy_regs := regs_by_province(g, enemies)
	var own_regs := {}
	var ids: Array = g.armies.keys()
	ids.sort()
	for id in ids:
		var o = g.armies[id]
		if o.owner_id == c.id and not o.is_moving():
			own_regs[o.province_id] = int(own_regs.get(o.province_id, 0)) + o.regiments
	var theaters: Array = AiTheater.build(g, c, doc, enemy_regs)
	g.ai_theaters[c.id] = theaters
	var lg := logistics(g, c.id)
	for id in ids:
		if not g.armies.has(id):
			continue
		var a = g.armies[id]
		if a.owner_id != c.id or a.is_moving():
			continue
		# 0) suprimento vem antes de tudo, inclusive de um cerco em andamento
		if _logistics_step(g, a, c, lg, enemy_regs):
			continue
		var here = g.provinces[a.province_id]
		if here.owner_id != c.id and g.sieges.has(here.id) and int(g.sieges[here.id]["by"]) == c.id:
			g.ai_notes[a.id] = "Sitiando %s" % here.name
			continue
		var mine: int = int(own_regs.get(a.province_id, a.regiments))
		var eh: int = int(enemy_regs.get(a.province_id, 0))
		var ring: int = ring_threat(g, a.province_id, enemy_regs)
		# postura: decide como o exército luta/marcha a partir da situação
		var want := choose_posture(g, a, c, mine, eh, ring)
		if want != a.posture:
			a.posture = want
			a.dug = 0
		# 1) autopreservação
		if should_retreat(mine, eh, ring, a.supply, doc):
			var fb := _fallback(g, a, c, own_regs, enemy_regs)
			if fb >= 0:
				_go(g, a, fb, "Recuando: suprimentos críticos" if a.supply < int(doc["supply"]) else "Recuando: inimigo superior", lg)
				if a.is_moving():
					continue
		if eh > 0 and eh * 100 >= mine * int(doc["retreat"]):
			continue   # sem rota de fuga: luta onde está
		# 2) concentração
		if mine < int(doc["below"]) and ring == 0 and eh == 0:
			var join := _join_target(g, a, own_regs, enemy_regs)
			if join >= 0:
				_go(g, a, join, "Juntando forças", lg)
				if a.is_moving():
					continue
		# apoio a uma batalha aliada vizinha
		var help := _battle_to_support(g, a, enemies, enemy_regs, own_regs)
		if help >= 0:
			_go(g, a, help, "Apoiando a batalha em %s" % g.provinces[help].name, lg)
			if a.is_moving():
				continue
		# 3) defesa: invasor em terra própria
		var inv := _invader(g, a, c, enemy_regs, enemies)
		if inv >= 0:
			_go(g, a, inv, "Expulsando invasor", lg)
			if a.is_moving():
				continue
		# 4) missão do teatro
		var th: Dictionary = AiTheater.theater_for(theaters, a.id)
		if th.is_empty():
			g.ai_notes[a.id] = "Sem teatro de operações"
			continue
		_execute_mission(g, a, c, th, enemy_regs, mine, doc, lg)
		# ocioso em zona de desgaste: volta para onde se abastece
		if not a.is_moving() and a.supply < SUPPLY_COMFORT and eh == 0:
			_withdraw_to_supply(g, a, lg, enemy_regs)


static func _withdraw_to_supply(g: Node, a, lg: Dictionary, enemy_regs: Dictionary) -> void:
	var h := haven(g, a, lg, enemy_regs)
	var dest := int(h["pid"])
	if dest < 0 or dest == a.province_id or int(h["supply"]) < a.supply + 10:
		return
	_go(g, a, dest, "Recuando para suprimento (%d%%)" % a.supply, lg)
	if a.is_moving():
		a.resupply = true


## Em paz, exércitos longe demais da capital ou de um depósito também voltam para casa.
static func peace_supply(g: Node, c) -> void:
	var hungry: Array = []
	var ids: Array = g.armies.keys()
	ids.sort()
	for id in ids:
		var a = g.armies[id]
		if a.owner_id == c.id and not a.is_moving() and a.supply < SUPPLY_COMFORT:
			hungry.append(a)
	if hungry.is_empty():
		return
	var lg := logistics(g, c.id)
	for a in hungry:
		_withdraw_to_supply(g, a, lg, {})


static func choose_posture(g: Node, a, c, mine: int, eh: int, ring: int) -> int:
	var h: int = g.provinces[a.province_id].holder()
	if h >= 0 and h != c.id and g.at_war(c.id, h):
		return WarRules.P_SIEGE
	if eh > 0 or ring > mine:
		return WarRules.P_ENTRENCH
	if ring == 0:
		return WarRules.P_ADVANCE
	return WarRules.P_NORMAL


static func _execute_mission(g: Node, a, c, th: Dictionary, enemy_regs: Dictionary, mine: int, doc: Dictionary, lg: Dictionary) -> void:
	var tag: String = "Teatro %s [%s]" % [g.countries[int(th["enemy"])].name, str(th["plan"])]
	match str(th["plan"]):
		"offensive":
			var obj: int = int(th["objective"])
			var okay: bool = obj >= 0 and a.supply >= int(doc["supply"]) and can_attack(g, a, obj, g.wars_of(c.id)) \
				and supply_at(g, a, obj, lg) >= SUPPLY_ADVANCE
			if okay:
				_go(g, a, obj, "%s: avançando sobre %s" % [tag, g.provinces[obj].name], lg)
				return
			var alt := best_target(g, a, c, g.wars_of(c.id), enemy_regs, mine, doc, lg)
			if alt >= 0:
				_go(g, a, alt, "%s: alvo alternativo %s" % [tag, g.provinces[alt].name], lg)
				return
			var rally := _rally_target(g, a, c)
			if rally >= 0:
				_go(g, a, rally, "%s: concentrando para atacar" % tag, lg)
				return
			g.ai_notes[a.id] = "%s: aguardando reforços" % tag
		"defensive":
			var hold: int = int(th["hold"])
			if hold >= 0 and hold != a.province_id:
				_go(g, a, hold, "%s: defendendo %s" % [tag, g.provinces[hold].name], lg)
			else:
				g.ai_notes[a.id] = "%s: mantendo a linha" % tag
		_:
			g.ai_notes[a.id] = "%s: vigilância" % tag


static func _join_target(g: Node, a, own_regs: Dictionary, enemy_regs: Dictionary) -> int:
	var origin: Vector2 = g.provinces[a.province_id].center
	var cands: Array = []
	for pid in own_regs.keys():
		if int(pid) == a.province_id or int(own_regs[pid]) < a.regiments:
			continue
		cands.append({"id": int(pid), "d": origin.distance_squared_to(g.provinces[int(pid)].center)})
	cands.sort_custom(func(x, y): return x["d"] < y["d"] or (x["d"] == y["d"] and x["id"] < y["id"]))
	for i in mini(cands.size(), 3):
		var pid: int = int(cands[i]["id"])
		if int(enemy_regs.get(pid, 0)) > 0:
			continue
		var n := path_len(g, a.province_id, pid)
		if n > 0 and n <= CONCENTRATE_HOPS:
			return pid
	return -1


## Sem vantagem sozinho: junta-se ao exército próprio mais forte que esteja perto.
static func _rally_target(g: Node, a, c) -> int:
	var cands: Array = []
	for o in g.armies.values():
		if o.owner_id != c.id or o.id == a.id or o.is_moving() or o.province_id == a.province_id:
			continue
		if o.regiments > a.regiments or (o.regiments == a.regiments and o.id < a.id):
			cands.append([-o.regiments, o.id, o.province_id])
	cands.sort()
	for i in mini(cands.size(), 4):
		var n := path_len(g, a.province_id, int(cands[i][2]))
		if n > 0 and n <= CONCENTRATE_HOPS:
			return int(cands[i][2])
	return -1


static func _invader(g: Node, a, c, enemy_regs: Dictionary, enemies: Array) -> int:
	var origin: Vector2 = g.provinces[a.province_id].center
	var best := -1
	var best_d := INF
	var keys: Array = enemy_regs.keys()
	keys.sort()
	for pid in keys:
		var ip = g.provinces[int(pid)]
		if ip.owner_id != c.id and ip.holder() != c.id:
			continue
		if not can_attack(g, a, int(pid), enemies):
			continue
		var d: float = origin.distance_squared_to(g.provinces[int(pid)].center)
		if d < best_d:
			best_d = d
			best = int(pid)
	if best >= 0:
		return best
	# retomar terra própria ocupada e vazia
	for p in g.provinces_occupied_of(c.id):
		var d2: float = origin.distance_squared_to(p.center)
		if int(enemy_regs.get(p.id, 0)) == 0 and p.id != a.province_id and d2 < best_d:
			best_d = d2
			best = p.id
	return best


static func best_target(g: Node, a, c, enemies: Array, enemy_regs: Dictionary, mine: int, doc: Dictionary, lg: Dictionary = {}) -> int:
	var origin: Vector2 = g.provinces[a.province_id].center
	var cands: Array = []
	for p in g.provinces:
		if enemies.has(p.holder()):
			var garr: int = int(enemy_regs.get(p.id, 0))
			if garr * 100 > mine * int(doc["garrison"]):
				continue
			cands.append({"id": p.id, "d": origin.distance_squared_to(p.center) / maxf(1.0, float(province_value(g, p, c)) / 40.0)})
	cands.sort_custom(func(x, y): return x["d"] < y["d"] or (x["d"] == y["d"] and x["id"] < y["id"]))
	var best := -1
	var best_s := -1000000
	var tried := 0
	for i in cands.size():
		if tried >= 6 or i >= 40:
			break
		var pid: int = int(cands[i]["id"])
		if (not lg.is_empty() and supply_at(g, a, pid, lg) < SUPPLY_ADVANCE) or not can_attack(g, a, pid, enemies):
			continue
		tried += 1
		var hops := path_len(g, a.province_id, pid)
		if hops < 0:
			continue
		var s := target_score(province_value(g, g.provinces[pid], c), hops, int(enemy_regs.get(pid, 0)), doc)
		if s > best_s:
			best_s = s
			best = pid
	return best
