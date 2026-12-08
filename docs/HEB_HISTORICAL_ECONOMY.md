# HEB — Historical Economic Baseline (estado)

Baseado no documento HEB v1.0 (Luis). Regra: o HEB dá o **estado inicial**; o EconomyManager calcula a economia corrente; a interface não recalcula.

| Etapa | Estado (v0.79.0) |
|---|---|
| E1 balança comercial | feito (v0.78.1) |
| E2 trabalho/desemprego unificados | feito: `LaborRules` (35% força de trabalho, 20% buscam emprego formal, 60 trabalhadores/vaga, pool 21%). Mesmos valores da simulação (sem mudança de balanço); relatório == simulação |
| HEB-1 inventário | catálogo de 9 fontes (nenhuma importada), dicionário das 28 mercadorias (conversões **pendentes**) |
| HEB-2 normalização | unidades físicas, moedas, bases de preço, métodos de alocação, esquemas, `HebValidator` + testes |
| HEB-3 baseline nacional | **pendente: exige séries reais** (nenhum número histórico novo foi inserido) |
| HEB-4 regionalização | pendente |
| HEB-5 integração ao cenário | pendente (só depois de HEB-3/4) |
| HEB-6 validação longa | parcial (GED + auditorias já existentes) |

## O que ainda precisa de decisão (seção 11 do documento)
Unidade interna por mercadoria e escala monetária; calendário (mensal/anual); fronteiras de 1836; método de alocação nacional→provincial; o que é capacidade instalada vs. observação; versionamento/hash do pacote para multiplayer e saves.

## Limites
Nada de dado histórico foi baixado por mim; as fontes estão só catalogadas. Cobertura real de cada série deve ser verificada antes (ex.: GGDC não cobre todos os países em 1836).
