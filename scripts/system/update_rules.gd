class_name UpdateRules
extends RefCounted
## Regras puras de validação de atualização/changelog (sem rede, sem autoload; testáveis).
## Implementa as correções do Plano Mestre: host validado por parsing (não por begins_with),
## SemVer com prerelease, limite de tamanho e BBCode do texto remoto neutralizado.

const ALLOWED_HOST := "github.com"
const ALLOWED_OWNER := "guilherme814"
const ALLOWED_REPO := "geoempire8"
const MAX_BODY := 4000
const MAX_TITLE := 120
const MAX_VERSION := 32


## "1.2.3" ou "v1.2.3-beta.1": três números e prerelease opcional.
static func is_valid_tag(tag: String) -> bool:
	var re := RegEx.new()
	re.compile("^v?[0-9]{1,5}\\.[0-9]{1,5}\\.[0-9]{1,5}(-[0-9A-Za-z.\\-]{1,16})?$")
	return re.search(tag) != null


static func normalize(tag: String) -> String:
	return tag.trim_prefix("v").trim_prefix("V")


static func _core(v: String) -> Array:
	var parts: PackedStringArray = normalize(v).split("-")[0].split(".")
	var out: Array = []
	for i in 3:
		out.append(int(parts[i]) if i < parts.size() else 0)
	return out


static func _pre(v: String) -> String:
	var n := normalize(v)
	var i := n.find("-")
	return "" if i < 0 else n.substr(i + 1)


## `remote` é mais novo que `local`? Versão final > prerelease da mesma base.
static func is_newer(remote: String, local: String) -> bool:
	var r: Array = _core(remote)
	var l: Array = _core(local)
	for i in 3:
		if int(r[i]) != int(l[i]):
			return int(r[i]) > int(l[i])
	var rp := _pre(remote)
	var lp := _pre(local)
	if rp == lp:
		return false
	if rp == "":
		return true
	if lp == "":
		return false
	return rp > lp


## URL https do repositório oficial: host exatamente github.com e caminho /dono/repo[/...].
static func url_allowed(url: String) -> bool:
	if not url.begins_with("https://"):
		return false
	var rest := url.substr(8)
	var slash := rest.find("/")
	if slash < 0:
		return false
	var host := rest.substr(0, slash)
	if host != ALLOWED_HOST:
		return false
	var path := rest.substr(slash + 1)
	for sep in ["?", "#"]:
		var k := path.find(sep)
		if k >= 0:
			path = path.substr(0, k)
	var segs: PackedStringArray = path.split("/")
	return segs.size() >= 2 and segs[0] == ALLOWED_OWNER and segs[1] == ALLOWED_REPO


## Texto remoto -> BBCode seguro: escapa colchetes (sem injeção de tags), limita o tamanho e
## converte só o Markdown simples (## título, **negrito**, "- item").
static func to_bbcode(md: String) -> String:
	var t := md.substr(0, MAX_BODY).replace("\r", "")
	t = t.replace("[", "[lb]")
	var re_b := RegEx.new()
	re_b.compile("\\*\\*(.+?)\\*\\*")
	t = re_b.sub(t, "[b]$1[/b]", true)
	var re_h := RegEx.new()
	re_h.compile("(?m)^#{1,3}\\s+(.+)$")
	t = re_h.sub(t, "[color=#e6c36a][b]$1[/b][/color]", true)
	var re_li := RegEx.new()
	re_li.compile("(?m)^[-*]\\s+")
	t = re_li.sub(t, "•  ", true)
	return t


## Normaliza e valida o payload de uma release; devolve {} se inválido.
static func clean_payload(p: Dictionary) -> Dictionary:
	if not p.has("version") or not p.has("body"):
		return {}
	var ver := str(p["version"])
	if ver.length() > MAX_VERSION or not is_valid_tag(ver):
		return {}
	var url := str(p.get("html_url", ""))
	if url != "" and not url_allowed(url):
		return {}
	return {
		"version": normalize(ver),
		"title": str(p.get("title", "Versão " + ver)).substr(0, MAX_TITLE),
		"body": str(p["body"]).substr(0, MAX_BODY),
		"published_at": str(p.get("published_at", "")).substr(0, 40),
		"html_url": url,
	}


# ---------------------------------------------------------------- manifesto de atualização (U1)
const CHANNELS := ["stable", "beta", "dev"]
const MANIFEST_SCHEMA := 1
const MAX_APK_BYTES := 1073741824   # 1 GiB: acima disso o manifesto é considerado inválido

## Erros específicos (código -> mensagem ao jogador).
const ERRORS := {
	"sem_rede": "Sem conexão com a internet. Tente de novo quando estiver online.",
	"tempo_esgotado": "O servidor demorou demais para responder.",
	"nao_publicado": "Ainda não há atualização publicada (manifesto não encontrado).",
	"limite_api": "O GitHub recusou o acesso (limite de requisições). Tente mais tarde.",
	"http": "O servidor respondeu com erro inesperado.",
	"json_invalido": "O manifesto de atualização está corrompido (JSON inválido).",
	"schema": "O manifesto usa um formato que esta versão do jogo não entende.",
	"campo": "O manifesto está incompleto ou com campo inválido.",
	"url": "O manifesto aponta para um endereço não permitido.",
	"hash": "O hash SHA-256 do manifesto é inválido.",
	"tamanho": "O tamanho do APK no manifesto é inválido.",
	"canal": "Canal de atualização desconhecido.",
	"espaco": "Espaço livre insuficiente para baixar a atualização.",
	"sem_retomada": "O servidor não aceitou continuar o download (resposta parcial inválida). Reinicie o download.",
	"disco": "Não foi possível gravar o arquivo no armazenamento do aparelho.",
	"tamanho_divergente": "O arquivo baixado tem tamanho diferente do publicado e foi descartado.",
	"hash_divergente": "O arquivo baixado não confere com o SHA-256 publicado e foi descartado.",
	"java_indisponivel": "Este aparelho não expôs a ponte com o Android; use a instalação manual.",
	"android_antigo": "A instalação dentro do jogo exige Android 10 ou mais novo; use a instalação manual.",
	"sem_permissao": "Falta liberar a instalação de apps para o GeoEmpire (configuração do Android).",
	"mediastore_falhou": "O Android recusou criar o arquivo em Downloads e a cópia direta também falhou. Use a instalação manual pela página oficial.",
	"gravacao_falhou": "A cópia do APK para Downloads não terminou.",
	"copia_falhou": "Não consegui salvar nem abrir o APK em Downloads. Use a instalação manual pela página oficial.",
	"intent_falhou": "Não foi possível abrir a tela do Android.",
	"incompativel_sdk": "Esta atualização exige uma versão do Android mais nova que a do seu aparelho.",
	"incompativel_abi": "Esta atualização não tem versão para a arquitetura do seu aparelho.",
	"interrompido": "O download foi interrompido. O que já foi baixado foi guardado: toque em continuar.",
}


static func error_text(code: String, detail: String = "") -> String:
	var t := str(ERRORS.get(code, "Falha ao verificar atualização."))
	return t if detail == "" else t + " (" + detail + ")"


## Traduz o resultado de um HTTPRequest em código de erro ("" = sucesso).
static func http_error(result: int, code: int) -> String:
	if result == HTTPRequest.RESULT_TIMEOUT:
		return "tempo_esgotado"
	if result != HTTPRequest.RESULT_SUCCESS:
		return "sem_rede"
	if code == 200:
		return ""
	if code == 404:
		return "nao_publicado"
	if code == 403 or code == 429:
		return "limite_api"
	return "http"


static func is_sha256(h: String) -> bool:
	var re := RegEx.new()
	re.compile("^[0-9a-fA-F]{64}$")
	return re.search(h) != null


static func is_safe_filename(n: String) -> bool:
	var re := RegEx.new()
	re.compile("^[A-Za-z0-9][A-Za-z0-9._\\-]{0,79}\\.apk$")
	return re.search(n) != null and not n.contains("..")


## Valida o texto do manifesto. Devolve {"ok": bool, "error": código, "detail": texto, "manifest": {...}}.
## O manifesto limpo só tem campos conhecidos, com tipos e limites verificados.
static func parse_manifest(text: String) -> Dictionary:
	var raw: Variant = JSON.parse_string(text)
	if not (raw is Dictionary):
		return {"ok": false, "error": "json_invalido", "detail": "", "manifest": {}}
	var d: Dictionary = raw
	if int(d.get("schema_version", 0)) != MANIFEST_SCHEMA:
		return {"ok": false, "error": "schema", "detail": "schema_version=" + str(d.get("schema_version", "?")), "manifest": {}}
	var ver := str(d.get("version", ""))
	if ver.length() > MAX_VERSION or not is_valid_tag(ver):
		return {"ok": false, "error": "campo", "detail": "version", "manifest": {}}
	if typeof(d.get("build", null)) != TYPE_FLOAT and typeof(d.get("build", null)) != TYPE_INT:
		return {"ok": false, "error": "campo", "detail": "build", "manifest": {}}
	var build := int(d["build"])
	if build < 0 or build > 100000000:
		return {"ok": false, "error": "campo", "detail": "build", "manifest": {}}
	var ch := str(d.get("channel", ""))
	if not CHANNELS.has(ch):
		return {"ok": false, "error": "canal", "detail": ch, "manifest": {}}
	var minv := str(d.get("minimum_supported_version", "0.0.0"))
	if not is_valid_tag(minv):
		return {"ok": false, "error": "campo", "detail": "minimum_supported_version", "manifest": {}}
	var apk_v: Variant = d.get("apk", null)
	if not (apk_v is Dictionary):
		return {"ok": false, "error": "campo", "detail": "apk", "manifest": {}}
	var apk: Dictionary = apk_v
	var fname := str(apk.get("filename", ""))
	if not is_safe_filename(fname):
		return {"ok": false, "error": "campo", "detail": "apk.filename", "manifest": {}}
	var size := int(apk.get("size", 0))
	if size <= 0 or size > MAX_APK_BYTES:
		return {"ok": false, "error": "tamanho", "detail": str(size), "manifest": {}}
	var sha := str(apk.get("sha256", ""))
	if not is_sha256(sha):
		return {"ok": false, "error": "hash", "detail": "", "manifest": {}}
	var url := str(apk.get("url", ""))
	if not url_allowed(url):
		return {"ok": false, "error": "url", "detail": "apk.url", "manifest": {}}
	var rel := str(d.get("release_url", ""))
	if rel != "" and not url_allowed(rel):
		return {"ok": false, "error": "url", "detail": "release_url", "manifest": {}}
	return {"ok": true, "error": "", "detail": "", "manifest": {
		"version": normalize(ver), "build": build, "channel": ch, "minimum_supported_version": normalize(minv),
		"published_at": str(d.get("published_at", "")).substr(0, 40),
		"title": str(d.get("title", "GeoEmpire 8 — v" + normalize(ver))).substr(0, MAX_TITLE),
		"notes": str(d.get("notes", "")).substr(0, MAX_BODY),
		"release_url": rel,
		"apk": {"filename": fname, "size": size, "sha256": sha.to_lower(), "url": url},
		"min_android_sdk": clampi(int(d.get("min_android_sdk", 0)), 0, 99),
		"abis": _clean_abis(d.get("abis", [])),
	}}


## O manifesto é mais novo que o instalado? Versão maior, ou mesma versão com build maior.
static func manifest_is_newer(m: Dictionary, local_version: String, local_build: int) -> bool:
	var mv := str(m.get("version", "0.0.0"))
	if is_newer(mv, local_version):
		return true
	if is_newer(local_version, mv):
		return false
	return int(m.get("build", 0)) > local_build


## A versão instalada já ficou abaixo do mínimo suportado (atualização obrigatória)?
static func is_below_minimum(m: Dictionary, local_version: String) -> bool:
	return is_newer(str(m.get("minimum_supported_version", "0.0.0")), local_version)


# ---------------------------------------------------------------- download retomável (U2)
const CHUNK_BYTES := 2097152   # 2 MiB por requisição parcial (Range)


## Cabeçalho Range do próximo pedaço: "bytes=a-b" (b limitado ao fim do arquivo).
static func chunk_range(offset: int, total: int, chunk: int = CHUNK_BYTES) -> String:
	var last: int = mini(offset + chunk, total) - 1
	return "bytes=%d-%d" % [offset, last]


## "bytes 0-2097151/52428800" -> {start,end,total}; {} se inválido.
static func parse_content_range(h: String) -> Dictionary:
	var re := RegEx.new()
	re.compile("^bytes\\s+(\\d+)-(\\d+)/(\\d+)$")
	var m := re.search(h.strip_edges())
	if m == null:
		return {}
	return {"start": int(m.get_string(1)), "end": int(m.get_string(2)), "total": int(m.get_string(3))}


## Há espaço para `need` bytes (com folga de 10% + 8 MiB)? free<=0 = o sistema não informou: não bloqueia.
static func space_ok(free: int, need: int) -> bool:
	if free <= 0:
		return true
	return free >= need + need / 10 + 8388608


static func format_bytes(n: int) -> String:
	if n >= 1048576:
		return "%.1f MB" % (float(n) / 1048576.0)
	return "%d KB" % maxi(1, n / 1024)


const ABIS := ["arm64-v8a", "armeabi-v7a", "x86_64", "x86"]


static func _clean_abis(v: Variant) -> Array:
	var out: Array = []
	if v is Array:
		for a in v:
			if ABIS.has(str(a)) and not out.has(str(a)):
				out.append(str(a))
	return out


## Compatibilidade com o aparelho: "" = ok, senão código de erro. sdk/abi 0/"" = desconhecido (não bloqueia).
static func compat_error(m: Dictionary, device_sdk: int, device_abi: String) -> String:
	var need := int(m.get("min_android_sdk", 0))
	if need > 0 and device_sdk > 0 and device_sdk < need:
		return "incompativel_sdk"
	var abis: Array = m.get("abis", [])
	if not abis.is_empty() and device_abi != "" and not abis.has(device_abi):
		return "incompativel_abi"
	return ""
