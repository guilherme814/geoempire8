class_name NetRules
extends RefCounted
## Regras PURAS do multijogador (sem autoloads): validação de comandos, limites, nomes, vagas e
## classificação de commits. O Net (autoload) só aplica estas regras; assim elas rodam no teste headless.

const PROTOCOL_VERSION := 5   # 5: IA militar e combate 0.87.0 mudam a simulação; versões antigas não entram
const MAX_NAME := 20
const MAX_CMD_KEYS := 24
const MAX_STR := 96
const MAX_ARRAY := 64
const MAX_CMDS_PER_COMMIT := 64
const MAX_PENDING_PER_PEER := 48      # comandos aceitos de um par entre dois commits
const HELLO_TIMEOUT_MS := 5000
const CONNECT_TIMEOUT_MS := 10000    # cliente desiste se o host não responder
const MAX_ROOM_NAME := 24
const MIN_ROOM_PLAYERS := 2
const MAX_ROOM_PLAYERS := 8
const RECONNECT_GRACE_FRAMES := 0     # 0 = a vaga fica reservada pelo nome durante toda a partida
const NET_HUMANS := "net_humans"      # comando interno do host (issuer -2): lista deterministica de humanos
const HOST_ISSUER := -2

enum Commit { APPLY, DROP_OLD, RESYNC }


## Nome seguro para exibição: sem controles, sem espaços nas pontas, tamanho limitado.
static func sanitize_name(raw: String, fallback: String = "Jogador") -> String:
	var out := ""
	for i in raw.length():
		var ch := raw.substr(i, 1)
		var code := ch.unicode_at(0)
		if code < 32 or code == 127:
			continue
		out += ch
	out = out.strip_edges()
	if out.length() > MAX_NAME:
		out = out.substr(0, MAX_NAME).strip_edges()
	return out if out != "" else fallback


## true se o valor é simples (número, texto curto, bool, lista/dicionário pequenos e rasos).
static func value_ok(v: Variant, depth: int = 0) -> bool:
	match typeof(v):
		TYPE_NIL, TYPE_BOOL, TYPE_INT:
			return true
		TYPE_FLOAT:
			return not is_nan(v) and not is_inf(v)
		TYPE_STRING, TYPE_STRING_NAME:
			return str(v).length() <= MAX_STR
		TYPE_ARRAY:
			if depth >= 3 or (v as Array).size() > MAX_ARRAY:
				return false
			for e in v:
				if not value_ok(e, depth + 1):
					return false
			return true
		TYPE_DICTIONARY:
			if depth >= 3 or (v as Dictionary).size() > MAX_CMD_KEYS:
				return false
			for k in v:
				if not (typeof(k) == TYPE_STRING or typeof(k) == TYPE_INT) or not value_ok(v[k], depth + 1):
					return false
			return true
	return false


## Valida um comando vindo de um cliente. Devolve "" se aceito ou o motivo da recusa.
## `players`: peer_id -> {"name","country"}. `host_only`: tipos que só o host (peer 1) pode enviar.
static func check_client_command(cmd: Dictionary, sender: int, players: Dictionary, host_only: Array, forbidden: Array) -> String:
	if not players.has(sender):
		return "remetente desconhecido"
	if not value_ok(cmd):
		return "comando malformado"
	var t := str(cmd.get("type", ""))
	if t == "":
		return "sem tipo"
	if t.begins_with("net_"):
		return "comando interno"
	if forbidden.has(t):
		return "comando proibido online"
	if host_only.has(t) and sender != 1:
		return "somente o host"
	if int(cmd.get("issuer", -1)) != int(players[sender]["country"]):
		return "emissor diferente do país do jogador"
	return ""


## Escolhe um país livre: o preferido (se vivo e livre) ou o primeiro vivo livre. -1 se nenhum.
static func pick_country(players: Dictionary, alive_ids: Array, preferred: int = -1) -> int:
	var taken := {}
	for pid in players:
		taken[int(players[pid]["country"])] = true
	if preferred >= 0 and alive_ids.has(preferred) and not taken.has(preferred):
		return preferred
	for cid in alive_ids:
		if not taken.has(int(cid)):
			return int(cid)
	return -1


## Lista ordenada e sem repetição dos países humanos (igual em todos os pares).
static func humans_of(players: Dictionary) -> Array:
	var out: Array = []
	for pid in players:
		var c := int(players[pid]["country"])
		if not out.has(c):
			out.append(c)
	out.sort()
	return out


## O que fazer com um commit recebido, dado o frame local.
static func classify_commit(local_frame: int, commit_frame: int) -> int:
	if commit_frame == local_frame:
		return Commit.APPLY
	if commit_frame < local_frame:
		return Commit.DROP_OLD   # duplicado/atrasado: já executado, descarta sem ressincronizar
	return Commit.RESYNC          # buraco: falta algum frame


## Limita o lote de comandos de um commit, preservando a ordem de chegada.
static func clamp_batch(cmds: Array) -> Array:
	if cmds.size() <= MAX_CMDS_PER_COMMIT:
		return cmds
	return cmds.slice(0, MAX_CMDS_PER_COMMIT)


## Média móvel exponencial de latência (ms, inteiro).
static func ewma_ms(prev: int, sample: int) -> int:
	if prev <= 0:
		return maxi(sample, 0)
	return (prev * 3 + maxi(sample, 0)) / 4


## Qualidade da conexão a partir do ping.
static func ping_label(ms: int) -> String:
	if ms <= 0:
		return "—"
	if ms < 80:
		return "ótima"
	if ms < 180:
		return "boa"
	if ms < 350:
		return "instável"
	return "ruim"


## Endereço IP/host simples e porta válida.
static func valid_address(addr: String) -> bool:
	var a := addr.strip_edges()
	if a == "" or a.length() > 253:
		return false
	for i in a.length():
		var c := a.unicode_at(i)
		var ok := (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 46 or c == 45 or c == 58
		if not ok:
			return false
	return true


static func valid_port(p: int) -> bool:
	return p >= 1024 and p <= 65535


## "" se o endereço é aceitável; senão a mensagem em português para o jogador.
static func check_address(addr: String) -> String:
	var a := addr.strip_edges()
	if a == "":
		return "Digite o endereço do anfitrião."
	if a.length() > 253:
		return "O endereço é longo demais."
	if not valid_address(a):
		return "O endereço tem caracteres inválidos."
	if a.find(":") >= 0:   # IPv6 simples: só hexadecimal e ':'
		var colons := a.count(":")
		for i in a.length():
			var c := a.unicode_at(i)
			if not (c == 58 or (c >= 48 and c <= 57) or (c >= 65 and c <= 70) or (c >= 97 and c <= 102) or c == 46):
				return "Endereço IPv6 inválido."
		return "" if colons >= 2 else "Endereço IPv6 inválido."
	var only_digits_dots := true
	for i in a.length():
		var c2 := a.unicode_at(i)
		if not ((c2 >= 48 and c2 <= 57) or c2 == 46):
			only_digits_dots = false
			break
	var parts := a.split(".")
	if only_digits_dots:
		if parts.size() != 4:
			return "IPv4 inválido: use quatro números de 0 a 255 (ex.: 192.168.0.10)."
		for part in parts:
			if part == "" or part.length() > 3 or int(part) > 255:
				return "IPv4 inválido: cada número vai de 0 a 255."
		if a == "0.0.0.0" or a == "255.255.255.255":
			return "Esse endereço não pode ser um anfitrião."
		return ""
	for part in parts:   # nome de host
		if part == "" or part.length() > 63 or part.begins_with("-") or part.ends_with("-"):
			return "Nome de host inválido."
	return ""


## Mensagem específica para um código de erro do ENet/Godot. `hosting`: true ao criar a sala.
static func error_text(err: int, hosting: bool) -> String:
	match err:
		ERR_CANT_CREATE:
			if hosting:
				return "Não foi possível abrir a porta. Ela pode estar em uso por outro aplicativo ou bloqueada pelo aparelho; tente outra porta."
			return "Não foi possível iniciar a conexão neste aparelho (ERR_CANT_CREATE)."
		ERR_ALREADY_IN_USE:
			return "Você já está em uma partida."
		ERR_CANT_RESOLVE:
			return "Não foi possível encontrar esse endereço."
		ERR_INVALID_PARAMETER:
			return "Endereço ou porta inválidos."
	return "Erro de rede (código %d: %s)." % [err, error_string(err)]


## Proteção CASUAL de sala: o hash evita enviar a senha pura, mas não protege contra quem escuta a rede
## (o ENet atual não é criptografado). Não armazenar a senha; só este hash.
static func password_hash(pw: String) -> String:
	if pw == "":
		return ""
	return ("geo8:" + pw).sha256_text()


static func clamp_room_players(n: int) -> int:
	return clampi(n, MIN_ROOM_PLAYERS, MAX_ROOM_PLAYERS)


## Identificador curto de sala (8 hex) a partir de um texto de semente (não usa o RNG do jogo).
static func make_room_id(seed_text: String) -> String:
	return seed_text.sha256_text().substr(0, 8)
