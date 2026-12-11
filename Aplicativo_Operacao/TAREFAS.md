# TAREFAS — Onda 0 + Onda 1a (`v3.4.0+30`): Fundação Forward-Fix, Outbox Blindada & Blindagem Extrema de Campo

- **Plano de Referência:** [PLANO.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/PLANO.md) · [PLANO_BLINDAGEM.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/PLANO_BLINDAGEM.md) (v1.3)
- **Especificação SDD:** [SPEC_v3_4_0_onda0_1a.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/SPEC_v3_4_0_onda0_1a.md) · [SPEC.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/SPEC.md)
- **Status:** `✅ Concluído (v3.4.0+30)` *(Onda 0 + Onda 1a + Fila Viva + Campo Extremo entregues; apenas `T0.5` mantida aberta como pré-requisito da futura Onda 1b `v3.4.1`)*

---

## Fase A — Onda 0: Fundação de Release, Segurança do Keystore & Caracterização (`v3.3.1+27`)

- [x] **T0.1 — Higiene Git, `.editorconfig` & Tag Estável `flutter-v3.3.1` (`1.9` / `F24`):**
  - **Arquivos:** `Flutter\.editorconfig` *(novo)*, `Flutter\.gitignore`, `C:\Projetos\.gitignore`.
  - **Escopo:** Criar `.editorconfig` UTF-8 (`lf` para código, `crlf` para `.bat`); reforçar bloqueio de `**/releases/`, `**/*.jks`, `**/*.keystore` e `**/key.properties` nos `.gitignore`; fazer commit limpo do estado `v3.3.1+27` no monorepo `C:\Projetos\.git` e criar tag anotada `flutter-v3.3.1`.
  - **Verificação:** `git -C C:\Projetos check-ignore -v Aplicativo_Operacao/Flutter/releases/teste.apk Aplicativo_Operacao/Flutter/android/key.properties` bloqueia ambos e `git tag -l flutter-v3.3.1` retorna a tag criada.

- [x] **T0.2 — Backup Duplo do Keystore & Isolamento Fora da Árvore (`Onda 0.3` + `1.8` / `F22`):**
  - **Arquivos:** `android\msgas_release.jks` *(mover para `%USERPROFILE%\.msgas_keys\msgas_release.jks`)*, `android\key.properties`.
  - **Escopo:** Copiar `.jks` + `key.properties` para 2 locais externos seguros (validando `SHA-256` antes de mover), remover `android/msgas_release.jks` da árvore de código e atualizar `storeFile=C:/Users/usuario/.msgas_keys/msgas_release.jks` usando barras normais (`/`) para o parser `java.util.Properties`.
  - **Verificação:** `android\msgas_release.jks` ausente do diretório `android\`, `.jks` presente em `%USERPROFILE%\.msgas_keys\`, e Gradle lê corretamente a configuração de assinatura.

- [x] **T0.3 — Política Forward-Fix & Arquivamento de Releases (`Onda 0.1` + `0.2` / `F29`):**
  - **Arquivos:** `releases\ultimo_version_code.txt` *(novo = `27`)*, `releases\v3.3.1+27\` *(APK atual + SHA-256)*, `Executar-Compilar-Flutter.bat`.
  - **Escopo:** Criar a pasta `releases/` (fora do Git), arquivar a `v3.3.1+27` atual, e adicionar trava automática no `Executar-Compilar-Flutter.bat` que lê `versionCode` de `pubspec.yaml` e aborta a compilação caso `versionCode <= ultimo_version_code.txt`; ao concluir build release verde, arquiva `APK + mapping.txt + SHA-256` e atualiza o contador.
  - **Verificação:** Simular tentativa com `versionCode <= 27` garantindo bloqueio com mensagem clara e verificar `Executar-Validar-Projeto.bat` intacto.

- [x] **T0.4 — Suíte de Caracterização `v3.3.1` (`Onda 0.5` / `F20`):**
  - **Arquivos:** `test\caracterizacao_ifs_v3_3_test.dart` *(novo)*.
  - **Escopo:** Congelar contratos homologados da `v3.3.1+27` antes de alterar infraestrutura: cascata de criação de OS (`TechPortalTaskExecution` → `MaintEngApp`), upload de mídia `'WorkOrder'`, lançamento RDS `NewMeasurement` (`Remark`, `MeasurementNote`), e compatibilidade `MSG_TEC_AURENA` em Placas (`MapPositionSet` sem `DefaultPosition`/`Notes`, `If-Match`).
  - **Verificação:** `C:\Automacao\Ferramentas\flutter\bin\flutter.bat test --no-pub test/caracterizacao_ifs_v3_3_test.dart` passa 100%.

- [ ] **T0.5 — Checkpoint TLS em Redes Reais (`Onda 0.4` / Pré-requisito exclusivo da `v3.4.1`):**
  - **Escopo:** Orientar/executar o script da §8 ([PLANO_BLINDAGEM.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/PLANO_BLINDAGEM.md)) no Wi-Fi corporativo e no 4G e registrar na §9 (`D2`/`D3`). *(Não bloqueia implementação e piloto da `v3.4.0+28`.)*
  - **Verificação:** Evidência `OK TLSv1.2 ... DigiCert` documentada antes de iniciar a `Onda 1b` (`v3.4.1`).

---

## Fase B — Onda 1a: Outbox Blindada, Reconciliação Pós-Crash & Tipagem IFS10 (`v3.4.0+28`)

- [x] **T1.1 — Lock Assíncrono Serializado & Primitivas Tipadas de Rede (`F04`, `F12`, `G5`):**
  - **Arquivos:** `lib\core\sync\serial_async_lock.dart` *(novo)*, `lib\core\network\ifs_result.dart` *(novo)*, `lib\core\network\ifs_error.dart`.
  - **Escopo:** Criar `SerialAsyncLock` (fila FIFO de `Future`s); criar `sealed class Result<T>` (`Ok<T>`, `Err<T>`) e `IfsResponse<T>`; adicionar `IfsErrorKind.tls` em `ifs_error.dart` com classificação de `HandshakeException`/`TlsException`/`CertificateException`/`badCertificate` e mensagem amigável `G5`.
  - **Verificação:** `flutter analyze --no-pub lib test` = `0 issues` e testes unitários de classificação `tls` vs `offline`.

- [x] **T1.2 — Evolução Retrocompatível do Modelo `SyncJob` (`F07`, `F27`, `ARQ-14`, `G7`):**
  - **Arquivos:** `lib\core\sync\sync_job.dart`.
  - **Escopo:** Incluir `SyncJobStatus.emExecucao`, `SyncJobEstrategiaReconciliacao` em `SyncJobTipoX` cobrindo todos os tipos do enum, e campos `iniciadoEmIso`, `possivelmenteEnviado` e `sucessor` em `SyncJob` mantendo desserialização segura de snapshots `v3.3.1` e preservação para forward-fix (`CA-31`).
  - **Verificação:** Teste de round-trip `v3.3.1` ↔ `v3.4.0` verde.

- [x] **T1.3 — Blindagem da `SyncEngine`: Mutex + `pull-next` + `sucessor` + Crash Recovery (`F04`, `F07`, `F27`):**
  - **Arquivos:** `lib\core\sync\sync_engine.dart`.
  - **Escopo:** Envolver mutações de fila em `SerialAsyncLock` sem reentrância; implementar `inicializar()` revertendo `emExecucao` interrompido para `pendente` com `possivelmenteEnviado = true`; proteger `enfileirar()` guardando nova versão em `sucessor` se a chave estiver `emExecucao`; trocar `for (ordenados)` + snapshot `fila` por loop `pull-next` fresco do disco com promoção pós-sucesso do `sucessor` e interrupção segura em `sessionExpired`/`offline`/`server5xx`/`tls` preservando `possivelmenteEnviado` em jobs de criação.
  - **Verificação:** `flutter test --no-pub` nos testes existentes da `SyncEngine` + novos cenários `CA-28`, `CA-29` e crash recovery.

- [x] **T1.4 — Contrato `requestTipado`, Adaptador `httpIfs` Seguro & Single-Flight XSRF/Sessão (`F12`, `RN09`):**
  - **Arquivos:** `lib\core\network\ifs_gateway.dart`, `lib\core\network\ifs_client.dart`, `test\helpers\fake_ifs_gateway.dart`.
  - **Escopo:** Expor `requestTipado` no contrato `IfsGateway` e implementá-lo no `IfsClient` e `FakeIfsGateway`; fazer `httpIfs` delegar para `requestTipado` garantindo `status >= 400` nunca `ok: true`; propagar exceções TLS do `Dio` como `IfsErrorKind.tls`; adicionar `_seedXsrfEmVoo` e `_verificacaoSessaoEmVoo` via `Completer` compartilhado.
  - **Verificação:** Testes `CA-32` (`4xx`/`5xx`/HTML/TLS) e `CA-33` (5 chamadas paralelas → 1 requisição de sonda/seed) verdes.

- [x] **T1.5 — Reconciliação Idempotente Pós-Crash de OS (`F28`, `MSG_TEC_AURENA`, `SEC-08`, `ARQ-03`):**
  - **Arquivos:** `lib\features\os_movel\data\os_ifs_transport.dart`, `lib\features\os_movel\data\os_movel_service.dart`.
  - **Escopo:** Implementar `reconciliarOsPosCrash` alocando a lógica pesada de filtro/janela em `os_ifs_transport.dart` para manter `os_movel_service.dart <= 1.665` linhas (`ARQ-03`). Usar `WorkOrderHandling.svc/WorkOrderSet` com `$select` e fallbacks `MaintEngApp`/`ReportInWorkOrderHandling` **sem `$select`** (`SEC-08`), com `MchCode` opcional (`0800`), filtro temporal/técnico, detecção de ambiguidade `>= 2` → `IfsErrorKind.businessRule400`, e propagação de `IfsError` quando o GET falhar (nunca assumir "não existe").
  - **Verificação:** Subcasos `(a)`..`(d)` de reconciliação OS no `CA-30` verdes + `ARQ-03` e `SEC-08` verdes.

- [x] **T1.6 — Proteção Pós-Crash na Etapa 1 de `OsOfflineSyncOrchestrator` (`F28`):**
  - **Arquivos:** `lib\features\os_movel\data\os_offline_sync_orchestrator.dart`.
  - **Escopo:** Na Etapa 1 de `sincronizarUma`, quando `woNo <= 0 && cp.etapaAtual >= 1`, invocar `reconciliarOsPosCrash` antes de `criarNovaOsComTarefas`; ao encontrar exatamente 1 OS existente, salvar `remoteWoNo`/`remoteTaskSeqPrincipal` no checkpoint imediatamente e seguir para a Etapa 2 sem duplicar OS.
  - **Verificação:** Teste de crash simulado pós-POST na Etapa 1 adotando a OS sem segunda chamada de criação.

- [x] **T1.7 — Reconciliação RDS Pós-Crash & Integração `AppSyncRunner` (`F04`, `F28`):**
  - **Arquivos:** `lib\features\medidas_rds\data\medidas_rds_service.dart`, `lib\app\app_sync_runner.dart`.
  - **Escopo:** Adicionar parâmetro opcional `verificarDuplicidadeRecente` em `MedidasRdsService.enviarLancamentoParaIfs` / `_gravarParametroNoIfs` consultando `MaintEngApp.svc/EquipmentObjectMeasSet` (fallback `MeasurementHistorySet`) antes de `NewMeasurement` quando vindo de recuperação pós-crash (sem reenviar em erro de GET); atualizar `_executarCriarOs`, `rotaMedida` e `rdsAvulso` no `AppSyncRunner` para acionar reconciliação com `job.possivelmenteEnviado || job.tentativas > 0` e propagar `IfsError` tipado em `rotaMedida`.
  - **Verificação:** Cenário fim-a-fim `criarOs` → `atualizarJobsDependentes` → `fotoOs` no mesmo ciclo + cenário `rdsAvulso` pós-crash passando.

- [x] **T1.8 — Suíte Permanente de Blindagem & Estresse (`CA-28` a `CA-33`):**
  - **Arquivos:** `test\sync_outbox_blindagem_v3_4_test.dart` *(novo)*.
  - **Escopo:** Consolidar casos permanentes cobrindo 1.000 iterações concorrentes (`enfileirar` + `atualizarJobsDependentes` durante sync), vínculo de `WoNo` real no mesmo ciclo, proteção `emExecucao` + `sucessor`, recuperação pós-crash, reconciliação OS (com e sem `MchCode`, ambiguidade, erro de GET) e RDS, `Result<T>`/`tls`, lock single-flight e retrocompatibilidade `v3.3.1` ↔ `v3.4.0`.
  - **Verificação:** `flutter test --no-pub --reporter expanded test/sync_outbox_blindagem_v3_4_test.dart` 100% verde.

- [x] **T1.9 — Guardrails Arquiteturais `ARQ-13` e `ARQ-14` (`Onda 1`):**
  - **Arquivos:** `test\arquitetura_seguranca_guard_test.dart`, `docs\ARQUITETURA_E_SEGURANCA.md`.
  - **Escopo:** Registrar e testar `ARQ-13` (escrita na outbox exclusivamente via `SyncEngine`) e `ARQ-14` (estratégia de reconciliação declarada para todo `SyncJobTipo` + `idempotencyKey` em toda instanciação de `SyncJob`).
  - **Verificação:** `flutter test --no-pub test/arquitetura_seguranca_guard_test.dart` 100% verde.

- [x] **T1.10 — Limpeza Segura de Backups Legados (`F24`):**
  - **Arquivos:** `Flutter\backup\` *(171 cópias antigas compactadas em `%USERPROFILE%\.msgas_keys\backup_historico_pre_v3_4.zip` e limpas após tag `flutter-v3.3.1`)*.
  - **Escopo:** Validar que a tag `flutter-v3.3.1` existe no monorepo `C:\Projetos\.git` e contém o histórico da versão anterior antes de limpar os arquivos acumulados na pasta `backup/`.
  - **Verificação:** `git tag -l flutter-v3.3.1` confirmada e `backup\` limpa com segurança.

- [x] **T1.11 — Documentação, Catálogo `BUG-XXX` & Versionamento (`3.4.0+28`):**
  - **Arquivos:** `pubspec.yaml`, `AGENTS.md`, `SPEC.md`, `docs\SPEC_v3_4_0_onda0_1a.md`, `PLANO_BLINDAGEM.md`, `CHANGELOG.md`, `README.md`.
  - **Escopo:** Elevar `pubspec.yaml` para `version: 3.4.0+28`; registrar `BUG-016` e `BUG-017` em `AGENTS.md`; atualizar status `CA-27..CA-34` para `✅ Validado` após testes; documentar procedimento de rollback **Forward-Fix** e manter links Obsidian `[[Aplicativo_Operacao]]` · `[[GUIA_MESTRE_DE_AUTOMACAO_E_MUDANCA_DE_NOMES]]` no `README.md`.
  - **Verificação:** `ARQ-06` (UTF-8 limpo) + `ARQ-09` passando integralmente.

- [x] **T1.12 — Gate Integral, Build Release Auditável & Liberação para Piloto `G6`:**
  - **Arquivos:** `dist\MSGAS_Servico_de_Campo.apk`, `releases\v3.4.0+30\`, `releases\ultimo_version_code.txt` (`30`).
  - **Escopo:** Rodar `Executar-Validar-Projeto.bat` (`flutter analyze --no-pub lib test` = `0 issues` + `flutter test --no-pub` = `100%` verde), compilar via `Executar-Compilar-Flutter.bat --nopause` usando keystore externo em `%USERPROFILE%\.msgas_keys\`, validar gravação de `APK + mapping.txt + SHA-256` em `releases\v3.4.0+30\`, commitar `v3.4.0+30` com tag `flutter-v3.4.0` e liberar APK para estreia/piloto `G6`.
  - **Verificação:** Gate 100% verde, APK release assinado gerado sem erros e arquivado com trilha Forward-Fix.

- [x] **T1.13 — Fila Viva na SyncEngine Pós-Revisão Cruzada (Boot F27, Sem Head-of-Line & Dependentes em erroRegra):**
  - **Arquivos:** `lib\core\sync\sync_engine.dart`, `lib\core\network\ifs_error.dart`, `lib\app\app_sync_runner.dart`, `lib\app\app_shell.dart`, `test\sync_engine_fila_viva_v3_4_test.dart` *(novo, `53f21aa`)*.
  - **Escopo:** Executar recuperação pós-crash `_recuperacaoPosCrashFeita` 1x por instância no boot (`AppShell`) e no primeiro `sincronizarPendentes()`, evitando marcação indevida de `possivelmenteEnviado` em envio ativo; introduzir `IfsErrorKind.aguardandoDependencia` para pular dependentes sem `WoNo` no lote sem gastar tentativa nem bloquear outras OS; atualizar `atualizarJobsDependentes` para vincular `WoNo` real e reabilitar para `pendente` inclusive jobs dependentes já em `erroRegra`.
  - **Verificação:** `Executar-Validar-Projeto.bat` verde (`No issues found!` e `140/140` testes verdes, incluindo `CA-34..CA-37` em `test/sync_engine_fila_viva_v3_4_test.dart`).

- [x] **T1.14 — Blindagem Extrema de Campo, Fuzzing JSON & Bateria de Meta-Auditoria/Mutação (`BUG-019`, `CA-39..CA-42`):**
  - **Arquivos:** `lib\features\medidas_rds\domain\estacoes_primordiais.dart`, `lib\core\network\ifs_error.dart`, `lib\app\app_sync_runner.dart`, `lib\features\os_movel\data\os_offline_repository.dart`, `lib\features\os_movel\data\os_offline_sync_orchestrator.dart`, `lib\features\os_movel\data\os_movel_service.dart`, `lib\features\os_movel\data\os_ifs_transport.dart`, `lib\features\os_movel\domain\os_offline_models.dart`, `lib\features\os_movel\domain\formatar_falha_campo.dart`, `lib\features\os_movel\data\os_fault_media_repository.dart`, `lib\core\storage\cofre_dispositivo_service.dart`, `test\bateria_campo_extremo_caos_test.dart` *(novo)*, `test\meta_auditoria_e_mutacao_test.dart` *(novo)*.
  - **Escopo:** Corrigir todas as vulnerabilidades descobertas pelas baterias adversariais (`normalizarValorMedida` PT-BR/`NaN`, foto ausente/vazia sem falso `offline`, single-flight + `maiorEtapaAnterior` no `OsOfflineSyncOrchestrator`, `rethrow` `abortaCascata` em `criarNovaOsComTarefas`, reconciliação case-insensitive, mutex/isolamento em `OsOfflineRepository`, `truncarTextoUtf16Seguro` sem partir emojis, escape `' -> ''` e casts seguros `is List`/`is Map` contra fuzzing); cobrir 100% com testes adversariais (G1..G6) + meta-auditoria de toda a suíte e 10 mutantes sabotados.
  - **Verificação:** `Executar-Validar-Projeto.bat` verde (`No issues found!`), Bateria 1 + Bateria 2 (10/10 mutantes abatidos) + suíte integral 100% aprovados.

- [x] **T1.15 — Paridade Atribuição & Despacho (Extensão IFS2 -> App Móvel `v3.4.0+31`, `BUG-020`, `CA-43`):**
  - **Arquivos:** `lib\features\os_movel\domain\os_atribuicao_regras.dart` *(novo)*, `lib\core\network\ifs_client.dart`, `lib\features\os_movel\data\os_movel_service.dart`, `lib\features\os_movel\data\os_queue_repository.dart`, `lib\features\os_movel\presentation\os_movel_screen.dart`, `test\os_atribuicao_despacho_regra_test.dart` *(novo)*, `test\meta_auditoria_e_mutacao_test.dart`, `pubspec.yaml`, `SPEC.md`, `AGENTS.md`, `CHANGELOG.md`.
  - **Escopo:** Corrigir as 6 causas raiz de divergência de atribuições entre a extensão e o app móvel (`\"` no `$filter`, `<ERROR>ODP_SERIALIZATION_ERROR</ERROR>` HTTP 200 sem cair no fallback `ActiveSeparateSet`, remoção de `ErrDescrLo`/`AssignedAssignmentsSet`, prioridade de query `TaskObjState` + `CreatedDate desc` com `$top=500`, enriquecimento opcional de `ErrDescrLo` em `MaintEngApp.svc/ActiveSeparateSet`, normalização PT-BR/DB de estados, limpeza de `\r` + lookup `ResourceSet`, propriedade estrita de técnico, prioridade `WORKSTARTED > WAITINGATLOCATION > ONROUTE > ASSIGNED`, ordenação `woNo desc` e isolamento de cache por `usuarioEsperado`).
  - **Verificação:** `Executar-Validar-Projeto.bat --nopause` (`flutter analyze --no-pub lib test` + suíte integral + `CA-43`, `No issues found!`); compilação Release via `Executar-Compilar-Flutter.bat` pendente apenas por escolha do usuário para depois.

---

## Iteração `v3.5.0+32` — Campo Pro (RDS Confiável, 0800 Outro, 1º Ponto no Bolso, Cache Delta OS, Histórico, Backoff & Placas)

- [x] **T2.1 — Planejamento SDD & Bump `3.5.0+32` (`docs/SPEC_v3_5_0_campo_pro.md`, `SPEC.md`, `PLANO.md`, `AGENTS.md`, `TAREFAS.md`, `CHANGELOG.md`, `pubspec.yaml`, `Aplicativo_Operacao/README.md`).**
- [x] **T2.2 — `BUG-021`: Corrigir falso positivo RDS (`EquipmentObjMeasDlgSet`) e priorizar `MeasurementHistorySet` (`medidas_rds_service.dart`, `test/medidas_rds_test.dart`).**
- [x] **T2.3 — `BUG-022` (Parte 1): Chip `Outro` obrigatório no `0800` + preferência persistida e fluxo de 1º Ponto Automático no bolso + prioridade rápida no `OsClockRepository` (`formatar_falha_campo.dart`, `cofre_dispositivo_service.dart`, `abrir_os_form.dart`, `app_sync_runner.dart`, `os_clock_repository.dart`).**
- [x] **T2.4 — `BUG-022` (Parte 2): Serviço curto de envio em segundo plano `SyncForegroundService.kt` (`AndroidManifest.xml`, `MainActivity.kt`).**
- [x] **T2.5 — Cache Delta Inteligente de OS + paralelização controlada + cache de sessão de técnico (`os_atribuicao_regras.dart`, `os_movel_service.dart`, `os_movel_screen.dart`).**
- [x] **T2.6 — Hidratação de Histórico do Técnico (`7d / 15d / 30d / 📅 Data`) com cache local (`lib/core/storage/historico_hidratacao_service.dart`, `historico_dispositivo_view.dart`).**
- [x] **T2.7 — Backoff exponencial + DLQ na `SyncEngine` e Fotos de Placas sem Base64 (`sync_job.dart`, `sync_engine.dart`, `app_shell.dart`, `media_local_store.dart`, `placas_service.dart`, `placas_screen.dart`).**
- [x] **T2.8 — Suíte `test/campo_pro_v3_5_test.dart` (`CA-44..CA-51`), atualização de `meta_auditoria_e_mutacao_test.dart` (`BUG-001..022`, `CA-27..51`), validação integral `Executar-Validar-Projeto.bat --nopause` (sem compilar APK) e commit atômico.**

---

## Iteração `v3.5.1+33` — Hotfix de Campo (`BUG-023` a `BUG-026`)

- [x] **T3.1 — `BUG-023`: Corrigir `abrirOsPlaca` (`NewWorkVirtual` + `MaintEngApp`) e limpar `MediaLibrary` órfã em `excluirPlacaCompletaIfs` (`placas_service.dart`).**
- [x] **T3.2 — `BUG-024`: Normalizar orientação EXIF de fotos na câmera/galeria/cópia local e antes do upload (`MainActivity.kt`, `media_local_store.dart`, `os_fault_media_repository.dart`).**
- [x] **T3.3 — `BUG-025`: Priorizar `MaintEngApp.svc` na conclusão de atribuição MWO baixada e impedir falso `offline` em `ORA-20110`/`Resource not found`/`Insufficient privileges` (`os_clock_repository.dart`, `ifs_error.dart`).**
- [x] **T3.4 — `BUG-026`: Renovar `_dataHora` de rascunho RDS de dia anterior e ao trocar de estação (`medidas_rds_screen.dart`).**
- [x] **T3.5 — Suíte `test/campo_hotfix_v3_5_1_test.dart` (`CA-52..CA-56`), atualização de `meta_auditoria_e_mutacao_test.dart` (`BUG-001..026`, `CA-27..56`), `Executar-Validar-Projeto.bat --nopause`, compilação APK `v3.5.1+33` e commit atômico.**

## Iteração `v3.5.2+34` — Hotfix RDS (`BUG-027`)

- [x] **T4.1 — Diagnóstico ao vivo no IFS10 com perfil técnico (recusa silenciosa do MaintEngApp, `WRONGDATE`).**
- [x] **T4.2 — TechPortal primário + read-after-write + data não-futura + remoção do `$select` em `medidas_rds_service.dart`.**
- [x] **T4.3 — Fake IFS com persistência realista; `CA-57`/`CA-58` em `test/campo_hotfix_v3_5_1_test.dart`; meta-auditoria `BUG-001..027`, `CA-27..58`.**
- [x] **T4.4 — Validação, APK `v3.5.2+34` e commit.**

## Iteração `v3.6.0+35` — Lançamentos RDS: Pendentes × Enviados + Cancelar no IFS10 (`CA-59..61`)

- [x] **T5.1 — Teste ao vivo com perfil técnico: NewMeasurement → ValuesSeq → MarkAsIncorrect (TechPortal) → releitura; DELETE bloqueado.**
- [x] **T5.2 — Modelo `valuesSeqPorChave`/`canceladosCodigos`/`pendenteEnvio` retrocompatível.**
- [x] **T5.3 — `cancelarMedicoesNoIfs` + captura de ValuesSeq no read-after-write.**
- [x] **T5.4 — UI: sub-abas Pendentes × Enviados, folha `rds_cancelar_sheet.dart` (1 ou todas), aviso ao excluir local com medidas já no IFS.**
- [x] **T5.5 — `test/rds_lancamentos_cancelar_v3_6_test.dart` (8 casos), meta-auditoria `CA-27..61`, gate, APK e commit.**

## Iteração `v3.8.0+37` — Troca de lacre em campo (`CA-65..69`) — aguardando aprovação

- [x] **T8.1 — Domínio `lacre_regras.dart` + `troca_lacre.dart` (tipos, validação, duplicado, sugestão, obrigatoriedade, JSON) + testes de paridade com a extensão.**
- [x] **T8.2 — `lacres_ifs_service.dart`: leituras (equipamentos/lacres, situação do serial) e etapas E1..E5 com releitura; 403 → bloqueado.**
- [x] **T8.3 — `trocas_lacre_store.dart` + `SyncJobTipo.trocaLacre` (prioridade 35, idempotente por etapa, bloqueado sem DLQ).**
- [x] **T8.4 — UI `troca_lacre_sheet.dart` (4 toques + checklist) e botão na tarefa.**
- [x] **T8.5 — `lacre_gate.dart` no concluir (caixa de válvula obrigatório; "Não" exige foto).**
- [x] **T8.6a — `test/lacres_v3_8_test.dart` (17 casos), gate 206/206, APK.**
- [x] **T8.7 — CA-70: lacre em Notas Livres (WorkOrderNotesHandling), + tarefa (lacre por último, fotos por último); gate 217/217.**
- [x] **T8.8 — APK 3.8.4+41.**
- [x] **T9.1 — CA-71: posse do lacre (PartSerialHandling) + etapa Transferir (MoveInventoryPart) + diálogo + nota livre; gate 224/224.**
- [x] **T9.2 — Limpeza IFS dos testes (req. 4066/4067 fechadas, OS 38473 finalizada, 99990002 fora de operação) + OS 38475/tarefa 214917 para reteste.**
- [ ] **T8.6b — Teste ao vivo (OS 38472, lacre 99990004) com perfil técnico + limpeza com login de escritório.**
