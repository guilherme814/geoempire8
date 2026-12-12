#!/usr/bin/env python3
"""Calcula, para cada provincia de data/world.json, o ponto de rotulo (polo de inacessibilidade,
algoritmo "polylabel") e a largura horizontal interna disponivel ao texto nesse ponto.

Grava dois campos novos por provincia: "label": [x, y] e "lw": largura em unidades do mapa.
So dados de apresentacao: a simulacao nao os le (nao entram no hash nem no save).
Uso: python3 tools/data_gen/label_anchors.py data/world.json
"""
import heapq, json, sys
import numpy as np


def seg_dist(px, py, ax, ay, bx, by):
    dx, dy = bx - ax, by - ay
    l2 = dx * dx + dy * dy
    if l2 == 0:
        return np.hypot(px - ax, py - ay)
    t = np.clip(((px - ax) * dx + (py - ay) * dy) / l2, 0.0, 1.0)
    return np.hypot(px - (ax + t * dx), py - (ay + t * dy))


def signed_dist(x, y, pts):
    """Distancia ao contorno, positiva dentro do poligono."""
    n = len(pts)
    inside = False
    best = 1e18
    for i in range(n):
        ax, ay = pts[i]
        bx, by = pts[(i + 1) % n]
        if ((ay > y) != (by > y)) and (x < (bx - ax) * (y - ay) / (by - ay) + ax):
            inside = not inside
        d = seg_dist(x, y, ax, ay, bx, by)
        if d < best:
            best = d
    return best if inside else -best


def polylabel(pts, precision=0.5):
    xs = [p[0] for p in pts]
    ys = [p[1] for p in pts]
    minx, maxx, miny, maxy = min(xs), max(xs), min(ys), max(ys)
    w, h = maxx - minx, maxy - miny
    cell = max(min(w, h), 1.0)
    half = cell / 2.0
    heap = []
    cnt = 0

    def push(cx, cy, hh):
        nonlocal cnt
        d = signed_dist(cx, cy, pts)
        heapq.heappush(heap, (-(d + hh * 1.4142135), cnt, cx, cy, hh, d))
        cnt += 1

    x = minx
    while x < maxx:
        y = miny
        while y < maxy:
            push(x + half, y + half, half)
            y += cell
        x += cell
    # candidato inicial: centroide da caixa
    best = (signed_dist(minx + w / 2, miny + h / 2, pts), minx + w / 2, miny + h / 2)
    while heap:
        _, _, cx, cy, hh, d = heapq.heappop(heap)
        if d > best[0]:
            best = (d, cx, cy)
        if d + hh * 1.4142135 - best[0] <= precision:
            continue
        hh /= 2.0
        for dx in (-hh, hh):
            for dy in (-hh, hh):
                push(cx + dx, cy + dy, hh)
    return best[1], best[2], best[0]


def span_at(pts, x, y):
    """Largura do trecho horizontal dentro do poligono que contem (x, y)."""
    xs = []
    n = len(pts)
    for i in range(n):
        ax, ay = pts[i]
        bx, by = pts[(i + 1) % n]
        if (ay > y) != (by > y):
            xs.append(ax + (y - ay) * (bx - ax) / (by - ay))
    xs.sort()
    for i in range(0, len(xs) - 1, 2):
        if xs[i] <= x <= xs[i + 1]:
            return xs[i + 1] - xs[i]
    return 0.0


def main(path):
    raw = open(path, encoding="utf-8").read()
    world = json.loads(raw)
    sep = (",", ":")
    again = json.dumps(world, separators=sep, ensure_ascii=False)
    if again != raw.strip():
        again = json.dumps(world, separators=sep, ensure_ascii=True)
        ascii_mode = True
        if again != raw.strip():
            sys.exit("formato do arquivo nao reproduzivel; abortando para nao reescrever o dataset")
    else:
        ascii_mode = False
    for p in world["provinces"]:
        flat = p["poly"]
        pts = [(float(flat[i]), float(flat[i + 1])) for i in range(0, len(flat), 2)]
        x, y, r = polylabel(pts)
        lw = span_at(pts, x, y)
        p["label"] = [round(x, 1), round(y, 1)]
        p["lw"] = int(round(max(lw, 2.0 * r)))
    out = json.dumps(world, separators=sep, ensure_ascii=ascii_mode)
    open(path, "w", encoding="utf-8").write(out)
    print("provincias:", len(world["provinces"]))


if __name__ == "__main__":
    main(sys.argv[1])
