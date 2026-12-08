class_name LanDiscovery
extends Node
## Descoberta de salas na rede local por UDP broadcast. Dois papéis independentes:
##  - anunciar(info_fn): o anfitrião envia o anúncio a cada ANNOUNCE_EVERY s enquanto a sala existir;
##  - escutar(): a tela multijogador recebe anúncios e mantém `rooms` (RoomList).
## Só fica ativo enquanto o nó existe; sockets fechados em stop()/_exit_tree(). Sem busca em loop apertado:
## no máximo MAX_PACKETS_PER_POLL pacotes por quadro e um envio a cada 2 s.
## LIMITES (não validados em aparelho): redes com isolamento de clientes e alguns aparelhos com economia de
## energia podem bloquear broadcast; multicast exigiria trava Java que o Godot não fornece.

signal rooms_changed

const ANNOUNCE_EVERY := 2.0
const MAX_PACKETS_PER_POLL := 16

var port: int = LanProto.PORT
var dest_override: String = ""          # testes: envia para este IP em vez de broadcast
var rooms := RoomList.new()

var _rx: PacketPeerUDP
var _tx: PacketPeerUDP
var _info_fn: Callable
var _acc := 0.0
var _announcing := false
var _listening := false
var last_error := ""


func escutar() -> bool:
	if _listening:
		return true
	_rx = PacketPeerUDP.new()
	var err := _rx.bind(port, "*")
	if err != OK:
		_rx = null
		last_error = "Não foi possível escutar a rede local (%s)." % error_string(err)
		return false
	_listening = true
	return true


func anunciar(info_fn: Callable) -> void:
	_info_fn = info_fn
	_announcing = true
	_acc = ANNOUNCE_EVERY   # primeiro envio imediato


func parar_anuncio() -> void:
	_announcing = false
	if _tx != null:
		_tx.close()
		_tx = null


func stop() -> void:
	parar_anuncio()
	if _rx != null:
		_rx.close()
		_rx = null
	_listening = false
	rooms.clear()


func _exit_tree() -> void:
	stop()


func _process(delta: float) -> void:
	poll(delta, Time.get_ticks_msec())


## Passo de trabalho (também chamado direto nos testes).
func poll(delta: float, now_ms: int) -> void:
	var changed := false
	if _listening and _rx != null:
		var n := 0
		while _rx.get_available_packet_count() > 0 and n < MAX_PACKETS_PER_POLL:
			n += 1
			var pkt := _rx.get_packet()
			var ip := _rx.get_packet_ip()
			if _rx.get_packet_error() != OK:
				continue
			var info := LanProto.decode(pkt)
			if rooms.upsert(info, ip, now_ms):
				changed = true
		if rooms.expire(now_ms):
			changed = true
	if _announcing:
		_acc += delta
		if _acc >= ANNOUNCE_EVERY:
			_acc = 0.0
			_send_announce()
	if changed:
		rooms_changed.emit()


func _send_announce() -> void:
	if not _info_fn.is_valid():
		return
	var data := LanProto.encode(_info_fn.call())
	if data.is_empty():
		return
	if _tx == null:
		_tx = PacketPeerUDP.new()
		_tx.set_broadcast_enabled(true)
	for dest in _destinations():
		_tx.set_dest_address(dest, port)
		_tx.put_packet(data)


func _destinations() -> Array:
	if dest_override != "":
		return [dest_override]
	var out: Array = ["255.255.255.255"]
	for a in IP.get_local_addresses():   # broadcast dirigido (/24) das interfaces IPv4 privadas
		var s := str(a)
		var p := s.split(".")
		if p.size() == 4 and (s.begins_with("192.168.") or s.begins_with("10.") or s.begins_with("172.")):
			var d := "%s.%s.%s.255" % [p[0], p[1], p[2]]
			if not out.has(d):
				out.append(d)
	return out
