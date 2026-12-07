#!/usr/bin/env python3
"""GED módulo E: compara duas execuções (pastas run_*). Uso: ged_compare.py A B [saida.md]
Avisa quando as condições iniciais diferem (comparação inválida) e lista as diferenças de
configuração declaradas (ex.: pressão salarial ligada/desligada)."""
import json, sys, os

def load(d, f):
    with open(os.path.join(d, f), encoding="utf-8") as fh:
        return json.load(fh)

def main():
    if len(sys.argv) < 3:
        print(__doc__); return 2
    a, b = sys.argv[1], sys.argv[2]
    ma, mb = load(a, "manifest.json"), load(b, "manifest.json")
    out = []
    out.append(f"# Comparação GED\n\nA = {ma['execucao']} (modo {ma['modo']}, v{ma['versao_jogo']})  \nB = {mb['execucao']} (modo {mb['modo']}, v{mb['versao_jogo']})\n")
    ia, ib = ma["condicoes_iniciais"], mb["condicoes_iniciais"]
    valid = ia["hash_estado"] == ib["hash_estado"] and ia["populacao"] == ib["populacao"]
    out.append("## Condições iniciais\n")
    out.append("- hash do estado inicial: %s vs %s -> %s" % (ia["hash_estado"], ib["hash_estado"], "IGUAL" if valid else "DIFERENTE (comparação inválida)"))
    out.append("- anos: %s vs %s, sem jogador: %s vs %s" % (ma["anos"], mb["anos"], ia.get("sem_jogador"), ib.get("sem_jogador")))
    diffs = [(k, ma["configuracao"].get(k), mb["configuracao"].get(k)) for k in sorted(set(ma["configuracao"]) | set(mb["configuracao"])) if ma["configuracao"].get(k) != mb["configuracao"].get(k)]
    out.append("\n## Diferenças de configuração (declaradas)\n")
    out += ["- %s: %s -> %s" % d for d in diffs] or ["- nenhuma"]
    if ma["versao_jogo"] != mb["versao_jogo"]:
        out.append("- versão do jogo: %s -> %s" % (ma["versao_jogo"], mb["versao_jogo"]))
    sa = {s["ano"]: s for s in load(a, "economic_summary.json")}
    sb = {s["ano"]: s for s in load(b, "economic_summary.json")}
    keys = ["pop", "countries", "unemployment_med", "ext_out", "fact_n", "fact_levels", "ext_levels", "wage_avg", "wage_press_pct", "wage_share_pct", "fact_loss_pct", "shortage_pct", "staff_avg", "treasury", "income", "expense"]
    for y in sorted(set(sa) & set(sb)):
        out.append(f"\n## Ano {y}\n\n| Indicador | A | B | B - A | % |\n|---|---|---|---|---|")
        for k in keys:
            va, vb = sa[y]["indicadores"].get(k, 0), sb[y]["indicadores"].get(k, 0)
            pct = f"{(vb - va) * 100 / va:+.1f}%" if va else "-"
            out.append(f"| {k} | {va} | {vb} | {vb - va:+} | {pct} |")
    out.append("\n## Anomalias\n")
    for tag, d in (("A", a), ("B", b)):
        an = load(d, "anomalies.json")
        r = an["resumo"]
        out.append(f"- {tag}: violações matemáticas {r['violacoes_matematicas']}, alertas (parâmetro estimado) {r['alertas_parametro_estimado']}, informativos {r['informativos']}, tempo {r['tempo_total_s']} s")
    text = "\n".join(out) + "\n"
    print(text)
    if len(sys.argv) > 3:
        with open(sys.argv[3], "w", encoding="utf-8") as fh:
            fh.write(text)
    return 0 if valid else 1

if __name__ == "__main__":
    sys.exit(main())
