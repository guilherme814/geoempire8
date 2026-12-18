# GeoEmpire 8 — Grand Strategy Evolution (0.90.0)

> Documento de engenharia e escopo. Base: branch `mapa-vivo`, versão declarada `0.87.0`, Godot 4.3 / GDScript / GL Compatibility.
> Esta proposta não declara funcionalidades implementadas. Cada item só passa a ser considerado concluído após integração, testes headless, auditoria de save/hash e validação Android.

## Objetivo

Aumentar a profundidade estratégica sem duplicar sistemas já existentes. A base já possui relações, alianças, tratados, justificativas de guerra, vassalagem, ofertas de paz, objetivos estratégicos da IA, logística, posturas, mobilização, tecnologias e mais de trinta tipos de construção. A evolução deve conectar esses sistemas e tornar suas consequências legíveis ao jogador.

## Contratos técnicos inegociáveis

1. Toda mutação de campanha acontece por `Game.submit_command(Cmd...)` e `Game.apply_command()`; a HUD nunca altera estado diretamente.
2. Simulação determinística: sem relógio de parede, aleatoriedade global ou dependência de ordem de dicionário. Use inteiros, ordenação estável de IDs e `Game.rng` apenas nos pontos já sincronizados.
3. Todo novo estado persistente precisa entrar em `serialize_state`, `load_state`, migração de save e `state_hash`.
4. Eventos visuais e notificações são derivados do estado/comandos; não podem decidir resultados de simulação.
5. Manter compatibilidade com o protocolo P2P: comandos novos precisam de validação, serialização e rejeição explícita quando inválidos.
6. Evitar ampliar ainda mais `hud.gd`: painéis novos devem ser componentes isolados e consumir snapshots/read models.
7. Não alterar regras econômicas existentes sem baseline comparativa de 10 anos e justificativa de balanceamento.

## Pacote A — Diplomacia sistêmica

### A1. Tratados com obrigações verificáveis
- Formalizar tratados comerciais, pactos defensivos, não agressão, acesso militar e garantias de independência.
- Cada tratado tem emissor, signatário, cláusulas, data de início, validade, renovação, condições de saída e penalidade por violação.
- Acordos comerciais modificam tarifas/capacidade/fluxo, sem criar dinheiro do nada.
- Pactos defensivos definem gatilhos claros: agressão externa, guerra ofensiva, vassalagem ou quebra de tratado.
- Tratados expiram por tick de simulação e são salvos/hashados.

### A2. Crises e ultimatos
- Crise nasce de reivindicação, incidente de fronteira, bloqueio, disputa de estreito ou proteção de aliado.
- Escalada em fases: incidente → protesto → ultimato → prazo → resolução.
- Resoluções possíveis: concessão, arbitragem, compensação, recuo, sanção ou guerra.
- A IA calcula custo esperado, legitimidade, apoio interno, equilíbrio de poder e risco de coalizão.
- O jogador recebe motivo, prazo e consequências antes de confirmar decisões irreversíveis.

### A3. Influência e dependência
- Esfera de influência é uma relação gradual, não anexação disfarçada.
- Influência resulta de comércio, investimento, tratados, proximidade, prestígio e poder relativo.
- País protegido mantém governo e território, mas pode sofrer pressão diplomática/econômica.
- Contrapesos: resistência local, aproximação com rivais, custo de manutenção e perda de legitimidade.

### A4. Diplomacia legível
- Painel por país com interesses, tratados ativos, confiança, rivalidades, dependência comercial e razões da atitude.
- Histórico diplomático com eventos verificáveis.
- Exibir claramente por que uma proposta foi aceita ou recusada.

## Pacote B — Guerra operacional

### B1. Teatros e frentes
- Agrupar exércitos em teatros com objetivo, prioridade, postura e orçamento de suprimento.
- Frentes calculadas a partir de fronteiras conectadas e objetivos estratégicos.
- Objetivos: defender capital, tomar capital, libertar núcleo, proteger porto, cortar abastecimento e manter corredor.
- Evitar ordens contraditórias entre exércitos; reservar forças para guarnição e defesa.

### B2. Ocupação, resistência e controle
- Diferenciar dono legal, controlador militar e estado de ocupação.
- Ocupação prolongada aumenta custo administrativo e resistência, sobretudo com baixa legitimidade.
- Guarnições reduzem resistência e protegem linhas logísticas, mas consomem efetivo e orçamento.
- Revoltas devem ter causas observáveis: nacionalidade, devastação, repressão, estabilidade e apoio externo.
- Paz transfere apenas territórios válidos segundo pontuação, reivindicações e cláusulas acordadas.

### B3. Economia de guerra
- Mobilização aumenta mão de obra militar e reduz temporariamente trabalhadores civis.
- Guerra eleva demanda por armas, aço, carvão, alimentos, transporte e orçamento.
- Bloqueio naval afeta rotas e preços; não deve bloquear comércio terrestre sem regra explícita.
- Exaustão combina perdas, ocupação, duração, déficit, estabilidade e objetivos não cumpridos.
- Desmobilização gradual evita saltos artificiais de emprego e produção.

### B4. Interface militar
- Painel de teatro: efetivos próprios/inimigos estimados, suprimento, objetivo, perdas e previsão de risco.
- Mostrar a origem das estimativas; preservar névoa de guerra da IA.
- Ordens devem ter confirmação contextual e explicação do custo/risco.

## Pacote C — IA nacional e estratégica

### C1. Planejador nacional comum
- Criar avaliação mensal por país com prioridades ponderadas: sobrevivência, estabilidade, solvência, abastecimento, desenvolvimento, diplomacia e guerra.
- Toda decisão recebe uma razão textual curta e dados que a sustentam.
- Usar horizonte de curto prazo (1–3 meses) e estratégico (1–5 anos) com heurísticas determinísticas.
- Limitar ações por ciclo para evitar picos de CPU.

### C2. Personalidades e memória
- Perfis nacionais alteram pesos e tolerância a risco, sem permitir decisões impossíveis.
- Memória diplomática registra tratados quebrados, guerras recentes, garantias honradas e perdas territoriais.
- Memória é estado persistente e determinístico; não usar aprendizado online não reproduzível.
- Países pequenos priorizam sobrevivência, alianças e garantias; grandes potências avaliam equilíbrio de poder.

### C3. Planejamento militar e econômico integrado
- IA compara custo de guerra com reservas, déficit projetado, produção industrial e capacidade logística.
- Antes de atacar, prepara suprimentos, guarnições, reservas e alianças.
- Em guerra, muda prioridades industriais e fiscais, mas respeita limites de estabilidade.
- Depois da guerra, repara infraestrutura, reduz mobilização e tenta normalizar relações.

### C4. Auditoria de decisões
- Registrar decisão, alternativas rejeitadas, pontuação, restrições e resultado.
- Testes de cenário para detectar passividade extrema, guerras suicidas, spam diplomático e colapso fiscal.
- X-ray de IA deve mostrar dados usados, sem revelar informações que a IA não deveria conhecer durante a partida.

## Pacote D — Construção e desenvolvimento regional

### D1. Especialização territorial
- Especializações: agrícola, extrativa, industrial, comercial, administrativa e militar.
- Potencial depende de recursos, terreno, população, acesso a mercado, infraestrutura e tecnologia.
- Especialização concede sinergias moderadas e custos de oportunidade; não deve tornar uma província universalmente superior.

### D2. Obras e cadeias de infraestrutura
- Fila de obras com duração, mão de obra, materiais e custo financeiro.
- Ferrovias e estações conectam províncias; capacidade limitada e manutenção explícita.
- Portos conectam mercados e abastecimento naval.
- Armazéns/depostos reduzem vulnerabilidade logística e suavizam interrupções.
- Construções avançadas exigem insumos produzidos/importados e tecnologia compatível.
- Cancelamento devolve apenas materiais não consumidos; obras interrompidas preservam progresso conforme regra explícita.

### D3. Cidades e população
- Urbanização cresce com emprego não agrícola, infraestrutura, serviços e migração.
- Habitação, saneamento, hospitais e transporte afetam crescimento, produtividade e padrão de vida.
- Congestionamento e falta de moradia criam custos reais; não adicionar apenas bônus positivos.
- Exibir empregos, salários, acesso a serviços, custo de vida e capacidade de infraestrutura.

### D4. Investimento
- Investimento público compete com orçamento militar e serviços.
- Investimento privado reage a estabilidade, demanda, acesso a insumos, infraestrutura e retorno esperado.
- Evitar duplicar a simulação de fábricas privadas existente; integrar ao modelo atual de empresas/salários.

## Pacote E — Mecânicas complementares de alto valor

1. **Prestígio e legitimidade internacional:** reconhecimento de grandes potências, reputação de tratados, vitórias e mediação.
2. **Conferências e congressos:** resolver crises e guerras com regras de participação, objetivos e garantias.
3. **Revoluções e movimentos nacionais:** separatismo, reformas, autonomia e apoio externo com causas mensuráveis.
4. **Tecnologia de transporte e comunicações:** ferrovias, telégrafo e vapor ampliam integração e logística de forma gradual.
5. **Eventos históricos contextuais:** disparados por condições do mundo, sem obrigar resultados históricos fixos.
6. **Objetivos nacionais configuráveis:** missões opcionais que ajudam novos jogadores sem restringir sandbox.

## Sequência de entrega sugerida

### 0.88.0 — Fundação e integridade
- Auditoria de estado/save/hash/comandos e migração.
- Snapshot de dados para HUD e separação de painéis.
- Baselines determinísticas de economia, IA, diplomacia e guerra.
- Corrigir bugs encontrados antes de ampliar escopo.

### 0.89.0 — Diplomacia e IA
- Tratados com cláusulas, validade e violações.
- Crises/ultimatos com resolução pacífica e escalada.
- Influência regional e dependência.
- Planejador nacional, memória diplomática e explicações.
- Testes de diplomacia entre IAs por 20 anos.

### 0.90.0 — Campanhas e desenvolvimento
- Teatros/frentes, guarnições e resistência à ocupação.
- Economia de guerra e desmobilização.
- Especialização regional, obras conectadas e cidades.
- Integração da IA com indústria, logística e diplomacia.
- Polimento visual, tutorial contextual e telemetria de desempenho.

## Critérios de aceitação

- Zero divergências de hash em simulações determinísticas repetidas.
- Save/load preserva 100% do novo estado e mantém migração de saves anteriores.
- Testes headless para tratados, expiração, violação, crise, ultimato, guerra, ocupação, revolta, obra, cancelamento e migração.
- Simulação sem jogador de 20 anos: nenhum spam infinito de tratados/guerras, nenhum país preso em estado inválido e relatório de falências, estabilidade, guerras e crescimento.
- Comparar baseline econômica antes/depois; nenhuma regressão silenciosa em PIB, preços, emprego, população e orçamento.
- Medir custo por ciclo e manter trabalho incremental dentro do orçamento de simulação existente.
- Build Android e smoke test em retrato/paisagem, toque, rotação, retomada, save/load e atualização.
- Nenhum recurso anunciado como pronto sem teste correspondente e evidência de execução.

## Fora do escopo desta release

- Não substituir o renderer ou migrar de Godot sem evidência de gargalo.
- Não reescrever o sistema econômico que já funciona.
- Não adicionar multiplayer online completo como parte desta entrega.
- Não aumentar o número de unidades/construções sem função sistêmica.
- Não integrar diretamente a branch experimental à `main`; revisão e CI são obrigatórios.

## Regra de release

A versão 0.90.0 só é candidata a lançamento quando os critérios de aceitação estiverem verdes, o APK estiver disponível e a campanha nova e os saves migrados forem validados. Até lá, usar branches de recurso e PRs revisáveis; nunca declarar release concluída apenas porque o código foi enviado.
