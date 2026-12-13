#!/usr/bin/env python3
"""Gera as camadas geograficas do mapa a partir do Natural Earth (dominio publico).

  assets/map/terrain.png  R = relevo sombreado real (128 = plano), G = distancia ate a costa (no mar),
                          B = mascara de terra (bordas suaves)
  data/rivers.json        rios e lagos reais, ja projetados (so apresentacao, fora do hash/save)

Uso: python3 tools/data_gen/bake_map_layers.py --sr SR_50M.tif --ne <pasta com os .geojson>
"""
import argparse
import json
import os

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi

Image.MAX_IMAGE_PIXELS = None
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")

ap = argparse.ArgumentParser()
ap.add_argument("--sr", required=True)
ap.add_argument("--ne", required=True)
a = ap.parse_args()

world = json.load(open(os.path.join(ROOT, "data", "world.json"), encoding="utf-8"))
MW, MH = world["map_size"]
TEX = 4096.0 / MW            # a textura e mais fina que o mapa (relevo nitido de perto)
W, H = 4096, int(round(MH * TEX))
pj = world["projection"]


def miller(lat):
    return 1.25 * np.log(np.tan(np.pi / 4 + 0.4 * np.radians(lat)))


Y_TOP, Y_BOT = miller(pj["lat_top"]), miller(pj["lat_bot"])
K = W / (2 * np.pi)


def project(lon, lat):
    lat = np.clip(lat, -85, 85)
    return (np.asarray(lon) + 180.0) / 360.0 * MW, (Y_TOP - miller(lat)) * MW / (2 * np.pi)


# --- relevo: reprojeta o raster equiretangular para Miller ---
src = Image.open(a.sr).convert("L")
src = src.resize((src.width * 2 // 3, src.height * 2 // 3), Image.LANCZOS)
s = np.asarray(src, dtype=np.float32)
xs = (np.arange(W) + 0.5) / W * 360.0 - 180.0
ys = (np.arange(H) + 0.5) / K
lats = np.degrees((np.arctan(np.exp((Y_TOP - ys) / 1.25)) - np.pi / 4) / 0.4)
col = (xs + 180.0) / 360.0 * s.shape[1] - 0.5
row = (90.0 - lats) / 180.0 * s.shape[0] - 0.5
rr, cc = np.meshgrid(row, col, indexing="ij")
shade = ndi.map_coordinates(s, [rr, cc], order=1, mode="nearest")

# --- mascara de terra a partir das proprias provincias (bate com o jogo) ---
SS = 2
mask = Image.new("L", (W * SS, H * SS), 0)
d = ImageDraw.Draw(mask)
shapes = os.path.join(ROOT, "data", "map_shapes.json")
rings = ([o["p"] for o in json.load(open(shapes, encoding="utf-8"))] if os.path.exists(shapes)
         else [p["poly"] for p in world["provinces"]])
for pts in rings:
    d.polygon([(pts[i] * TEX * SS, pts[i + 1] * TEX * SS) for i in range(0, len(pts), 2)], fill=255, outline=255)
land = np.asarray(mask.resize((W, H), Image.BOX), dtype=np.float32) / 255.0
solid = land > 0.5

flat = float(np.median(shade[solid]))
relief = np.clip(128.0 + (shade - flat) * 1.9, 0, 255)
relief = ndi.gaussian_filter(relief, 0.7)
relief[~ndi.binary_dilation(solid, iterations=2)] = 128.0
COAST_RANGE = 48.0 * TEX  # px do mundo ate "mar aberto"
dist = np.clip(ndi.distance_transform_edt(~solid) / COAST_RANGE, 0, 1) * 255.0

img = np.dstack([relief, dist, land * 255.0]).round().astype(np.uint8)
Image.fromarray(img, "RGB").save(os.path.join(ROOT, "assets", "map", "terrain.png"), optimize=True)


# --- rios e lagos ---
def dp(pts, tol):
    if len(pts) < 3:
        return pts
    a0, b0 = pts[0], pts[-1]
    ab = b0 - a0
    n = np.hypot(*ab)
    rel = pts - a0
    dd = np.abs(rel[:, 0] * ab[1] - rel[:, 1] * ab[0]) / n if n > 1e-9 else np.hypot(rel[:, 0], rel[:, 1])
    i = int(np.argmax(dd))
    if dd[i] <= tol:
        return np.array([a0, b0])
    return np.vstack([dp(pts[: i + 1], tol)[:-1], dp(pts[i:], tol)])


def proj_line(coords, tol):
    c = np.asarray(coords, dtype=np.float64)
    x, y = project(c[:, 0], c[:, 1])
    pts = dp(np.column_stack([x, y]), tol)
    return [round(float(v), 1) for v in pts.ravel()]


def parts(geom, kind):
    if geom["type"] == kind:
        return [geom["coordinates"]]
    if geom["type"] == "Multi" + kind:
        return geom["coordinates"]
    return []


rivers, lakes = [], []
for f in json.load(open(os.path.join(a.ne, "ne_10m_rivers_lake_centerlines.geojson"), encoding="utf-8"))["features"]:
    pr = f["properties"]
    rank = int(pr.get("scalerank", 9))
    if rank > 7 or f["geometry"] is None or "Canal" in str(pr.get("featurecla", "")):
        continue  # canais (Suez, Panama) nao existiam em 1836
    for line in parts(f["geometry"], "LineString"):
        lats_l = [c[1] for c in line]
        if len(line) < 2 or max(lats_l) > pj["lat_top"] or min(lats_l) < pj["lat_bot"]:
            continue
        p = proj_line(line, 0.45)
        if len(p) >= 4:
            rivers.append({"r": rank, "p": p})

for f in json.load(open(os.path.join(a.ne, "ne_50m_lakes.geojson"), encoding="utf-8"))["features"]:
    pr = f["properties"]
    if f["geometry"] is None or "Reservoir" in str(pr.get("featurecla", "")):
        continue  # represas sao obra do seculo XX
    for poly in parts(f["geometry"], "Polygon"):
        ring = poly[0]
        if max(c[1] for c in ring) > pj["lat_top"] or min(c[1] for c in ring) < pj["lat_bot"]:
            continue
        p = proj_line(ring, 0.5)
        if len(p) >= 8 and p[:2] == p[-2:]:
            p = p[:-2]
        if len(p) < 6:
            continue
        cx = int(np.mean(p[0::2]) * TEX) % W
        cy = min(H - 1, max(0, int(np.mean(p[1::2]) * TEX)))
        if not solid[cy, cx]:
            continue  # ja e mar no mapa do jogo (ex.: Caspio)
        lakes.append({"r": int(pr.get("scalerank", 5)), "p": p})

with open(os.path.join(ROOT, "data", "rivers.json"), "w", encoding="utf-8") as out:
    json.dump({"rivers": rivers, "lakes": lakes}, out, separators=(",", ":"))
print("rios", len(rivers), "lagos", len(lakes), "plano", flat)
