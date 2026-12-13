class_name WarHub
extends VBoxContainer
## Central de Guerra (Fase 1): resumo militar + abas Exércitos / Guerras / Logística.
## Camada de apresentação: lê o motor (WarData → Game) e pede ações por Cmd; não calcula regras.

signal focus_army(aid: int)
signal open_diplomacy(enemy: int)
signal show_on_map()

var _tabs: SegmentedTabs
var _summary: HBoxContainer
var _content: VBoxContainer
var _confirm_disband := -1
var _open_army := -1


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary = HBoxContainer.new()
	_summary.add_theme_constant_override("separation", 10)
	add_child(_summary)
	_tabs = SegmentedTabs.new().setup(["Exércitos", "Guerras", "Logística"])
	_tabs.selected.connect(func(_i: int): _confirm_disband = -1; refresh())
	add_child(_tabs)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 8)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(_content)


func refresh() -> void:
	if _content == null or not Game.loaded:
		return
	var me: int = Game.player_country
	var e := Game.estimate_monthly(Game.countries[me])
	UIKit.clear(_summary)
	var lg := WarData.logistics(Game, me)
	var wars: Array = Game.wars_of(me)
	_summary.add_child(StatusCard.stat("%d" % int(lg["regiments"]), "regimentos em %d exército(s)" % int(lg["armies"])))
	_summary.add_child(StatusCard.stat("%d" % WarData.ships_of(Game, me), "navios"))
	_summary.add_child(StatusCard.stat("%d" % wars.size(), "guerra(s) em curso", UIKit.NEG if not wars.is_empty() else UIKit.TEXT))
	_summary.add_child(StatusCard.stat("%d%%" % int(lg["avg_supply"]), "abastecimento médio", StatusCard.color_for_ratio(int(lg["avg_supply"]))))
	_summary.add_child(StatusCard.stat(Money.fmt(int(e["upkeep_army"]) + int(e["upkeep_barracks"]) + int(e["upkeep_navy"])), "manutenção/mês"))
	_tabs.set_label(1, "Guerras (%d)" % wars.size() if not wars.is_empty() else "Guerras")
	UIKit.clear(_content)
	match _tabs.current:
		0:
			_armies_tab(me)
		1:
			_wars_tab(me)
		_:
			_logistics_tab(lg)


# ---------------------------------------------------------------- Exércitos
func _armies_tab(me: int) -> void:
	var rows := WarData.army_rows(Game, me)
	var c: Country = Game.countries[me]
	if not Game.wars_of(me).is_empty():
		var af := UIKit.button("Frente automática (exército e frota): %s" % ("LIGADA" if c.auto_front else "desligada"), Vector2(0, 46), "PrimaryButton" if c.auto_front else "")
		af.pressed.connect(func():
			Game.submit_command(Cmd.set_auto_front(not Game.countries[Game.player_country].auto_front))
			refresh())
		_content.add_child(af)
	if c.mob > 0 or not Game.wars_of(me).is_empty():
		var mob := UIKit.button("Desmobilizar reservas (%d regimentos)" % c.mob if c.mob > 0 else "Mobilizar reservas (+%d reg., %s/mês cada)" % [WarRules.mobilize_size(Game, me), Money.fmt(Game.MOB_UPKEEP)], Vector2(0, 46))
		mob.pressed.connect(func():
			Game.submit_command(Cmd.mobilize(Game.countries[Game.player_country].mob == 0))
			refresh())
		_content.add_child(mob)
	if rows.is_empty():
		_content.add_child(StatusCard.note("Você não tem exércitos. Recrute regimentos pelo cartão de uma província sua (botão Recrutar)."))
		return
	for r in rows:
		var col := StatusCard.card(_content, "")
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 10)
		col.add_child(top)
		var title := UIKit.serif_label("Exército #%d" % int(r["id"]), 19, UIKit.GOLD_BRIGHT)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(title)
		top.add_child(UIKit.label("%d regimento(s) · %d homens" % [int(r["regs"]), int(r["men"])], 16, UIKit.TEXT))
		var where := "Em %s" % str(r["prov_name"])
		if bool(r["moving"]):
			where += "  →  %s (%d dias)" % [str(r["dest_name"]), int(r["eta"])]
		col.add_child(StatusCard.note(where, UIKit.TEXT, 16))
		var srow := HBoxContainer.new()
		srow.add_theme_constant_override("separation", 10)
		col.add_child(srow)
		srow.add_child(UIKit.label("Abastecimento", 15, UIKit.TEXT_DIM))
		srow.add_child(UIKit.bar(float(r["supply"]), 100.0, StatusCard.color_for_ratio(int(r["supply"])), 14.0))
		srow.add_child(UIKit.label("%d%% (%s)" % [int(r["supply"]), str(r["supply_label"])], 15, StatusCard.color_for_ratio(int(r["supply"]))))
		if bool(r["attrition"]):
			col.add_child(StatusCard.note("Abaixo de 75%: o exército perde regimentos todo mês.", UIKit.NEG, 14))
		if _open_army == int(r["id"]):
			_army_detail(col, int(r["id"]))
		var brow := HBoxContainer.new()
		brow.add_theme_constant_override("separation", 6)
		col.add_child(brow)
		var aid: int = int(r["id"])
		var det := UIKit.button("Ocultar detalhes" if _open_army == aid else "Detalhes", Vector2(0, 42))
		det.pressed.connect(func():
			_open_army = -1 if _open_army == aid else aid
			refresh())
		brow.add_child(det)
		var see := UIKit.button("Ver no mapa", Vector2(130, 42))
		see.pressed.connect(func(): focus_army.emit(aid))
		brow.add_child(see)
		if bool(r["moving"]):
			var stop := UIKit.button("Parar", Vector2(90, 42))
			stop.pressed.connect(func():
				Game.submit_command(Cmd.stop_army(aid))
				refresh())
			brow.add_child(stop)
		var dis := UIKit.button("Confirmar dissolução?" if _confirm_disband == aid else "Dissolver", Vector2(0, 42))
		dis.pressed.connect(func():
			if _confirm_disband == aid:
				_confirm_disband = -1
				Game.submit_command(Cmd.disband_army(aid))
			else:
				_confirm_disband = aid
			refresh())
		brow.add_child(dis)


# ---------------------------------------------------------------- Guerras
func _wars_tab(me: int) -> void:
	var rows := WarData.war_rows(Game, me)
	if rows.is_empty():
		_content.add_child(StatusCard.note("Seu país está em paz. Declarações de guerra são feitas pela janela de Diplomacia."))
		return
	_conflict_card(me)
	for r in rows:
		var e: int = int(r["enemy"])
		var oc: Country = Game.countries[e]
		var col := StatusCard.card(_content, "")
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 10)
		col.add_child(top)
		var fl := FlagRect.new()
		fl.custom_minimum_size = Vector2(46, 30)
		fl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		fl.set_country(oc.tag, oc.color)
		top.add_child(fl)
		var t := UIKit.serif_label("Guerra contra %s" % str(r["name"]), 20, UIKit.NEG)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(t)
		top.add_child(UIKit.label("%d dias" % int(r["days"]), 16, UIKit.TEXT_DIM))
		if bool(r["civil"]):
			col.add_child(StatusCard.note("Guerra civil: só é possível encerrar anexando o país.", UIKit.GOLD, 14))
		col.add_child(UIKit.kv_row("Pontuação de guerra", "você %d  x  %d %s" % [int(r["score_me"]), int(r["score_them"]), str(r["name"])], UIKit.TEXT, 16))
		col.add_child(UIKit.bar(float(r["score_me"]), 100.0, UIKit.POS, 14.0))
		col.add_child(UIKit.kv_row("Regimentos", "você %d  x  %d %s" % [int(r["my_regs"]), int(r["enemy_regs"]), str(r["name"])], UIKit.TEXT, 16))
		col.add_child(UIKit.kv_row("Cercos", "seus: %d · contra você: %d" % [int(r["sieges_by_me"]), int(r["sieges_vs_me"])], UIKit.TEXT, 16))
		if str(r["goal_name"]) != "":
			col.add_child(UIKit.kv_row("Objetivo da guerra", "%s (%s)" % [str(r["goal_name"]), "seu" if bool(r["goal_mine"]) else "do inimigo"], UIKit.TEXT, 16))
		col.add_child(UIKit.kv_row("Exaustão de guerra", "você %d  x  %d %s" % [int(r["exh_me"]), int(r["exh_them"]), str(r["name"])], UIKit.NEG if int(r["exh_me"]) >= 60 else UIKit.TEXT, 16))
		var taken := WarData.taken_names(Game, me, e)
		if not (taken["me"] as Array).is_empty():
			col.add_child(StatusCard.note("Tomadas por você (%d): %s" % [(taken["me"] as Array).size(), ", ".join(PackedStringArray(taken["me"]))], UIKit.POS, 15))
		if not (taken["foe"] as Array).is_empty():
			col.add_child(StatusCard.note("Tomadas pelo inimigo (%d): %s" % [(taken["foe"] as Array).size(), ", ".join(PackedStringArray(taken["foe"]))], UIKit.NEG, 15))
		for sg in WarData.siege_list(Game, me, e).slice(0, 6):
			col.add_child(StatusCard.note("%s: %s há %d dias (%d regimento(s) no local)" % [("Seu cerco" if bool(sg["by_me"]) else "Cerco inimigo"), str(sg["name"]), int(sg["days"]), int(sg["regs"])], UIKit.POS if bool(sg["by_me"]) else UIKit.NEG, 15))
		col.add_child(StatusCard.note("Termos de paz que você pode impor (regras do motor):", UIKit.TEXT_DIM, 14))
		for term in r["terms_me"]:
			var ok: bool = bool(term["ok"]) and bool(r["can_peace"])
			var need := "" if int(term["need"]) == 0 else " (exige %d%%)" % int(term["need"])
			col.add_child(StatusCard.note(("✔ " if ok else "✖ ") + str(term["label"]) + need, UIKit.POS if ok else UIKit.TEXT_DIM, 15))
		if not bool(r["can_peace"]):
			col.add_child(StatusCard.note("Ainda não é possível negociar paz (guerra recente).", UIKit.TEXT_DIM, 14))
		var brow := HBoxContainer.new()
		brow.add_theme_constant_override("separation", 6)
		col.add_child(brow)
		var neg := UIKit.button("Negociar paz / Diplomacia", Vector2(0, 44), "PrimaryButton")
		neg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		neg.pressed.connect(func(): open_diplomacy.emit(e))
		brow.add_child(neg)
		if not bool(r["civil"]):
			var tre := UIKit.button("Escolher territórios", Vector2(0, 44))
			tre.disabled = not bool(r["can_peace"])
			tre.pressed.connect(func():
				var t2 := TreatyPanel.new()
				t2.enemy = e
				get_tree().root.add_child(t2))
			brow.add_child(tre)
	_content.add_child(StatusCard.note("Conquista em guerra é ocupação: a província só muda de dono no tratado de paz. Segurar o objetivo rende pontos; a exaustão aproxima a paz.", UIKit.TEXT_DIM, 14))


# ---------------------------------------------------------------- Logística
func _logistics_tab(lg: Dictionary) -> void:
	var col := StatusCard.card(_content, "Abastecimento", "sword")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	row.add_child(StatusCard.stat("%d" % int(lg["ok"]), "exércitos normais", UIKit.POS))
	row.add_child(StatusCard.stat("%d" % int(lg["low"]), "com abastecimento baixo", UIKit.GOLD))
	row.add_child(StatusCard.stat("%d" % int(lg["crit"]), "em estado crítico", UIKit.NEG))
	row.add_child(StatusCard.stat("%d" % int(lg["depots"]), "níveis de depósito"))
	col.add_child(StatusCard.note("O abastecimento vem da capital e dos depósitos, e cai com a distância e com o excesso de regimentos por fonte (cálculo do motor, a cada 5 dias). Abaixo de 75% há desgaste mensal. Construa Depósitos (Infraestrutura) perto das frentes."))
	var worst: Array = lg["worst"]
	if worst.is_empty():
		_content.add_child(StatusCard.note("Sem exércitos para acompanhar."))
		return
	var wc := StatusCard.card(_content, "Exércitos mais pressionados", "")
	for r in worst:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		wc.add_child(line)
		var l := UIKit.label("#%d · %d reg. · %s" % [int(r["id"]), int(r["regs"]), str(r["prov_name"])], 16, UIKit.TEXT)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.clip_text = true
		line.add_child(l)
		line.add_child(UIKit.label("%d%% (%s)" % [int(r["supply"]), str(r["supply_label"])], 16, StatusCard.color_for_ratio(int(r["supply"]))))
		var aid: int = int(r["id"])
		var see := UIKit.button("Ver", Vector2(70, 38))
		see.pressed.connect(func(): focus_army.emit(aid))
		line.add_child(see)


func _army_detail(col: VBoxContainer, aid: int) -> void:
	var d := WarData.army_detail(Game, aid)
	if d.is_empty():
		return
	col.add_child(HSeparator.new())
	col.add_child(UIKit.kv_row("Local", "%s (%s)" % [str(d["prov_name"]), "seu território" if bool(d["own_land"]) else str(d["prov_owner"])], UIKit.TEXT, 16))
	col.add_child(UIKit.kv_row("Mão de obra local", "%d" % int(d["manpower"]), UIKit.TEXT, 16))
	col.add_child(UIKit.kv_row("Custo médio", "%s por regimento/mês (média nacional)" % Money.fmt(int(d["upkeep_each"])), UIKit.TEXT, 16))
	var route: Array = d["route"]
	if route.is_empty():
		col.add_child(StatusCard.note("Parado. Toque numa província no mapa para marchar.", UIKit.TEXT_DIM, 14))
	else:
		var shown: Array = route.slice(0, 6)
		col.add_child(StatusCard.note("Rota (%d dias): %s%s" % [int(d["eta"]), " → ".join(PackedStringArray(shown)), " → …" if route.size() > 6 else ""], UIKit.TEXT, 15))
	if int(d["enemy_here"]) > 0:
		col.add_child(StatusCard.note("Inimigos na mesma província: %d regimento(s)." % int(d["enemy_here"]), UIKit.NEG, 15))
	if int(d["enemy_near"]) > 0:
		col.add_child(StatusCard.note("Inimigos em províncias vizinhas: %d regimento(s)." % int(d["enemy_near"]), UIKit.GOLD, 15))
	if bool(d["hostile_border"]) and int(d["enemy_here"]) == 0 and int(d["enemy_near"]) == 0:
		col.add_child(StatusCard.note("Em fronteira com território inimigo.", UIKit.GOLD, 15))
	var sg: Dictionary = d["siege"]
	if not sg.is_empty():
		col.add_child(StatusCard.note("Província sob cerco de %s há %d dias." % [str(sg["by_name"]), int(sg["days"])], UIKit.NEG, 15))
	if str(d["order"]) != "":
		col.add_child(StatusCard.note("Ordem da frente automática: %s" % str(d["order"]), UIKit.GOLD, 15))
	col.add_child(StatusCard.note("Comandantes e tipos de unidade ainda não existem no motor: todo regimento é igual.", UIKit.TEXT_DIM, 13))


## Cabeçalho do conflito: os dois lados com seus participantes, forças e o atalho para o mapa de guerra.
func _conflict_card(me: int) -> void:
	var confs := WarData.conflicts(Game, me)
	if confs.is_empty():
		return
	var members: Array = confs[0]["members"]
	var col := StatusCard.card(_content, "Conflito em curso", "sword")
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 14)
	col.add_child(cols)
	for sd in 2:
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_theme_constant_override("separation", 4)
		cols.add_child(box)
		box.add_child(UIKit.serif_label("Seu lado" if sd == 0 else "Inimigos", 17, UIKit.POS if sd == 0 else UIKit.NEG))
		var total := 0
		for m in members:
			if int(m["side"]) != sd:
				continue
			total += int(m["regs"])
			var r := HBoxContainer.new()
			r.add_theme_constant_override("separation", 6)
			var c: Country = Game.countries[int(m["id"])]
			var fl := FlagRect.new()
			fl.custom_minimum_size = Vector2(30, 20)
			fl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			fl.set_country(c.tag, c.color)
			r.add_child(fl)
			var tag := ""
			if int(m["id"]) == me:
				tag = " (você)"
			elif bool(m["ally_of_me"]):
				tag = " (aliado)"
			elif int(m["overlord"]) == me:
				tag = " (vassalo)"
			var nm := UIKit.label("%s%s" % [str(m["name"]), tag], 15, UIKit.TEXT)
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nm.clip_text = true
			r.add_child(nm)
			r.add_child(UIKit.label("%d reg." % int(m["regs"]), 14, UIKit.TEXT_DIM))
			box.add_child(r)
		box.add_child(UIKit.label("Total: %d regimentos" % total, 14, UIKit.TEXT_DIM))
	var mapb := UIKit.button("Mostrar no mapa (modo Guerra)", Vector2(0, 44), "PrimaryButton")
	mapb.pressed.connect(func(): show_on_map.emit())
	col.add_child(mapb)
