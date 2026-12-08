class_name PerfMonitor
extends RefCounted
## Medição leve de desempenho (Fase 0 do plano de otimização): tempo por etapa em ms, com média,
## p95 e máximo sobre as últimas amostras. Só mede; não altera a simulação.

const MAX_SAMPLES := 600
static var _samples: Dictionary = {}


static func begin() -> int:
	return Time.get_ticks_usec()


static func record(label: String, t0: int) -> void:
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var arr: Array = _samples.get(label, [])
	arr.append(ms)
	if arr.size() > MAX_SAMPLES:
		arr.remove_at(0)
	_samples[label] = arr


## Acumuladores do mes (so medicao): tempo e numero de chamadas de uma funcao quente.
static var _acc: Dictionary = {}


static func acc(label: String, t0: int) -> void:
	var a: Array = _acc.get(label, [0, 0])
	a[0] = int(a[0]) + (Time.get_ticks_usec() - t0)
	a[1] = int(a[1]) + 1
	_acc[label] = a


## Fecha o mes: grava "<label>_ms" e "<label>_n" e zera os acumuladores.
static func acc_flush() -> void:
	for k in _acc.keys():
		var a: Array = _acc[k]
		add(str(k) + "_ms", float(a[0]) / 1000.0)
		add(str(k) + "_n", float(a[1]))
	_acc.clear()


## Grava um valor ja medido (ms), sem relogio. Usado para contagens e somas.
static func add(label: String, value: float) -> void:
	var arr: Array = _samples.get(label, [])
	arr.append(value)
	if arr.size() > MAX_SAMPLES:
		arr.remove_at(0)
	_samples[label] = arr


## Soma das amostras guardadas (ex.: tempo total de espera).
static func total(label: String) -> float:
	var t := 0.0
	for v in _samples.get(label, []):
		t += float(v)
	return t


## Última amostra de uma etapa (0 se não houver).
static func last(label: String) -> float:
	var arr: Array = _samples.get(label, [])
	return 0.0 if arr.is_empty() else float(arr[-1])


## As `n` etapas mais lentas (pela última amostra): "etapa 12.3 ms, ...".
static func slowest(prefix: String, n: int) -> String:
	var items: Array = []
	for k in _samples.keys():
		if str(k).begins_with(prefix):
			items.append([last(str(k)), str(k)])
	items.sort_custom(func(a, b): return a[0] > b[0])
	var parts := PackedStringArray()
	for i in mini(n, items.size()):
		parts.append("%s %.0f ms" % [str(items[i][1]), float(items[i][0])])
	return ", ".join(parts)


static func clear() -> void:
	_samples.clear()


static func summary(label: String) -> Dictionary:
	var arr: Array = _samples.get(label, [])
	if arr.is_empty():
		return {"n": 0, "avg": 0.0, "p95": 0.0, "max": 0.0}
	var sorted: Array = arr.duplicate()
	sorted.sort()
	var total := 0.0
	for v in sorted:
		total += float(v)
	var i95: int = clampi(int(ceil(float(sorted.size()) * 0.95)) - 1, 0, sorted.size() - 1)
	return {"n": sorted.size(), "avg": total / float(sorted.size()), "p95": float(sorted[i95]), "max": float(sorted[-1])}


static func report() -> String:
	var keys: Array = _samples.keys()
	keys.sort()
	var out := ""
	for k in keys:
		var s: Dictionary = summary(str(k))
		out += "PERF %-10s n=%4d  media %.2f ms  p95 %.2f ms  max %.2f ms\n" % [k, s["n"], s["avg"], s["p95"], s["max"]]
	return out
