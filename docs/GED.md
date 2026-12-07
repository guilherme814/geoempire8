# GeoEmpire Economic Diagnostic (GED)

Objetivo: poder **investigar a causa** de um fenômeno econômico, não só observar que ele aconteceu.
O GED não substitui o `PerfMonitor` (tempo por etapa); reúne indicadores, rastros de cálculo,
anomalias e comparações numa estrutura comum. Tudo é **somente leitura**: não altera o estado do jogo,
não usa RNG e não depende de autoloads (o jogo é passado como parâmetro).

## Módulos
| Módulo | O que faz | Estado (v0.77.0) |
|---|---|---|
| A. Monitoramento econômico | instantâneo anual do mundo + variações (%, pp, absoluto) | feito (`Ged.world_snapshot`, `Ged.deltas`) |
| B. Rastro de cálculos | abre fábrica e salário: identidade, entradas, regra/versão, modificadores, resultado, fonte do salário | feito para fábricas e salário; outros cálculos pendentes |
| C. Decisões da IA | decisão, condições, alternativas, resultado posterior | **não iniciado** (depende da IA-1/E7; não adiantar) |
| D. Anomalias | violações matemáticas separadas de alertas de parâmetro estimado | feito (conjunto inicial) |
| E. Comparação | `tools/ged_compare.py` compara duas execuções e avisa se as condições iniciais diferem | feito |
| F. Desempenho/integridade | tempo por ano, memória, entidades; identidades contábeis das fábricas | parcial (tempo por etapa mensal e conservação de estoques/finanças pendentes) |

## Classificação
- **critico**: `quebra_de_regra`, `valor_impossivel`, `corrupcao_estado` (sempre **matemáticas**: base `matematica`).
- **alerta**: comportamento suspeito ou desequilíbrio persistente — base **`parametro_estimado`** (não é verdade econômica).
- **informativo**: mudança relevante a acompanhar. **desempenho**: etapas lentas, memória.

## Arquivos de uma execução (`run_AAAAMMDD_<modo>_NNN/`)
`manifest.json` (versão, commit, Godot, condições iniciais com hash, configuração, versões das regras) ·
`yearly.csv` (todos os indicadores por ano) · `economic_summary.json` (checkpoints com variações) ·
`anomalies.json` · `traces.json` (5 piores fábricas e 5 maiores pressões salariais, em 10, 25 e último ano) ·
`perf.csv` · `<run>.zip` ao lado da pasta.
Formatos: JSON para configuração/rastros/anomalias; CSV para séries; (Markdown para comparações).

## Onde grava
- CI: `$GED_OUT` (`ged_out/`, publicado como artefato `ged-diagnostic`).
- Padrão: `user://GeoEmpire/diagnostic`. **Cópia para Downloads no Android ainda não existe** (depende da
  permissão de armazenamento já usada por `GameLog`); é a próxima etapa do GED.

## GED-1.1 / 1.2 / 1.3 (v0.77.0)
- **1.1 Confiabilidade:** cada alerta, informativo e violação aparece no log do CI; teste de aceitação injeta corrupção (população negativa, estoque negativo, dono inconsistente) e confere que os detectores disparam e que o estado é restaurado; coluna "folha por vaga" corrigida (milésimos).
- **1.2 Ruído:** o CI roda 3 réplicas (offsets 0/7/31 dias, perturbação determinística) × {pressão ligada, desligada} por 25 anos; `tools/ged_noise.py` calcula efeito médio, desvio e diz se o efeito é "indistinguível do ruído" ou "detectável (indicativo)". Não prova causalidade; réplicas não são sementes aleatórias independentes e n é pequeno.
- **1.3 Exportação:** botão "Exportar diagnóstico econômico (.zip)" em Opções > logs grava o diagnóstico da partida em `user://GeoEmpire/diagnostic` e copia para `Downloads/GeoEmpire/diagnostic`. **Não validado no Android** (permissão/armazenamento restrito podem impedir a cópia; o status do botão diz onde o .zip ficou).

## Limites conhecidos
- "Outros custos operacionais" **não existem no modelo** (registrado como 0 / `outros_custos_modelados: false`).
- Imposto de referência fixo (10%) nos relatórios de fábrica, igual em todas as medições.
- Não há conservação de estoques/finanças nem rastro de decisões da IA ainda.
