class_name DevPanel
extends VBoxContainer
## Ferramentas de desenvolvimento (só offline): sandbox de guerra e paz, editor de cenário,
## raio-X da IA, inspetor de combate, profiler e gravador/replay determinístico.
## Toda alteração de estado passa por Cmd.dev (por isso entra no replay).

signal closed_request

var map_view: MapView
var overlay: MapOverlay
var _other := -1
var _out: Label
var _status: Label
var _snapshot: Dictionary = {}
var _end_frame := 0
var _end_hash := 0
var _xray: XRayLayer


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status = UIKit.label("", 15, UIKit.GOLD)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)

	_head("Raio-X e mapa")
	var g1 := _grid()
	_btn(g1, "Raio-X da IA", _toggle_xray)
	_btn(g1, "Teatros e suprimentos", func(): map_view.set_mode(MapView.Mode.SUPPLY))

	_head("Sandbox (país-alvo × seu país)")
	var g2 := _grid()
	_btn(g2, "Alvo = dono da província", func():
		var p := _prov()
		if p != null:
			_other = p.owner_id
			_say("Alvo: %s" % Game.countries[_other].name))
	_btn(g2, "Declarar guerra", func(): _send("war", {"a": Game.player_country, "b": _other}))
	_btn(g2, "Forçar paz branca", func(): _send("peace", {"a": Game.player_country, "b": _other}))
	_btn(g2, "Abrir mesa de paz", _open_treaty)
	_btn(g2, "Ocupar província (eu)", func(): _on_prov("occupy", {"a": Game.player_country}))
	_btn(g2, "Ocupar província (alvo)", func(): _on_prov("occupy", {"a": _other}))
	_btn(g2, "Criar 10 regimentos meus", func(): _on_prov("army", {"a": Game.player_country, "n": 10}))
	_btn(g2, "Criar 10 do alvo", func(): _on_prov("army", {"a": _other, "n": 10}))
	_btn(g2, "Mover exército aqui", func():
		var p := _prov()
		if p != null and overlay.selected_army >= 0:
			Game.submit_command(Cmd.move_army(overlay.selected_army, p.id)))
	_btn(g2, "Moral 20 (exército)", func(): _tune({"morale": 20}))
	_btn(g2, "Suprimento 10 (exército)", func(): _tune({"supply": 10}))
	_btn(g2, "Moral e suprimento 100", func(): _tune({"morale": 100, "supply": 100}))
	_btn(g2, "Jogar como o alvo", func(): _send("spectate", {"a": _other}))

	_head("Editor de cenário (toque numa província antes)")
	var g3 := _grid()
	_btn(g3, "Dono = alvo", func(): _on_prov("owner", {"a": _other}))
	_btn(g3, "Dono = eu", func(): _on_prov("owner", {"a": Game.player_country}))
	_btn(g3, "Reivindicação = eu", func(): _on_prov("core", {"a": Game.player_country}))
	_btn(g3, "Forte +1", func():
		var p := _prov()
		if p != null:
			_send("fort", {"province": p.id, "n": (p.barracks + 1) % 6}))
	_btn(g3, "Exportar cenário (JSON)", _export_scenario)

	_head("Depuração")
	var g4 := _grid()
	_btn(g4, "Inspetor de combate", _show_battles)
	_btn(g4, "Profiler militar", _show_profiler)
	_btn(g4, "Gravar replay", _record)
	_btn(g4, "Parar e conferir", _verify)
	_out = UIKit.label("", 14, UIKit.TEXT)
	_out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_out)


func _head(t: String) -> void:
	add_child(UIKit.serif_label(t, 17, UIKit.GOLD_BRIGHT))


func _grid() -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	add_child(g)
	return g


func _btn(parent: Control, text: String, cb: Callable) -> void:
	var b := UIKit.button(text, Vector2(0, 44))
	b.add_theme_font_size_override("font_size", 15)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	parent.add_child(b)


func _say(t: String) -> void:
	_status.text = t


var selected_province := -1


func _prov() -> Province:
	if selected_province < 0 or selected_province >= Game.provinces.size():
		_say("Feche esta janela, toque numa província e volte.")
		return null
	return Game.provinces[selected_province]


func _send(op: String, args: Dictionary) -> void:
	if Net.is_online():
		_say("Ferramentas desligadas no jogo online.")
		return
	Game.submit_command(Cmd.dev(op, args))
	_say("Feito: %s" % op)


func _on_prov(op: String, args: Dictionary) -> void:
	var p := _prov()
	if p != null:
		args["province"] = p.id
		_send(op, args)


func _tune(args: Dictionary) -> void:
	if overlay.selected_army < 0:
		_say("Selecione um exército no mapa.")
		return
	args["army"] = overlay.selected_army
	_send("tune", args)


func _toggle_xray() -> void:
	if _xray == null:
		_xray = XRayLayer.new()
		map_view.add_child(_xray)
	else:
		_xray.visible = not _xray.visible
	_say("Raio-X %s" % ("ligado" if _xray.visible else "desligado"))


func _open_treaty() -> void:
	if _other < 0 or not Game.at_war(Game.player_country, _other):
		_say("Escolha um alvo em guerra com você.")
		return
	var t := TreatyPanel.new()
	t.enemy = _other
	get_tree().root.add_child(t)


func _show_battles() -> void:
	if Game.battle_log.is_empty():
		_out.text = "Nenhuma batalha registrada ainda."
		return
	var lines: Array[String] = []
	for i in range(Game.battle_log.size() - 1, maxi(-1, Game.battle_log.size() - 7), -1):
		var r: Dictionary = Game.battle_log[i]
		lines.append("Dia %d · %s · %s" % [int(r["tick"]), Game.provinces[int(r["pid"])].name, WarRules.PHASE_NAMES[int(r["bx"]["phase"])]])
		for side in ["x", "y"]:
			var b: Dictionary = r["b" + side]
			lines.append("  %s: %d reg, perde %d | moral %d (×%d%%) sup %d | terreno ×%d%% postura ×%d%% general ×%d%% armas ×%d%%" % [
				Game.countries[int(r[side])].tag, int(r["r" + side]), int(r["l" + side]), int(r["m" + side]), int(b["morale"]),
				int(r["s" + side]), int(b["terrain"]), int(b["posture"]), int(b["general"]), int(b["arms"])])
	_out.text = "\n".join(lines)


func _show_profiler() -> void:
	var lines: Array[String] = ["Tempo por etapa (ms): média / p95 / máx"]
	for label in ["armies", "supply", "war", "ai", "month", "day"]:
		var s: Dictionary = PerfMonitor.summary(label)
		lines.append("%s: %s / %s / %s (%d amostras)" % [label, str(s.get("avg", 0)), str(s.get("p95", 0)), str(s.get("max", 0)), int(s.get("n", 0))])
	_out.text = "\n".join(lines)


func _record() -> void:
	if Net.is_online():
		return
	Game.finish_month()
	_snapshot = Game.serialize_state()
	Game.dev_recording.clear()
	Game.dev_is_recording = true
	_say("Gravando. Jogue um pouco (menos de um mês é o ideal) e toque em Parar e conferir.")


## Recarrega o instante inicial, repete os mesmos comandos nos mesmos quadros e compara o hash.
func _verify() -> void:
	if not Game.dev_is_recording:
		_say("Toque em Gravar primeiro.")
		return
	Game.dev_is_recording = false
	Game.finish_month()
	_end_frame = Game.frame
	_end_hash = Game.state_hash()
	var final_state: Dictionary = Game.serialize_state()
	var cmds: Array = Game.dev_recording.duplicate(true)
	var result := DevPanel.replay(_snapshot, cmds, _end_frame)
	_say("Replay %s (%d comandos, %d quadros)." % ["idêntico" if result == _end_hash else "DIVERGIU", cmds.size(), _end_frame - int(_snapshot.get("frame", 0))])
	Game.load_state(final_state)


static func replay(snapshot: Dictionary, cmds: Array, end_frame: int) -> int:
	Game.load_state(snapshot.duplicate(true))
	var i := 0
	var guard := 0
	while Game.frame < end_frame and guard < 20000:
		guard += 1
		var batch: Array = []
		while i < cmds.size() and int(cmds[i][0]) <= Game.frame:
			batch.append((cmds[i][1] as Dictionary).duplicate(true))
			i += 1
		Game.step(batch)
		Game.finish_month()
	while i < cmds.size():
		Game.apply_command((cmds[i][1] as Dictionary).duplicate(true))
		i += 1
	Game.finish_month()
	return Game.state_hash()


func _export_scenario() -> void:
	var out := {"date": Game.clock.format(), "provinces": [], "armies": []}
	for p in Game.provinces:
		out["provinces"].append({"id": p.id, "name": p.name, "owner": Game.countries[p.owner_id].tag if p.owner_id >= 0 else "",
			"core": Game.countries[p.core_owner].tag if p.core_owner >= 0 else "", "forts": p.barracks, "depot": int(p.bld.get("depot", 0))})
	for a in Game.armies.values():
		out["armies"].append({"owner": Game.countries[a.owner_id].tag, "province": a.province_id, "regiments": a.regiments})
	var f := FileAccess.open("user://cenario.json", FileAccess.WRITE)
	if f == null:
		_say("Não consegui gravar o arquivo.")
		return
	f.store_string(JSON.stringify(out))
	f.close()
	_say("Cenário salvo em %s" % ProjectSettings.globalize_path("user://cenario.json"))
