class_name BootCheck
extends RefCounted
## Pré-carregamento e validação dos dados na abertura (Guia v6.0, seção 1).
## Inventário -> schema e chaves -> saneamento com fallback -> índices -> relatório.
## Opera sobre objetos recebidos (sem autoloads), então roda igual no jogo e nos testes.
## O saneamento só corrige campos de apresentação ou textos vazios; nunca mexe em estado simulado.

const REQUIRED_FILES := [
	"res://data/world.json", "res://data/history_1836.json", "res://data/regions.json",
	"res://data/events.json", "res://data/leaders_1836.json", "res://data/sea_gates.json",
]
const OPTIONAL_FILES := [
	"res://data/ai_profiles.json", "res://data/briefings_1836.json", "res://data/changelog_fallback.json",
	"res://data/cultures_1836.json", "res://data/flags.json", "res://data/real_economy_1836.json",
]


## Fase 1: os arquivos existem e abrem. Retorna {"errors": [...], "warnings": [...]}.
static func inventory(required: Array = REQUIRED_FILES, optional: Array = OPTIONAL_FILES) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	for path in required:
		if not FileAccess.file_exists(path):
			errors.append("Arquivo obrigatório ausente: %s" % path)
		elif FileAccess.get_file_as_string(path).strip_edges().is_empty():
			errors.append("Arquivo obrigatório vazio: %s" % path)
	for path in optional:
		if not FileAccess.file_exists(path):
			warnings.append("Arquivo opcional ausente: %s" % path)
	return {"errors": errors, "warnings": warnings}


## Fases 2 e 3: confere as províncias e os países já carregados e aplica fallbacks seguros.
## `fixed` conta correções aplicadas; `errors` são problemas que o fallback não resolve.
static func check_world(provinces: Array, countries: Array) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	var fixed := 0
	var n := provinces.size()
	var tags := {}
	for c in countries:
		if str(c.tag).strip_edges().is_empty():
			errors.append("País %d sem tag." % c.id)
		elif tags.has(c.tag):
			errors.append("Tag repetida: %s (países %d e %d)." % [c.tag, tags[c.tag], c.id])
		else:
			tags[c.tag] = c.id
		if str(c.name).strip_edges().is_empty():
			c.name = "País %d" % c.id
			fixed += 1
			warnings.append("País %d sem nome; usado o fallback." % c.id)
		if c.capital < 0 or c.capital >= n:
			errors.append("País %s com capital inválida (%d)." % [c.tag, c.capital])
	for i in n:
		var p = provinces[i]
		if p.id != i:
			errors.append("Província na posição %d tem id %d (o jogo indexa por posição)." % [i, p.id])
			continue
		if str(p.name).strip_edges().is_empty():
			p.name = "Província %d" % p.id
			fixed += 1
			warnings.append("Província %d sem nome; usado o fallback." % p.id)
		if p.poly.size() < 3:
			errors.append("Província %d (%s) com polígono degenerado." % [p.id, p.name])
		if p.owner_id < -1 or p.owner_id >= countries.size():
			errors.append("Província %d (%s) com dono inválido (%d)." % [p.id, p.name, p.owner_id])
		for nb in p.neighbors:
			if nb < 0 or nb >= n:
				errors.append("Província %d aponta para vizinha inexistente (%d)." % [p.id, nb])
			elif nb == p.id:
				errors.append("Província %d é vizinha de si mesma." % p.id)
			elif not (provinces[nb].neighbors as Array).has(p.id):
				warnings.append("Vizinhança assimétrica: %d -> %d." % [p.id, nb])
		for sl in p.sea_links:
			if sl < 0 or sl >= n:
				errors.append("Província %d tem travessia para id inexistente (%d)." % [p.id, sl])
		# Âncora do rótulo: se estiver fora da caixa da província, cai no centro (só apresentação).
		if not p.bounds.grow(1.0).has_point(p.label_pos):
			p.label_pos = p.center
			fixed += 1
			warnings.append("Âncora de rótulo fora da província %d; usado o centro." % p.id)
		if p.label_w <= 0.0:
			p.label_w = maxf(p.bounds.size.x * 0.6, 4.0)
			fixed += 1
	return {"errors": errors, "warnings": warnings, "fixed": fixed, "tags": tags}


## Roda tudo sobre o estado carregado de `g` e devolve o relatório. `ok` é falso se houver erro.
static func run(g: Object) -> Dictionary:
	var inv := inventory()
	var w := check_world(g.provinces, g.countries)
	var errors: Array = []
	errors.append_array(inv["errors"])
	errors.append_array(w["errors"])
	var warnings: Array = []
	warnings.append_array(inv["warnings"])
	warnings.append_array(w["warnings"])
	return {
		"ok": errors.is_empty(), "errors": errors, "warnings": warnings, "fixed": int(w["fixed"]),
		"provinces": g.provinces.size(), "countries": g.countries.size(), "tags": (w["tags"] as Dictionary).size(),
	}
