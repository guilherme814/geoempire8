class_name AndroidInstaller
extends RefCounted
## Ponte com o instalador do Android (U3), SEM plugin nativo: usa JavaClassWrapper do Godot 4.3.
## O APK verificado vai para Downloads/GeoEmpire (MediaStore; se o Android recusar, cópia direta + MediaStore.Files;
## por fim a lista de Downloads) e é aberto com ACTION_VIEW via content:// (sem FileProvider: o projeto não usa Gradle).
## O Android pede a confirmação do jogador e a instalação por cima mantém os dados. Tudo é defensivo: qualquer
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


## Nome unico por tentativa: evita conflito no MediaStore com arquivo de mesmo nome deixado por instalacao anterior
## (outro dono/assinatura) e deixa claro qual copia e qual. So caracteres seguros.
static func unique_name(apk_path: String, unix: int) -> String:
	var base := apk_path.get_file().get_basename()
	var rx := RegEx.new()
	rx.compile("[^A-Za-z0-9._-]")
	base = rx.sub(base, "_", true)
	if base == "":
		base = "GeoEmpire"
	return "%s_%d.apk" % [base, unix]


## Codigos que install() pode devolver (todos precisam ter texto em UpdateRules.ERRORS).
const CODES := ["java_indisponivel", "android_antigo", "sem_permissao", "disco", "mediastore_falhou", "gravacao_falhou", "copia_falhou"]
const MEDIA_DOWNLOADS := ["content://media/external/downloads", "content://media/external_primary/downloads"]
const MEDIA_FILES := "content://media/external/file"


static func _download_dirs() -> Array:
	var dirs: Array = []
	var sys := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if sys != "":
		dirs.append(sys)
	for extra in ["/storage/emulated/0/Download", "/sdcard/Download"]:
		if not dirs.has(extra):
			dirs.append(extra)
	return dirs


static func _device_line() -> String:
	var b: Object = JavaClassWrapper.wrap("android.os.Build")
	if b == null:
		return "aparelho desconhecido"
	return "%s %s, Android SDK %d" % [str(b.get("MANUFACTURER")), str(b.get("MODEL")), sdk_int()]


static func _open_view(a: Object, uri: Object) -> bool:
	var intent_cls: Object = JavaClassWrapper.wrap("android.content.Intent")
	if intent_cls == null or uri == null:
		return false
	var it: Object = intent_cls.new("android.intent.action.VIEW")
	if it == null:
		return false
	it.setDataAndType(uri, MIME)
	it.addFlags(1 | 268435456)   # FLAG_GRANT_READ_URI_PERMISSION | FLAG_ACTIVITY_NEW_TASK
	a.startActivity(it)
	return true


## Alternativa ao VIEW: a acao de instalacao de pacote do sistema, com o mesmo content://.
static func _open_install_package(a: Object, uri: Object, steps: Array) -> bool:
	var intent_cls: Object = JavaClassWrapper.wrap("android.content.Intent")
	if intent_cls == null or uri == null:
		return false
	var it: Object = intent_cls.new("android.intent.action.INSTALL_PACKAGE")
	if it == null:
		return false
	it.setData(uri)
	it.addFlags(1 | 268435456)
	a.startActivity(it)
	steps.append("instalador aberto (INSTALL_PACKAGE)")
	return true


## Estrategia 1: cria a entrada em MediaStore.Downloads e grava o APK nela. Devolve o Uri (ou null) e anota `steps`.
static func _mediastore_insert(a: Object, apk_path: String, name: String, steps: Array) -> Object:
	var cv_cls: Object = JavaClassWrapper.wrap("android.content.ContentValues")
	var uri_cls: Object = JavaClassWrapper.wrap("android.net.Uri")
	var resolver: Object = a.getContentResolver()
	if cv_cls == null or uri_cls == null or resolver == null:
		steps.append("mediastore: classes Java indisponiveis")
		return null
	for rel in ["Download/GeoEmpire", "Download"]:
		var cv: Object = cv_cls.new()
		cv.put("_display_name", name)
		cv.put("mime_type", MIME)
		cv.put("relative_path", rel)
		var chk: Variant = cv.getAsString("_display_name")   # se vier vazio, a sobrecarga de put() do JavaClassWrapper falhou
		if chk == null or str(chk) != name:
			steps.append("mediastore: ContentValues vazio (put nao gravou _display_name)")
		for table_s in MEDIA_DOWNLOADS:
			var dest: Object = resolver.insert(uri_cls.parse(table_s), cv)
			if dest != null:
				steps.append("mediastore: entrada criada (%s, %s)" % [table_s.get_slice("/", 3), rel])
				return dest
			steps.append("mediastore: insert nulo (%s, %s)" % [table_s.get_slice("/", 3), rel])
	return null


## Estrategia 2/3: grava o APK direto em Download/GeoEmpire (o app tem acesso total a arquivos, como o exportador de log).
## Devolve o caminho gravado ("" se falhar).
static func _copy_to_downloads(apk_path: String, name: String, steps: Array) -> String:
	var src_abs := ProjectSettings.globalize_path(apk_path)
	for d in _download_dirs():
		var dir: String = str(d).path_join("GeoEmpire")
		if DirAccess.make_dir_recursive_absolute(dir) != OK and not DirAccess.dir_exists_absolute(dir):
			steps.append("copia: sem pasta %s" % dir)
			continue
		for old in DirAccess.get_files_at(dir):
			if str(old).ends_with(".apk"):
				DirAccess.remove_absolute(dir.path_join(str(old)))   # restos de tentativas anteriores
		var dest: String = dir.path_join(name)
		var err := DirAccess.copy_absolute(src_abs, dest)
		var f := FileAccess.open(dest, FileAccess.READ)
		var got: int = int(f.get_length()) if f != null else -1
		var src_f := FileAccess.open(src_abs, FileAccess.READ)
		var want: int = int(src_f.get_length()) if src_f != null else -2
		if err == OK and got == want and got > 0:
			steps.append("copia direta: %s (%d bytes)" % [dest, got])
			return dest
		steps.append("copia direta falhou em %s (erro %d, %d/%d bytes)" % [dir, err, got, want])
	return ""


## Descobre o content:// do arquivo copiado: pede a indexacao (scan) e consulta MediaStore.Files por _data.
static func _files_uri_for(a: Object, path: String, steps: Array) -> Object:
	var uri_cls: Object = JavaClassWrapper.wrap("android.net.Uri")
	var msc: Object = JavaClassWrapper.wrap("android.media.MediaScannerConnection")
	var resolver: Object = a.getContentResolver()
	if uri_cls == null or resolver == null:
		return null
	if msc != null:
		msc.scanFile(a, PackedStringArray([path]), PackedStringArray([MIME]), null)
		steps.append("scan pedido")
	var base: Object = uri_cls.parse(MEDIA_FILES)
	for i in range(12):
		var cur: Object = resolver.query(base, PackedStringArray(["_id"]), "_data=?", PackedStringArray([path]), null)
		if cur != null:
			var found := bool(cur.moveToFirst())
			var id := int(cur.getLong(0)) if found else -1
			cur.close()
			if found and id > 0:
				steps.append("mediastore.files: id %d" % id)
				return uri_cls.parse("%s/%d" % [MEDIA_FILES, id])
		OS.delay_msec(250)
	steps.append("mediastore.files: arquivo nao indexado")
	return null


## Ultimo recurso: abre a lista de Downloads do sistema; o jogador toca no APK ja salvo.
static func _open_downloads_ui(a: Object, steps: Array) -> bool:
	var intent_cls: Object = JavaClassWrapper.wrap("android.content.Intent")
	if intent_cls == null:
		return false
	var it: Object = intent_cls.new("android.intent.action.VIEW_DOWNLOADS")
	if it == null:
		return false
	it.addFlags(268435456)
	a.startActivity(it)
	steps.append("lista de Downloads aberta")
	return true


## Instala o APK verificado: tenta MediaStore; se o Android recusar, copia direto para Download/GeoEmpire e tenta de novo
## por content:// (MediaStore.Files); por fim abre a lista de Downloads. Devolve
## {"ok", "code", "steps", "manual" (true = o jogador precisa tocar no arquivo), "path"}; steps vai para o log.
static func install(apk_path: String) -> Dictionary:
	var steps: Array = []
	var a := _activity()
	if a == null:
		return {"ok": false, "code": "java_indisponivel", "steps": steps, "manual": false, "path": ""}
	if sdk_int() < 29:
		return {"ok": false, "code": "android_antigo", "steps": steps, "manual": false, "path": ""}
	if not can_install():
		return {"ok": false, "code": "sem_permissao", "steps": steps, "manual": false, "path": ""}
	steps.append("permissao ok")
	steps.append(_device_line())
	var src := FileAccess.open(apk_path, FileAccess.READ)
	if src == null:
		return {"ok": false, "code": "disco", "steps": steps, "manual": false, "path": ""}
	var name := unique_name(apk_path, int(Time.get_unix_time_from_system()))
	# Estrategia 1: MediaStore.
	var dest: Object = _mediastore_insert(a, apk_path, name, steps)
	if dest != null:
		var resolver: Object = a.getContentResolver()
		var out: Object = resolver.openOutputStream(dest)
		if out != null:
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
			if done == total and _open_view(a, dest):
				steps.append("instalador aberto (mediastore)")
				return {"ok": true, "code": "", "steps": steps, "manual": false, "path": ""}
		else:
			steps.append("mediastore: openOutputStream nulo")
	# Estrategia 2: copia direta + content:// via MediaStore.Files.
	var path := _copy_to_downloads(apk_path, name, steps)
	if path == "":
		return {"ok": false, "code": "mediastore_falhou", "steps": steps, "manual": false, "path": ""}
	var files_uri: Object = _files_uri_for(a, path, steps)
	if files_uri != null and _open_view(a, files_uri):
		steps.append("instalador aberto (copia direta)")
		return {"ok": true, "code": "", "steps": steps, "manual": false, "path": path}
	if files_uri != null and _open_install_package(a, files_uri, steps):
		return {"ok": true, "code": "", "steps": steps, "manual": false, "path": path}
	if files_uri == null:
		steps.append("sem content:// para o arquivo copiado")
	# Estrategia 3: o jogador toca no arquivo salvo (o APK ja esta em Download/GeoEmpire).
	var listed := _open_downloads_ui(a, steps)
	if not listed:
		steps.append("lista de Downloads nao abriu; abrir pelo gerenciador de arquivos")
	return {"ok": true, "code": "", "steps": steps, "manual": true, "path": path, "listed": listed}
