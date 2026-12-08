# Multijogador — central de partidas

Decisão de arquitetura: **descoberta de salas e transporte de rede são camadas separadas**.
O diretório (local ou global) só ENCONTRA a sala; o ENet (ou relay) estabelece a conexão; o lockstep
determinístico continua controlando a simulação. Nada aqui altera Game, comandos, hash ou regras.

## Estado por fase
| Fase | Conteúdo | Estado (v0.78.0) |
|---|---|---|
| 0 | Auditoria; Godot 4.7.2 | feita (CI passa; hash idêntico à 4.3) |
| 1 | Diagnóstico "Can't create", validação de IP/porta, timeout de conexão, mensagens, senha (protocolo 3) | feita no código; **não testada em aparelho** |
| 2 | Descoberta UDP na rede local (anúncio, lista, expiração, entrada em um toque) | feita no código; **não testada em aparelho** |
| 3 | Diretório global de salas (Cloudflare Workers) | pendente: precisa da conta Cloudflare |
| 4 | Relay WebSocket seguro (`relay_peer.gd`, MultiplayerPeerExtension) e, opcional, STUN | pendente |
| 5 | Testes reais (2 aparelhos, redes diferentes, dados móveis, NAT) | pendente |

## Arquivos
- `scripts/net/net_rules.gd` — regras puras (endereço, erros em português, senha, limites).
- `scripts/net/lan_proto.gd` — formato e validação do anúncio UDP (só localização, nunca autenticação).
- `scripts/net/room_list.gd` — lista de salas: expiração (7 s), deduplicação, defesa contra anúncio falsificado (id preso ao primeiro IP), limites (64 salas, 4 por IP).
- `scripts/net/lan_discovery.gd` — sockets UDP (porta 47778): anuncia a cada 2 s e escuta; só vive com a tela/sala aberta.
- `scripts/net/p2p_network.gd` — transporte ENet (host, join, senha, vagas, timeout de 10 s, bind IPv4 alternativo).
- `scripts/ui/main_menu.gd` — central: partidas na rede local, criar partida, conexão direta.

## Sobre o "Can't create"
Vem de `ERR_CANT_CREATE` ao criar o servidor/cliente ENet. Causas prováveis: porta em uso/bloqueada; vínculo
dual-stack IPv4/IPv6 falhando em alguns aparelhos. O jogo agora tenta de novo só com IPv4 (`0.0.0.0`) e registra
no log (categoria `rede`) o código de erro, a porta e o sistema. **A causa real no aparelho ainda não foi confirmada**.

## Segurança (limites honestos)
- A senha de sala é **proteção casual**: vai como hash SHA-256 no hello, mas o ENet atual não é criptografado,
  então quem escuta a rede consegue repetir o hash. Não é autenticação forte.
- O anúncio UDP pode ser falsificado; por isso ele só localiza. Versão, senha, vaga e país são validados pelo host na conexão.
- Wi-Fi com isolamento de clientes e alguns aparelhos com economia de energia podem bloquear broadcast.
  O jogo usa broadcast (255.255.255.255 e /24 das interfaces privadas); multicast exigiria uma trava Java que o Godot não fornece.

## Mudança de protocolo
`PROTOCOL_VERSION` 2 → 3: `_rpc_hello(version, name, pass_hash)`. Versões antigas e novas não se conectam (a mensagem de incompatibilidade aparece).
