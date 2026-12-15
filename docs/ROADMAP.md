# GeoEmpire 8 — Roadmap e guia do projeto

Branch de trabalho: `v0.12-base-historica` (não fazer merge na `main` antes da aceitação).
Motor: Godot 4.3, GDScript, GL Compatibility. Alvo: Android.

## Trilha A — Base (fases 1 a 6, concluídas)

| # | Fase | Estado |
|---|------|--------|
| 1 | Desempenho (mês fatiado, cache, throttle de UI) | feita (v0.13.x) |
| 2 | Mundo e IA (pressão, finanças e espionagem da IA, infâmia, vitória/derrota) | feita (v0.14.0) |
| 3 | Economia de mercado (métodos de produção das fábricas) | feita (v0.15.0) |
| 4 | Política interna (correntes ligadas às leis) | feita (v0.16.0) |
| 5 | Governo (orçamento por ministérios, decretos) | feita (v0.17.0) |
| 6 | Diplomacia (casus belli, tratados) | feita (v0.18.0), falta validar no aparelho |

Fases antigas 7 a 12 (guerra, tecnologia e cultura, eventos e história, interface, online, polimento) ficam em pausa até a Trilha B terminar.

## Trilha B — Economia e política (25 etapas, foco atual)

Economia
| # | Etapa | Estado |
|---|-------|--------|
| B1 | Pops reais: população por profissão em cada província | feita no código (v0.19.0) |
| B2 | Salários e padrão de vida por pop | feita no código (v0.20.0), só leitura |
| B3 | Necessidades e consumo: cestas de bens por classe | feita no código (v0.21.0) |
| B4 | Mercados: oferta, demanda e preço por mercado regional | feita no código (v0.22.0): alimento regional e fome; preço regional fica para B11 |
| B5 | Cadeias produtivas ampliadas: novos bens e edifícios | feita no código (v0.23.0): papel e máquinas |
| B6 | Métodos de produção para fazendas, minas e fábricas, por tecnologia | feita no código (v0.24.0) |
| B7 | Propriedade: capitalistas privados x Estado, dividendos, investimento privado | feita no código (v0.25.0); nacionalização fica para B23 |
| B8 | Comércio exterior: rotas, tarifas, balança comercial | feita no código (v0.26.0) |
| B9 | Moeda, inflação, juros e dívida pública | feita no código (v0.27.0) |
| B10 | Impostos detalhados por classe, consumo e tarifa; evasão | feita no código (v0.31.0) |
| B11 | Infraestrutura e transporte entre mercados; comboios marítimos | feita no código (v0.32.0) |
| B12 | Ciclos econômicos: expansão, recessão, crises | feita no código (v0.33.0): risco, pânico; ranking e gráficos |
| B13 | Desigualdade e bem-estar: pobreza, natalidade e mortalidade | feita no código (v0.46.0): miséria, demografia, assistência, ligação com agitação |

Política
| # | Etapa | Estado |
|---|-------|--------|
| B14 | Partidos por corrente, programas e filiação por classe | feita no código (v0.34.0): partidos por corrente |
| B15 | Eleições e parlamento: cadeiras, coalizão, aprovação | feita no código (v0.34.0): eleições a cada 4 anos, 100 cadeiras |
| B16 | Grupos de interesse: industriais, latifundiários, sindicatos, militares, Igreja | feita no código (v0.35.0) |
| B17 | Leis ampliadas e votação das leis no parlamento | feita no código (v0.36.0): votação em 3 fases; leis novas ficam para depois |
| B18 | Movimentos: sindicatos, greves, protestos | feita no código (v0.37.0): radicalização, agitação por província, rebeldes e relógio; efeitos no mapa |
| B19 | Golpes, revoluções e guerras civis; mudança de regime | B19 inteira feita no código: B19a golpe/revolução (v0.39.0), B19b secessão (v0.40.0), B19c guerra civil (v0.41.0) |
| B20 | Reformas, concessões e repressão: crise de legitimidade | feita no código (v0.42.0): concessões, repressão, estado de sítio, aparato de segurança |
| B21 | Burocracia: capacidade do Estado e corrupção | feita no código (v0.43.0): administração, corrupção, vazamento de arrecadação |
| B22 | Cultura, religião e minorias; propaganda | feita no código (v0.44.0): culturas, religiões, minorias, assimilação/conversão, modos de mapa |
| B23 | Política econômica avançada: planejamento, subsídios, monopólios, nacionalização | feita no código (v0.45.0): plano quinquenal, subsídios, estatização, monopólio estatal |
| B24 | IA econômica e política reagindo a crises | feita no código (v0.47.0): concessão, sítio, repressão, segurança, assistência, anticorrupção, plano e subsídio pela IA |

Fechamento
| # | Etapa | Estado |
|---|-------|--------|
| B25 | Balanceamento, painéis finais de economia e política, auditorias | feita no código (v0.49.0): painel político e alertas na auditoria, demografia e crescimento do PIB calibrados (~2x em 10 anos)
| B26a | Setor de obras: fila, capacidade, canteiro de obras | feita no código (v0.50.0) |
| B26b | Estruturas novas: vidraçaria, química, bairro operário, prefeitura, estação | feita no código (v0.50.0) |
| B26c | Gráficos: edifícios no mapa, cartão de província ilustrado, painel de obras | feita no código (v0.51.0): mapa, cena da província, guindaste de obras; não visto em aparelho |
| B27 | Gráficos em 11 fases (F1–F11): edifícios, cena, cidades, ferrovias, navios, exércitos, terreno, painel, clima, gráficos, IA de ferrovias | feita no código (v0.52.0); não visto em aparelho |

## Trilha C — Nova HUD (referência visual enviada em 20/11/2026)

Identidade: interface estratégica premium, painéis modulares, cores vivas, leve para celular (sem transparência pesada nem animação constante). Mantém todos os sistemas existentes.
Layout de referência: topo com indicadores nacionais e velocidade; esquerda com ficha do país; centro com o mapa; direita com eventos e província selecionada; parte inferior com Governo, Economia, Sociedade, Diplomacia, Militar, Pesquisa, Leis e Estatísticas.
Não serão usados retratos, bandeiras reais nem imagens do mockup; todo o visual será desenhado no próprio jogo.

| # | Etapa | Estado |
|---|-------|--------|
| C1 | Tema visual: paleta, molduras e bandeira ondulando | feita no código (v0.28.0), falta ver no aparelho |
| C1b | Gráfico do mapa-múndi: oceano, costas, fronteiras, cores | feita no código (v0.29.0), falta ver no aparelho |
| C8a | Desempenho: resolução 720p, IA diária, suprimentos | feita no código (v0.30.0), falta medir no aparelho |
| C2 | Barra superior com indicadores e controle de velocidade | feita no código (v0.53.0): miséria, obras, alertas de agitação |
| C3 | Ficha do país à esquerda, recolhível | feita parcialmente (v0.53.0): lista de painéis rolável e recolhível + painel Obras |
| C4 | Eventos e província selecionada à direita | pendente |
| C5 | Barra inferior de 8 categorias, cada uma abrindo seu painel | pendente |
| C6 | Painéis Governo, Sociedade e Estatísticas reorganizados | pendente |
| C7 | Adaptação a telas pequenas e modo paisagem | HUD adaptativa feita no código (v0.58.0): densidade da barra, margens seguras, botões por altura; falta validar no aparelho |
| C8 | Passada de desempenho e teste no aparelho | regulador de quadros + medição por camada (v0.54.0); falta validar no aparelho |

Regra de ritmo: uma etapa por vez, com CI verde, changelog e versão; entre etapas o log do aparelho é conferido.

## Regras de arquitetura (não quebrar)

1. **Determinismo.** Todo estado muda só por `Game.apply_command` ou `_simulate_*`. Só inteiros.
2. **Estado novo = salvar + hash.** Qualquer variável de simulação entra em `serialize_state`, `load_state` e `state_hash`. Dados só de apresentação (logs, histórico de gráficos, caches de UI) não entram.
3. **Mês fatiado.** `_simulate_month` e a versão fatiada rodam os mesmos estágios (`STAGE_NAMES`). Um estágio novo precisa dar o mesmo hash nas duas versões (há teste com `month_budget_us=1`).
4. **Comandos** ficam em `scripts/core/commands.gd`, com validação `can_*` em `game_state.gd` (a UI usa o mesmo `can_*`).
5. **Godot headless.** Testes `--script` não compilam scripts que citam autoloads (`Events` etc.); exponha o resultado por retorno em `Game`.
6. Não inferir tipo com `:=` a partir de `Variant`.

## Mapa do código

- `scripts/core/` — simulação (`game_state.gd`, `province.gd`, `country.gd`, `economy_manager.gd`, `ai_*.gd`, `commands.gd`).
- `scripts/ui/` — interface (`hud.gd`, `ui_kit.gd`).
- `scripts/system/` — log, breadcrumb e diagnóstico de queda.
- `data/` — conteúdo em JSON (changelog, eventos).
- `tools/` — `acceptance_test.gd` (regras), `economy_audit.gd` (economia).

## Como testar e lançar

1. `git push` na branch; o GitHub Actions roda smoke, `acceptance_test.gd` e `economy_audit.gd`.
2. `gh workflow run "Build APK (Godot)" --ref v0.12-base-historica` gera o APK em `latest-apk`.
3. O CI não valida o aparelho. A validação real é o log exportado (`GeoEmpire_log_*.txt`).
4. Cada fase: atualizar `data/changelog_fallback.json`, `config/version` em `project.godot` e esta tabela.

## Referências estudadas (só documentação pública)

Victoria 3 (métodos de produção, infâmia), Age of History 3, Geopolitical Simulator. Código proprietário desses jogos não é usado.


Pesquisa de referência (Victoria 3 e história econômica): `docs/ECONOMIA_PESQUISA.md` e `docs/POLITICA_PESQUISA.md`.

## Atualizador (U)
| Etapa | Descrição | Estado |
|---|---|---|
| U1 | Manifesto (versão/build/canal/APK+SHA-256), detecção e erros específicos | feita no código (v0.55.0); falta ver a release real publicada |
| U2 | Aba única de estados + download retomável + SHA-256 + espaço livre | feita no código (v0.56.0); falta testar download real no aparelho |
| U3 | Instalação pelo Android (JavaClassWrapper + MediaStore, permissão, compatibilidade) | feita no código (v0.57.0); NÃO testada no aparelho |
| U4 | Assinatura digital do manifesto (chave privada só no CI) | pendente |

## Guerra e Relações Exteriores (G)
| Fase | Entrega | Estado |
|---|---|---|
| G1 | Central de Guerra + componentes compartilhados (abas, cartões) | feita no código (v0.59.0); falta validar no aparelho |
| G2 | Detalhes dos exércitos (rota, vizinhança, cerco, custo) | feita no código (v0.60.0); comandante/composição não existem no motor |
| G3 | Central de conflitos (lados, tomados, cercos, mapa de guerra) | feita no código (v0.61.0); sem histórico/objetivos (motor não tem) |
| G4 | Redesign das Relações Exteriores (resumo, diretório com filtros, ficha por abas, ações em grupos) | feita no código (v0.62.0); falta validar no aparelho |
| G5 | Dossiês diplomáticos (governo, sociedade, economia, forças, ranking, alianças) | feita no código (v0.63.0); sem histórico de eventos (motor não guarda) |
| G6 | Atlas diplomático no mapa (relações, alianças, tratados, vassalagem, infâmia; guerras = modo Guerra) | feita no código (v0.64.0); falta validar no aparelho |
| G7 | Responsividade e testes no Android | pendente |

## Dados históricos (H) — proposta, ainda não iniciada
Já existem `data/history_1836.json` (35 países + guerras iniciais), `real_economy_1836.json`, `leaders_1836.json`, `briefings_1836.json`, `cultures_1836.json`, `ai_profiles.json`.
| Etapa | Entrega | Estado |
|---|---|---|
| H1 | Auditar a cobertura dos arquivos atuais por país (governo, economia, sociedade, forças, geopolítica) e documentar em `data/history/sources.json` a origem e a licença de cada campo | pendente |
| H2 | Estrutura `data/history/<área>/<TAG>.json` lida por um carregador próprio (sem misturar com `game_state.gd`), servindo só de condição inicial e referência da IA | pendente |
| H3 | Ampliar países e campos (população urbana, dívida, comércio, doutrina militar) a partir de fontes com licença verificada | pendente |
Atenção: fontes como Correlates of War, Maddison, Clio Infra e V-Dem têm condições de uso próprias (inclusive restrição a uso comercial); nenhum arquivo externo entra no jogo sem verificar a licença. A simulação continua livre para divergir da história real.


## Multijogador (M)
Modelo: lockstep determinístico; o host sequencia comandos (ENet por IP:porta). Regras puras e testáveis em `scripts/net/net_rules.gd`; transporte em `scripts/net/p2p_network.gd` (autoload `Net`).
| Etapa | Entrega | Estado |
|---|---|---|
| M1 | Painel Multijogador; humanos deterministas no commit (`net_humans`, comando interno do host); queda vira IA; reconexão por nome; validação/limites no host; commits duplicados descartados; timeout de hello; ping; testes das regras e da repetição de commits | feita no código (v0.66.0); NÃO testada em rede real |
| M2 | Lobby com lista de jogadores/ping na interface, chat, pausa/velocidade por votação | pendente |
| M3 | Teste real LAN/VPN entre dois aparelhos; relato de latência e dessincronização | pendente (precisa do aparelho) |
| M4 | WebRTC/sinalização para atravessar NAT; migração de host | pendente |
Limites conhecidos: só o host muda a velocidade; sem chat; alianças com jogadores não existem no motor; save/continuar online não é suportado.

## G7 — gestos no Android (em andamento)
v0.67.0: `TouchScroll` passou a tratar `InputEventScreenTouch/ScreenDrag` (mouse emulado ignorado, mouse real mantido); lógica em `TouchGesture` (testada). Roteiro de teste no Xiaomi 12 e em tela menor: arrastar começando sobre botão; toque rápido em botão; lista longa; novo toque durante a inércia; gestos nas bordas e entre painel e mapa; pinça com um dedo sobre o painel; retomar o app após minimizar durante um arrasto.

## IA estratégica (IA) — PDF de 5/12/2026
| Etapa | Entrega | Estado |
|---|---|---|
| IA-0 | Auditoria do código atual (`docs/IA_AUDITORIA.md`) + testes de inventário | feita (v0.68.0); aguarda decisões A/B/C |
| IA-1 | Ciclo estratégico com rastreio de decisões (AiTrace, só leitura) | pendente |
| IA-2 | Diplomacia ativa (ações pacíficas, recuo de crise) | pendente |
| IA-3 | Decisão de guerra com justificativa e comando oficial | pendente |
| IA-4 | Campanha militar com propósito | pendente (base: AiTheater/AiWar) |
| IA-5 | Paz e memória (campo novo no save/hash exige aprovação) | pendente |
| IA-6 | Equilíbrio global: simulações longas com várias seeds | pendente |

## Economia — prioridade definida em 06/12/2026 (E)
Ordem: construções → materiais → emprego → especialização regional → auditoria econômica → IA estratégica/econômica → diplomacia autônoma → guerras autônomas.
| Etapa | Entrega | Estado |
|---|---|---|
| E-C1 | Fila de obras com prazo, progresso, cancelamento. Já existia (B26a); v0.69.0 acrescenta meses restantes por obra e restituição de 50% ao cancelar | feita no código (v0.69.0); prazo ainda não depende de tecnologia; materiais são ouro a preço de mercado (sem estoque físico) |
| E-C2a | Estoque físico de materiais de obra por país, entrada pelo excedente (30%), consumo conforme a obra avança, importação com sobretaxa de 60%, bem Tijolos e construção Olaria (só perto de carvão/madeira/sal/ferro) | feita no código (v0.70.0); não validada no aparelho |
| E-C2b | Estoque tira bens do comércio (reserva sai da oferta exportável), sobretaxa de importação por guerra/embargo/cais, construção Armazém de obras | feita no código (v0.71.0); não validada no aparelho |
| E-C2c | Mais cadeias ligadas a recursos (serraria, cimento, equipamentos), só depois da auditoria de E-C4 | pendente |
| E-C3a | Mão de obra local limita o ganho de extração (minas, fazendas, madeireiras, oficinas); mecanização reduz vagas; intensidade de trabalho por recurso | feita no código (v0.72.0); intensidades são estimativas SEM fonte numérica confirmada |
| E-C3a2 | 30% da produção-base depende do preenchimento das vagas | feita (v0.74.0); auditoria de 50 anos: efeito ainda pequeno (<0,4%) |
| E-C3b | Salários: pressão salarial por demanda/oferta de trabalhadores entra na folha, no imposto das fábricas e no investimento privado; atrai participação local | feita no código (v0.75.0); parâmetros são estimativas; auditoria E3 (10/25/50 anos) pendente |
| E-C3c | Migração interna (só depois da auditoria dos salários) | pendente |
| E-C3d | Especialização regional; IA econômica que planeja com salários/migração | pendente |
| E-C4 | Auditoria de 10/25/50 anos e comparação industrial x agrícola | pendente |

### Futuro — construir no mapa estilo Victoria 3 (E-C5)
Hoje a obra é escolhida num painel da província e entra na fila do país. A etapa futura:
1. **Vagas de construção por região** (estado/região com número de vagas por tipo, em vez de nível ilimitado por província).
2. **Colocar no mapa:** modo de mapa "Construir" com lista de tipos, marcação das províncias/regiões válidas (recurso, porto, ferrovia, vaga livre), custo e prazo no cursor, confirmação por toque. Continua sendo só apresentação: a validação é `can_build` e o comando é `build`.
3. **Gestão de empresas/empregos por construção** (nível, empregados, lucro), após E-C3.
Pré-requisitos: E-C2b (materiais integrados ao comércio) e E-C3 (emprego real). Não será iniciado antes da auditoria de E-C4.


## GED — GeoEmpire Economic Diagnostic
Ver `docs/GED.md`. Fase 1 (v0.76.0): módulos A, B (fábrica/salário), D, E e parte de F. Pendentes: C (decisões da IA, junto com IA-1), cópia para Downloads/exportar zip no Android, conservação de estoques e finanças, rastro de outros cálculos. Decisão pendente do usuário: equilíbrio da indústria têxtil (margem pré-salário ~18% < folha 30%).


## Multijogador — central de partidas
Ver `docs/MULTIPLAYER.md`. Fases 1 e 2 feitas no código (v0.78.0), sem teste em aparelho. Fase 3 (diretório global, Cloudflare Workers) aguarda a conta do usuário; Fase 4 (relay) e 5 (testes reais) pendentes. Godot do projeto/CI: 4.7.2.

## Economia — próximos passos (auditoria)
- E1 (v0.78.1): balança comercial = exportações − importações (feito no código, aguarda CI).
- E2 (v0.79.0): trabalho/desemprego unificados em `LaborRules` (feito no código, aguarda CI).
- HEB-1/HEB-2 (v0.79.0): estrutura, catálogo, validador. HEB-3+ exigem séries reais (ver docs/HEB_HISTORICAL_ECONOMY.md).
- Depois: produção industrial limitada por disponibilidade/alocação de insumos; investimento privado financiando obras (sem ciclos de dependência).
- Regra: nada compromete determinismo, salvamentos ou lockstep.

## Desempenho do turno mensal (v0.79.1)
- Log do aparelho (v0.78.0): mês de 4-6 s de espera, ~2 s de CPU de etapas: fatiamento (9 ms por quadro de ~33 ms) multiplica a espera. Agora medidos separadamente: `month_sim` x `month_wait` x `month_frames`.
- Próximo: perfil por etapa (CI `MPROF`) e só então otimizar/ajustar orçamento. Qualquer otimização deve manter o mesmo hash para o mesmo estado e comandos.

## HUD — separação do hud.gd (v0.79.4+)
Regras de aceite (cada extração): sem regra econômica/populacional/diplomática/militar na interface; sinais preservados; ações via `Game.submit_command(Cmd...)`; atualização por `Events`; sem regressão em MapView/MapOverlay/MapCamera/CountrySelect; Net/P2P e lockstep intocados; hash da simulação idêntico antes/depois.
- HUD-1 (v0.79.4): `HudFormat` (cor/texto/ranking) — 3536 → ~3495 linhas.
- Próximas candidatas (uma por vez, com teste): legendas do mapa (`_build_war_legend`/`_build_atlas_legend`), painel de ranking/líderes, cartas de política (`_add_*_card`), economia/finanças, tecnologia.
- Pendente de validação humana: layout retrato/paisagem, toque, rolagem e áreas seguras só se verificam em aparelho.

## Fechamento semestral (v0.80.0)
- Pedido: crescimento do PIB medido a cada 6 meses para achar gargalos, erros repetidos, loops sem crescimento ou déficit sem efeito real; jogo pausado com aviso 'calculando' no canto inferior direito.
- Feito como **análise só de leitura** (`EconSemester`): PIB real em 6 meses, saldo acumulado, `real_deficit` = saldo negativo E tesouro caiu, recorrência vs. semestre anterior. IAs usam histórico em rodízio de 6 meses (saldo aproximado).
- A pausa é a espera já existente do mês pendente (os dias não avançam); agora com aviso e orçamento maior (40 ms/quadro). Online (lockstep) o mês roda inteiro num quadro: sem aviso, sem comando de pausa, sem risco de dessincronia.
- NÃO feito (decisão pendente): fazer o crescimento do PIB virar **regra** semestral na simulação. Isso muda balanço e hash e precisa de avaliação própria com o GED antes.
- Fatiadas: etapa 0 (população/mão de obra) e etapa 10 (paz e ofertas da IA). Restam monolíticas, menores: `m_migr_c`, `m_trade_a/c`, `m_emit`.

## v0.80.2 — Novo Jogo limpo e pausa no menu
- `Game.start_new_campaign()` (offline): zera o estado de execução (turno mensal, comandos, crônica, IA, vitória/derrota) e recarrega o mundo histórico; chamado ao escolher Novo Jogo ou Hospedar no menu principal.
- Trocar de país e Carregar não passam por ele.
- O painel Menu pausa a simulação enquanto aberto (offline).
- Teste `_novo_jogo()`: 1836 de novo, estado limpo, mesmo hash inicial em duas campanhas, save/load.

## v0.80.4 — Desempenho: etapas 2 e 3 do diagnóstico
- Orçamento do mês fatiado: 6 ms/quadro.
- Cache de `estimate_monthly` TESTADO E DESCARTADO: dentro de uma etapa não há repetição (0 acertos); valendo o mês inteiro, só 21% dos cálculos repetiam e 26 de 169 acertos divergiam (etapas 8 e 9 alteram o estado entre chamadas), mudando o hash. Reduzir chamadas exige reestruturar as etapas 8/9.
- `autosave_async()` (worker) no trimestre; saída para segundo plano continua síncrona.
- Painel de economia montado em etapas fora da árvore, com troca atômica.

## v0.80.6 — Etapa 1 do diagnóstico (UI/toque)
- Guarda de 250 ms contra toque do mapa logo após toque na interface; rede de segurança em `Hud.is_over_ui`.
- Versão e novidades dinâmicas (cartão, tela de novidades, splash).

## v0.80.7 — Ajustes pós-log do aparelho (v0.80.6)
- Orçamento do mês 6 ms → 40 ms: log mostrou espera 4648 ms (3,7x a CPU, 111 quadros) com 6 ms; meses de fechamento (40 ms) esperaram ~2,2 s.
- Atualizador: INSTALL_PACKAGE como alternativa; APK copiado vale como resultado manual com o caminho; passos na tela quando falha.

## v0.81.0 — Diplomacia realista (PDF Iniciativa Privada & Diplomacia, pilar II, parte 1)
- Trégua 360 → 1800 dias; vassalagem exige alcance + 2x população; anexação exige alcance. Muda a simulação (hash/GED).
- Pendente do PDF: projeção naval pelo alcance da marinha, escalonar a IA diplomática por dia (já fatiada), exaustão de guerra; fundo privado e pintura de obras.

## v0.82.0 — Pontos diplomáticos e ultimato (PDF IA, Diplomacia, Infâmia e PD)
- A infâmia já existia (INFAMY_*); novo: `Country.dp`, `_dp_step`, custo de guerra da IA, `_ai_ultimatum` (IA contra IA). Jogador não gasta PD ainda (falta UI); ultimato contra jogador segue a escalada de pressão existente.
- Pendente: exaustão como limiar de declaração, alcance naval, IDE/concessões, bloqueio naval, união aduaneira.

## v0.82.1 — Revoltas (PDF Economia, UI, IA e Revoltas, seção 3)
- Guarnição (-12 na agitação-alvo se > 40) e `Province.rebel_cd` (24 meses). Amortecimento e imposto neutro já existiam (sat ±2/mês; (imposto-30)/2).

## v0.82.2 — Investimento privado na fila de obras
- `_private_invest` enfileira obra (7º campo = 1) paga por `private_capital`; `_works_step` usa o capital privado como fonte de pagamento; cancelamento bloqueado.
- Pendente: produção limitada por insumos; Pintura de Obras (UI).

## v0.82.3 — Pintura de Obras
- Modo de pintura no painel Construir (só interface; construção via `Cmd.build` / `submit_command`, regra no `Game.can_build`).
- 'Construir nos melhores': até 5 províncias por líquido previsto do próximo nível.
- Corrige serialização da marca de obra privada (7º campo) e o teste antigo do capital privado.
- Simulação inalterada em relação à v0.82.2.

## v0.82.4 — Fase 1 do plano de refatoração (UI e telemetria)
- Nome em português nos gargalos e no monopólio (`RESOURCE_PT`).
- Telemetria: CPU via /proc/cpuinfo, RAM via /proc/meminfo, memória do GDScript via `Performance.MEMORY_STATIC`.
- Marcador de tropa desvia do rótulo do país (só desenho; o mesmo retângulo vale para o toque).
- Evento: esconde o painel lateral e pausa o relógio (offline), restaura ao resolver.
- Simulação, hash e saves inalterados. Fase 2 (draw calls) pendente: o mapa é desenhado por `_draw`, não por nós por província; precisa de medição por camada antes de mexer.

## v0.82.5 — Navios ambientais e diagnóstico de render
- `ShipTrafficFx`: rotas por `find_sea_path` entre portos (doca/estaleiro) ou pares de mar; zoom >= 1,7, qualidade >= 2; sem estado, sem hash, sem RNG do jogo.
- Log: linha `render` com dc/prim/nós e nós visíveis por camada da cena.
- Das 7 construções do pacote, ja existem: ferrovia, universidade, siderurgica (aco) e estaleiro. Faltam porto comercial, fabrica de fertilizantes e quartel-general: mexem no balanço e precisam de avaliacao no GED.

## v0.82.6 — Repaginação visual, Etapa A (parcial)
- Realce do país selecionado (contorno externo dourado de 2,5 px), só desenho em `map_view`.
- Já existiam no código: rótulos com contorno e LOD por zoom, grade náutica, nomes de oceano, aro costeiro duplo e 9 modos de mapa.
- Pendentes: escurecer o resto do globo, estreitos clicáveis, barra de 5 modos com badges de obra, ícone de pincel na barra inferior, pool de tooltips, pulso de toque.

## v0.82.7 — HUD: centros administrativos (1a fatia)
- Barra lateral agrupada em 7 entradas; submenus para Economia e Governo. Mesmas janelas, mesmos comandos (`submit_command`), nenhuma regra na interface.
- Do PDF da HUD ficam pendentes: janela unica por centro com abas internas, Centro Militar integrado (substituir painel de exercito e lista lateral), top bar enxuta (PIB, saldo, estabilidade, prestigio), pool de tooltips.
- Do PDF do mapa: o jogo nao usa arquivos de fonte (fonte padrao), entao MSDF nao se aplica; relevo (hillshade), batimetria, shader unico, clustering de fichas militares e camadas Z ficam pendentes.

## v0.83.0 — HUD fase 1 (dock de centros, barra superior enxuta)
- Dock inferior A-F; barra lateral escondida (codigo mantido para o estado das janelas).
- Barra superior: PIB (+crescimento), tesouro/saldo, estabilidade e prestigio (posicao no ranking do PIB, calculado 1x/mes). Demais indicadores ficam fora da barra.
- Abas de construcao contextuais (provincia propria selecionada ou pintura ativa).
- Proximas: Centro de Economia em gaveta lateral com abas (fase 2); mapa vivo (fase 3).

## v0.83.1 — HUD fase 2 (Centro de Economia)
- Gaveta lateral esquerda com 8 abas; Orçamento, Mercado e Infra. reaproveitam os painéis antigos; Geral, Produção, Comércio, Trabalho e Invest. são novas, só leitura (relatório de EconomyManager).
- Mercado e Obras redirecionam para abas do centro.
- Pendente: Centros Militar, Governo, Diplomacia e População no mesmo formato.

## v0.83.2 — Mapa vivo (fase 3)
- `ReliefLayer`: normais procedurais (ruido FBM) + shader `blend_mul`, forca 0.30 (0.20 em qualidade media); so nos modos politico e terreno.
- Oceano na paleta do PDF (#5D8299 no centro, ardosia nas bordas); mistura de terreno 16% -> 28% nas cores politicas.
- Nomes de provincia com zoom >= 3,2 (ate 90 por quadro); MSAA 2D 2x so na qualidade Alta.
- Nao feito: hillshade por terreno (relevo e global), faixa interna colorida na fronteira, chokepoints clicaveis novos, fichas de exercito agrupadas.

## v0.83.3 — Correção do mapa e da HUD (PDF "Relatório de Correção")
- Janelas exclusivas: abrir centro, ranking ou menu esconde o cartão da província; tocar no mapa fecha as janelas globais (exceto durante a Pintura de Obras).
- Nomes de província por LOD (zoom >= 2,2): cabem na largura interna ao redor do polo de inacessibilidade (`label`/`lw` em `world.json`, gerados por `tools/data_gen/label_anchors.py`), dividem em duas linhas, reduzem a fonte até 9 px e somem se não couberem; capitais e províncias maiores têm prioridade e não colidem entre si nem com o nome do país.
- Texto de nomes de país e de província desenhado em pixels de tela (`draw_set_transform` com escala 1/zoom).
- Ícone de exército acima do polo, nome abaixo. Fronteira internacional 1,9 -> 2,2 px.
- 65 províncias numeradas (grupos de 2 a 4) renomeadas por ponto cardeal; Texas -> West/Central/East Texas (`tools/data_gen/rename_numbered_provinces.py`). 93 em grupos maiores (Nunavut, Alaska...) seguem numeradas.
- Não encontrados no dataset: "Amstermadamchen", "Berlubsztan"; "Lincolnshire" está correto.
- Não feito: fichas de exército agrupadas por proximidade, hillshade/rios/biomas reais (exigem DEM e hidrografia), nomes curvados, 5 modos de mapa do PDF.

## v0.83.4 — Botão de menu
- O Menu (salvar, carregar, trocar de país) estava só na barra lateral, oculta desde a v0.83.0. Agora há um botão na barra superior, ao lado da data, com estado pressionado sincronizado.

## v0.84.0 — Guia v6.0: boot validado, eventos e revoluções suspensos
- `BootCheck`: inventário de arquivos, schema (ids por posição, dono, vizinhança, travessias, tags, capitais), fallbacks (nomes vazios, âncora de rótulo) e relatório no log, com progresso real na abertura.
- `ENABLE_EVENTS` e `ENABLE_REVOLUTIONS` (constantes em `game_state.gd`, ambas false): cortam a etapa m_events e o `_unrest_step`. Muda o hash e o GED; para reativar, troque para true.
- Nomes de país e de província desaparecem com fade antes de tocar a borda da tela.
- HUD: barra superior e painel de exércitos com MOUSE_FILTER_STOP; aviso "nenhuma província elegível" não repete a cada toque; botões de ícone aparecem com texto no log.
- Não feito do guia: cache de estimativas (testado e descartado na v0.80.5: 21% de reuso, mudava o hash), agrupamento de draw calls, painéis recolhíveis.

## v0.85.0 — Mapa vivo com geografia real
- `tools/data_gen/bake_map_layers.py` gera `assets/map/terrain.png` (relevo, distância à costa, terra) e `data/rivers.json` a partir do Natural Earth (domínio público).
- Camadas novas: `ocean_layer.gd` (shader animado), `relief_layer.gd` (relevo real), `water_layer.gd` (rios/lagos), `border_band.gd`, `country_labels.gd` (nomes curvos) e `front_fx.gd` (frente pulsante). Só desenho: sem mudança em simulação, hash ou save.
- Fotos do mapa e teste de aceitação sem publicar APK: `.github/workflows/map-preview.yml` (push na branch `mapa-vivo`); as fotos vão para a branch `mapa-fotos`.
- Contornos sem serrilhado: `tools/data_gen/smooth_shapes.py` gera `data/map_shapes.json` (usado só para desenho e toque, via `scripts/map/map_shapes.gd`; `Province.poly` continua sendo o da simulação).
- Pendente: medir FPS e memória no aparelho.

## v0.86.0 — Guerra v2 (PDF "Arquitetura Militar Avançada v2")
- `scripts/core/war_rules.gd`: ocupação x soberania (`ctrl`/`occ`/`integ` na província), extração de 35% pelo ocupante, controle que sobe com tropas e cai isolado, libertação, cessão na paz (termo `cede`, `TreatyPanel`), integração.
- Combate: moral, 3 fases, terreno, 5 posturas, 4 traços de comandante, cavalaria/artilharia, cerco/rendição, recuo, penalidade de desembarque. Guerra com objetivo, exaustão e mobilização de reservas.
- IA: frente calculada por quem controla o terreno, bônus para o alvo do aliado, retomada de terra ocupada, escolha de postura, mobilização e proposta de cessão.
- Ferramentas (menu, só offline): sandbox, editor com exportação JSON, raio-X, inspetor de combate, profiler, gravação/replay. `tools/war_sim.gd` simula 3 anos com a IA no CI e acusa anomalias.
- Os campos novos entram no save e no hash do online; saves antigos carregam (moral 100, sem ocupação).
- Não feito / simplificado: tecnologias de guerra novas (espoleta, mecânica de precisão) além das que já existiam; frotas com escolta de desembarque (só a penalidade); pressão de vassalos como termo separado; alerta automático de tempo de CPU; editor não move fronteiras por desenho, só troca dono/reivindicação/forte.
- Pendente: testar no aparelho.

### 0.86.0 — correções do relatório de pendências
- IA não volta duas vezes seguidas para a província anterior (só recuando); `Army.prev`/`osc` no save e no hash.
- Placar de cessão/indenização conta o inimigo como no máximo 35 províncias, +10 segurando o objetivo; vassalar e anexar seguem o placar cheio.
- Simulador: 5 campanhas e alerta quando a IA passa de 80 ms por mês (medido no servidor, não no celular).
- Protocolo online 4: versões antigas não entram na sala.
- Backlog: tecnologias militares, escolta naval, cláusulas de vassalo, edição de fronteiras; testar APK no aparelho.

## v0.87.0 — IA militar e combate tático (PDFs "Evolução da IA Militar" e "Código e Impactos")
- IA: recuo por suprimento com histerese (55%/80%), vantagem mínima 115%, no máximo 2 exércitos por alvo, apoio a batalhas, capital/ferrovia priorizadas, países pensando em dias alternados.
- Combate: largura de frente por terreno, cerco -25% por ciclo, bônus de pinça, fator decisivo.
- Paz entre IAs: custo de anexação sem recálculo O(n²), no máximo 2 tratados por mês; atrito soma exaustão.
- UX: cartão de batalha, "Recuar p/ suprimentos", alerta em lote (MultiMesh), setas por risco, menos detalhe no zoom distante.
- Não seguido do PDF: orçamento de CPU em milissegundos (dessincronizaria o online).
- Próximo: IA diplomática (impasse -> trégua). Testar APK no aparelho.
