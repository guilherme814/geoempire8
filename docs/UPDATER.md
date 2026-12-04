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

## U3 — instalação pelo Android (sem plugin nativo)
- O preset de exportação pede `REQUEST_INSTALL_PACKAGES` em `permissions/custom_permissions` (a chave `permissions/request_install_packages` não existe na 4.3: o CI mostrou a permissão ausente); o CI confere com `aapt dump permissions` (aviso se faltar).
- `AndroidInstaller` (JavaClassWrapper): confere `canRequestPackageInstalls`, abre `MANAGE_UNKNOWN_APP_SOURCES` se preciso, copia o APK verificado para `Download/GeoEmpire` via MediaStore (API 29+) e abre `ACTION_VIEW` com o `content://` resultante. O Android faz a confirmação e a troca; a versão atual só é substituída se o jogador confirmar.
- Compatibilidade: o manifesto traz `min_android_sdk` (24) e `abis` (`arm64-v8a`); o app compara com o aparelho e esconde a instalação se não servir.
- Riscos conhecidos (não testados): resolução de métodos sobrecarregados do JavaClassWrapper (`ContentValues.put`, `Intent`), leitura de `Build.VERSION.SDK_INT`, comportamento do instalador de cada fabricante. Cada passo vai para o log (tag `atualizacao`). Se falhar de forma persistente, o caminho robusto é um plugin Android nativo (exige build com Gradle).
- Cancelamento pelo jogador não é detectável; a tela só informa que cancelar não muda nada.
