extends SceneTree
## Fotografa o mapa (precisa de tela, ex.: xvfb-run): godot --path . --rendering-driver opengl3
## --resolution 1600x720 --script tools/map_shot.gd -- out=<pasta>
## Só monta o MapView e uma câmera; não toca no estado do jogo, salvo a guerra de demonstração.

# nome, lon, lat, zoom, guerra de demonstração
const SHOTS := [
	["1_mundo", 10.0, 22.0, 0.52, false],
	["2_europa", 14.0, 49.0, 2.2, false],
	["3_america_do_sul", -55.0, -18.0, 1.5, false],
	["4_asia", 90.0, 32.0, 1.5, false],
	["5_alpes_perto", 11.0, 46.0, 4.5, false],
	["6_guerra", 14.0, 49.0, 2.6, true],
]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := "user://"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	var g: Node = root.get_node("Game")
	if not g.loaded:
		g.load_world()
	var view: Node2D = load("res://scripts/map/map_view.gd").new()
	root.add_child(view)
	var overlay: Node2D = load("res://scripts/map/map_overlay.gd").new()
	overlay.name = "MapOverlay"
	view.add_child(overlay)
	var cam := Camera2D.new()
	root.add_child(cam)
	cam.make_current()
	for s in SHOTS:
		if s[4]:
			_start_war(g)
		var y_top := 1.25 * log(tan(PI / 4.0 + 0.4 * deg_to_rad(78.0)))
		var y := 1.25 * log(tan(PI / 4.0 + 0.4 * deg_to_rad(float(s[2]))))
		cam.position = Vector2((float(s[1]) + 180.0) / 360.0 * g.map_size.x, (y_top - y) * g.map_size.x / TAU)
		cam.zoom = Vector2.ONE * float(s[3])
		view.set_zoom_level(float(s[3]))
		view.queue_redraw()
		for i in 20:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("%s.png" % s[0]))
		print("SHOT ", s[0])
	await _war_shots(g, view, overlay, cam, out)
	await _hud_shots(g, view, out)
	quit()


func _save(out: String, name: String) -> void:
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("%s.png" % name))
	print("SHOT ", name)


## Ocupação, batalha, modo de suprimentos, raio-X, tratado e painel de desenvolvimento.
func _war_shots(g: Node, view: Node2D, overlay: Node2D, cam: Camera2D, out: String) -> void:
	var events := root.get_node("Events")
	g.load_world()
	var att := -1
	var def := -1
	var pid := -1
	for p in g.provinces:
		if p.owner_id < 0 or p.lon < 2.0 or p.lon > 20.0 or p.lat < 45.0 or p.lat > 55.0:
			continue
		for nb in p.neighbors:
			var o: int = g.provinces[int(nb)].owner_id
			if o >= 0 and o != p.owner_id and g.countries[o].province_ids.size() >= 4:
				att = p.owner_id
				def = o
				pid = int(nb)
				break
		if pid >= 0:
			break
	g.player_country = att
	g._start_war(att, def)
	var taken: Array = [pid]
	for q in g.provinces[pid].neighbors:
		if g.provinces[int(q)].owner_id == def and taken.size() < 3:
			taken.append(int(q))
	for i in taken.size():
		g.apply_command({"type": "dev", "op": "occupy", "a": att, "province": taken[i], "issuer": att})
		g.provinces[taken[i]].occ = 40 + i * 30
	g._add_regiments(pid, att, 14)
	g._add_regiments(pid, def, 9)
	g._add_regiments(taken.back(), att, 6, 2)
	g._advance_war()
	view.set_zoom_level(8.0)
	overlay.set_zoom_level(view.zoom_level)
	cam.position = g.provinces[pid].center
	cam.zoom = Vector2.ONE * 8.0
	view._refresh_all()
	events.state_loaded.emit()
	overlay.queue_redraw()
	await _save(out, "7_ocupacao_batalha")

	var xray: Node2D = load("res://scripts/map/xray_layer.gd").new()
	view.add_child(xray)
	xray.zoom_level = view.zoom_level
	xray.queue_redraw()
	await _save(out, "8_raio_x")
	xray.queue_free()

	view.set_mode(view.Mode.SUPPLY)
	view.set_zoom_level(2.2)
	overlay.set_zoom_level(view.zoom_level)
	cam.zoom = Vector2.ONE * 2.2
	await _save(out, "9_suprimentos")
	view.set_mode(view.Mode.POLITICAL)

	g.wars[g._war_index(att, def)]["days"] = 200
	var treaty: CanvasLayer = load("res://scripts/ui/war/treaty_panel.gd").new()
	treaty.enemy = def
	root.add_child(treaty)
	await _save(out, "10_tratado")
	treaty.queue_free()

	var layer := CanvasLayer.new()
	root.add_child(layer)
	var panel := PanelContainer.new()
	panel.theme = load("res://scripts/ui/ui_kit.gd").make_theme()
	panel.position = Vector2(400, 20)
	panel.size = Vector2(640, 680)
	layer.add_child(panel)
	var sc := ScrollContainer.new()
	panel.add_child(sc)
	var dev: VBoxContainer = load("res://scripts/ui/dev/dev_panel.gd").new()
	dev.custom_minimum_size = Vector2(610, 0)
	dev.map_view = view
	dev.overlay = overlay
	sc.add_child(dev)
	await process_frame
	dev._show_battles()
	await _save(out, "11_ferramentas")
	layer.queue_free()


## Interface real sobre a guerra: painel do exército, cartão da província ocupada e central de guerra.
func _hud_shots(g: Node, view: Node2D, out: String) -> void:
	var events := root.get_node("Events")
	var hud: CanvasLayer = load("res://scripts/ui/hud.gd").new()
	hud.name = "HUD"
	hud.map_view = view
	root.add_child(hud)
	for i in 5:
		await process_frame
	var mine := -1
	for a in g.armies.values():
		if a.owner_id == g.player_country:
			mine = a.id
			break
	events.army_selected.emit(mine)
	var occ: Array = g.occupied.keys()
	occ.sort()
	if not occ.is_empty():
		events.province_selected.emit(int(occ[0]))
	await _save(out, "12_painel_exercito")
	# cartão de batalha e alerta de suprimento
	var card: GDScript = load("res://scripts/ui/war/battle_card.gd")
	var foes: Array = g.wars_of(g.player_country)
	g.speed = 0      # pausado: a batalha montada não pode andar enquanto a tela desenha
	for a in g.armies.values():
		if a.owner_id == g.player_country and not foes.is_empty():
			g._add_regiments(a.province_id, int(foes[0]), 7)
			a.supply = 30
			a.bdays = 2
			events.army_selected.emit(a.id)
			events.province_selected.emit(a.province_id)
			if card.sides_at(g, a.province_id).is_empty():
				print("SEM BATALHA para o cartao")
			await _save(out, "15_cartao_de_batalha")
			break
	events.army_selected.emit(-1)
	hud._toggle_window("war")
	hud._war_hub._tabs.current = 1
	hud._war_hub.refresh()
	await _save(out, "13_central_de_guerra")
	hud._toggle_window("war")
	hud._toggle_window("dev")
	await _save(out, "14_ferramentas_no_menu")
	print("HUD OK")


## Primeiro par de vizinhos europeus, só para mostrar a linha de frente.
func _start_war(g: Node) -> void:
	for p in g.provinces:
		if p.owner_id < 0 or p.lon < 5.0 or p.lon > 20.0 or p.lat < 45.0 or p.lat > 55.0:
			continue
		for nb in p.neighbors:
			var o: int = g.provinces[int(nb)].owner_id
			if o >= 0 and o != p.owner_id:
				g._start_war(p.owner_id, o)
				root.get_node("Events").war_changed.emit()
				return
