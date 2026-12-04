#!/usr/bin/env python3
"""Gera o manifesto de atualização (contrato U1) publicado junto do APK. Ver docs/UPDATER.md."""
import argparse, json, datetime, os

ap = argparse.ArgumentParser()
for k in ("version", "build", "channel", "apk", "sha256", "size", "repo", "out"):
    ap.add_argument("--" + k, required=True)
ap.add_argument("--minimum", default="0.0.0")
a = ap.parse_args()

notes = ""
try:
    notes = json.load(open("data/changelog_fallback.json", encoding="utf-8")).get("body", "")
except Exception:
    pass
fname = os.path.basename(a.apk)
m = {
    "schema_version": 1,
    "game": "GeoEmpire 8",
    "version": a.version,
    "build": int(a.build),
    "channel": a.channel,
    "minimum_supported_version": a.minimum,
    "published_at": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "title": "GeoEmpire 8 — v" + a.version,
    "notes": notes[:3900],
    "release_url": "https://github.com/%s/releases/tag/latest-apk" % a.repo,
    "apk": {
        "filename": fname,
        "size": int(a.size),
        "sha256": a.sha256,
        "url": "https://github.com/%s/releases/download/latest-apk/%s" % (a.repo, fname),
    },
    "min_android_sdk": 24,
    "abis": ["arm64-v8a"],
    "signature": "",  # reservado: assinatura digital do manifesto (etapa futura)
}
json.dump(m, open(a.out, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
