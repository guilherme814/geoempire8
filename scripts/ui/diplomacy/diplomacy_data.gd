class_name DiplomacyData
extends RefCounted
## Dados da central de Relações Exteriores (G4), lidos do motor. Nenhuma regra nova: disponibilidade
## vem dos can_*() do Game, textos de requisito vêm das constantes dele, comandos são os de Cmd.
## `g` (Game) é parâmetro para a lógica ser testável sem a interface.

const FILTERS := ["Todos", "Aliados e vassalos", "Em guerra", "Com tratado"]


## Situação diplomática do par: {"text", "kind"} (kind: war, vassal, overlord, vassal_of, ally, embargo, truce, neutral).
static func status(g: Object, me: int, t: int) -> Dictionary:
	var tc = g.countries[t]
	if g.at_war(me, t):
		return {"text": "Em guerra", "kind": "war"}
	if tc.overlord == me:
		return {"text": "Seu vassalo", "kind": "vassal"}
	if g.countries[me].overlord == t:
		return {"text": "Seu suserano", "kind": "overlord"}
	if tc.overlord >= 0:
		return {"text": "Vassalo de %s" % g.countries[tc.overlord].name, "kind": "vassal_of"}
	if g.allied(me, t):
		return {"text": "Aliado", "kind": "ally"}
	if g.embargoes.has(me * 1000 + t) or g.embargoes.has(t * 1000 + me):
		return {"text": "Embargo", "kind": "embargo"}
	if g.truce_left(me, t) > 0:
		return {"text": "Trégua (%d dias)" % g.truce_left(me, t), "kind": "truce"}
	return {"text": "Neutro", "kind": "neutral"}


static func has_any_treaty(g: Object, me: int, t: int) -> bool:
	for tk in g.TREATY_COST.size():
		if g.treaty_active(me, t, tk):
			return true
	return false


## Diretório de países vivos (exceto o jogador), já filtrado e ordenado: guerra, vassalagem, aliança, resto; por opinião.
static func directory(g: Object, me: int, filter: int = 0) -> Array:
	var rows: Array = []
	var mc = g.countries[me]
	for c in g.countries:
		if c.id == me or not c.is_alive():
			continue
		var st := status(g, me, c.id)
		var kind: String = st["kind"]
		var pr := 3
		if kind == "war":
			pr = 0
		elif kind == "vassal" or kind == "overlord":
			pr = 1
		elif kind == "ally":
			pr = 2
		match filter:
			1:
				if pr != 1 and pr != 2:
					continue
			2:
				if pr != 0:
					continue
			3:
				if not has_any_treaty(g, me, c.id):
					continue
		rows.append({"id": c.id, "name": str(c.name), "tag": str(c.tag), "pr": pr, "op": int(g.opinion(me, c.id)), "status": st, "color": c.color})
	rows.sort_custom(func(x, y):
		if int(x["pr"]) != int(y["pr"]):
			return int(x["pr"]) < int(y["pr"])
		if int(x["op"]) != int(y["op"]):
			return int(x["op"]) > int(y["op"])
		return int(x["id"]) < int(y["id"]))
	return rows


## Números do resumo: aliados, vassalos, guerras, tratados ativos, embargos que envolvem o jogador e infâmia.
static func summary(g: Object, me: int) -> Dictionary:
	var treaties := 0
	var embargoes := 0
	for c in g.countries:
		if c.id == me or not c.is_alive():
			continue
		for tk in g.TREATY_COST.size():
			if g.treaty_active(me, c.id, tk):
				treaties += 1
		if g.embargoes.has(me * 1000 + c.id) or g.embargoes.has(c.id * 1000 + me):
			embargoes += 1
	return {
		"allies": g.allies_of(me).size(), "vassals": g.vassals_of(me).size(), "wars": g.wars_of(me).size(),
		"treaties": treaties, "embargoes": embargoes, "infamy": int(g.countries[me].infamy),
		"overlord": int(g.countries[me].overlord),
	}


static func war_block_reason(g: Object, me: int, t: int) -> String:
	if g.countries[me].overlord >= 0:
		return "Vassalos não declaram guerra."
	if g.countries[t].overlord == me:
		return "Não se ataca o próprio vassalo."
	if g.allied(me, t):
		return "Rompa a aliança antes."
	if g.truce_left(me, t) > 0:
		return "Trégua por mais %d dias." % g.truce_left(me, t)
	return ""


static func _act(id: String, label: String, enabled: bool, hint: String, cmd: Dictionary) -> Dictionary:
	return {"id": id, "label": label, "enabled": enabled, "hint": hint, "cmd": cmd}


## Ações contra `t` em quatro grupos. `enabled` = can_*() do motor; `hint` = requisito/efeito das constantes.
static func action_groups(g: Object, me: int, t: int) -> Array:
	var tc = g.countries[t]
	var groups: Array = []
	var rel: Array = []
	rel.append(_act("improve", "Melhorar relações (%d)" % g.IMPROVE_COST, g.can_improve(me, t), "Sobe a opinião dele sobre você.", Cmd.improve_relations(t)))
	rel.append(_act("aid", "Enviar ajuda (%d)" % g.AID_COST, g.can_send_aid(me, t), "O país recebe %d de ouro e a opinião sobe %d." % [g.AID_GIFT, g.AID_OPINION], Cmd.send_aid(t)))
	groups.append({"title": "Relações", "actions": rel})

	var tre: Array = []
	for tk in 2:
		if g.treaty_active(me, t, tk):
			var left: int = int(g.treaties.get(g._pair(me, t) * 10 + tk, 0)) - g.tick
			var extra := " Romper custa %d de infâmia e %d de opinião." % [g.PACT_BREAK_INFAMY, g.PACT_BREAK_OPINION] if tk == 0 else ""
			tre.append(_act("break_treaty_%d" % tk, "Romper: %s" % g.TREATY_NAMES[tk], true, "Vence em %d dias.%s" % [left, extra], Cmd.break_treaty(t, tk)))
		else:
			var eff: String = "Bloqueia declarações de guerra entre os dois." if tk == 0 else "+%d%% de comércio para cada lado (máx. 3 acordos)." % g.TREATY_TRADE_PCT
			tre.append(_act("treaty_%d" % tk, "%s (%d)" % [g.TREATY_NAMES[tk], int(g.TREATY_COST[tk])], g.can_treaty(me, t, tk), "Exige opinião %d. Dura %d dias. %s" % [int(g.TREATY_MIN_OPINION[tk]), g.TREATY_DAYS, eff], Cmd.propose_treaty(t, tk)))
	var is_ally: bool = g.allied(me, t)
	var vassal_pair: bool = tc.overlord == me or g.countries[me].overlord == t
	var ally_hint := "Exige opinião %d e nenhum dos dois vassalo ou pária." % g.ALLIANCE_MIN_OPINION
	if not is_ally and g.is_human(t):
		ally_hint = "Alianças com jogadores ainda não existem no motor."
	tre.append(_act("alliance", "Romper aliança" if is_ally else "Propor aliança", not vassal_pair and (is_ally or (g.can_ally(me, t) and not g.is_human(t))), ally_hint if not is_ally else "Aliados são chamados nas guerras defensivas.", Cmd.break_alliance(t) if is_ally else Cmd.propose_alliance(t)))
	groups.append({"title": "Tratados e alianças", "actions": tre})

	var strat: Array = []
	var spy_names := ["Roubar tecnologia", "Sabotar economia", "Insuflar revolta"]
	for oi in 3:
		strat.append(_act("spy_%d" % oi, "%s (%d)" % [spy_names[oi], g.SPY_COST], g.can_spy(me, t), "Chance base %d%%; falhar custa %d de opinião. Espera: %d meses (restam %d)." % [int(g.SPY_CHANCE[oi]), g.SPY_CAUGHT_OPINION, g.SPY_COOLDOWN, g.countries[me].spy_cd], Cmd.spy(t, oi)))
	var jlabel := "Justificar guerra (%d)" % g.JUSTIFY_COST
	if g.has_cb(me, t):
		jlabel = "Casus belli pronto"
	elif g.cb_pending_days(me, t) > 0:
		jlabel = "Justificando (%d dias)" % g.cb_pending_days(me, t)
	strat.append(_act("justify", jlabel, g.can_justify(me, t), "Com casus belli, declarar guerra não gera infâmia nem coalizão. Pronto em %d dias, vale %d dias." % [g.JUSTIFY_DAYS, g.CB_VALID_DAYS], Cmd.justify(t)))
	var has_emb: bool = g.embargoes.has(me * 1000 + t)
	strat.append(_act("embargo", "Suspender embargo" if has_emb else "Embargar", has_emb or g.can_embargo(me, t), "Bloqueia o comércio entre os dois países.", Cmd.lift_embargo(t) if has_emb else Cmd.embargo(t)))
	groups.append({"title": "Estratégia", "actions": strat})

	var war: Array = []
	if not g.at_war(me, t):
		var why := war_block_reason(g, me, t)
		war.append(_act("declare", "Declarar guerra", g.can_declare_war(me, t), why if why != "" else "Sem casus belli gera infâmia.", Cmd.declare_war(t)))
	if tc.overlord == me:
		war.append(_act("annex", "Anexar vassal (%s)" % Money.fmt(g.annex_cost(t)), g.can_annex_vassal(me, t), "Exige %d dias de vassalagem." % g.ANNEX_MIN_DAYS, Cmd.annex_vassal(t)))
		war.append(_act("release", "Libertar vassal", true, "O país volta a ser independente.", Cmd.release_vassal(t)))
	if not war.is_empty():
		groups.append({"title": "Guerra e vassalagem", "actions": war})
	return groups


## Termos de paz com o inimigo (guerra em curso), exatamente os do motor.
static func peace_rows(g: Object, me: int, t: int) -> Array:
	var out: Array = []
	for o in g.peace_options(me, t):
		out.append({"id": str(o["id"]), "label": str(o["label"]), "need": int(o["need"]), "ok": bool(o["ok"]), "cmd": Cmd.make_peace(t, str(o["id"]))})
	return out


static func _names(g: Object, ids: Array) -> Array:
	var out: Array = []
	for i in ids:
		out.append(str(g.countries[int(i)].name))
	out.sort()
	return out


## Posição (1 = maior) de `cid` entre os países vivos, pela métrica dada (population, provinces, regiments, ships).
static func rank_of(g: Object, cid: int, metric: String) -> int:
	var mine := _metric(g, cid, metric)
	var better := 0
	for c in g.countries:
		if c.is_alive() and c.id != cid and _metric(g, c.id, metric) > mine:
			better += 1
	return better + 1


static func _metric(g: Object, cid: int, metric: String) -> int:
	var c = g.countries[cid]
	match metric:
		"population":
			return g.population_of(c)
		"provinces":
			return c.province_ids.size()
		"regiments":
			return g.regiments_of(cid)
		"ships":
			return c.ships
	return 0


## Dossiê de um país (só leitura): governo e regime, sociedade, economia, forças, alianças/conflitos e ranking.
static func dossier(g: Object, me: int, t: int) -> Dictionary:
	var c = g.countries[t]
	var e: Dictionary = g.estimate_monthly(c)
	var laws := {}
	for id in ["gov", "press", "military", "economy", "trade"]:
		var gi: int = Laws.group_index(id)
		var oi: int = int(c.laws[gi]) if gi >= 0 and gi < c.laws.size() else -1
		if gi >= 0 and oi >= 0:
			laws[id] = str(Laws.option(gi, oi)["name"])
	var allies: Array = g.allies_of(t)
	var foes: Array = g.wars_of(t)
	var vassals: Array = g.vassals_of(t)
	var bilateral_treaties: Array = []
	for tk in g.TREATY_COST.size():
		if g.treaty_active(me, t, tk):
			bilateral_treaties.append(str(g.TREATY_NAMES[tk]))
	return {
		"name": str(c.name), "capital": str(g.provinces[c.capital].name) if c.capital >= 0 and c.capital < g.provinces.size() else "—",
		"laws": laws, "culture": Cultures.cname(c.culture) if c.culture >= 0 else "—", "faith": Cultures.rname(c.faith) if c.faith >= 0 else "—",
		"stability": int(c.stability), "overlord": str(g.countries[c.overlord].name) if c.overlord >= 0 else "",
		"population": int(g.population_of(c)), "literacy_x10": int(c.literacy), "poverty": int(c.poverty),
		"income": int(c.last_income), "expense": int(c.last_expense), "debt": int(c.debt),
		"standard_x10": int(g.standard_of_living_x10(c, e)), "techs": c.techs.size(), "research_pct": int(c.research_pct),
		"provinces": c.province_ids.size(), "regiments": int(g.regiments_of(t)), "ships": int(c.ships),
		"allies": _names(g, allies), "wars": _names(g, foes), "vassals": _names(g, vassals),
		"bilateral_treaties": bilateral_treaties,
		"truce_left": int(g.truce_left(me, t)), "has_cb": bool(g.has_cb(me, t)),
		"ranks": {
			"population": rank_of(g, t, "population"), "provinces": rank_of(g, t, "provinces"),
			"regiments": rank_of(g, t, "regiments"), "ships": rank_of(g, t, "ships"),
		},
	}


const GRAD_LOW := Color(0.82, 0.18, 0.16)
const GRAD_MID := Color(0.40, 0.42, 0.46)
const GRAD_HIGH := Color(0.30, 0.78, 0.45)


## Cor do degradê do atlas: relações (vermelho→cinza→verde) e infâmia (verde→amarelo→vermelho).
static func atlas_gradient(kind: int, t: float) -> Color:
	if kind == 4:
		var mid := Color(0.95, 0.78, 0.20)
		return GRAD_HIGH.lerp(mid, t * 2.0) if t < 0.5 else mid.lerp(GRAD_LOW, (t - 0.5) * 2.0)
	return GRAD_LOW.lerp(GRAD_MID, t * 2.0) if t < 0.5 else GRAD_MID.lerp(GRAD_HIGH, (t - 0.5) * 2.0)


const ATLAS_KINDS := ["Relações", "Alianças", "Tratados", "Vassalagem", "Infâmia"]


## Papel/valor de cada país vivo para o atlas diplomático (só leitura do Game).
## Devolve {país: {"role": String, "t": float}}; `t` (0..1) alimenta os mapas em degradê (relações, infâmia).
## kind: 0 Relações (opinião), 1 Alianças, 2 Tratados e embargos, 3 Vassalagem, 4 Infâmia.
static func atlas_map(g: Object, me: int, kind: int) -> Dictionary:
	var out := {}
	for c in g.countries:
		if not c.is_alive():
			continue
		var role := "none"
		var t := 0.5
		if c.id == me:
			role = "me"
		else:
			match kind:
				0:
					var op: int = int(g.opinion(me, c.id))
					t = clampf((float(op) + 100.0) / 200.0, 0.0, 1.0)
					role = "gradient"
				1:
					if g.at_war(me, c.id):
						role = "war"
					elif g.allied(me, c.id):
						role = "ally"
				2:
					if g.at_war(me, c.id):
						role = "war"
					elif g.embargoes.has(me * 1000 + c.id) or g.embargoes.has(c.id * 1000 + me):
						role = "embargo"
					elif has_any_treaty(g, me, c.id):
						role = "treaty"
				3:
					if c.overlord == me:
						role = "vassal"
					elif g.countries[me].overlord == c.id:
						role = "overlord"
					elif c.overlord >= 0:
						role = "other_vassal"
					else:
						role = "independent"
				4:
					role = "gradient"
		if kind == 4:
			role = "gradient" if c.id != me else "me"
			t = clampf(float(c.infamy) / float(g.INFAMY_MAX), 0.0, 1.0)
		out[c.id] = {"role": role, "t": t}
	return out
