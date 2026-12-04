class_name AndroidInstaller
extends RefCounted
## Ponte com o instalador do Android (U3), SEM plugin nativo: usa JavaClassWrapper do Godot 4.3.
## O APK verificado é copiado para Downloads/GeoEmpire pelo MediaStore (gera um content:// que o
## instalador consegue ler, sem FileProvider nem arquivo file://) e aberto com ACTION_VIEW; o Android
## pede a confirmação do jogador e a instalação por cima mantém os dados. Tudo é defensivo: qualquer
## falha devolve um código (UpdateRules.ERRORS) e o jogo cai para a instalação manual.
## ATENÇÃO: não pôde ser testado em aparelho; cada passo é registrado em `steps` para o log.

const MIME := "application/vnd.android.package-archive"
const COPY_CHUNK := 1048576

## Versão (release) -> API aproximada, usada só se SDK_INT não puder ser lido.
const RELEASE_TO_SDK := {7: 24, 8: 26, 9: 28, 10: 29, 11: 30, 12: 31, 13: 33, 14: 34, 15: 35, 16: 36}


static func available() -> bool:
	return OS.get_name() == "Android" and Engine.has_singleton("AndroidRuntime")


static func _activity() -> Object:
	if not available():
		return null
	return Engine.get_singleton("AndroidRuntime").getActivity()


static func sdk_int() -> int:
	if not available():
		return 0
	var bv: Object = JavaClassWrapper.wrap("android.os.Build$VERSION")
	if bv != null:
		var v: Variant = bv.get("SDK_INT")
		if v != null and int(v) > 0:
			return int(v)
	var major := int(OS.get_version().split(".")[0])
	return int(RELEASE_TO_SDK.get(major, 0))


## Arquitetura do aparelho no formato do manifesto ("arm64-v8a", "armeabi-v7a", "x86_64", "x86").
static func abi() -> String:
	if OS.has_feature("arm64"):
		return "arm64-v8a"
	if OS.has_feature("arm32"):
		return "armeabi-v7a"
	if OS.has_feature("x86_64"):
		return "x86_64"
	if OS.has_feature("x86_32"):
		return "x86"
	return ""


## O jogador já liberou "instalar apps desconhecidos" para o GeoEmpire?
static func can_install() -> bool:
	var a := _activity()
	if a == null:
		return false
	var pm: Object = a.getPackageManager()
	return pm != null and bool(pm.canRequestPackageInstalls())


## Abre a tela de sistema onde o jogador libera a instalação. Devolve "" se abriu.
static func open_install_settings() -> String:
	var a := _activity()
	if a == null:
		return "java_indisponivel"
	var intent_cls: Object = JavaClassWrapper.wrap("android.content.Intent")
	var uri_cls: Object = JavaClassWrapper.wrap("android.net.Uri")
	if intent_cls == null or uri_cls == null:
		return "java_indisponivel"
	var uri: Object = uri_cls.parse("package:" + str(a.getPackageName()))
	var it: Object = intent_cls.new("android.settings.MANAGE_UNKNOWN_APP_SOURCES", uri)
	if it == null:
		return "intent_falhou"
	a.startActivity(it)
	return ""


## Copia o APK verificado para Downloads/GeoEmpire (MediaStore) e abre o instalador do Android.
## Devolve {"ok": bool, "code": código de erro, "steps": [texto]} (steps vai para o log).
static func install(apk_path: String) -> Dictionary:
	var steps: Array = []
	var a := _activity()
	if a == null:
		return {"ok": false, "code": "java_indisponivel", "steps": steps}
	if sdk_int() < 29:
		return {"ok": false, "code": "android_antigo", "steps": steps}
	if not can_install():
		return {"ok": false, "code": "sem_permissao", "steps": steps}
	steps.append("permissao ok")
	var src := FileAccess.open(apk_path, FileAccess.READ)
	if src == null:
		return {"ok": false, "code": "disco", "steps": steps}
	var cv_cls: Object = JavaClassWrapper.wrap("android.content.ContentValues")
	var uri_cls: Object = JavaClassWrapper.wrap("android.net.Uri")
	var intent_cls: Object = JavaClassWrapper.wrap("android.content.Intent")
	if cv_cls == null or uri_cls == null or intent_cls == null:
		return {"ok": false, "code": "java_indisponivel", "steps": steps}
	var cv: Object = cv_cls.new()
	cv.put("_display_name", apk_path.get_file())
	cv.put("mime_type", MIME)
	cv.put("relative_path", "Download/GeoEmpire")
	var resolver: Object = a.getContentResolver()
	var table: Object = uri_cls.parse("content://media/external/downloads")   # = MediaStore.Downloads.EXTERNAL_CONTENT_URI
	var dest: Object = resolver.insert(table, cv) if resolver != null else null
	if dest == null:
		return {"ok": false, "code": "mediastore_falhou", "steps": steps}
	steps.append("mediastore: entrada criada")
	var out: Object = resolver.openOutputStream(dest)
	if out == null:
		return {"ok": false, "code": "mediastore_falhou", "steps": steps}
	var total := int(src.get_length())
	var done := 0
	while done < total:
		var chunk: PackedByteArray = src.get_buffer(mini(COPY_CHUNK, total - done))
		if chunk.is_empty():
			break
		out.write(chunk, 0, chunk.size())
		done += chunk.size()
	out.flush()
	out.close()
	steps.append("copiado %d/%d bytes" % [done, total])
	if done != total:
		return {"ok": false, "code": "gravacao_falhou", "steps": steps}
	var it: Object = intent_cls.new("android.intent.action.VIEW")
	it.setDataAndType(dest, MIME)
	it.addFlags(1 | 268435456)   # FLAG_GRANT_READ_URI_PERMISSION | FLAG_ACTIVITY_NEW_TASK
	a.startActivity(it)
	steps.append("instalador aberto")
	return {"ok": true, "code": "", "steps": steps}
