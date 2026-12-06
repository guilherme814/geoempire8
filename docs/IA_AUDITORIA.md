# IA estratégica — IA-0: auditoria do código atual (v0.67.0)

Base: PDF "Inteligência Artificial Estratégica e Sistema de Conflitos" (5/12/2026). Esta etapa **não altera regras**; só inventaria o que existe, onde difere do PDF e o que precisa de decisão antes de IA-1/IA-2. Inventário travado por testes (`_ia_inventario` em `tools/acceptance_test.gd`).

## 1. O que já existe

| Área do PDF | Onde está hoje | Observação |
|---|---|---|
| Orquestração (AIController) | `GameState._advance_ai` (`game_state.gd`) | Cada país vivo e não humano planeja 1x a cada 30 dias (`id % 30 == tick % 30`); guerra/exércitos a cada 5 dias. Já é espalhado em fatias para não travar o celular. |
| Percepção (AIPerception) | `AiBrain.own_power`, `perceived_power`, `_visible_power`, `neighbors`, `hegemon` | Só leitura. A força do rival é estimada com ruído determinístico (hash de ids + semestre), ou seja, **já há informação incompleta**. |
| Estratégia / objetivos | `AiBrain.GOALS` (10 objetivos), `evaluate` | Reconquista, unificação, reivindicação, intervenção, rivalidade, estreitos, contenção, oportunismo, recursos, expansão. Cada um tem `need` (razão de força exigida) e `tension` (opinião máxima). |
| Personalidade | `data/ai_profiles.json` (29 países) + `AiBrain.profile_of`, `AiWar.PERSONALITIES` | Ambição, ousadia, pesos por objetivo, rivais, reivindicações, protegidos, flag `balance`; doutrina militar à parte. Países sem perfil recebem valores derivados do id. |
| Escalada gradual | `AiBrain.plan` → estágios `none/defend/prepare/pressure/war`; `GameState.pressure_escalate` (protesto → ultimato → prazo esgotado, degrau mínimo de 45 dias) | Contra humano a IA só ataca com nível de pressão ≥ 2 (`PRESSURE_WAR_LEVEL`). |
| Decisão de guerra | `AiBrain.plan` + `GameState._ai_declare_war` | Condições: sem guerra em curso, após 360 dias, não vassalo, `can_declare_war`, tesouro ≥ 6 meses de despesa, estabilidade ≥ 35, ≥ 3 regimentos, razão de força ≥ `need`. Depois sorteio `rng` (1 em 12, ou 1 em 4 se motivo ≥ 30). |
| Elegibilidade do motor | `can_declare_war` (trégua, tratado de não agressão, aliança, vassalagem), `has_cb`/`can_justify` (casus belli), infâmia ao declarar sem CB | O jogador paga `JUSTIFY_COST`; a IA **não fabrica casus belli** (declara sem CB e paga infâmia). |
| Diplomacia da IA | `AiBrain.court_allies` (aliança), `apply_pressure`, `_ai_treaties` (acordo comercial / não agressão), `_ai_spy`, `AiDiplomacy.rally`/`ally_joins`/`coalition_joins` (terceiros) | Terceiros entram por decisão própria (personalidade, opinião, motivo). |
| Paz | `AiDiplomacy.weariness/accepts/review` (cansaço de guerra), `GameState._ai_peace` (IA x IA, após 120 dias, 50% por mês) | Termos: branca, indenização, vassalagem, anexação. |
| IA militar | `AiTheater`, `AiWar` (doutrinas, teatros, retirada, concentração) | Documentada em `docs/GEAI.md`. |
| Economia da IA | `AiEconomy` (impostos, ordem de construção), `_ai_invest/_ai_recruit/_ai_finance` | Sem custo de oportunidade de guerra. |
| Memória | **não existe** | Só estados correntes: relações, alianças, tratados, trégua, `cb`, `pressure`. |
| Instrumentação | **não existe** para a IA | `Events.trace` existe (usado em UI/boot), mas nenhuma decisão da IA gera registro. |

## 2. Divergências em relação ao PDF

1. **Paz inicial.** O PDF diz que todos começam em paz. Hoje `data/history_1836.json` define `_start_wars` com **3 guerras** (MEX×TEX, FRA×ABD, RUS×CAU), aplicadas por `_apply_start_wars`; existe teste de aceitação que exige essas guerras. Decisão necessária: remover as guerras iniciais (e ajustar o teste) ou manter como exceção histórica declarada.
2. **IA escreve direto no estado.** O PDF (seção 2) exige comandos. Pontos encontrados (travados por teste):
   - `ai_brain.gd`: `relations[...]` em 3 lugares (deriva do equilíbrio de poder, pressão, cortejo) e `alliances.append` (1);
   - `ai_diplomacy.gd`: `wars.append` e `relations[...]` ao entrar na guerra (`_join`);
   - `game_state._ai_declare_war` chama `_start_war` direto, sem passar por `Cmd.declare_war`/`apply_command`;
   - `_ai_treaties` já usa `apply_command` (correto, mas sem `submit_command`).
   Hoje isso é **determinístico** (todos os pares executam a mesma IA com o mesmo estado e o mesmo rng do motor), então não quebra o multiplayer. É uma divergência de arquitetura, não um bug.
3. **Sem justificativa observável pelo jogador** além do aviso de pressão e do rótulo do objetivo (`goal_label`). Não há registro consultável.
4. **Sem memória estratégica** (guerras recentes, tratados rompidos, recusas). Só o cooldown de oferta de paz (`peace_cd`) e a trégua pós-paz (360 dias) evitam repetição.
5. **Sem alternativa pacífica explícita:** "exigir concessão" não existe como ação do motor; a pressão só escala até a guerra ou relaxa (`_pressure_relax`). Não há comando de concessão/recuo.
6. **Alianças com humanos:** `PROPOSE_ALLIANCE` recusa jogadores (motor); a IA corteja só países IA.
7. **Custo de oportunidade:** a guerra não compete com outros objetivos econômicos.

## 3. Determinismo (PDF §12)

- Ordem de países por id; chaves de dicionário ordenadas (`keys.sort()`) nos pontos de decisão — conforme.
- Sem relógio local. Ruído por hash determinístico; sorteios usam `rng` do motor (estado serializado e hasheado).
- A decisão de guerra depende de `rng.randi_range` (ordem de chamada importa): qualquer nova chamada ao rng na IA muda a sequência global; IA-1 deve usar hash determinístico (como `_noise`) em vez de rng novo.

## 4. Plano proposto a partir daqui (sem implementar ainda)

1. **IA-1 (ciclo + rastreio):** `AiTrace` somente leitura que registra, por decisão, país, objetivo, fatores (razão, motivo, `need`, reservas, estabilidade), alternativa escolhida e comando; buffer curto em memória (não vai para save/hash), com tela de depuração. Zero mudança de regra.
2. **IA-2 (diplomacia ativa):** ações pacíficas pelo motor existente (melhorar relações, tratados, alianças) escolhidas por utilidade, com recuo da crise.
3. **Comando de declaração:** trocar a chamada direta `_start_war` da IA por `Game.apply_command(Cmd.declare_war(...))` mantendo o mesmo efeito (precisa de decisão: hoje o comando exige regras de CB/infâmia equivalentes).
4. **Só depois:** IA-3 (decisão de guerra com justificativa), IA-4, IA-5, IA-6.

## 5. Decisões que dependem de você

- **A.** Guerras iniciais de 1836: manter as 3 (exceção histórica) ou começar com todos em paz?
- **B.** Autorizar a migração das escritas diretas da IA (relações/alianças/entrada de aliados) para comandos? Muda código do motor, mas não o comportamento.
- **C.** Permitir memória estratégica persistente (campo novo no save e no hash) em IA-5?

Limite honesto: esta auditoria é leitura de código e testes de inventário; não mede se a IA é boa. Isso só aparece em simulações longas (IA-6) e no aparelho.
