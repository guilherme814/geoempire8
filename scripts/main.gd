extends Node
## Cena principal: monta mapa, câmera e HUD e liga os sinais entre eles.
## Os nós são criados por código para que o .tscn seja mínimo e fácil de versionar.
##
## Toque no mapa:
##  - sobre um marcador de exército  -> seleciona o exército;
##  - com um exército SEU selecionado, sobre uma província -> ordem de marcha;
##  - caso contrário -> seleciona a província (mar limpa a seleção).

var map_view: MapView
var overlay: MapOverlay
var camera: MapCamera
var hud: HUD
var select: CountrySelect
var menu: MainMenu
var _host_port: int = 0
var _known_players: Dictionary = {}
var _splash: SplashScreen


func _ready() -> void:
	if not Game.loaded:
		push_error("GeoEmpire: mundo não carregado; verifique data/world.json")
		return
	var splash: SplashScreen = null
	if not Net.is_online():
		splash = SplashScreen.new()
		_splash = splash
		add_child(splash)
		await get_tree().process_frame
		await get_tree().process_frame
	_boot(splash)
	Game.slice_months = not Net.is_online()   # turno mensal fatiado só no jogo local


func _step(splash: SplashScreen, p: float, text: String) -> void:
	Events.trace.emit("boot", "%s (%.0f%%, %d ms desde o início)" % [text, p * 100.0, Time.get_ticks_msec()])
	if splash != null and is_instance_valid(splash):
		splash.set_progress(p, text)


func _boot(splash: SplashScreen) -> void:
	_step(splash, 0.04, "Verificando arquivos e dados do cenário…")
	await get_tree().process_frame
	var report: Dictionary = BootCheck.run(Game)
	Game.boot_report = report
	var warn_n: int = (report["warnings"] as Array).size()
	Events.trace.emit("boot", "Dados: %d províncias, %d países, %d tags | %d correção(ões) | %d aviso(s) | %d erro(s)" % [
		report["provinces"], report["countries"], report["tags"], report["fixed"], warn_n, (report["errors"] as Array).size()])
	for line in (report["errors"] as Array).slice(0, 12):
		Events.trace.emit("boot", "ERRO de dados: %s" % line)
	for line in (report["warnings"] as Array).slice(0, 12):
		Events.trace.emit("boot", "Aviso de dados: %s" % line)
	_step(splash, 0.08, "Dados validados (%d províncias, %d países)" % [report["provinces"], report["countries"]])
	await get_tree().process_frame

	_step(splash, 0.1, "Preparando o som…")
	var audio := AudioManager.new()
	audio.name = "Audio"
	add_child(audio)
	await get_tree().process_frame

	_step(splash, 0.3, "Desenhando o mapa-múndi…")
	map_view = MapView.new()
	map_view.name = "MapView"
	add_child(map_view)

	overlay = MapOverlay.new()
	overlay.name = "MapOverlay"
	map_view.add_child(overlay)   # filho: desenhado por cima do mapa estático
	await get_tree().process_frame

	_step(splash, 0.6, "Posicionando a câmera…")
	camera = MapCamera.new()
	camera.name = "MapCamera"
	camera.map_size = Game.map_size
	add_child(camera)
	await get_tree().process_frame

	_step(splash, 0.8, "Montando a interface…")
	hud = HUD.new()
	hud.name = "HUD"
	hud.map_view = map_view
	add_child(hud)
	await get_tree().process_frame

	camera.ui_blocker = _is_over_ui
	camera.tapped.connect(_on_map_tapped)
	camera.zoom_changed.connect(_on_zoom_changed)
	Events.player_country_changed.connect(_on_player_changed)
	Events.focus_province.connect(_on_focus_province)
	hud.country_select_requested.connect(_open_country_select)
	hud.main_menu_requested.connect(_open_main_menu)
	Net.players_changed.connect(_on_net_players_changed)
	Net.join_failed.connect(func(reason: String): Events.notice.emit(reason))

	if Net.is_online():
		# Online o país vem do lobby: enquadra a capital direto.
		_on_player_changed(Game.player_country)
	elif splash != null and is_instance_valid(splash):
		hud.set_ui_visible(false)
		camera.focus_rect(Rect2(Vector2.ZERO, Game.map_size), 1.0)
		splash.set_progress(1.0, "Pronto")
		splash.set_loaded()
		await splash.finished
		_open_main_menu()
	else:
		_open_main_menu()


func _is_over_ui(pos: Vector2) -> bool:
	if _splash != null and is_instance_valid(_splash):
		return true
	if hud.is_over_ui(pos):
		return true
	if menu != null and is_instance_valid(menu) and menu.is_over_ui(pos):
		return true
	return select != null and is_instance_valid(select) and select.is_over_ui(pos)


func _open_main_menu() -> void:
	Events.trace.emit("tela", "Menu principal")
	if Net.state != Net.State.OFFLINE:
		Net.leave()
		Game.slice_months = true
	if menu != null and is_instance_valid(menu) and menu.active:
		return
	if select != null and is_instance_valid(select):
		select.queue_free()
		select = null
	hud.set_ui_visible(false)
	Game.speed = 0
	Events.speed_changed.emit(0)
	menu = MainMenu.new()
	menu.camera = camera
	menu.new_game_pressed.connect(_on_menu_new_game)
	menu.continue_pressed.connect(_on_menu_continue)
	menu.host_requested.connect(_on_menu_host)
	menu.online_joined.connect(_on_menu_joined)
	add_child(menu)
	camera.focus_rect(Rect2(Vector2.ZERO, Game.map_size), 1.0)


func _on_menu_new_game() -> void:
	Events.trace.emit("tela", "Novo jogo")
	# Campanha limpa: sem isto o "Novo Jogo" herdava a campanha em andamento (data, obras, guerras).
	if not Game.start_new_campaign():
		Events.trace.emit("tela", "Novo jogo: falha ao reconstruir o mundo")
	if menu != null and is_instance_valid(menu):
		menu.close()
	_open_country_select()


func _on_menu_host(_player_name: String, port: int) -> void:
	Events.trace.emit("tela", "Hospedar partida (porta %d)" % port)
	_host_port = port
	if not Game.start_new_campaign():
		Events.trace.emit("tela", "Hospedar: falha ao reconstruir o mundo")
	if menu != null and is_instance_valid(menu):
		menu.close()
	_open_country_select()


func _on_menu_joined() -> void:
	Events.trace.emit("tela", "Entrou na partida online")
	if menu != null and is_instance_valid(menu):
		menu.close()
	Game.slice_months = false
	hud.set_ui_visible(true)
	_on_player_changed(Game.player_country)
	Events.notice.emit("Conectado. Você governa %s." % Game.countries[Game.player_country].name)


## Avisa quando alguém entra ou sai (a lista vem do host).
func _on_net_players_changed() -> void:
	var now := {}
	for pid in Net.players:
		now[int(pid)] = str(Net.players[pid]["name"])
	for pid in now:
		if not _known_players.has(pid) and _known_players.size() > 0:
			Events.notice.emit("%s entrou na partida." % now[pid])
	for pid in _known_players:
		if not now.has(pid) and now.size() > 0:
			Events.notice.emit("%s saiu; o país passa para a IA." % _known_players[pid])
	_known_players = now


func _on_menu_continue() -> void:
	Events.trace.emit("tela", "Continuar jogo salvo")
	if menu != null and is_instance_valid(menu):
		menu.close()
	hud.set_ui_visible(true)
	_on_player_changed(Game.player_country)


func _open_country_select() -> void:
	if select != null and is_instance_valid(select):
		return
	select = CountrySelect.new()
	select.hud = hud
	select.finished.connect(_on_select_finished)
	select.back_requested.connect(_open_main_menu)
	add_child(select)
	camera.focus_rect(Rect2(Vector2.ZERO, Game.map_size), 1.0)


func _on_select_finished() -> void:
	if _host_port > 0:
		var port := _host_port
		_host_port = 0
		Game.slice_months = false
		var err: int = Net.host_game(port, Game.player_country, Net.pending_opts)
		Net.pending_opts = {}
		if err != OK:
			Game.slice_months = true
			Events.notice.emit(NetRules.error_text(err, true))
			Events.trace.emit("rede", "falha ao hospedar: " + Net.last_error_detail)
		else:
			Events.notice.emit("Partida hospedada na porta %d. Quem estiver na mesma rede Wi-Fi vê a sala sozinho; outros entram pelo seu IP." % port)
	Events.trace.emit("tela", "País escolhido: %s" % Game.countries[Game.player_country].tag)
	select = null
	if not Onboarding.tutorial_done():
		get_tree().create_timer(1.2).timeout.connect(func():
			if is_inside_tree():
				Onboarding.show_tutorial(self))


func _on_focus_province(pid: int) -> void:
	if pid < 0 or pid >= Game.provinces.size():
		return
	camera.focus_rect(Game.provinces[pid].bounds.grow(80.0), 1.0)


func _on_zoom_changed(z: float) -> void:
	map_view.set_zoom_level(z)
	overlay.set_zoom_level(z)


## Instante (ms) do último toque que começou sobre a interface. O mapa ignora toques colados nele:
## o dedo que acabou de apertar um botão/painel não deve selecionar o que está atrás.
var _ui_press_ms: int = -10000
var _ui_press_pos := Vector2.ZERO
const UI_TAP_GUARD_MS := 250
const UI_TAP_GUARD_PX := 56.0     # só é "o mesmo dedo" se o toque cair perto do botão apertado


func _input(event: InputEvent) -> void:
	var pos := Vector2.ZERO
	if event is InputEventScreenTouch and event.pressed:
		pos = event.position
	elif event is InputEventMouseButton and event.pressed and event.device != InputEvent.DEVICE_ID_EMULATION \
			and event.button_index == MOUSE_BUTTON_LEFT:
		pos = event.position
	else:
		return
	if _is_over_ui(pos):
		_ui_press_ms = Time.get_ticks_msec()
		_ui_press_pos = pos


func _on_map_tapped(world_pos: Vector2) -> void:
	if Time.get_ticks_msec() - _ui_press_ms < UI_TAP_GUARD_MS \
			and (get_viewport().get_canvas_transform() * world_pos).distance_to(_ui_press_pos) < UI_TAP_GUARD_PX:
		Events.trace.emit("mapa", "Toque ignorado (colado numa ação da interface)")
		return
	var tpid: int = map_view.province_at(world_pos)
	if tpid >= 0 and tpid < Game.provinces.size():
		var tp: Province = Game.provinces[tpid]
		Events.trace.emit("mapa", "Toque na província %d (%s, dono %s)" % [tpid, tp.name, Game.countries[tp.owner_id].tag if tp.owner_id >= 0 else "-"])
	else:
		Events.trace.emit("mapa", "Toque no mar/vazio")
	# Na tela de escolha de nação, tocar no mapa escolhe o país dono da província.
	if select != null and is_instance_valid(select) and select.active:
		select.pick_province(map_view.province_at(world_pos))
		return
	# Frotas: tocar numa frota SUA seleciona; tocar nela de novo para e desmarca;
	# com frota selecionada, tocar no mar ou num porto manda navegar.
	var fid := overlay.fleet_at(world_pos)
	var fsel: Fleet = Game.fleets.get(overlay.selected_fleet)
	if fid >= 0:
		var tapped: Fleet = Game.fleets[fid]
		if fsel != null and fid == fsel.id:
			if fsel.is_moving():
				Game.submit_command(Cmd.stop_fleet(fsel.id))
			Events.fleet_selected.emit(-1)
			return
		if tapped.owner_id == Game.player_country:
			Events.army_selected.emit(-1)
			Events.fleet_selected.emit(fid)
			Events.notice.emit("Frota de %d navio(s). Toque no mar ou num porto para navegar; toque nela de novo para parar." % tapped.ships)
			return
	if fsel != null and fsel.owner_id == Game.player_country:
		var target := -1
		var tp := map_view.province_at(world_pos)
		if tp >= 0:
			target = Game.provinces[tp].port
			if target < 0:
				Events.notice.emit("Esta província não tem porto.")
				return
		else:
			target = Game.cell_at(world_pos)
		if not Game.is_sea_cell(target):
			Events.notice.emit("Navios só navegam no mar.")
			return
		Game.submit_command(Cmd.move_fleet(fsel.id, target))
		return

	var aid := overlay.army_at(world_pos)
	if aid >= 0:
		var a: Army = Game.armies[aid]
		Events.fleet_selected.emit(-1)
		Events.army_selected.emit(aid)
		Events.province_selected.emit(a.province_id)
		return

	var pid := map_view.province_at(world_pos)
	var sel: Army = Game.armies.get(overlay.selected_army)
	if sel != null and pid >= 0 and sel.owner_id == Game.player_country:
		if pid == sel.province_id and not sel.is_moving():
			Events.army_selected.emit(-1)      # tocar na própria província desmarca
			Events.province_selected.emit(pid)
			return
		var group: Array = [sel.id]
		if overlay.group_order:
			var near: Array = Game.provinces[sel.province_id].neighbors
			for other in Game.armies.values():
				if other.id != sel.id and other.owner_id == sel.owner_id and (other.province_id == sel.province_id or near.has(other.province_id)):
					group.append(other.id)
			group.sort()
		for gid in group:
			Game.submit_command(Cmd.move_army(gid, pid))
		Events.province_selected.emit(pid)
		return

	# Sem seleção: tocar numa província com exército SEU seleciona o exército (alvo grande no celular).
	if pid >= 0:
		for a in Game.armies.values():
			var army: Army = a
			if army.owner_id == Game.player_country and army.province_id == pid:
				Events.army_selected.emit(army.id)
				Events.province_selected.emit(pid)
				return

	Events.army_selected.emit(-1)
	Events.province_selected.emit(pid)


func _on_player_changed(country_id: int) -> void:
	var cap := Game.provinces[Game.countries[country_id].capital]
	var half := Vector2(260.0, 160.0)
	camera.focus_rect(Rect2(cap.center - half, half * 2.0), 1.0)
