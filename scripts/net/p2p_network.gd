extends Node
## PRÉ-ESTRUTURA DA CONEXÃO P2P (autoload "Net")
##
## Status: v2 (M1) — lista de humanos deterministica, limites/validação em NetRules, ping, reconexão por nome.
## Ainda NÃO testado em rede real. Serve de base
## para o modo online; o jogo offline não depende dele (is_online() == false).
##
## ---------------------------------------------------------------------------
## MODELO: LOCKSTEP DETERMINÍSTICO
## ---------------------------------------------------------------------------
## Ninguém envia estado do mundo; todos enviam apenas COMANDOS (veja Cmd).
## Todos os pares rodam a mesma simulação (Game.step) com os mesmos comandos,
## na mesma ordem -> o mesmo mundo. Isso exige determinismo (veja game_state.gd).
##
##   1. A UI chama Game.submit_command(cmd)  ->  Net.send_command(cmd)
##   2. O comando chega ao SEQUENCIADOR (hoje: o host).
##   3. A cada frame de rede o sequenciador empacota os comandos recebidos e
##      envia "commit(frame, comandos)" para todos, e executa Game.step(comandos).
##   4. Cada cliente executa Game.step(comandos) ao receber o commit.
##   5. A cada HASH_EVERY_FRAMES os clientes reportam Game.state_hash(); se
##      divergir do host, o host manda um snapshot (_rpc_resync).
##
## O ritmo do jogo (dias/s) é ditado pelo host: Game.speed vira a frequência de
## commits; pausado, o host continua mandando frames ociosos (IDLE_FRAME_HZ)
## para que comandos (ex.: despausar) sejam processados.
##
## ---------------------------------------------------------------------------
## FASES
## ---------------------------------------------------------------------------
##  A (este arquivo): ENet direto por IP:porta, host sequencia. Funciona em LAN
##     ou com porta aberta/UPnP/VPN (ex.: Tailscale/ZeroTier).
##  B (TODO): WebRTC mesh + servidor de sinalização (WebSocket) para atravessar
##     NAT sem abrir porta. ATENÇÃO: WebRTC fora da web exige a extensão
##     "webrtc-native" no Android. Implementar em host_game_webrtc()/join_game_webrtc()
##     mantendo EXATAMENTE os mesmos RPCs e a mesma lógica de commit.
##  C (TODO): salas/lobby (lista, senha), escolha de país, reconexão com snapshot,
##     jogador desconectado vira IA, chat, ping/latência na UI.
##  D (TODO): host migration (o par de menor id assume o sequenciamento).
##
## SEGURANÇA: RPCs "any_peer" SEMPRE validam o remetente (get_remote_sender_id).
## Nunca confie em "issuer" vindo do cliente sem conferir com players[sender].

signal state_changed(new_state: int)
signal players_changed
signal join_failed(reason: String)
signal desync_detected(frame: int, peer_id: int)
signal ping_updated

enum State { OFFLINE, HOSTING, CONNECTING, CONNECTED }
enum Transport { ENET_DIRECT, WEBRTC_MESH }   # WEBRTC_MESH: fase B

const PROTOCOL_VERSION := NetRules.PROTOCOL_VERSION
const PING_EVERY := 2.0
const HOST_ONLY_CMDS := ["set_speed"]
const FORBIDDEN_CMDS := ["transfer_province"]
const DEFAULT_PORT := 7777
const MAX_PLAYERS := 8
const IDLE_FRAME_HZ := 10.0
const HASH_EVERY_FRAMES := 30
const HASH_LOG_SIZE := 600

var state: int = State.OFFLINE
var transport_kind: int = Transport.ENET_DIRECT
var local_name: String = "Jogador"
## peer_id -> {"name": String, "country": int}
var players: Dictionary = {}

var _peer: ENetMultiplayerPeer
var _host_inbox: Array = []       # comandos aguardando o próximo commit (host)
var _commit_queue: Array = []     # commits recebidos aguardando execução (cliente)
var _frame_acc: float = 0.0
var _hash_log: Dictionary = {}    # frame -> hash do host (para comparar com clientes)
var _slots: Dictionary = {}       # nome -> país reservado (reconexão); só no host
var _hello_deadline: Dictionary = {}   # peer_id -> ms limite para o hello (host)
var _pending_count: Dictionary = {}    # peer_id -> comandos aceitos desde o último commit (host)
var _resync_wait: bool = false
var _ping_acc: float = 0.0
## peer_id -> latência (ms, média móvel); no cliente só o próprio vem em players[id]["ping"]
var ping_ms: Dictionary = {}

# Sala (Fase 1/2). Configurada antes de hospedar; zerada em leave().
var room_id: String = ""
var room_name: String = ""
var max_players_cfg: int = MAX_PLAYERS
var room_password_hash: String = ""
var last_error_detail: String = ""      # diagnóstico do último erro de criação (vai para o log)
var _join_pass_hash: String = ""
var _join_target: String = ""
var _connect_deadline: int = 0
var _host_port_used: int = DEFAULT_PORT
var pending_opts: Dictionary = {}       # {name, max, password}: definido pelo menu antes de hospedar
var _lan: LanDiscovery = null


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


# ---------------------------------------------------------------------------
# API pública
# ---------------------------------------------------------------------------
func is_online() -> bool:
	return state == State.HOSTING or state == State.CONNECTED


func is_host() -> bool:
	return state == State.HOSTING


func local_peer_id() -> int:
	return multiplayer.get_unique_id()


## Cria uma partida. `country` é o país do host.
func host_game(port: int = DEFAULT_PORT, country: int = 0, opts: Dictionary = {}) -> Error:
	if state != State.OFFLINE:
		return ERR_ALREADY_IN_USE
	max_players_cfg = NetRules.clamp_room_players(int(opts.get("max", MAX_PLAYERS)))
	room_name = NetRules.sanitize_name(str(opts.get("name", "")), "")
	room_password_hash = NetRules.password_hash(str(opts.get("password", "")))
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, max_players_cfg - 1)
	var bind_used := "padrão (*)"
	if err == ERR_CANT_CREATE:
		# Alguns aparelhos falham no vínculo dual-stack IPv4/IPv6: tenta só IPv4.
		var peer4 := ENetMultiplayerPeer.new()
		peer4.set_bind_ip("0.0.0.0")
		var err4 := peer4.create_server(port, max_players_cfg - 1)
		last_error_detail = "create_server porta %d: padrão=%d (%s); IPv4 0.0.0.0=%d (%s); SO=%s" % [port, err, error_string(err), err4, error_string(err4), OS.get_name()]
		if err4 == OK:
			peer = peer4
			err = OK
			bind_used = "IPv4 (0.0.0.0)"
	else:
		last_error_detail = "create_server porta %d: %d (%s); SO=%s" % [port, err, error_string(err), OS.get_name()]
	Events.trace.emit("rede", "%s | bind %s" % [last_error_detail, bind_used])
	if err != OK:
		return err
	room_id = NetRules.make_room_id("%d|%d|%s|%d" % [Time.get_unix_time_from_system(), OS.get_process_id(), NetRules.sanitize_name(local_name), port])
	_peer = peer
	_host_port_used = port
	multiplayer.multiplayer_peer = peer
	players = {1: {"name": NetRules.sanitize_name(local_name), "country": country, "ping": 0}}
	_slots = {str(players[1]["name"]): country}
	Game.set_player_country(country)
	_reset_sync()
	Game.net_humans = [country]
	Game.lockstep = true
	_set_state(State.HOSTING)
	if bool(opts.get("announce", true)):
		_lan = LanDiscovery.new()
		add_child(_lan)
		_lan.anunciar(room_info)
	players_changed.emit()
	return OK


## Entra numa partida. O país é atribuído pelo host.
func join_game(address: String, port: int = DEFAULT_PORT, password: String = "") -> Error:
	if state != State.OFFLINE:
		return ERR_ALREADY_IN_USE
	var bad := NetRules.check_address(address)
	if bad != "" or not NetRules.valid_port(port):
		last_error_detail = bad if bad != "" else "porta fora de 1024–65535"
		return ERR_INVALID_PARAMETER
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address.strip_edges(), port)
	last_error_detail = "create_client %s:%d: %d (%s); SO=%s" % [address, port, err, error_string(err), OS.get_name()]
	Events.trace.emit("rede", last_error_detail)
	if err != OK:
		return err
	_join_pass_hash = NetRules.password_hash(password)
	_join_target = "%s:%d" % [address.strip_edges(), port]
	_connect_deadline = Time.get_ticks_msec() + NetRules.CONNECT_TIMEOUT_MS
	_peer = peer
	multiplayer.multiplayer_peer = peer
	_set_state(State.CONNECTING)
	return OK


func host_game_webrtc(_signaling_url: String, _country: int = 0) -> Error:
	push_warning("Net: WebRTC (fase B) ainda não implementado")
	return ERR_UNAVAILABLE


func join_game_webrtc(_signaling_url: String, _room: String) -> Error:
	push_warning("Net: WebRTC (fase B) ainda não implementado")
	return ERR_UNAVAILABLE


## Anúncio da sala para a rede local (Fase 2). Sem senha, só se existe uma.
func room_info() -> Dictionary:
	var host_country := ""
	if Game.loaded and Game.player_country >= 0 and Game.player_country < Game.countries.size():
		host_country = str(Game.countries[Game.player_country].name)
	var st := "waiting"
	if players.size() >= max_players_cfg:
		st = "full"
	elif Game.tick > 0:
		st = "started"
	return {"id": room_id, "host": NetRules.sanitize_name(local_name),
		"camp": room_name if room_name != "" else "Campanha", "country": host_country,
		"players": mini(players.size(), max_players_cfg), "max": max_players_cfg, "port": _host_port_used,
		"ver": str(ProjectSettings.get_setting("application/config/version", "?")), "proto": PROTOCOL_VERSION,
		"map": map_id(), "state": st, "pw": room_password_hash != ""}


## Identidade simples do mapa (quantidade de províncias e países): evita entrar com mundo diferente.
func map_id() -> String:
	if not Game.loaded:
		return ""
	return ("%d.%d" % [Game.provinces.size(), Game.countries.size()]).sha256_text().substr(0, 8)


func leave() -> void:
	if _peer != null:
		_peer.close()
	multiplayer.multiplayer_peer = null
	_peer = null
	players.clear()
	_slots.clear()
	ping_ms.clear()
	if _lan != null:
		_lan.queue_free()
		_lan = null
	room_id = ""
	room_password_hash = ""
	_join_pass_hash = ""
	_connect_deadline = 0
	_reset_sync()
	Game.net_humans = []
	Game.lockstep = false
	_set_state(State.OFFLINE)
	players_changed.emit()


## Chamado por Game.submit_command quando is_online().
func send_command(cmd: Dictionary) -> void:
	if state == State.HOSTING:
		_host_inbox.append(cmd)
	elif state == State.CONNECTED:
		_rpc_submit.rpc_id(1, cmd)


# ---------------------------------------------------------------------------
# Laço de sincronização
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	if state == State.CONNECTING and _connect_deadline > 0 and Time.get_ticks_msec() > _connect_deadline:
		var target := _join_target
		leave()
		join_failed.emit("Tempo esgotado ao conectar em %s. Confira o IP e a porta, se o anfitrião está hospedando e se vocês estão na mesma rede (Wi-Fi sem isolamento de clientes)." % target)
		return
	if not Game.loaded:
		return
	if state == State.HOSTING:
		_host_process(delta)
		_host_housekeeping(delta)
	elif state == State.CONNECTED:
		_client_process()


## Timeout de hello e ping periódico (só no host).
func _host_housekeeping(delta: float) -> void:
	var now := Time.get_ticks_msec()
	for id in _hello_deadline.keys():
		if now > int(_hello_deadline[id]):
			_hello_deadline.erase(id)
			if _peer != null and not players.has(id):
				_peer.disconnect_peer(id)
	_ping_acc += delta
	if _ping_acc >= PING_EVERY and players.size() > 1:
		_ping_acc = 0.0
		_rpc_ping.rpc(now)


func _host_process(delta: float) -> void:
	var hz: float = IDLE_FRAME_HZ
	if Game.speed > 0:
		hz = Game.SPEED_TPS[Game.speed]
	var interval := 1.0 / hz
	_frame_acc += delta
	var guard := 0
	while _frame_acc >= interval and guard < 4:
		_frame_acc -= interval
		guard += 1
		_commit_frame()
	if guard >= 4:
		_frame_acc = 0.0


func _commit_frame() -> void:
	var cmds: Array = NetRules.clamp_batch(_host_inbox).duplicate()
	_host_inbox = _host_inbox.slice(cmds.size())   # excedente fica para o próximo commit
	_pending_count.clear()
	var frame_id := Game.frame
	_rpc_commit.rpc(frame_id, cmds)   # call_remote: só para os outros pares
	Game.step(cmds)
	_hash_log[Game.frame] = Game.state_hash()
	_hash_log.erase(Game.frame - HASH_LOG_SIZE)


func _client_process() -> void:
	while not _commit_queue.is_empty():
		var c: Dictionary = _commit_queue.pop_front()
		var verdict := NetRules.classify_commit(Game.frame, int(c["frame"]))
		if verdict == NetRules.Commit.DROP_OLD:
			continue
		if verdict == NetRules.Commit.RESYNC:
			push_warning("Net: buraco de frames (esperado %d, veio %d); pedindo resync" % [Game.frame, int(c["frame"])])
			_commit_queue.clear()
			if not _resync_wait:
				_resync_wait = true
				_rpc_request_resync.rpc_id(1)
			return
		Game.step(c["cmds"])
		if Game.frame % HASH_EVERY_FRAMES == 0:
			_rpc_report_hash.rpc_id(1, Game.frame, Game.state_hash())


# ---------------------------------------------------------------------------
# RPCs  (as assinaturas precisam ser idênticas em todos os pares)
# ---------------------------------------------------------------------------
## Cliente -> host: apresentação logo após conectar.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_hello(version: int, player_name: String, pass_hash: String) -> void:
	if not is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	_hello_deadline.erase(id)
	if players.has(id):
		return   # hello repetido
	if version != PROTOCOL_VERSION:
		_kick(id, "Versão do protocolo incompatível (host %d, você %d)" % [PROTOCOL_VERSION, version])
		return
	if room_password_hash != "" and pass_hash != room_password_hash:
		_kick(id, "Senha incorreta")
		return
	if players.size() >= max_players_cfg:
		_kick(id, "Sala cheia")
		return
	var pname := NetRules.sanitize_name(player_name)
	var alive: Array = []
	for c in Game.countries:
		if c.is_alive():
			alive.append(c.id)
	# Reconexão: o mesmo nome recupera o país reservado, se ainda livre e vivo.
	var country := NetRules.pick_country(players, alive, int(_slots.get(pname, -1)))
	if country < 0:
		_kick(id, "Sem países livres")
		return
	var taken_name := false
	for pid in players:
		if str(players[pid]["name"]) == pname:
			taken_name = true
	if taken_name:
		pname = "%s (%d)" % [pname, id % 100]
	players[id] = {"name": pname, "country": country, "ping": 0}
	_slots[pname] = country
	var snapshot := Game.serialize_state()   # antes do comando de humanos: ele chega no próximo commit
	_rpc_welcome.rpc_id(id, players, snapshot, country)
	_queue_humans()
	_rpc_players.rpc(players)
	players_changed.emit()


## Host -> cliente: aceita a entrada e envia o snapshot inicial.
@rpc("authority", "call_remote", "reliable")
func _rpc_welcome(player_list: Dictionary, snapshot: Dictionary, country: int) -> void:
	if not Game.load_state(snapshot):
		leave()
		join_failed.emit("Snapshot incompatível com este mapa")
		return
	players = player_list
	_reset_sync()
	Game.lockstep = true
	Game.set_player_country(country)
	_set_state(State.CONNECTED)
	players_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _rpc_players(player_list: Dictionary) -> void:
	players = player_list
	players_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _rpc_rejected(reason: String) -> void:
	leave()
	join_failed.emit(reason)


## Cliente -> host: comando de jogo.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_submit(cmd: Dictionary) -> void:
	if not is_host():
		return
	var sender := multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	var why := NetRules.check_client_command(cmd, sender, players, HOST_ONLY_CMDS, FORBIDDEN_CMDS)
	if why != "":
		push_warning("Net: comando recusado de %d (%s)" % [sender, why])
		return
	var n: int = int(_pending_count.get(sender, 0)) + 1
	_pending_count[sender] = n
	if n > NetRules.MAX_PENDING_PER_PEER:
		return   # inundação: descarta o excesso até o próximo commit
	_host_inbox.append(cmd)


## Host: publica a lista de humanos NO fluxo de commits (todos aplicam no mesmo frame).
func _queue_humans() -> void:
	_host_inbox.append({"type": NetRules.NET_HUMANS, "issuer": NetRules.HOST_ISSUER, "list": NetRules.humans_of(players)})


## Host -> clientes: comandos de um frame.
@rpc("authority", "call_remote", "reliable")
func _rpc_commit(frame_id: int, cmds: Array) -> void:
	_commit_queue.append({"frame": frame_id, "cmds": cmds})


## Cliente -> host: hash do estado para detectar dessincronização.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_report_hash(frame_id: int, state_hash: int) -> void:
	if not is_host():
		return
	var sender := multiplayer.get_remote_sender_id()
	if _hash_log.has(frame_id) and int(_hash_log[frame_id]) != state_hash:
		push_warning("Net: DESYNC do par %d no frame %d" % [sender, frame_id])
		desync_detected.emit(frame_id, sender)
		_rpc_resync.rpc_id(sender, Game.serialize_state())


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_resync() -> void:
	if is_host():
		_rpc_resync.rpc_id(multiplayer.get_remote_sender_id(), Game.serialize_state())


## Host -> cliente: substitui o estado local pelo do host.
@rpc("authority", "call_remote", "reliable")
func _rpc_resync(snapshot: Dictionary) -> void:
	_commit_queue.clear()
	_resync_wait = false
	Game.load_state(snapshot)
	if players.has(multiplayer.get_unique_id()):
		Game.set_player_country(int(players[multiplayer.get_unique_id()]["country"]))


## Host -> clientes: sonda de latência.
@rpc("authority", "call_remote", "reliable")
func _rpc_ping(host_ms: int) -> void:
	_rpc_pong.rpc_id(1, host_ms)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_pong(host_ms: int) -> void:
	if not is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	if not players.has(id):
		return
	var rtt := Time.get_ticks_msec() - host_ms
	ping_ms[id] = NetRules.ewma_ms(int(ping_ms.get(id, 0)), rtt)
	players[id]["ping"] = int(ping_ms[id])
	ping_ms[1] = 0
	_rpc_players.rpc(players)
	ping_updated.emit()


# ---------------------------------------------------------------------------
# Conexão
# ---------------------------------------------------------------------------
func _on_peer_connected(id: int) -> void:
	# O host só registra o jogador quando chega o _rpc_hello; sem ele em 5 s, desconecta.
	if is_host():
		_hello_deadline[id] = Time.get_ticks_msec() + NetRules.HELLO_TIMEOUT_MS


func _on_peer_disconnected(id: int) -> void:
	if not is_host():
		return
	_hello_deadline.erase(id)
	_pending_count.erase(id)
	ping_ms.erase(id)
	if not players.has(id):
		return
	players.erase(id)
	_queue_humans()   # o país vira IA em todos os pares no mesmo frame; a vaga segue reservada pelo nome
	_rpc_players.rpc(players)
	players_changed.emit()


func _on_connected_to_server() -> void:
	_rpc_hello.rpc_id(1, PROTOCOL_VERSION, NetRules.sanitize_name(local_name), _join_pass_hash)


func _on_connection_failed() -> void:
	var target := _join_target
	leave()
	join_failed.emit("Não foi possível conectar em %s. Confira se o anfitrião está hospedando, se o IP e a porta estão certos e se estão na mesma rede." % target)


func _on_server_disconnected() -> void:
	leave()
	join_failed.emit("O host encerrou a partida")


func _kick(id: int, reason: String) -> void:
	_rpc_rejected.rpc_id(id, reason)
	await get_tree().create_timer(0.25).timeout   # deixa a mensagem chegar
	if _peer != null:
		_peer.disconnect_peer(id)


func _reset_sync() -> void:
	_host_inbox.clear()
	_commit_queue.clear()
	_hash_log.clear()
	_hello_deadline.clear()
	_pending_count.clear()
	_resync_wait = false
	_ping_acc = 0.0
	_frame_acc = 0.0


func _set_state(s: int) -> void:
	state = s
	state_changed.emit(s)
