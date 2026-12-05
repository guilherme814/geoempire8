class_name DiplomacyHub
extends VBoxContainer
## Central de Relações Exteriores (G4): resumo + diretório de países (filtros, rolagem própria) +
## ficha do país com abas Visão geral / Ações / Guerra e paz. Camada de apresentação: lê DiplomacyData
## (→ Game) e envia os comandos de sempre por Game.submit_command.

signal show_atlas(kind: int)

var target := -1

var _summary: HBoxContainer
var _filters: SegmentedTabs
var _dir_box: VBoxContainer
var _detail: VBoxContainer
var _tabs: SegmentedTabs
var _tab_content: VBoxContainer
var _built := false


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary = HBoxContainer.new()
	_summary.add_theme_constant_override("separation", 10)
	add_child(_summary)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 12)
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(cols)
	# diretório (esquerda)
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(320, 0)
	left.add_theme_constant_override("separation", 6)
	cols.add_child(left)
	var atlas_btn := UIKit.button("Atlas diplomático no mapa", Vector2(0, 42), "PrimaryButton")
	atlas_btn.pressed.connect(func(): show_atlas.emit(0))
	left.add_child(atlas_btn)
	_filters = SegmentedTabs.new().setup(["Todos", "Aliados", "Guerra", "Tratados"])
	_filters.selected.connect(func(_i: int): refresh())
	left.add_child(_filters)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = Vector2(0, _list_h())
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(sc)
	_dir_box = VBoxContainer.new()
	_dir_box.add_theme_constant_override("separation", 4)
	_dir_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_dir_box)
	# ficha (direita)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	cols.add_child(right)
	_detail = VBoxContainer.new()
	_detail.add_theme_constant_override("separation", 6)
	right.add_child(_detail)
	_tabs = SegmentedTabs.new().setup(["Dossiê", "Ações", "Guerra e paz"])
	_tabs.selected.connect(func(_i: int): refresh())
	right.add_child(_tabs)
	var sc2 := ScrollContainer.new()
	sc2.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc2.custom_minimum_size = Vector2(0, _list_h() - 70.0)
	sc2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(sc2)
	_tab_content = VBoxContainer.new()
	_tab_content.add_theme_constant_override("separation", 8)
	_tab_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc2.add_child(_tab_content)
	_built = true


func _list_h() -> float:
	return clampf(get_viewport().get_visible_rect().size.y - 330.0, 220.0, 460.0)


static func status_color(kind: String) -> Color:
	match kind:
		"war":
			return UIKit.NEG
		"vassal", "overlord":
			return UIKit.GOLD_BRIGHT
		"vassal_of":
			return UIKit.GOLD
		"ally":
			return UIKit.POS
		"embargo":
			return UIKit.WARN
		"truce":
			return UIKit.TEXT_DIM
	return UIKit.TEXT


func refresh() -> void:
	if not _built or not Game.loaded:
		return
	var me: int = Game.player_country
	var sm := DiplomacyData.summary(Game, me)
	UIKit.clear(_summary)
	_summary.add_child(StatusCard.stat("%d" % int(sm["allies"]), "aliado(s)", UIKit.POS if int(sm["allies"]) > 0 else UIKit.TEXT))
	_summary.add_child(StatusCard.stat("%d" % int(sm["vassals"]), "vassalo(s)"))
	_summary.add_child(StatusCard.stat("%d" % int(sm["wars"]), "guerra(s)", UIKit.NEG if int(sm["wars"]) > 0 else UIKit.TEXT))
	_summary.add_child(StatusCard.stat("%d" % int(sm["treaties"]), "tratado(s)"))
	_summary.add_child(StatusCard.stat("%d" % int(sm["embargoes"]), "embargo(s)"))
	_summary.add_child(StatusCard.stat("%d" % int(sm["infamy"]), "sua infâmia", UIKit.NEG if int(sm["infamy"]) >= Game.INFAMY_BAD else UIKit.TEXT))
	if int(sm["overlord"]) >= 0:
		_summary.add_child(StatusCard.stat("%d%%" % Game.VASSAL_TRIBUTE_PCT, "tributo a %s" % Game.countries[int(sm["overlord"])].name, UIKit.WARN))
	# diretório
	var rows := DiplomacyData.directory(Game, me, _filters.current)
	UIKit.clear(_dir_box)
	if target < 0 or target == me or not Game.countries[target].is_alive():
		var all := DiplomacyData.directory(Game, me, 0)
		target = int(all[0]["id"]) if not all.is_empty() else -1
	if rows.is_empty():
		_dir_box.add_child(StatusCard.note("Nenhum país neste filtro."))
	for r in rows:
		var tid: int = int(r["id"])
		var st: Dictionary = r["status"]
		var b := Button.new()
		b.flat = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 44)
		b.clip_text = true
		b.text = "%s%s — %s (%+d)" % ["▶ " if tid == target else "", str(r["name"]), str(st["text"]), int(r["op"])]
		b.add_theme_font_size_override("font_size", 16)
		b.add_theme_color_override("font_color", UIKit.GOLD_BRIGHT if tid == target else status_color(str(st["kind"])))
		b.pressed.connect(func():
			target = tid
			refresh())
		_dir_box.add_child(b)
	# ficha
	UIKit.clear(_detail)
	UIKit.clear(_tab_content)
	if target < 0:
		return
	var tc: Country = Game.countries[target]
	var st2 := DiplomacyData.status(Game, me, target)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_detail.add_child(head)
	var fl := FlagRect.new()
	fl.custom_minimum_size = Vector2(54, 36)
	fl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fl.set_country(tc.tag, tc.color)
	head.add_child(fl)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(col)
	col.add_child(UIKit.serif_label(tc.name, 22, UIKit.GOLD_BRIGHT))
	col.add_child(UIKit.label(str(st2["text"]), 16, status_color(str(st2["kind"]))))
	var at_war := Game.at_war(me, target)
	_tabs.set_label(2, "Guerra e paz" if at_war else "Guerra")
	match _tabs.current:
		0:
			_overview(me, target)
		1:
			_actions(me, target)
		_:
			_war(me, target, at_war)


func _overview(me: int, t: int) -> void:
	var tc: Country = Game.countries[t]
	var d := DiplomacyData.dossier(Game, me, t)
	var rk: Dictionary = d["ranks"]
	# relação bilateral
	var card := StatusCard.card(_tab_content, "Relação com você", "flag")
	var op: int = Game.opinion(me, t)
	card.add_child(UIKit.kv_row("Opinião sobre você", "%+d" % op, UIKit.POS if op > 10 else (UIKit.NEG if op < -10 else UIKit.TEXT)))
	var inf: int = tc.infamy
	var inf_state := "pária" if inf >= Game.INFAMY_PARIAH else ("mal visto" if inf >= Game.INFAMY_BAD else "respeitado")
	card.add_child(UIKit.kv_row("Infâmia dele", "%d (%s)" % [inf, inf_state], UIKit.NEG if inf >= Game.INFAMY_BAD else UIKit.TEXT))
	for tn in d["bilateral_treaties"]:
		var tk := 0 if str(tn) == str(Game.TREATY_NAMES[0]) else 1
		card.add_child(UIKit.kv_row(str(tn), "vence em %d dias" % (int(Game.treaties.get(Game._pair(me, t) * 10 + tk, 0)) - Game.tick)))
	if Game.allied(me, t):
		card.add_child(UIKit.label("Aliança militar", 16, UIKit.POS))
	if Game.embargoes.has(me * 1000 + t):
		card.add_child(UIKit.label("Você embargou este país", 16, UIKit.WARN))
	if Game.embargoes.has(t * 1000 + me):
		card.add_child(UIKit.label("Este país embargou você", 16, UIKit.WARN))
	if int(d["truce_left"]) > 0:
		card.add_child(UIKit.kv_row("Trégua", "%d dias" % int(d["truce_left"])))
	if bool(d["has_cb"]):
		card.add_child(UIKit.label("Você tem casus belli contra ele", 16, UIKit.GOLD))
	if (d["bilateral_treaties"] as Array).is_empty() and not Game.allied(me, t):
		card.add_child(StatusCard.note("Nenhum acordo vigente.", UIKit.TEXT_DIM, 14))
	# governo e regime
	var gov := StatusCard.card(_tab_content, "Governo e regime", "crown")
	gov.add_child(UIKit.kv_row("Capital", str(d["capital"])))
	var labels := {"gov": "Sistema de governo", "press": "Imprensa", "military": "Serviço militar", "economy": "Política econômica", "trade": "Política comercial"}
	for k in ["gov", "press", "military", "economy", "trade"]:
		if (d["laws"] as Dictionary).has(k):
			gov.add_child(UIKit.kv_row(str(labels[k]), str(d["laws"][k])))
	gov.add_child(UIKit.kv_row("Cultura · religião de Estado", "%s · %s" % [str(d["culture"]), str(d["faith"])]))
	gov.add_child(UIKit.kv_row("Estabilidade", "%d%%" % int(d["stability"]), StatusCard.color_for_ratio(int(d["stability"]))))
	if str(d["overlord"]) != "":
		gov.add_child(UIKit.kv_row("Suserano", str(d["overlord"]), UIKit.GOLD))
	# sociedade e economia
	var eco := StatusCard.card(_tab_content, "Sociedade e economia", "coin")
	eco.add_child(UIKit.kv_row("População", "%s (nº %d)" % [_fmt_pop(int(d["population"])), int(rk["population"])]))
	eco.add_child(UIKit.kv_row("Alfabetização", "%.1f%%" % (float(int(d["literacy_x10"])) / 10.0)))
	eco.add_child(UIKit.kv_row("Miséria", "%d%%" % int(d["poverty"]), UIKit.NEG if int(d["poverty"]) >= 50 else UIKit.TEXT))
	eco.add_child(UIKit.kv_row("Padrão de vida", "%.1f" % (float(int(d["standard_x10"])) / 10.0)))
	eco.add_child(UIKit.kv_row("Receita · despesa (último mês)", "%s · %s" % [Money.fmt(int(d["income"])), Money.fmt(int(d["expense"]))]))
	if int(d["debt"]) > 0:
		eco.add_child(UIKit.kv_row("Dívida", Money.fmt(int(d["debt"])), UIKit.NEG))
	eco.add_child(UIKit.kv_row("Tecnologias · pesquisa", "%d · %d%% da renda" % [int(d["techs"]), int(d["research_pct"])]))
	# forças
	var mil := StatusCard.card(_tab_content, "Poder comparado", "sword")
	mil.add_child(UIKit.kv_row("Províncias", "%d (nº %d) × %d (você)" % [int(d["provinces"]), int(rk["provinces"]), Game.countries[me].province_ids.size()]))
	mil.add_child(UIKit.kv_row("Regimentos", "%d (nº %d) × %d (você)" % [int(d["regiments"]), int(rk["regiments"]), Game.regiments_of(me)]))
	mil.add_child(UIKit.kv_row("Navios", "%d (nº %d) × %d (você)" % [int(d["ships"]), int(rk["ships"]), Game.countries[me].ships]))
	# alianças e conflitos
	var net := StatusCard.card(_tab_content, "Alianças e conflitos", "globe")
	net.add_child(UIKit.kv_row("Aliados", ", ".join(PackedStringArray(d["allies"])) if not (d["allies"] as Array).is_empty() else "nenhum", UIKit.POS if not (d["allies"] as Array).is_empty() else UIKit.TEXT_DIM))
	net.add_child(UIKit.kv_row("Em guerra com", ", ".join(PackedStringArray(d["wars"])) if not (d["wars"] as Array).is_empty() else "ninguém", UIKit.NEG if not (d["wars"] as Array).is_empty() else UIKit.TEXT_DIM))
	if not (d["vassals"] as Array).is_empty():
		net.add_child(UIKit.kv_row("Vassalos", ", ".join(PackedStringArray(d["vassals"]))))
	net.add_child(StatusCard.note("O motor não guarda o histórico de eventos diplomáticos; o dossiê mostra a situação atual.", UIKit.TEXT_DIM, 13))
	if tc.overlord == me:
		var vc := StatusCard.card(_tab_content, "Vassalagem", "crown")
		var left_days := maxi(0, Game.ANNEX_MIN_DAYS - (Game.tick - tc.overlord_since))
		vc.add_child(UIKit.kv_row("Tributo mensal", Money.fmt(maxi(0, tc.last_income) * Game.VASSAL_TRIBUTE_PCT / 100), UIKit.POS))
		vc.add_child(UIKit.kv_row("Anexação", "pronta" if left_days == 0 else "em %d dias" % left_days))


func _actions(me: int, t: int) -> void:
	for grp in DiplomacyData.action_groups(Game, me, t):
		var card := StatusCard.card(_tab_content, str(grp["title"]))
		for a in grp["actions"]:
			var b := UIKit.button(str(a["label"]), Vector2(0, 46))
			b.disabled = not bool(a["enabled"])
			var cmd: Dictionary = a["cmd"]
			b.pressed.connect(func():
				Game.submit_command(cmd)
				refresh())
			card.add_child(b)
			card.add_child(StatusCard.note(("" if bool(a["enabled"]) else "Indisponível agora · ") + str(a["hint"]), UIKit.TEXT_DIM, 13))


func _war(me: int, t: int, at_war: bool) -> void:
	if not at_war:
		_tab_content.add_child(StatusCard.note("Vocês não estão em guerra."))
		var why := DiplomacyData.war_block_reason(Game, me, t)
		if why != "":
			_tab_content.add_child(StatusCard.note(why, UIKit.WARN))
		return
	var wc := StatusCard.card(_tab_content, "Guerra e paz", "sword")
	var mine_sc: int = Game.war_score(me, t)
	var their_sc: int = Game.war_score(t, me)
	wc.add_child(UIKit.kv_row("Pontuação de guerra (você × eles)", "%d × %d" % [mine_sc, their_sc], UIKit.POS if mine_sc > their_sc else UIKit.NEG))
	if not Game.is_human(t):
		var wl: String = AiDiplomacy.willingness(Game, t, me)
		wc.add_child(UIKit.kv_row("Disposição a negociar", wl.capitalize(), UIKit.POS if wl == "alta" else (UIKit.TEXT if wl == "média" else UIKit.NEG)))
	var left_d: int = Game.WAR_MIN_DAYS - Game.war_days(me, t)
	if left_d > 0:
		wc.add_child(StatusCard.note("Paz possível em %d dias." % left_d))
	for o in DiplomacyData.peace_rows(Game, me, t):
		var need := int(o["need"])
		var b := UIKit.button(str(o["label"]) + ("" if need == 0 else " (≥%d)" % need), Vector2(0, 46))
		b.disabled = not bool(o["ok"])
		var cmd: Dictionary = o["cmd"]
		b.pressed.connect(func():
			Game.submit_command(cmd)
			refresh())
		wc.add_child(b)
	wc.add_child(StatusCard.note("Conquistar províncias, cercar e tomar a capital aumenta a pontuação.", UIKit.TEXT_DIM, 14))


static func _fmt_pop(n: int) -> String:
	if n >= 1000000:
		return "%.2f mi" % (float(n) / 1000000.0)
	return "%.1f mil" % (float(n) / 1000.0)
