class_name GedExport
extends RefCounted
## Exporta um diagnóstico da PARTIDA atual (instantâneo, violações matemáticas, rastros) em .zip e tenta
## copiá-lo para Downloads/GeoEmpire/diagnostic. Só leitura do jogo; sem autoloads (o jogo vem em `g`).


static func download_dirs() -> Array:
	var dirs: Array = []
	var sys := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if sys != "":
		dirs.append(sys)
	if OS.get_name() == "Android":
		for extra in ["/storage/emulated/0/Download", "/sdcard/Download"]:
			if not dirs.has(extra):
				dirs.append(extra)
	return dirs


@warning_ignore("integer_division")
## Devolve {"ok": bool, "status": String, "zip": String, "copia": String}.
static func export_game(g, copy_downloads: bool = true) -> Dictionary:
	var w := GedWriter.new()
	if not w.open_run("partida", "user://GeoEmpire/diagnostic"):
		return {"ok": false, "status": "Não consegui criar a pasta de diagnóstico no app.", "zip": "", "copia": ""}
	var snap: Dictionary = Ged.world_snapshot(g)
	var year: int = int(g.tick) / 365
	snap["ano"] = year
	var math: Dictionary = Ged.check_math(g)
	var viol := 0
	for k in math.keys():
		viol += int(math[k]["count"])
	w.write_json("manifest.json", {
		"formato": 1, "execucao": w.run_name, "modo": "partida",
		"versao_jogo": str(ProjectSettings.get_setting("application/config/version", "?")),
		"plataforma": OS.get_name(), "data_utc": Time.get_datetime_string_from_system(true),
		"condicoes_iniciais": {"hash_estado": int(g.state_hash()), "dia_simulado": int(g.tick), "paises_vivos": snap["countries"], "populacao": snap["pop"]},
		"configuracao": {"pressao_salarial_ativa": Province.wage_pressure_on},
		"versoes_das_regras": Ged.RULE_VERSIONS,
	})
	w.write_json("economic_summary.json", [{"ano": year, "indicadores": snap}])
	w.write_json("anomalies.json", {"matematicas": math, "resumo": {"violacoes_matematicas": viol}})
	w.write_json("traces.json", [Ged.collect_traces(g, year)])
	var zp: String = w.zip_run()
	if zp == "":
		return {"ok": false, "status": "Diagnóstico gravado em %s, mas o .zip falhou." % w.run_dir, "zip": "", "copia": ""}
	var status := "Diagnóstico (%d violações matemáticas) salvo em: %s" % [viol, ProjectSettings.globalize_path(zp)]
	var copy := ""
	if copy_downloads:
		var rf := FileAccess.open(zp, FileAccess.READ)
		var bytes: PackedByteArray = rf.get_buffer(rf.get_length()) if rf != null else PackedByteArray()
		var tried := PackedStringArray()
		for d in download_dirs():
			var dst: String = str(d).path_join("GeoEmpire/diagnostic")
			DirAccess.make_dir_recursive_absolute(dst)
			var out := FileAccess.open(dst.path_join(w.run_name + ".zip"), FileAccess.WRITE)
			if out != null:
				out.store_buffer(bytes)
				out.close()
				copy = dst.path_join(w.run_name + ".zip")
				break
			tried.append("%s (erro %d)" % [d, FileAccess.get_open_error()])
		status = "Diagnóstico exportado: %s" % copy if copy != "" else "Não consegui copiar para Downloads (%s). O .zip ficou em %s." % [", ".join(tried), ProjectSettings.globalize_path(zp)]
	return {"ok": true, "status": status, "zip": zp, "copia": copy}
