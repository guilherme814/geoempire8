#!/usr/bin/env python3
"""Troca sufixos numericos artificiais (I, II, III...) de provincias por pontos cardeais, no mesmo
padrao que o dataset ja usa ("Baja California Norte", "British Columbia Leste").

So grupos de 2 a 4 provincias com o mesmo nome-base (grupos maiores ficam numerados: nao ha nome
historico honesto para 15 fatias de Nunavut). O Texas recebe nomes regionais reais.
Uso: python3 tools/data_gen/rename_numbered_provinces.py data/world.json [--dry]
"""
import json, re, sys, collections

ROMAN = r" (I|II|III|IV|V|VI|VII|VIII|IX|X|XI|XII|XIII|XIV|XV)$"
TEXAS = ["West Texas", "Central Texas", "East Texas"]      # do oeste para o leste


def pos(p):
    return p["label"] if "label" in p else p["center"]


def names_for(group):
    n = len(group)
    xs = [pos(p)[0] for p in group]
    ys = [pos(p)[1] for p in group]
    spread_x, spread_y = max(xs) - min(xs), max(ys) - min(ys)
    if n == 4:
        cx, cy = sum(xs) / 4.0, sum(ys) / 4.0
        card = {(True, True): "Noroeste", (True, False): "Nordeste", (False, True): "Sudoeste", (False, False): "Sudeste"}
        q = [card[(pos(p)[1] < cy, pos(p)[0] < cx)] for p in group]
        if len(set(q)) == 4:
            return q
    horizontal = spread_x >= spread_y
    key = (lambda p: pos(p)[0]) if horizontal else (lambda p: pos(p)[1])
    order = sorted(range(n), key=lambda i: key(group[i]))
    if horizontal:
        labels = {2: ["Oeste", "Leste"], 3: ["Oeste", "Centro", "Leste"], 4: ["Oeste", "Centro-Oeste", "Centro-Leste", "Leste"]}[n]
    else:
        labels = {2: ["Norte", "Sul"], 3: ["Norte", "Centro", "Sul"], 4: ["Norte", "Centro-Norte", "Centro-Sul", "Sul"]}[n]
    out = [None] * n
    for rank, i in enumerate(order):
        out[i] = labels[rank]
    return out


def main(path, dry):
    raw = open(path, encoding="utf-8").read()
    world = json.loads(raw)
    ascii_mode = json.dumps(world, separators=(",", ":"), ensure_ascii=False) != raw.strip()
    P = world["provinces"]
    groups = collections.defaultdict(list)
    for p in P:
        m = re.search(ROMAN, p["name"])
        if m:
            groups[(re.sub(ROMAN, "", p["name"]), p["owner"])].append(p)
    existing = {p["name"] for p in P}
    changes = []
    for (base, owner), g in groups.items():
        if base == "Texas" and len(g) == 3:
            order = sorted(g, key=lambda p: pos(p)[0])
            new = {id(p): TEXAS[i] for i, p in enumerate(order)}
        elif 2 <= len(g) <= 4:
            suf = names_for(g)
            new = {id(p): "%s %s" % (base, suf[i]) for i, p in enumerate(g)}
        else:
            continue
        for p in g:
            nn = new[id(p)]
            if nn in existing and nn != p["name"]:
                nn = None
            changes.append((p, p["name"], nn))
    # rejeita o grupo inteiro se algum nome novo colidir
    final = []
    seen = set()
    for p, old, nn in changes:
        if nn is None or nn in seen:
            continue
        seen.add(nn)
        final.append((p, old, nn))
    for p, old, nn in final:
        print("%4d  %-34s -> %s" % (p["id"], old, nn))
        if not dry:
            p["name"] = nn
    # Nomes repetidos dentro do mesmo pais (confunde o jogador e o painel): separa por Norte/Sul ou Oeste/Leste.
    byname = collections.defaultdict(list)
    for p in P:
        byname[(p["owner"], p["name"])].append(p)
    for (owner, name), g in byname.items():
        if len(g) != 2:
            continue
        xs = [pos(p)[0] for p in g]
        ys = [pos(p)[1] for p in g]
        if max(xs) - min(xs) > 2.0 * (max(ys) - min(ys)):
            first, second = sorted(g, key=lambda p: pos(p)[0]), ("Oeste", "Leste")
        else:
            first, second = sorted(g, key=lambda p: pos(p)[1]), ("Norte", "Sul")
        for p, suf in zip(first, second):
            nn = "%s %s" % (name, suf)
            if nn in {q["name"] for q in P}:
                continue
            print("%4d  %-34s -> %s  (repetido no pais %d)" % (p["id"], name, nn, owner))
            if not dry:
                p["name"] = nn
    print("renomeadas:", len(final), "de", len(changes))
    if not dry:
        open(path, "w", encoding="utf-8").write(json.dumps(world, separators=(",", ":"), ensure_ascii=ascii_mode))


if __name__ == "__main__":
    main(sys.argv[1], "--dry" in sys.argv)
