#!/usr/bin/env python3
"""Gera data/map_shapes.json: os contornos das provincias sem o serrilhado do raster, so para desenho.

world.json (usado pela simulacao) nao muda. Cada trecho de fronteira e suavizado UMA vez e
reaproveitado pelas duas provincias, entao nao surgem frestas nem sobreposicoes entre vizinhas.
Uso: python3 tools/data_gen/smooth_shapes.py   (rodar antes de bake_map_layers.py)
"""
import json
import os
from collections import defaultdict

import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
STEP = 1.6      # espacamento da reamostragem (unidades do mapa)
PASSES = 6      # passadas da media 1-2-1
MAX_MOVE = 1.8  # quanto um ponto pode se afastar do tracado original (o degrau do raster)
TOL = 0.18      # simplificacao final

world = json.load(open(os.path.join(ROOT, "data", "world.json"), encoding="utf-8"))
MW, MH = world["map_size"]
provs = world["provinces"]
rings = [list(zip(p["poly"][0::2], p["poly"][1::2])) for p in provs]


def key(a, b):
    return (a, b) if a < b else (b, a)


adj = defaultdict(set)
owners = defaultdict(set)   # aresta -> provincias que a usam
for pid, r in enumerate(rings):
    for i, a in enumerate(r):
        b = r[(i + 1) % len(r)]
        adj[a].add(b)
        adj[b].add(a)
        owners[key(a, b)].add(pid)


def pinned(v):
    if len(adj[v]) != 2:
        return True
    x, y = adj[v]
    if owners[key(v, x)] != owners[key(v, y)]:
        return True
    return v[0] <= 0 or v[1] <= 0 or v[0] >= MW or v[1] >= MH


# --- quebra o grafo em trechos entre juncoes ---
arc_of = {}   # aresta orientada -> (indice do trecho, posicao, sentido)
arcs = []


def walk(a, b):
    chain = [a, b]
    while not pinned(chain[-1]) and chain[-1] != a:
        prev, cur = chain[-2], chain[-1]
        nxt = next(n for n in adj[cur] if n != prev)
        chain.append(nxt)
    return chain


def register(chain):
    i = len(arcs)
    arcs.append(chain)
    for k in range(len(chain) - 1):
        arc_of[(chain[k], chain[k + 1])] = (i, k, 1)
        arc_of[(chain[k + 1], chain[k])] = (i, k, -1)


for v in sorted(adj):
    if pinned(v):
        for n in sorted(adj[v]):
            if (v, n) not in arc_of:
                register(walk(v, n))
for v in sorted(adj):          # ilhas: aneis sem juncao
    for n in sorted(adj[v]):
        if (v, n) not in arc_of:
            register(walk(v, n))


def resample(pts):
    out = [pts[0]]
    for a, b in zip(pts[:-1], pts[1:]):
        n = max(1, int(np.ceil(np.hypot(*(b - a)) / STEP)))
        for k in range(1, n + 1):
            out.append(a + (b - a) * k / n)
    return np.array(out)


def dp(pts, tol):
    if len(pts) < 3:
        return pts
    a, b = pts[0], pts[-1]
    ab = b - a
    n = np.hypot(*ab)
    rel = pts - a
    d = np.abs(rel[:, 0] * ab[1] - rel[:, 1] * ab[0]) / n if n > 1e-9 else np.hypot(rel[:, 0], rel[:, 1])
    i = int(np.argmax(d))
    if d[i] <= tol:
        return np.array([a, b])
    return np.vstack([dp(pts[: i + 1], tol)[:-1], dp(pts[i:], tol)])


def smooth(chain):
    pts = np.array(chain, dtype=np.float64)
    closed = len(chain) > 3 and chain[0] == chain[-1] and not pinned(chain[0])
    q = resample(pts)
    orig = q.copy()
    for _ in range(PASSES):
        s = q.copy()
        if closed:
            body = q[:-1]
            body = 0.25 * np.roll(body, 1, 0) + 0.5 * body + 0.25 * np.roll(body, -1, 0)
            s = np.vstack([body, body[:1]])
        else:
            s[1:-1] = 0.25 * q[:-2] + 0.5 * q[1:-1] + 0.25 * q[2:]
        d = s - orig
        ln = np.hypot(d[:, 0], d[:, 1])[:, None]
        q = orig + d * np.minimum(1.0, MAX_MOVE / np.maximum(ln, 1e-9))
    if closed:
        h = len(q) // 2
        res = np.vstack([dp(q[: h + 1], TOL)[:-1], dp(q[h:], TOL)])
        if len(res) < 5:
            return pts
    else:
        res = dp(q, TOL)
    return np.round(res, 2)


smoothed = [smooth(c) for c in arcs]
raw = [False] * len(arcs)   # trechos que voltaram ao tracado original


def build(pid):
    r = rings[pid]
    n = len(r)
    segs = [arc_of[(r[i], r[(i + 1) % n])] for i in range(n)]
    # comeca onde muda de trecho
    start = next((i for i in range(n) if segs[i][0] != segs[i - 1][0]), None)
    edges = provs[pid]["edges"]
    if start is None:   # anel inteiro e um unico trecho
        i, _, sense = segs[0]
        a = np.array(arcs[i], float) if raw[i] else smoothed[i]
        if sense < 0:
            a = a[::-1]
        return a[:-1], [edges[0]] * (len(a) - 1), {i}
    pts, out_edges, used = [], [], set()
    k = 0
    while k < n:
        j = (start + k) % n
        i, _, sense = segs[j]
        a = np.array(arcs[i], float) if raw[i] else smoothed[i]
        if sense < 0:
            a = a[::-1]
        pts.extend(a[:-1])
        out_edges.extend([edges[j]] * (len(a) - 1))
        used.add(i)
        k += len(arcs[i]) - 1
    return np.array(pts), out_edges, used


def crosses(p):
    """True se o anel se auto-intercepta (a triangulacao no Godot falharia)."""
    n = len(p)
    a = p
    d = np.roll(p, -1, 0) - p
    for i in range(n - 2):
        js = np.arange(i + 2, n if i else n - 1)
        if not len(js):
            continue
        e = d[js]
        w0 = a[js] - a[i]
        den = d[i, 0] * e[:, 1] - d[i, 1] * e[:, 0]
        ok = np.abs(den) > 1e-12
        t = np.where(ok, (w0[:, 0] * e[:, 1] - w0[:, 1] * e[:, 0]) / np.where(ok, den, 1), -1)
        u = np.where(ok, (w0[:, 0] * d[i, 1] - w0[:, 1] * d[i, 0]) / np.where(ok, den, 1), -1)
        if np.any((t > 1e-7) & (t < 1 - 1e-7) & (u > 1e-7) & (u < 1 - 1e-7)):
            return True
    return False


for attempt in range(8):
    built = [build(i) for i in range(len(provs))]
    bad = [i for i, (p, _, _) in enumerate(built)
           if len(p) < 3 or (crosses(p) and not crosses(np.array(rings[i], float)))]
    changed = False
    for i in bad:
        for a in built[i][2]:
            changed |= not raw[a]
            raw[a] = True
    print("passada", attempt, "provincias com cruzamento:", len(bad))
    if not changed:
        break

out = []
for p, e, _ in built:
    out.append({"p": [round(float(v), 2) for v in p.ravel()], "e": e})
    assert len(p) == len(e)
with open(os.path.join(ROOT, "data", "map_shapes.json"), "w", encoding="utf-8") as f:
    json.dump(out, f, separators=(",", ":"))
print("trechos", len(arcs), "mantidos originais", sum(raw), "vertices", sum(len(o["e"]) for o in out))
