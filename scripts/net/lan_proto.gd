class_name LanProto
extends RefCounted
## Protocolo PURO do anúncio de salas na rede local (UDP). É só LOCALIZAÇÃO, nunca autenticação:
## o ENet valida versão, senha e vaga na conexão. Sem autoloads; testável no CI.

const MAGIC := "GEO8LAN1"
const PORT := 47778
const MAX_PACKET := 600
const STATES := ["waiting", "started", "full"]


## Monta o texto do anúncio. `info` usa as chaves: id, host, camp, country, players, max, port, ver, proto, map, state, pw.
static func encode(info: Dictionary) -> PackedByteArray:
	var clean := _clean(info)
	if clean.is_empty():
		return PackedByteArray()
	var s := MAGIC + JSON.stringify(clean)
	var b := s.to_utf8_buffer()
	return b if b.size() <= MAX_PACKET else PackedByteArray()


## Lê um pacote recebido. Devolve {} se não for um anúncio válido (lixo, tamanho, tipos, campos fora do limite).
static func decode(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < MAGIC.length() + 2 or bytes.size() > MAX_PACKET:
		return {}
	var s := bytes.get_string_from_utf8()
	if not s.begins_with(MAGIC):
		return {}
	var parsed = JSON.parse_string(s.substr(MAGIC.length()))
	if not (parsed is Dictionary):
		return {}
	return _clean(parsed)


## Sanitiza e valida; {} se faltar campo essencial ou algum valor for inválido.
static func _clean(raw: Dictionary) -> Dictionary:
	for k in ["id", "host", "port", "proto", "ver", "players", "max", "state"]:
		if not raw.has(k):
			return {}
	var id := str(raw["id"]).strip_edges()
	if id.length() < 4 or id.length() > 16 or not _is_hex(id):
		return {}
	if not (typeof(raw["port"]) in [TYPE_INT, TYPE_FLOAT]) or not NetRules.valid_port(int(raw["port"])):
		return {}
	for k2 in ["proto", "players", "max"]:
		if not (typeof(raw[k2]) in [TYPE_INT, TYPE_FLOAT]):
			return {}
	var mx := int(raw["max"])
	var pl := int(raw["players"])
	if mx < NetRules.MIN_ROOM_PLAYERS or mx > NetRules.MAX_ROOM_PLAYERS or pl < 0 or pl > mx:
		return {}
	var state := str(raw["state"])
	if not STATES.has(state):
		return {}
	return {
		"id": id,
		"host": NetRules.sanitize_name(str(raw["host"])),
		"camp": NetRules.sanitize_name(str(raw.get("camp", "Campanha")), "Campanha"),
		"country": NetRules.sanitize_name(str(raw.get("country", "")), "—"),
		"players": pl, "max": mx, "port": int(raw["port"]), "proto": int(raw["proto"]),
		"ver": str(raw["ver"]).substr(0, 16),
		"map": str(raw.get("map", "")).substr(0, 16),
		"state": state, "pw": bool(raw.get("pw", false)),
	}


static func _is_hex(s: String) -> bool:
	for i in s.length():
		var c := s.unicode_at(i)
		if not ((c >= 48 and c <= 57) or (c >= 97 and c <= 102)):
			return false
	return true


## "" se o jogador pode tentar entrar; senão o motivo (para mostrar na lista).
static func incompatible_reason(info: Dictionary, my_proto: int, my_map: String) -> String:
	if int(info["proto"]) != my_proto:
		return "Versão do multijogador diferente (sala %d, você %d)" % [int(info["proto"]), my_proto]
	if str(info.get("map", "")) != "" and my_map != "" and str(info["map"]) != my_map:
		return "Mapa diferente"
	if str(info["state"]) == "full" or int(info["players"]) >= int(info["max"]):
		return "Sala cheia"
	return ""
