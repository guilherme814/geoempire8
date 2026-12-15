class_name Army
extends RefCounted
## Exército: pilha de regimentos numa província, que pode estar em marcha.
## Estado inteiro e simples para entrar no snapshot e no hash de rede.

var id: int = 0
var owner_id: int = 0
var province_id: int = 0          # província onde está (ou de onde partiu)
var regiments: int = 0
var path: Array[int] = []         # próximas províncias, sem incluir a atual
var move_left: int = 0            # dias até chegar a path[0]
var morale: int = 100            # 0..100
var posture: int = 0             # WarRules.P_*
var dug: int = 0                 # dias entrincheirado
var cav: int = 0                 # regimentos de cavalaria (dentro de regiments)
var art: int = 0                 # regimentos de artilharia (idem)
var bdays: int = 0               # dias seguidos em batalha (fase do combate)
var prev: int = -1               # província de onde veio (anti vai-e-vem da IA)
var osc: int = 0                 # quantas vezes voltou direto para ela
var resupply: bool = false       # IA: recuando/aguardando suprimento (histerese 55% -> 80%)
var cut: int = 0                 # ciclos seguidos cercado (-25% de suprimento cada)
var supply: int = 100             # abastecimento (0..100), recalculado a cada 5 dias


func is_moving() -> bool:
	return not path.is_empty()


func men() -> int:
	return regiments * 1000


func to_dict() -> Dictionary:
	var pth: Array = []
	for v in path:
		pth.append(v)
	return {"id": id, "owner": owner_id, "prov": province_id, "regs": regiments, "path": pth, "left": move_left, "sup": supply, "mor": morale, "pos": posture, "dug": dug, "cav": cav, "art": art, "bd": bdays, "prv": prev, "osc": osc, "rs": resupply, "cut": cut}


static func from_dict(d: Dictionary) -> Army:
	var a := Army.new()
	a.id = int(d["id"])
	a.owner_id = int(d["owner"])
	a.province_id = int(d["prov"])
	a.regiments = int(d["regs"])
	a.move_left = int(d.get("left", 0))
	a.supply = int(d.get("sup", 100))
	a.morale = int(d.get("mor", 100))
	a.posture = int(d.get("pos", 0))
	a.dug = int(d.get("dug", 0))
	a.cav = int(d.get("cav", 0))
	a.art = int(d.get("art", 0))
	a.bdays = int(d.get("bd", 0))
	a.prev = int(d.get("prv", -1))
	a.osc = int(d.get("osc", 0))
	a.resupply = bool(d.get("rs", false))
	a.cut = int(d.get("cut", 0))
	var raw: Array = d.get("path", [])
	for v in raw:
		a.path.append(int(v))
	return a
