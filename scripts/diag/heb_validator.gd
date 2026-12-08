class_name HebValidator
extends RefCounted
## HEB-2: valida observacoes e arquivos do Historical Economic Baseline. Sem autoload, sem rede,
## sem aleatoriedade; roda fora do tick. Regras vem de data/historical_economy/schema/*.json.
const BASE := "res://data/historical_economy/"


static func load_json(rel: String) -> Variant:
	var f := FileAccess.open(BASE + rel, FileAccess.READ)
	if f == null:
		return null
	return JSON.parse_string(f.get_as_text())


## Retorna lista de problemas (vazia = valida).
static func validate_observation(o: Dictionary, schema: Dictionary, units: Dictionary) -> Array:
	var errs: Array = []
	for k in schema.get("required", []):
		if not o.has(k):
			errs.append("campo obrigatorio ausente: %s" % k)
	if not errs.is_empty():
		return errs
	var enums: Dictionary = schema.get("enums", {})
	for k in enums.keys():
		if o.has(k) and not (o[k] in enums[k]):
			errs.append("valor invalido em %s: %s" % [k, str(o[k])])
	var unit: String = str(o["unit"])
	var u: Dictionary = units.get(unit, {})
	if u.is_empty():
		errs.append("unidade desconhecida/ambigua: %s" % unit)
	else:
		var flow := str(o["measure_type"]).ends_with("_flow")
		var tb: String = str(u.get("time_basis", "none"))
		if flow and tb == "none":
			errs.append("fluxo com unidade de estoque (%s)" % unit)
		if str(o["measure_type"]) == "stock" and tb != "none":
			errs.append("estoque com unidade de fluxo (%s)" % unit)
		if str(u.get("dimension", "")) == "money":
			for k in schema.get("required_when_monetary", []):
				if not o.has(k):
					errs.append("valor monetario sem %s" % k)
	if not (o["year"] is float or o["year"] is int) or int(o["year"]) < 1000 or int(o["year"]) > 2100:
		errs.append("ano invalido")
	if not (o["value"] is float or o["value"] is int) or float(o["value"]) < 0.0:
		errs.append("valor nao numerico ou negativo")
	if str(o["measure_type"]) in ["production_flow", "consumption_flow", "trade_flow", "stock", "price"] and not o.has("good_id"):
		errs.append("mercadoria (good_id) obrigatoria para %s" % str(o["measure_type"]))
	if str(o["transformation"]) != "none":
		for k in schema.get("required_when_transformed", []):
			if not o.has(k):
				errs.append("transformacao sem %s" % k)
	if str(o["transformation"]) == "allocation" or str(o["entity_type"]) == "province":
		if not o.has("allocation_method"):
			errs.append("dado provincial sem allocation_method")
		elif str(o["evidence_level"]) in ["A", "B"] and str(o["allocation_method"]) != "none":
			errs.append("alocacao regional nao pode ter evidencia A/B")
	return errs


## Dicionario de mercadorias cobre exatamente as do jogo.
static func goods_coverage(dict: Dictionary, game_goods: Array) -> Array:
	var errs: Array = []
	var goods: Dictionary = dict.get("goods", {})
	for g in game_goods:
		if not goods.has(g):
			errs.append("mercadoria do jogo sem entrada no dicionario: %s" % g)
	for g in goods.keys():
		if not (g in game_goods):
			errs.append("entrada do dicionario nao existe no jogo: %s" % g)
	return errs


static func catalog_errors(cat: Dictionary) -> Array:
	var errs: Array = []
	var seen := {}
	for s in cat.get("sources", []):
		var id := str(s.get("source_id", ""))
		if id == "" or seen.has(id):
			errs.append("source_id vazio ou duplicado: %s" % id)
		seen[id] = true
		for k in ["title", "institution", "url", "period", "coverage", "license_terms", "intended_use", "limits"]:
			if not s.has(k) or str(s[k]) == "":
				errs.append("%s sem %s" % [id, k])
	return errs
