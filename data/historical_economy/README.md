# Historical Economic Baseline (HEB)

Camada de dados iniciais da economia (documento HEB v1.0). **Estado: HEB-1 e HEB-2 (estrutura, catalogo, unidades, validador). Nenhuma serie historica nova foi importada.**

- `sources/catalog.json`: fontes catalogadas (nao importadas).
- `normalized/goods_dictionary.json`: todas as mercadorias do jogo; conversoes `pendente`.
- `conversions/`: unidades fisicas, moedas, bases de preco, metodos de alocacao.
- `schema/`: campos obrigatorios e enums lidos pelo validador `HebValidator`.
- Regra: o HEB fornece o ESTADO INICIAL; o EconomyManager calcula a economia corrente. Nao e usado em tempo de tick.
- Evidencia: A observada, B estimativa academica, C regionalizada, D modelada (sempre sinalizada).
