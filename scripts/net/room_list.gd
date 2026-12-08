class_name RoomList
extends RefCounted
## Lista PURA de salas descobertas: atualiza, expira, deduplica e limita. Sem autoloads.
## Defesas: o `id` fica preso ao primeiro IP visto (anúncio falsificado de outro IP é ignorado
## enquanto o original estiver vivo); no máximo MAX_ROOMS e MAX_PER_IP salas; ignora a própria sala.

const TTL_MS := 7000          # sem anúncio por este tempo = sala some
const MAX_ROOMS := 64
const MAX_PER_IP := 4

var rooms: Dictionary = {}    # id -> {"info": Dictionary, "ip": String, "seen": int}
var own_id: String = ""


## true se a lista mudou (nova sala ou dados diferentes).
func upsert(info: Dictionary, ip: String, now_ms: int) -> bool:
	if info.is_empty() or ip == "":
		return false
	var id := str(info["id"])
	if id == own_id:
		return false
	if rooms.has(id):
		var cur: Dictionary = rooms[id]
		if str(cur["ip"]) != ip:
			return false      # id já pertence a outro endereço: possível falsificação
		var changed: bool = cur["info"] != info
		cur["info"] = info
		cur["seen"] = now_ms
		return changed
	if rooms.size() >= MAX_ROOMS:
		return false
	var from_ip := 0
	for k in rooms:
		if str(rooms[k]["ip"]) == ip:
			from_ip += 1
	if from_ip >= MAX_PER_IP:
		return false
	rooms[id] = {"info": info, "ip": ip, "seen": now_ms}
	return true


## Remove salas sem anúncio recente. true se removeu alguma.
func expire(now_ms: int) -> bool:
	var dead: Array = []
	for id in rooms:
		if now_ms - int(rooms[id]["seen"]) > TTL_MS:
			dead.append(id)
	for id in dead:
		rooms.erase(id)
	return not dead.is_empty()


## Salas ordenadas por nome do anfitrião e id (estável). Cada item: info + "ip".
func list() -> Array:
	var out: Array = []
	for id in rooms:
		var e: Dictionary = (rooms[id]["info"] as Dictionary).duplicate()
		e["ip"] = rooms[id]["ip"]
		out.append(e)
	out.sort_custom(func(a, b):
		if str(a["host"]) != str(b["host"]):
			return str(a["host"]) < str(b["host"])
		return str(a["id"]) < str(b["id"]))
	return out


func clear() -> void:
	rooms.clear()


## Texto estável do conteúdo; a interface só reconstrói a lista quando ele muda.
func signature() -> String:
	var parts := PackedStringArray()
	for e in list():
		parts.append("%s|%s|%d|%d|%s|%s" % [e["id"], e["ip"], e["players"], e["max"], e["state"], e["pw"]])
	return ";".join(parts)
