#!/usr/bin/env python3
"""GED: estima o RUIDO DE TRAJETORIA e diz se o efeito da pressão salarial é distinguível dele.
Uso: ged_noise.py PASTA_COM_RUNS [saida.md]
Lê as pastas run_* (manifest.json + economic_summary.json). Cada `offset_dias` é uma perturbação
determinística (passos extras antes de medir) e funciona como "réplica". Para cada offset pareia
modo `on` e `off` (mesmo hash inicial). Efeito = on - off. Teste grosseiro (t de Student, n pequeno):
só indica se o efeito supera a variação entre réplicas; NÃO prova causalidade."""
import json, os, sys, math

KEYS = ["pop", "countries", "ext_out", "fact_n", "fact_levels", "fact_loss_pct", "wage_share_pct", "shortage_pct", "staff_avg", "treasury"]
T95 = {1: 12.71, 2: 4.30, 3: 3.18, 4: 2.78, 5: 2.57, 6: 2.45}

def load(d, f):
    with open(os.path.join(d, f), encoding="utf-8") as fh:
        return json.load(fh)

def main():
    root = sys.argv[1]
    runs = {}
    for d in sorted(os.listdir(root)):
        full = os.path.join(root, d)
        if not (d.startswith("run_") and os.path.isdir(full) and os.path.exists(os.path.join(full, "manifest.json"))):
            continue
        m = load(full, "manifest.json")
        key = (m["condicoes_iniciais"].get("offset_dias", 0), m["modo"])
        runs[key] = (m, {s["ano"]: s["indicadores"] for s in load(full, "economic_summary.json")})
    offsets = sorted({k[0] for k in runs if (k[0], "on") in runs and (k[0], "off") in runs})
    out = ["# GED - ruído de trajetória x efeito da pressão salarial\n"]
    out.append(f"Réplicas pareadas (offset em dias): {offsets}. Efeito = on - off. n = {len(offsets)}.\n")
    hashes = {runs[(o, 'on')][0]["condicoes_iniciais"]["hash_estado"] == runs[(o, 'off')][0]["condicoes_iniciais"]["hash_estado"] for o in offsets}
    if hashes != {True}:
        out.append("**AVISO: algum par tem estado inicial diferente; comparação inválida.**\n")
    if len(offsets) < 3:
        out.append("**Réplicas insuficientes (<3): sem conclusão.**\n")
    years = sorted(set.intersection(*[set(runs[(o, m)][1]) for o in offsets for m in ("on", "off")])) if offsets else []
    for y in [v for v in years if v in (10, 25, max(years or [0]))]:
        out.append(f"\n## Ano {y}\n\n| Indicador | média on | média off | efeito médio | desvio do efeito | variação entre réplicas (on) | leitura |\n|---|---|---|---|---|---|---|")
        for k in KEYS:
            on = [runs[(o, "on")][1][y].get(k, 0) for o in offsets]
            off = [runs[(o, "off")][1][y].get(k, 0) for o in offsets]
            d = [a - b for a, b in zip(on, off)]
            n = len(d)
            mean = sum(d) / n
            sd = math.sqrt(sum((x - mean) ** 2 for x in d) / (n - 1)) if n > 1 else 0.0
            sd_on = math.sqrt(sum((x - sum(on) / n) ** 2 for x in on) / (n - 1)) if n > 1 else 0.0
            if n < 3:
                read = "insuficiente"
            elif sd == 0:
                read = "efeito constante" if mean != 0 else "sem diferença"
            else:
                t = abs(mean) / (sd / math.sqrt(n))
                read = "efeito detectável (indicativo)" if t > T95.get(n - 1, 2.0) else "indistinguível do ruído"
            out.append(f"| {k} | {sum(on)/n:.1f} | {sum(off)/n:.1f} | {mean:+.1f} | {sd:.1f} | {sd_on:.1f} | {read} |")
    out.append("\nLimites: as réplicas são perturbações determinísticas (início deslocado), não sementes aleatórias independentes; n é pequeno. Tratar 'detectável' como indício, não como causa.")
    text = "\n".join(out) + "\n"
    print(text)
    if len(sys.argv) > 2:
        with open(sys.argv[2], "w", encoding="utf-8") as fh:
            fh.write(text)

if __name__ == "__main__":
    main()
