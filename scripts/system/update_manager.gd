extends Node
## Autoload UpdateManager: versão instalada, changelog offline (data/changelog_fallback.json),
## cache da última release do GitHub e consulta assíncrona e opcional. Nunca bloqueia o boot e
## nunca instala nada: só informa e abre a página oficial quando o jogador pede.

signal update_check_completed(has_new_remote_version: bool, release_info: Dictionary)
signal update_check_failed(code: String, message: String)
signal app_just_updated(new_version: String, changelog_text: String)

## Endereço estável do manifesto (a tag "latest-apk" é fixa; o CI recria a release, mas o caminho não muda).
const MANIFEST_URL := "https://github.com/guilherme814/geoempire8/releases/download/latest-apk/manifest.json"
const STATE_PATH := "user://version_state.cfg"
const CACHE_PATH := "user://cached_release.json"
const FALLBACK_PATH := "res://data/changelog_fallback.json"
const CHECK_INTERVAL_SECS := 6 * 3600

var current_version: String = "0.0.0"
var current_build: int = 0               # 0 = build local/de desenvolvimento (o CI grava o número real)
var manifest: Dictionary = {}            # último manifesto válido (cache ou rede)
var last_error: String = ""              # código de UpdateRules.ERRORS ("" = sem erro)
var last_error_text: String = ""
var below_minimum: bool = false          # versão instalada abaixo da mínima suportada
var latest_release: Dictionary = {}    # o que o modal mostra: cache/embutido
var history: Array = []                # versões embutidas (mais novas primeiro)
var has_remote_update: bool = false
var just_updated: bool = false
var _http: HTTPRequest
var downloader: UpdateDownloader


func _ready() -> void:
	current_version = str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	current_build = int(ProjectSettings.get_setting("application/config/build", 0))
	_load_fallback()
	_load_cache()
	_check_if_app_was_updated()
	if DisplayServer.get_name() == "headless":
		return   # CI/testes: sem rede
	call_deferred("check_github_releases")


func _load_fallback() -> void:
	latest_release = {"version": current_version, "title": "GeoEmpire 8 — v" + current_version, "body": "Melhorias gerais de estabilidade e desempenho."}
	if not FileAccess.file_exists(FALLBACK_PATH):
		return
	var f := FileAccess.open(FALLBACK_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		var d: Dictionary = parsed
		var clean := UpdateRules.clean_payload(d)
		if not clean.is_empty():
			latest_release = clean
		var h: Variant = d.get("history", [])
		if h is Array:
			for e in h:
				if e is Dictionary:
					var ce := UpdateRules.clean_payload(e)
					if not ce.is_empty():
						history.append(ce)


## Cache do último manifesto válido: se for mais novo que a build, vira o destaque do modal.
func _load_cache() -> void:
	if not FileAccess.file_exists(CACHE_PATH):
		return
	var f := FileAccess.open(CACHE_PATH, FileAccess.READ)
	if f == null:
		return
	var r := UpdateRules.parse_manifest(f.get_as_text())   # cache em formato antigo é simplesmente ignorado
	if r["ok"]:
		_apply_manifest(r["manifest"])


func _apply_manifest(m: Dictionary) -> void:
	manifest = m
	if downloader == null:
		downloader = UpdateDownloader.new()
		add_child(downloader)
	has_remote_update = UpdateRules.manifest_is_newer(m, current_version, current_build)
	below_minimum = UpdateRules.is_below_minimum(m, current_version)
	if has_remote_update and downloader.state != UpdateDownloader.State.DOWNLOADING and downloader.state != UpdateDownloader.State.VERIFYING:
		downloader.prepare(m["apk"])
	if has_remote_update:
		var clean := UpdateRules.clean_payload({
			"version": m["version"], "title": m["title"], "body": m["notes"],
			"published_at": m["published_at"], "html_url": m["release_url"],
		})
		if not clean.is_empty():
			latest_release = clean


func _check_if_app_was_updated() -> void:
	var cfg := ConfigFile.new()
	cfg.load(STATE_PATH)
	var last: String = str(cfg.get_value("version", "last_installed", ""))
	if last != current_version:
		cfg.set_value("version", "last_installed", current_version)
		cfg.save(STATE_PATH)
		if last != "":   # primeira instalação não é "atualização": quem recebe é o onboarding
			just_updated = true
			var notes := str(history[0]["body"]) if not history.is_empty() else str(latest_release.get("body", ""))
			app_just_updated.emit(current_version, notes)


## O menu chama isto ao abrir: devolve true uma vez se o jogo acabou de ser atualizado.
func consume_just_updated() -> bool:
	var v := just_updated
	just_updated = false
	return v


func current_notes() -> Dictionary:
	if not history.is_empty():
		return history[0]
	return {"version": current_version, "title": "GeoEmpire 8 — v" + current_version, "body": str(latest_release.get("body", ""))}


func check_github_releases() -> void:
	check_for_update(false)


## Consulta o manifesto. `force` ignora o intervalo de 6 h (botão "Verificar agora").
func check_for_update(force: bool) -> void:
	if _http != null:
		return   # já há uma verificação em andamento
	var cfg := ConfigFile.new()
	cfg.load(STATE_PATH)
	var now: int = int(Time.get_unix_time_from_system())
	if not force and now - int(cfg.get_value("version", "last_check", 0)) < CHECK_INTERVAL_SECS and not manifest.is_empty():
		update_check_completed.emit(has_remote_update, latest_release)
		return
	_http = HTTPRequest.new()
	_http.timeout = 10.0
	_http.body_size_limit = 65536
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)
	if _http.request(MANIFEST_URL, PackedStringArray(["Accept: application/json", "User-Agent: GeoEmpire8-Client"])) != OK:
		_http.queue_free()
		_http = null
		_fail("sem_rede", "")


func _fail(code: String, detail: String) -> void:
	last_error = code
	last_error_text = UpdateRules.error_text(code, detail)
	Events.trace.emit("atualizacao", "Falha: " + code + (" (" + detail + ")" if detail != "" else ""))
	update_check_failed.emit(code, last_error_text)
	update_check_completed.emit(has_remote_update, latest_release)   # segue com o que já se sabe (cache/embutido)


func _on_request_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if _http != null:
		_http.queue_free()
		_http = null
	var err := UpdateRules.http_error(result, code)
	if err != "":
		_fail(err, "HTTP %d" % code if code > 0 and err == "http" else "")
		return
	var text := body.get_string_from_utf8()
	var r := UpdateRules.parse_manifest(text)
	if not r["ok"]:
		_fail(str(r["error"]), str(r["detail"]))
		return
	last_error = ""
	last_error_text = ""
	var cfg := ConfigFile.new()
	cfg.load(STATE_PATH)
	cfg.set_value("version", "last_check", int(Time.get_unix_time_from_system()))
	cfg.save(STATE_PATH)
	var f := FileAccess.open(CACHE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
	_apply_manifest(r["manifest"])
	Events.trace.emit("atualizacao", "Manifesto v%s build %d (%s): %s" % [manifest["version"], manifest["build"], manifest["channel"], "NOVA" if has_remote_update else "em dia"])
	update_check_completed.emit(has_remote_update, latest_release)


func open_release_page() -> void:
	var url := str(latest_release.get("html_url", ""))
	if url == "" or not UpdateRules.url_allowed(url):
		url = "https://github.com/%s/%s/releases" % [UpdateRules.ALLOWED_OWNER, UpdateRules.ALLOWED_REPO]
	OS.shell_open(url)
