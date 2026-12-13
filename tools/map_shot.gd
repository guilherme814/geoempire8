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
	quit()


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
