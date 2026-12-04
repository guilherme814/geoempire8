# Atualizador — contrato U1

- **Manifesto**: `https://github.com/guilherme814/geoempire8/releases/download/latest-apk/manifest.json` (tag fixa `latest-apk`; o CI recria a release, o caminho não muda). Gerado por `tools/make_manifest.py`.
- **Campos**: `schema_version` (1), `game`, `version` (pública), `build` (nº da execução do CI, gravado em `config/build`), `channel` (`stable` na main, `beta` nas demais), `minimum_supported_version`, `published_at`, `title`, `notes`, `release_url`, `apk{filename,size,sha256,url}`, `signature` (reservado, vazio).
- **Cliente**: `UpdateRules.parse_manifest` valida tudo (host github.com/dono/repo, SHA-256 de 64 hex, nome `.apk` seguro, tamanho, canal); `UpdateManager.check_for_update` busca com timeout de 10 s e traduz falhas em códigos (`UpdateRules.ERRORS`).
- **Comparação**: versão maior, ou mesma versão com build maior. Build local = 0.
- **Segurança**: o SHA-256 publicado no mesmo canal do APK detecta corrupção/divergência, não prova o autor. Assinatura do manifesto (chave privada só no CI, pública no app) está planejada (U4).
- **Instalação manual** pela página da release continua como alternativa.

## U2 — download retomável
- `UpdateDownloader` baixa o APK em pedaços de 2 MiB (`Range`) para `user://updates/<arquivo>.apk.part`; ao reabrir, continua do tamanho já gravado. Exige resposta 206 com `Content-Range` coerente; senão, erro `sem_retomada`.
- Ao completar: confere tamanho e SHA-256; divergência descarta o parcial. Só então renomeia para `.apk`. Restos de outras versões são apagados.
- Antes de baixar: confere espaço livre (folga de 10% + 8 MiB; se o sistema não informar, não bloqueia). Até 3 tentativas por pedaço.
- Não verificado ainda: versão do Android e arquitetura (planejado para U3).
