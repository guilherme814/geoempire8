class_name UpdateDownloader
extends Node
## Download retomável do APK (U2). Baixa em pedaços de 2 MiB com cabeçalho Range para um arquivo
## ".part" em user://updates; se o jogo fechar, o que já foi baixado é aproveitado. Ao terminar,
## confere tamanho e SHA-256 do manifesto; só então o arquivo vira ".apk". Nunca toca na instalação atual.
## Sem autoloads: testável e independente da interface.

signal state_changed(state: int)
signal progress(done: int, total: int)

enum State { IDLE, DOWNLOADING, VERIFYING, READY, ERROR }

const DIR := "user://updates"
const MAX_RETRIES := 3

var state: int = State.IDLE
var error_code := ""
var error_text := ""
var done := 0
var total := 0
var apk_path := ""

var _apk: Dictionary = {}
var _part := ""
var _http: HTTPRequest
var _retries := 0
var _stop := false


func part_path_for(filename: String) -> String:
	return DIR + "/" + filename + ".part"


## Prepara para um manifesto: limpa restos de outras versões e devolve quanto já existe baixado.
func prepare(apk: Dictionary) -> int:
	_apk = apk
	total = int(apk["size"])
	_part = part_path_for(str(apk["filename"]))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var keep := str(apk["filename"])
	var d := DirAccess.open(DIR)
	if d != null:
		for f in d.get_files():
			if f != keep and f != keep + ".part":
				d.remove(f)
	if FileAccess.file_exists(DIR + "/" + keep):
		var sha := FileAccess.get_sha256(DIR + "/" + keep)
		if sha == str(apk["sha256"]):
			apk_path = DIR + "/" + keep
			done = total
			_set_state(State.READY)
			return done
		d.remove(keep)
	done = _part_size()
	if done > total:
		_discard_part()
		done = 0
	_set_state(State.IDLE)
	return done


func _part_size() -> int:
	if not FileAccess.file_exists(_part):
		return 0
	var f := FileAccess.open(_part, FileAccess.READ)
	return 0 if f == null else int(f.get_length())


func start() -> void:
	if _apk.is_empty() or state == State.DOWNLOADING or state == State.VERIFYING:
		return
	_stop = false
	_retries = 0
	error_code = ""
	error_text = ""
	var need: int = total - _part_size()
	if not UpdateRules.space_ok(_space_left(), need):
		_fail("espaco", "precisa de " + UpdateRules.format_bytes(need))
		return
	done = _part_size()
	_set_state(State.DOWNLOADING)
	if done >= total:
		_verify()
	else:
		_next_chunk()


func _space_left() -> int:
	var d := DirAccess.open(DIR)
	return 0 if d == null else int(d.get_space_left())


## Pausa: o que já foi baixado fica guardado para continuar depois.
func pause() -> void:
	_stop = true
	if _http != null:
		_http.cancel_request()
		_http.queue_free()
		_http = null
	if state == State.DOWNLOADING:
		_fail("interrompido", "")


## Descarta o parcial e começa do zero na próxima vez.
func discard() -> void:
	pause()
	_discard_part()
	done = 0
	error_code = ""
	error_text = ""
	_set_state(State.IDLE)


func _discard_part() -> void:
	if FileAccess.file_exists(_part):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_part))


func _next_chunk() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 30.0
	_http.body_size_limit = UpdateRules.CHUNK_BYTES + 65536
	add_child(_http)
	_http.request_completed.connect(_on_chunk)
	var hdr := PackedStringArray(["Range: " + UpdateRules.chunk_range(done, total), "User-Agent: GeoEmpire8-Client"])
	if _http.request(str(_apk["url"]), hdr) != OK:
		_http.queue_free()
		_http = null
		_retry_or_fail("sem_rede", "")


func _on_chunk(result: int, code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	if _http != null:
		_http.queue_free()
		_http = null
	if _stop:
		return
	var err := UpdateRules.http_error(result, code)
	if code == 206:
		err = ""
	if err != "":
		_retry_or_fail(err, "HTTP %d" % code if err == "http" else "")
		return
	if code == 200:
		# servidor ignorou o Range: só serve se veio o arquivo inteiro
		if done != 0 or body.size() != total:
			_fail("sem_retomada", "")
			return
	else:
		var cr := {}
		for h in headers:
			if h.to_lower().begins_with("content-range:"):
				cr = UpdateRules.parse_content_range(h.substr(14))
		if cr.is_empty() or int(cr["start"]) != done or int(cr["total"]) != total:
			_fail("sem_retomada", "")
			return
	if body.is_empty():
		_retry_or_fail("sem_retomada", "")
		return
	var f := FileAccess.open(_part, FileAccess.READ_WRITE if FileAccess.file_exists(_part) else FileAccess.WRITE)
	if f == null:
		_fail("disco", "")
		return
	f.seek(done)
	f.store_buffer(body)
	f.close()
	done += body.size()
	_retries = 0
	progress.emit(done, total)
	if done >= total:
		_verify()
	else:
		_next_chunk()


func _retry_or_fail(code: String, detail: String) -> void:
	_retries += 1
	if _retries < MAX_RETRIES and not _stop:
		get_tree().create_timer(1.5 * float(_retries)).timeout.connect(func():
			if state == State.DOWNLOADING and _http == null and not _stop:
				_next_chunk())
		return
	_fail(code, detail)


func _verify() -> void:
	_set_state(State.VERIFYING)
	if _part_size() != total:
		_discard_part()
		done = 0
		_fail("tamanho_divergente", "")
		return
	var sha := FileAccess.get_sha256(_part)
	if sha != str(_apk["sha256"]):
		_discard_part()
		done = 0
		_fail("hash_divergente", "")
		return
	var final := DIR + "/" + str(_apk["filename"])
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(_part), ProjectSettings.globalize_path(final)) != OK:
		_fail("disco", "")
		return
	apk_path = final
	_set_state(State.READY)


func _fail(code: String, detail: String) -> void:
	error_code = code
	error_text = UpdateRules.error_text(code, detail)
	_set_state(State.ERROR)


func _set_state(s: int) -> void:
	state = s
	state_changed.emit(s)
