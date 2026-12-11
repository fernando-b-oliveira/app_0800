# PLANO DE BLINDAGEM — MSGÁS Serviço de Campo

> **Status:** EM EXECUÇÃO — **Onda 0 + Onda 1a + Fila Viva + Blindagem de Campo Extremo (`v3.4.0+30`) implementadas** (próximo marco: piloto `G6` e validação `D2`/`D3` para liberar `Onda 1b` `v3.4.1`).
> **Revisão do plano:** v1.3 (02/12/2026) — consolida auditoria Claude + Antigravity + v1.2 + ajustes cirúrgicos finais (`1.5`, `1.9`, `2a.3/D6`) e vincula a especificação, plano executivo e checklist da Onda 0 + Onda 1a (`v3.4.0+30`).
> **Artefatos SDD (Onda 0 + 1a / v3.4.0+30):** [SPEC_v3_4_0_onda0_1a.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/SPEC_v3_4_0_onda0_1a.md) · [PLANO.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/PLANO.md) · [TAREFAS.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/TAREFAS.md)
> **App atual:** 3.4.0+30 · Flutter 3.24.5 / Dart 3.5.4 · compileSdk/targetSdk 34 · build `--no-pub`.
> **Versões-alvo do app:** v3.4.0 → v3.4.1 → v3.5.x → v4.0.0 → v4.1+.
> **Princípio:** não reescrever do zero. O conhecimento do IFS10 (MSG_TEC_AURENA × MSG_FULL, NewMeasurement,
> CreateAndConnectMedia, KeepReturn, StartReturnTravel, classificação Caixa de Válvula × RDS × SPC × Odorização,
> regras 0800, fallbacks de projeção) é o ativo mais caro do projeto: **preservado e encapsulado, nunca reescrito**.

---

## 0. ⛔ REGRA INEGOCIÁVEL — CONTINUIDADE DA OPERAÇÃO EM CAMPO

**Nenhuma entrega pode impedir um técnico de logar, trabalhar offline ou sincronizar — no 4G ou no Wi-Fi.**
Segurança que tira o técnico do ar é falha, não melhoria. Toda tarefa obedece às garantias abaixo; qualquer uma
violada no piloto = **release barrada**.

| # | Garantia | Como é cumprida |
|---|---|---|
| G1 | Login funciona no 4G e no Wi-Fi | TLS estrito só após teste de cadeia em cabo ✅ (02/12), Wi-Fi corporativo e 4G (script na §8). Rede com proxy SSL ⇒ corrigir na rede antes; release não sai |
| G2 | Atualizar o APK não desloga | Sessão migrada para o formato novo; nada apaga `ifs_session_cookies_v1` sem reautenticação bem-sucedida antes |
| G3 | Nada pendente se perde na atualização | Fila, rascunhos, RDS e fotos migrados com backup prévio + conferência de contagem + rollback automático da migração |
| G4 | Offline nunca é bloqueado | Mudanças de rede/TLS só afetam envio; abrir OS, apontar, medir e fotografar seguem 100 % offline |
| G5 | Erro explicado, nunca silencioso | Erro TLS ≠ sem rede: "Rede bloqueando conexão segura — troque para 4G"; registrado no histórico do dispositivo |
| G6 | Implantação em etapas | (1) seu aparelho → (2) piloto 1–2 técnicos, 2–3 dias, 4G + Wi-Fi → (3) todos. Sem piloto aprovado não avança |
| G7 | **Volta segura = forward-fix** | Android **não instala `versionCode` menor sem desinstalar** (e desinstalar apaga `filesDir`). Logo: rollback = recompilar o código anterior com `versionCode` **maior**. Toda mudança de formato mantém **leitura do formato anterior por ≥ 1 versão** e grava o formato antigo em paralelo até o piloto aprovar (ver §5.3) |
| G8 | Uma área de risco por release | Rede **ou** armazenamento **ou** permissões — nunca duas juntas |
| G9 | Sem atrito novo para o técnico | Nada de senha extra, backup manual obrigatório ou bloqueio de print; recursos de segurança visíveis são opt-in configurados pela TI |

---

## 1. Inventário consolidado de falhas

Origem: **C** Claude · **A** Antigravity · **C+A** ambos · **R** revisão cruzada v1.2.

| ID | Sev. | Origem | Falha | Evidência | Onda |
|---|---|---|---|---|---|
| F01 | 🔴 | C | WebView aceita qualquer certificado (`PROCEED`) → MITM captura senha/cookies | `ifs_login_webview.dart:439` | 1b |
| F02 | 🔴 | C+A | Pinning falso: lista vazia ⇒ `badCertificateCallback` aceita toda falha TLS; hash FNV-1a; `_dioHtml` nem valida | `ifs_client.dart:43-60, 519` | 1b |
| F03 | 🔴 | C | `src="user"` confia em CA instalada pelo usuário | `network_security_config.xml:13` | 1b |
| F04 | 🔴 | C+A | SyncEngine: snapshot `fila` sobrescreve jobs novos e o `WoNo` de `atualizarJobsDependentes`; `for (job in ordenados)` roda foto com `woNo = 0` no mesmo ciclo | `sync_engine.dart:165-183`, `app_sync_runner.dart:246-269` | 1a |
| F05 | 🔴 | C+A | Cofre externo em `Documents/` só GZIP, relido e **mesclado** a cada `resumed` ⇒ vazamento + injeção | `MainActivity.kt:155-186, 557`; `cofre_dispositivo_service.dart:675-692`; `main.dart` | 2 |
| F06 | 🔴 | A | Celular é o backend: ~77 `httpIfs`, 15+ projeções, cascatas de fallback; multi-etapa sem retomada | `placas_service.dart`, `os_movel_service.dart` | 3/5 |
| F27 | 🔴 | R | **Job preso em `emExecucao`** se o app morrer durante a chamada (com o pull-next) | desenho 1.4 | 1a |
| F28 | 🔴 | R | **Duplicação pós-crash**: IFS criou a OS, app morreu antes de gravar ⇒ próximo sync cria 2ª OS | `criarOs`, jobs de criação | 1a |
| F29 | 🔴 | R | **Rollback G7 original impossível** sem perder dados (downgrade exige desinstalar) | processo de release | 0 |
| F07 | 🟠 | C | `enfileirar` substitui job em execução ⇒ duplicado/payload trocado | `sync_engine.dart:108-127` | 1a |
| F08 | 🟠 | C | Cripto fail-open (`ENC1` devolve texto puro em exceção; `v0:` Base64 < API 23; chave invalidada ⇒ dados somem calados) | `MainActivity.kt:610-645`, `SecureVaultCrypto.kt` | 2b |
| F09 | 🟠 | C | `MANAGE_EXTERNAL_STORAGE` + `requestLegacyExternalStorage` | `AndroidManifest.xml:12,22` | 2c |
| F10 | 🟠 | C | FileProvider expõe raiz; share aceita qualquer caminho | `file_paths.xml`, `MainActivity.kt:875, 916` | 2c |
| F11 | 🟠 | C | Cookies sem domain/secure/TTL; `_checarSessaoInicial()` roda **antes** do App Lock | `ifs_client.dart:121-139`, `app_shell.dart:165` | 2b |
| F12 | 🟠 | C+A | `validateStatus < 600` + `Map` de retorno ⇒ erro pode virar sucesso | `ifs_client.dart:67` | 1a/4 |
| F13 | 🟠 | A | JSON monolítico (`historico`, `osRascunhos`, `rdsLancamentos`, `placasFilaOffline` c/ base64, `placasLixeira`) regravado inteiro a cada 220 ms. Outbox/filas OS já fatiadas em `filesDir/dados_app/` | `cofre_dispositivo_service.dart:952-1123` | 3 |
| F14 | 🟠 | A | Fotos de Placas em base64 no JSON/memória | `placas_*`, `mapa_camera_widgets.dart` | 2a |
| F15 | 🟠 | C+A | 14 arquivos > 1.000 linhas; `MainActivity.kt` 999 linhas | — | 4 |
| F16 | 🟠 | C+A | DI de fachada: `IfsClient()` 60×, `CofreDispositivoService()` 45×, 281 `setState` | `app_dependencies.dart` | 4 |
| F30 | 🟠 | R | Backup só manual + senha do técnico ⇒ na prática ninguém faz/lembra | desenho 2.3 v1.1 | 2a |
| F31 | 🟠 | R | ForegroundService no Android 14+ exige `foregroundServiceType` + permissão; Android 15 limita `dataSync` (~6 h/24 h) | desenho 3.5 | 3 |
| F17 | 🟡 | C | Retry infinito sem backoff/teto | `sync_engine.dart:213-223` | 2a |
| F18 | 🟡 | A | Sync depende do processo Flutter vivo + WakeLock | `manterSyncBolso` | 3 |
| F19 | 🟡 | A | 401 `Map<String,dynamic>` em 34 arquivos | — | 4 |
| F20 | 🟡 | C+A | Testes sobre fakes; zero teste de concorrência/fluxo | `test/` | 1a→4 |
| F21 | 🟡 | A | Sem telemetria central | — | 5 |
| F22 | 🟡 | C+A | `.jks` + `key.properties` na árvore (ignorados pelo Git do monorepo, nunca versionados) | `android/` | 1a |
| F23 | 🟡 | C | `catch (_: Exception) {}` vazios no Kotlin | `MainActivity.kt`, `SecureVaultCrypto.kt` | 2b |
| F32 | 🟡 | R | `FLAG_SECURE` bloquearia prints que técnicos mandam no Teams | desenho 2.12 v1.1 | 2c |
| F24 | 🟢 | C | `backup/` com 168 cópias antigas (já ignorado pelo Git) | `Flutter/backup/` | 1a |
| F26 | 🟢 | C | Dependências `^` sem auditoria; `minSdk 22` | `pubspec.yaml`, `build.gradle` | 2b/2d |
| ~~F25~~ | — | — | **Falso positivo** (mojibake era leitura ANSI do PowerShell 5.1; `main.dart` está em UTF-8 limpo) | — | — |

---

## 2. Arquitetura-alvo

```
┌───────────────────────────── PRESENTATION ─────────────────────────────┐
│ Screens/Widgets "burros" (≤ 400 linhas) ← Controllers (ChangeNotifier)  │
│ Sem regra de negócio em setState · sem import de core/network           │
└──────────────────────────────────┬─────────────────────────────────────┘
                                   │ UseCases
┌───────────────────────────── DOMAIN ───────────────────────────────────┐
│ Entidades imutáveis tipadas (classes manuais fromJson/toJson, sem codegen)│
│ UseCases: AbrirOs, ApontarHoras, LancarMedidaRds, CriarPlaca, ...        │
│ Regras IFS: classificação, builders de falha por tipo de serviço         │
└──────────────┬─────────────────────────────────────┬───────────────────┘
               │ Repository (interfaces)             │
┌──────────────▼──────────────── DATA ───────────────▼───────────────────┐
│ LocalStore: sqflite + DAOs tipados (ACID)     Remote: OsIfsApi,         │
│  sync_jobs · os_drafts · rds_lancamentos ·    PlacasIfsApi, RdsIfsApi   │
│  placas_offline · historico_eventos ·          └─ IfsTransport (1 Dio,  │
│  media_refs · preferencias · checkpoints          TLS do sistema,       │
│ MediaLocalStore (arquivos, nunca base64)          Result<T,IfsError>,   │
│ Outbox: mutex + pull-next + backoff + DLQ +       lock único de sessão) │
│  recuperação de crash + reconciliação IFS                               │
│ BackupAutomatico (SAF persistente, chave de recuperação TI)             │
└────────────────────────────────────────────────────────────────────────┘
┌───────────────────────────── PLATFORM (Kotlin) ────────────────────────┐
│ MainActivity (só roteia canais) → CameraHelper · BiometricHelper ·      │
│ VaultCrypto (fail-closed) · BackupSafHelper · ShareHelper (allowlist) · │
│ AppIconHelper · PowerHelper · SyncForegroundService (dataSync)          │
└────────────────────────────────────────────────────────────────────────┘
Opcional (Onda 5): App ──HTTPS──▶ BFF corporativo ──▶ IFS10
```

### 2.1 Guardrails automatizados (`arquitetura_seguranca_guard_test.dart`)
| Regra | Verificação |
|---|---|
| ARQ-10 | `presentation/` não importa `core/network` nem `IfsClient` (ratchet: lista de exceções só diminui) |
| ARQ-11 | Nenhum arquivo em `lib/` > teto atual (ratchet: teto baixa a cada release até 800; meta 500) |
| ARQ-12 | Novas chamadas remotas retornam `Result<T, IfsError>` (ratchet sobre contagem de `Map<String, dynamic>` em `data/`) |
| ARQ-13 | Escrita na outbox só via `SyncEngine` com mutex (grep de `salvarJobs` fora dela = falha) |
| ARQ-14 | Todo `SyncJob` de criação tem `idempotencyKey` e estratégia de reconciliação declarada |
| SEC-09 | Proibido `badCertificateCallback`, `ServerTrustAuthResponseAction.PROCEED`, `src="user"`; `onReceivedServerTrustAuthRequest` só com `CANCEL` (substitui SEC-01) |
| SEC-10 | Nada persistido fora de `filesDir`, exceto backup SAF cifrado e `cacheDir/camera_tmp/`; cripto fail-closed |
| SEC-11 | FileProvider/ShareHelper só `filesDir/fotos_os/`, `filesDir/exports/`, `cacheDir/camera_tmp/` (canonicalPath) |
| SEC-12 | Sessão só é restaurada/consultada após App Lock desbloqueado |

---

## 3. Ondas de execução

Cada release: tag Git prefixada no monorepo pai (`flutter-v3.4.0`), `versionCode` sempre crescente,
APK + mapping ProGuard arquivados, tabela `Caso | Esperado | Obtido | Status`, piloto G6.

### 🌊 Onda 0 — Fundação de release (antes de qualquer código) · F29
| Tarefa | Detalhe |
|---|---|
| 0.1 Processo forward-fix | Documentar no README: rollback = branch do código anterior + `versionCode` maior. Script `Executar-Compilar-Flutter.bat` recusa build com `versionCode` ≤ último publicado (lê `releases/ultimo_version_code.txt`) |
| 0.2 Arquivo de releases | `releases/<versao>/` (fora do Git): APK, `mapping.txt`, checksum SHA-256, notas |
| 0.3 Backup da chave | `.jks` + `key.properties` copiados cifrados para 2 locais (pendrive TI + cofre corporativo) **antes** de qualquer movimentação |
| 0.4 Teste de rede | Script da §8 rodado em cabo ✅, Wi-Fi corporativo e 4G; resultado anexado à §9 |
| 0.5 Testes de caracterização | Congelar comportamento atual (payloads IFS de criarOs, fotos, RDS, placas) antes de mexer |

### 🌊 Onda 1a — v3.4.0 · Fila confiável (invisível ao técnico) · F04 F07 F12 F20 F22 F24 F27 F28
| Tarefa | Detalhe | Arquivos |
|---|---|---|
| 1.1 Mutex único | `_SerialLock` (cadeia de Futures) envolvendo **todo** load→modify→save: `enfileirar`, `atualizarJobsDependentes`, `removerPorAlvo`, `reabilitarErrosRegra`, sync | `sync_engine.dart` |
| 1.2 Loop pull-next | Sob lock: lê do disco o **próximo** job elegível (respeitando dependência/prioridade) → marca `emExecucao` + `iniciadoEm` → libera lock → executa rede → readquire lock → relê disco → aplica delta (remove concluído / atualiza tentativas). Resolve snapshot stale e `woNo` no mesmo ciclo | `sync_engine.dart` |
| 1.3 Estado `emExecucao` + sucessor | `enfileirar` com mesma `idempotencyKey` de job em execução cria **sucessor** que só roda após o atual concluir | `sync_job.dart`, `sync_engine.dart` |
| 1.4 Recuperação de crash (F27) | Em `inicializar()`: todo job `emExecucao` volta a `pendente` com flag `possivelmenteEnviado = true` | `sync_engine.dart` |
| 1.5 Reconciliação pós-crash (F28) | Jobs de **criação** (`criarOs`, `rotaMedida`, `rdsAvulso` — e futuro `criarPlaca`) com `possivelmenteEnviado` consultam o IFS antes de reenviar: para OS usa `WorkOrderHandling.svc/WorkOrderSet` **com `$select`** (liberado em `MSG_TEC_AURENA`) e fallback `MaintEngApp`/`ReportInWorkOrderHandling` (**sem `$select`**, `SEC-08`) pela chave natural (`ErrDescr + janela de RegDate + técnico`, com `MchCode` opcional por causa do `0800`); para medições usa `MaintEngApp.svc/EquipmentObjectMeasSet` (tag + parâmetro + data/hora). Encontrou único ⇒ adota o ID e dispara `atualizarJobsDependentes`. Ambíguo (`≥ 2`) ⇒ `erroRegra` ("verificar no IFS antes de reenviar"). Se o GET de reconciliação falhar (`offline`/`tls`/`401`/`403`/`5xx`), **nunca** assume "não existe" (pausa sem duplicar). Proteção equivalente aplicada também à Etapa 1 de `OsOfflineSyncOrchestrator` (`cp.etapaAtual >= 1 && remoteWoNo == null`) | `app_sync_runner.dart`, `os_movel_service.dart`, `os_offline_sync_orchestrator.dart`, `medidas_rds_service.dart` |
| 1.6 `IfsResponse` tipado | `sealed class Result<T>` + `IfsResponse{status, json, ms}` + `IfsError` com `kind` (`offline`, `tls`, `sessionExpired`, `businessRule400`, `server5xx`). Adaptador legado mantém o `Map` para os chamadores atuais; status ≥ 400 nunca vira `ok: true` | `ifs_client.dart`, `ifs_error.dart` |
| 1.7 Lock de sessão/XSRF | Uma renovação em voo (`Completer` compartilhado) | `ifs_client.dart`, `session_keep_alive.dart` |
| 1.8 Keystore fora da árvore | Após 0.3: mover para `%USERPROFILE%\.msgas_keys\`; `storeFile=C:/Users/.../.msgas_keys/msgas_release.jks` (barras normais); build release validado na hora | `android/key.properties` |
| 1.9 Higiene | `.editorconfig` UTF-8; commit atômico do estado `v3.3.1+27` no monorepo `C:\Projetos\.git` + tag `flutter-v3.3.1`; reforçar `*.jks`, `*.keystore`, `**/key.properties` e `**/releases/` no `.gitignore` raiz e só então apagar `backup/` | raiz Flutter, `.gitignore` |
| 1.10 Testes | (a) enfileirar durante sync — 1.000 iterações, zero perda; (b) criarOs → atualizarJobsDependentes → fotoOs com WoNo real no mesmo ciclo; (c) kill simulado em `emExecucao` → volta pendente; (d) reconciliação encontra OS existente → não duplica; (e) status 4xx/5xx nunca `ok`; (f) migração da outbox v3.3.1 → v3.4.0 lê formato antigo | `test/` |

**Compatibilidade G7:** o novo campo `status=emExecucao` é ignorado/tratado como `pendente` por um forward-fix do código 3.3.1.

### 🌊 Onda 1b — v3.4.1 · Rede segura · F01 F02 F03
Pré-requisito: §9 com Wi-Fi corporativo **e** 4G = OK.
| Tarefa | Detalhe | Arquivos |
|---|---|---|
| 1b.1 WebView | `onReceivedServerTrustAuthRequest` → `CANCEL` + tela G5 + `AppLogger` | `ifs_login_webview.dart` |
| 1b.2 Dio | Remover os 2 `badCertificateCallback` e o FNV-1a; trust store do sistema, **sem pinning**; `HandshakeException`/`TlsException` ⇒ `IfsErrorKind.tls` (não `offline`) | `ifs_client.dart` |
| 1b.3 Network config | Remover `src="user"` | `network_security_config.xml` |
| 1b.4 Guarda | SEC-01 → SEC-09 | `arquitetura_seguranca_guard_test.dart` |
| 1b.5 Piloto dirigido | Técnico piloto loga em: Wi-Fi sede, Wi-Fi base operacional, 4G (2 operadoras se possível) | — |

### 🌊 Onda 2 — Dados e superfície Android (fatiada por G8)

**v3.5.0 · 2a — Fila e mídia** · F14 F17 F30
| Tarefa | Detalhe |
|---|---|
| 2a.1 Fotos Placas → arquivo | `MediaLocalStore`; outbox guarda `mediaRef`; migração converte base64 existente em arquivo (com contagem) e mantém o base64 até o piloto aprovar (G7) |
| 2a.2 Retry robusto | Backoff exponencial + jitter (30 s → 30 min), teto 8 ⇒ `mortoAguardandoUsuario` visível na `SyncStatusBar` com botão "tentar de novo" |
| 2a.3 Backup automático SAF | No primeiro uso, técnico escolhe pasta **uma vez** (`ACTION_OPEN_DOCUMENT_TREE` + `takePersistableUriPermission`); backup diário + a cada sync bem-sucedido, rotação de 7 arquivos. Cifra AES-256-GCM sem senha para o técnico (G9) — preferencialmente via **envelope híbrido com chave pública** embutida no APK (RSA/X25519 + AES-GCM), mantendo a **chave privada exclusivamente com a TI** (para uso apenas no restore em aparelho novo), ou chave simétrica rotacionável via `--dart-define`. Restauração: Configurações → Restaurar, com prévia + confirmação |

**v3.5.1 · 2b — Cripto e sessão** · F08 F11 F23 F26(minSdk)
| Tarefa | Detalhe |
|---|---|
| 2b.1 Fail-closed | Falha de cifra ⇒ não grava + erro visível + log; dado continua em memória e tenta de novo |
| 2b.2 minSdk 23 | Antes: levantar modelos/Android da frota (obterInfoDispositivo já coleta). Elimina `v0:` com migração `v0 → v1` |
| 2b.3 Chave invalidada | `KeyPermanentlyInvalidatedException` ⇒ aviso + restauração do backup 2a.3 |
| 2b.4 Sessão | Cookies com domain/path/secure; TTL por **inatividade** 48 h (renovado por keep-alive OK); validar XSRF em `/` e `/main/ifsapplications/` |
| 2b.5 App Lock primeiro (SEC-12) | `_checarSessaoInicial()` só após desbloqueio (`app_shell.dart:165`); com App Lock desligado, comportamento atual |
| 2b.6 Catch vazio | Todo catch Kotlin loga via canal nativo → `AppLogger` |

**v3.5.2 · 2c — Permissões e armazenamento** · F05 F09 F10 F32
Pré-requisito: 2a.3 em produção há ≥ 1 semana (backup automático substitui o espelho).
| Tarefa | Detalhe |
|---|---|
| 2c.1 Migração única do espelho | Na 1ª abertura: se existir `Documents/MSGAS_Servico_Campo/`, importa **uma vez** (com contagem), gera backup 2a.3, e renomeia a pasta para `_migrado_<data>` (não apaga — G7) |
| 2c.2 Fim do merge no `resumed` | Remove `forcarReleituraExterna` e a leitura do externo no ciclo de vida |
| 2c.3 Permissões | Remove `MANAGE_EXTERNAL_STORAGE`, `requestLegacyExternalStorage`, `READ/WRITE_EXTERNAL_STORAGE` |
| 2c.4 Caminhos antes do FileProvider | `photoTempFile` → `cacheDir/camera_tmp/`; Excel → `filesDir/exports/` |
| 2c.5 FileProvider mínimo | `file_paths.xml` só `fotos_os/`, `exports/`, `camera_tmp/`; `ShareHelper` valida canonicalPath |
| 2c.6 Teste de regressão de campo | Câmera OS, câmera Placas, galeria, Excel, Teams, backup/restore |
| 2c.7 FLAG_SECURE | **Desligado por padrão**; opção TI em Configurações. Prints para Teams continuam funcionando (G9) |

**v3.5.3 · 2d — Dependências** · F26
| 2d.1 | Fixar versões exatas; `flutter pub outdated`; atualizar `flutter_inappwebview` só se compatível com Flutter 3.24.5 / compileSdk 34 / acesso a pub.dev+Maven; senão registrar CVEs conhecidas e mitigação (WebView só para domínio IFS — já garantido por SEC-05) |

### 🌊 Onda 3 — v4.0.0 · Persistência transacional · F13 F18 F31 F06(parcial)
| Tarefa | Detalhe |
|---|---|
| 3.1 sqflite + DAOs | Tabelas: `sync_jobs`, `os_drafts`, `rds_lancamentos`, `placas_offline`, `historico_eventos`, `media_refs`, `preferencias`, `checkpoints`; `PRAGMA journal_mode=WAL`; índices `chaveAlvo`/`status`; `user_version` para migrações |
| 3.2 Outbox SQLite | Mutex vira transação; pull-next = `UPDATE ... SET status='emExecucao' WHERE id=(SELECT ...)` atômico |
| 3.3 Migração JSON → SQLite | Backup do JSON, migração com contagem por tabela, rollback automático se divergir. **JSON continua sendo gravado em paralelo (dual-write) durante o piloto** para permitir forward-fix 3.5.x (G7). Desliga dual-write na v4.0.1 |
| 3.4 Histórico com retenção | Paginação; expurgo > 90 dias / > 3.000 eventos |
| 3.5 SyncForegroundService | `foregroundServiceType="dataSync"` + `FOREGROUND_SERVICE` + `FOREGROUND_SERVICE_DATA_SYNC` no manifest; notificação discreta "Sincronizando N pendências" só enquanto fila > 0; encerra ao zerar; respeita limite ~6 h/24 h do Android 15 (para e retoma no próximo abrir/rede); testar Samsung OneUI + Motorola |
| 3.6 Checkpoints multi-etapa | `criarPlacaCompleta` e afins gravam checkpoint por etapa (`mchCodeCriado`, `woNoCriado`, ...); retomada idempotente do passo seguinte; reconciliação 1.5 aplicada a cada etapa de criação. Sem compensação/DELETE (perfil MSG_TEC_AURENA) |

### 🌊 Onda 4 — v4.1+ · Desacoplamento · F12(final) F15 F16 F19 F20
Regra: só estrutura, zero regra nova por PR; testes de caracterização (0.5) verdes antes e depois.
| Tarefa | Detalhe |
|---|---|
| 4.1 DI real | `AppDependencies` como composition root; zerar `IfsClient()`/`CofreDispositivoService()` fora dele (ratchet ARQ-10) |
| 4.2 IfsApi por feature | `OsIfsApi`, `PlacasIfsApi`, `RdsIfsApi` com `Result<T,IfsError>`; fallbacks de projeção encapsulados e documentados; remove adaptador legado `Map` (fecha F12) |
| 4.3 Controllers | Ordem por risco/benefício: `os_movel_card` → `os_rota_card` → `placas_screen` → `medidas_rds_screen` → `app_shell` |
| 4.4 Domínio | `formatar_falha_campo.dart` → builders por tipo de serviço; `estacoes_primordiais` → asset JSON |
| 4.5 Kotlin | `MainActivity` só roteia; helpers da §2 |
| 4.6 Modelos tipados | Classes manuais `fromJson/toJson` nas fronteiras (ARQ-12) |
| 4.7 Testes | Controller + widget de fluxo (OS offline → sync → foto vinculada; placa completa com kill no passo 3); cobertura domínio ≥ 80 % |

### 🌊 Onda 5 — Observabilidade e backend · F06 F21
| Caminho | Quando | Entrega |
|---|---|---|
| 5A BFF corporativo (FastAPI, linha do Portal Mestre) | TI libera servidor acessível do 4G (VPN/APIM) | `/os`, `/placas`, `/medidas`; checkpoints e reconciliação no servidor; correção sem reinstalar APK |
| 5B Direto no IFS10 | Sem servidor | 4.2 + 3.6 + feature flags remotas (JSON assinado com chave pública embutida) |
| Telemetria (ambos) | — | Envio opcional/anonimizado de erros e métricas de sync (endpoint interno ou pasta Teams) → painel no Dashboard CGR |

---

## 4. Cronograma indicativo

| Release | Conteúdo | Esforço dev | Piloto | Total |
|---|---|---|---|---|
| Onda 0 | Fundação | 1 dia | — | 1 dia |
| v3.4.0 | 1a | 3–4 dias | 3 dias | ~1,5 sem |
| v3.4.1 | 1b | 1 dia | 3 dias | ~1 sem |
| v3.5.0–3 | 2a → 2d | 2 + 2 + 2 + 1 dias | 3 dias cada | ~4 sem |
| v4.0.0 | 3 | 5–7 dias | 1 sem | ~2,5 sem |
| v4.1+ | 4 | contínuo, 1 tela por release | 2 dias cada | contínuo |
| Onda 5 | decisão TI | — | — | — |

---

## 5. Riscos e mitigação

### 5.1 Matriz
| Risco | Prob. | Impacto | Mitigação |
|---|---|---|---|
| TLS estrito derrubar login em rede com proxy SSL | Média | Crítico | Onda 0.4 + 1b.5; G5 explica e orienta 4G |
| Troca de CA/fornecedor do certificado em 2027 | Alta | Alto | Sem pinning; trust store do sistema |
| Downgrade apagar dados | Alta se ignorado | Crítico | G7 forward-fix + `versionCode` crescente forçado (0.1) |
| Crash no meio do envio duplicar OS | Média | Alto | 1.4 + 1.5 + 3.6 |
| Migração JSON → SQLite perder dados | Baixa | Crítico | Backup, contagem, rollback, dual-write no piloto |
| Remover espelho externo deixar técnico sem backup | Média | Alto | 2a.3 em produção ≥ 1 semana antes da 2c; migração 2c.1 renomeia, não apaga |
| Chave de recuperação TI vazar | Baixa | Médio | Rotacionável por build; backup só útil com o arquivo físico; cifra autenticada |
| FileProvider quebrar câmera/Excel | Média | Alto | 2c.4 antes de 2c.5 + teste 2c.6 |
| ForegroundService crash/limite Android 14/15 | Média | Médio | Tipo `dataSync` declarado; parar/retomar; testar OneUI |
| `flutter_inappwebview` incompatível | Média | Médio | Checkpoint isolado 2d |
| Refatoração gerar regressão | Média | Alto | Caracterização 0.5; 1 tela por release |
| Keystore perdido | Baixa | Crítico | 0.3 antes de 1.8 |
| `minSdk 23` excluir aparelho da frota | Baixa | Médio | Levantamento 2b.2 antes |

### 5.2 Critério de "parar o piloto"
Qualquer um ⇒ release suspensa e forward-fix: técnico não consegue logar; job some ou duplica; foto sem vínculo; tempo de sync > 2× o anterior; crash > 0 em 3 dias.

### 5.3 Compatibilidade de formato (G7)
| Mudança | Versão anterior consegue ler? | Como |
|---|---|---|
| `emExecucao` na outbox (1a) | Sim | Forward-fix trata como `pendente` |
| Fotos Placas em arquivo (2a.1) | Sim | base64 mantido até aprovação do piloto |
| Fail-closed / `v0→v1` (2b) | Sim | Formato `v1`/`ENC1` já existia |
| Fim do espelho externo (2c) | Sim | Pasta renomeada, não apagada |
| SQLite (3) | Sim | Dual-write do JSON até v4.0.1 |

---

## 6. Fora de escopo
- Reescrever o app ou trocar Flutter; iOS.
- Alterar regras de negócio IFS10 homologadas.
- Certificate pinning.
- Riverpod, drift, freezed ou qualquer codegen (decisão: ChangeNotifier + sqflite + classes manuais).

## 7. Critérios de aceite globais
1. Zero `badCertificateCallback`, `PROCEED`, `src="user"` (SEC-09 verde).
2. Outbox: 1.000 iterações concorrentes sem perda; WoNo real no mesmo ciclo; kill em `emExecucao` recupera; reconciliação não duplica.
3. Nenhum dado fora de `filesDir` exceto backup SAF cifrado e `camera_tmp/`.
4. Toda release: `versionCode` > anterior, APK + mapping arquivados, piloto G6 aprovado.
5. Fim da Onda 4: nenhum arquivo `lib/` > 800 linhas; `IfsClient()` só no composition root.
6. `flutter analyze` sem warnings; testes verdes; validação em aparelho real.
7. Nenhum passo extra imposto ao técnico (G9).

## 8. Script de teste de rede (Onda 0.4)
Rodar no notebook conectado a cada rede (Wi-Fi sede, Wi-Fi base, hotspot 4G):
```powershell
& "C:\Users\usuario\AppData\Local\anaconda3\python.exe" -I -c "import ssl,socket,certifi;h='erp.exemplo.com.br';s=ssl.create_default_context(cafile=certifi.where()).wrap_socket(socket.create_connection((h,48080),timeout=10),server_hostname=h);print('OK',s.version(),dict(x[0] for x in s.getpeercert()['issuer']))"
```
`OK ... DigiCert` = rede limpa. Erro de certificado ou outro emissor = proxy SSL ⇒ tratar antes da v3.4.1.

## 9. Evidências e decisões

| # | Item | Status |
|---|---|---|
| D1 | Cadeia TLS IFS10 (cabo, domínio) | ✅ 02/12/2026 — DigiCert Global Root G2 → RapidSSL TLS RSA CA G1 → `erp.exemplo.com.br`, TLS 1.2, cadeia completa enviada, validada sem AIA. Folha vence 09/06/2027, intermediário 02/11/2027 |
| D2 | Cadeia TLS — Wi-Fi corporativo | ⏳ pendente |
| D3 | Cadeia TLS — 4G | ⏳ pendente |
| D4 | Stack Ondas 3/4 | ✅ Confirmado — `sqflite` + DAOs + `ChangeNotifier` + classes manuais (aprovado para `v4.0+`) |
| D5 | BFF (5A) × direto (5B) | ⏳ depende da TI; Ondas 0–4 valem para ambos |
| D6 | Chave de recuperação do backup (2a.3) sob guarda de quem na TI (preferencialmente chave pública no APK + chave privada só com a TI) | ⏳ definir |
| D7 | **Aprovar Onda 0 + v3.4.0** | ✅ Aprovado e implementado (`v3.4.0+28`, pronto para piloto `G6`) |
