class_name GedWriter
extends RefCounted
## Escrita dos relatórios do GED: uma pasta por execução (manifest.json, CSV, JSON) e pacote .zip.
## Sem autoloads. Caminho base: variável GED_OUT, ou user://GeoEmpire/diagnostic.

var run_dir := ""
var run_name := ""


static func base_dir() -> String:
	var e: String = OS.get_environment("GED_OUT")
	return e if e != "" else "user://GeoEmpire/diagnostic"


## Cria a pasta `run_AAAAMMDD_<tag>_NNN` (NNN sequencial) e devolve se deu certo.
func open_run(tag: String, base: String = "") -> bool:
	var root_dir: String = base if base != "" else base_dir()
	DirAccess.make_dir_recursive_absolute(root_dir)
	var d: Dictionary = Time.get_date_dict_from_system()
	var stamp := "%04d%02d%02d" % [d["year"], d["month"], d["day"]]
	for n in range(1, 1000):
		var name := "run_%s_%s_%03d" % [stamp, tag, n]
		if not DirAccess.dir_exists_absolute(root_dir + "/" + name):
			run_name = name
			run_dir = root_dir + "/" + name
			return DirAccess.make_dir_recursive_absolute(run_dir) == OK
	return false


func write_text(file: String, text: String) -> bool:
	var f := FileAccess.open(run_dir + "/" + file, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return true


func write_json(file: String, data) -> bool:
	return write_text(file, JSON.stringify(data, "\t", true))


## CSV a partir de linhas de Dictionary (colunas = união das chaves, ordenadas; "ano" primeiro).
func write_csv(file: String, rows: Array) -> bool:
	if rows.is_empty():
		return write_text(file, "")
	var cols: Array = []
	for r in rows:
		for k in (r as Dictionary).keys():
			if not cols.has(k):
				cols.append(k)
	cols.sort()
	if cols.has("ano"):
		cols.erase("ano")
		cols.push_front("ano")
	var lines := PackedStringArray([",".join(PackedStringArray(cols))])
	for r in rows:
		var cells := PackedStringArray()
		for k in cols:
			cells.append(str((r as Dictionary).get(k, "")))
		lines.append(",".join(cells))
	return write_text(file, "\n".join(lines) + "\n")


## Empacota a pasta da execução em `<run_name>.zip` ao lado dela. Devolve o caminho do zip ("" se falhar).
func zip_run() -> String:
	var path: String = run_dir + ".zip"
	var z := ZIPPacker.new()
	if z.open(path) != OK:
		return ""
	var da := DirAccess.open(run_dir)
	if da == null:
		z.close()
		return ""
	for fn in da.get_files():
		var f := FileAccess.open(run_dir + "/" + fn, FileAccess.READ)
		if f == null:
			continue
		z.start_file(run_name + "/" + fn)
		z.write_file(f.get_buffer(f.get_length()))
		z.close_file()
		f.close()
	z.close()
	return path
