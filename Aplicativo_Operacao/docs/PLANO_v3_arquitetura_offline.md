# PLANO — MSGÁS Serviço de Campo `v3.0.0+21` (Arquitetura Blindada, Offline Total & OS Offline)

- **Especificação de referência:** [SPEC_v3_arquitetura_offline.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/SPEC_v3_arquitetura_offline.md)
- **Princípio de execução:** Reestruturação incremental em **5 Ondas**, mantendo `100%` dos testes existentes passando e gerando APK compilável e testável ao final de cada onda, sempre com flag `--no-pub` (zero novas dependências externas).

---

## 1. Arquitetura-Alvo em Camadas (`app/` -> `features/` -> `core/`)

```text
lib/
├── app/
│   ├── bootstrap.dart                # runZonedGuarded, FlutterError.onError, ErrorWidget.builder
│   ├── app.dart                      # MaterialApp, AppTheme, Lifecycle sem race condition
│   ├── app_shell.dart                # IndexedStack (OS/Rotas | Medidas RDS | Placas) + SyncStatusBar
│   └── app_dependencies.dart         # Composição explícita e injeção de dependências (testável)
├── core/
│   ├── logging/
│   │   └── app_logger.dart           # Ring-buffer local (500 eventos sanitizados) + exportação diagnóstico
│   ├── network/
│   │   ├── ifs_gateway.dart          # Contrato abstrato (http, patchBinario, verificarBinario, login, sessão)
│   │   ├── ifs_http_client.dart      # Implementação Dio + TLS restrito + CookieJar persistente + SessionGuard
│   │   ├── ifs_error.dart            # Hierarquia tipada: Offline, SessionExpired, Forbidden403, BusinessRule400, Etag412, NotFound404, Server5xx
│   │   └── ifs_client.dart           # Facade fina compatível mantendo API para migração progressiva
│   ├── storage/
│   │   ├── local_vault_store.dart    # Interface + arquivos fatiados com mutex Dart + IO async Kotlin
│   │   ├── secure_cookie_store.dart  # Ponte com AndroidKeyStore (AES-256-GCM) no MainActivity.kt
│   │   ├── media_local_store.dart    # Armazenamento de fotos locais + cálculo SHA-256 p/ idempotência
│   │   └── cofre_dispositivo_service.dart
│   ├── sync/
│   │   ├── sync_job.dart             # Modelo imutável de comando idempotente + status + erro
│   │   └── sync_engine.dart          # Fila ordenada por dependência, pause em SessionExpired, retry com backoff
│   ├── geo/
│   │   └── geo_utils.dart
│   ├── widgets/
│   │   └── historico_dispositivo_view.dart
│   └── ui/                           # Design System MSGÁS (alvos 52dp, alto contraste, badges, banners)
│       ├── app_theme.dart
│       ├── status_banner.dart
│       ├── sync_status_bar.dart
│       └── session_reauth_sheet.dart # Sheet rápido de re-login sem descartar a tela atual
├── features/
│   ├── auth/
│   │   └── presentation/
│   │       └── ifs_login_screen.dart # Login direto + fallback WebView + botão "Entrar Offline (Ver últimas OS)"
│   ├── os_movel/
│   │   ├── domain/
│   │   │   ├── os_models.dart        # Modelos tipados (OrdemMovelItem, TarefaMovel, ExecucaoTarefaMovel, Etapas)
│   │   │   ├── os_offline_models.dart# OsOfflineRegistro, SyncCheckpoint, FotoLocalPendente
│   │   │   ├── os_draft_models.dart  # Draft tipado substituindo Map<String, dynamic> solto
│   │   │   └── os_rules.dart         # Formatação painel/Teams/0800/Acomp/Rota (limpa de estado UI)
│   │   ├── data/
│   │   │   ├── os_queue_repository.dart        # Carga IFS + cache automático últimas OS do técnico
│   │   │   ├── os_offline_repository.dart      # CRUD local + fila de OS Offline
│   │   │   ├── os_offline_sync_orchestrator.dart # Pipeline transacional 7 etapas com checkpoint idempotente
│   │   │   ├── os_clock_repository.dart        # Ponto 4 horários e WorkflowConfigId = 2
│   │   │   ├── os_fault_media_repository.dart  # InspectionNote painel + fotos JtTask / WorkOrder
│   │   │   └── os_movel_service.dart           # Facade modular delegando aos repositórios acima
│   │   ├── application/
│   │   │   └── os_movel_controller.dart        # Estado único da fila, cache offline, sync e busca
│   │   └── presentation/
│   │       ├── os_movel_screen.dart
│   │       ├── os_movel_card.dart
│   │       ├── os_offline_card.dart            # Card destacado "⚡ OS OFFLINE · Sincronizar OS"
│   │       ├── os_rota_card.dart               # Resumo limpo da rota + lista reordenável de estações
│   │       ├── os_rota_estacao_screen.dart     # Tela focada da estação (1 ação principal + StationMeasurementForm)
│   │       ├── bloco_falha_tarefa_painel.dart
│   │       └── abrir_os_form.dart              # Suporta criação online E fallback automático p/ OS Offline
│   ├── medidas_rds/
│   │   ├── domain/                   # Modelos, catálogo loader (`assets/data/estacoes_base.json`), ordenação física + CV
│   │   ├── data/                     # MedidasRdsService alinhado a MaintEngApp + outbox idempotente
│   │   └── presentation/
│   │       ├── station_measurement_form.dart   # Componente ÚNICO compartilhado (Medidas RDS + OS de Rota)
│   │       └── medidas_rds_screen.dart
│   ├── placas/
│   │   ├── domain/
│   │   ├── data/
│   │   │   └── placas_service.dart   # Lógica de Placas extraída de IfsClient e main.dart
│   │   └── presentation/
│   │       ├── placas_screen.dart    # Abas Conferir / Reposic. / Problema / Histórico extraídas de main.dart
│   │       ├── mapa_camera_widgets.dart
│   │       └── radar_placas_widget.dart
│   └── configuracoes/
│       └── presentation/
│           └── configuracoes_screen.dart # Inclui botão "Exportar Diagnóstico Técnico"
└── main.dart                         # Ponto de entrada enxuto (~30 linhas) chamando bootstrap()
```

### Fluxo da "OS Offline" e do Botão `"🔄 Sincronizar OS"`

```mermaid
flowchart TD
    Start["Abrir OS (sem rede ou servidor fora)"] --> SaveOff["Salva OsOfflineRegistro (OFF-AAAAMMDD-HHMMSS) + Fotos SHA-256"]
    SaveOff --> CardOff["Card destacado: OS OFFLINE · NÃO SINCRONIZADA<br/>Técnico edita campos, 4 horários, tarefas, falhas, fotos, Teams, Concluir Offline"]
    CardOff --> WaitNet{"Servidor IFS + Sessão OK?"}
    WaitNet -->|Não| CacheView["Exibe banner offline + botão Reconectar / Entrar<br/>Últimas OS do técnico seguem editáveis"]
    WaitNet -->|Sim| ShowBtn["Exibe botão destacado: 🔄 Sincronizar OS"]
    ShowBtn --> Step1{"Etapa 1: remoteWoNo == null?"}
    Step1 -->|Sim| CreateWo["POST criarNovaOsComTarefas -> Salva remoteWoNo/TaskSeq/ExecSeq em disco"]
    Step1 -->|Não| Step2
    CreateWo --> Step2["Etapa 2: Criar tarefas extras sem remoteTaskSeq"]
    Step2 --> Step3["Etapa 3: Upload fotos pendentes (dedup SHA-256 + remoteItemId)"]
    Step3 --> Step4["Etapa 4: PATCH ErrDescrLo + gravarNotaInspecaoNoIfs (JtTask.InspectionNote)"]
    Step4 --> Step5["Etapa 5: Enviar medidas RDS via MaintEngApp (idempotente)"]
    Step5 --> Step6{"Etapa 6: Concluída Offline?"}
    Step6 -->|Sim| FinishWo["Aplicar horários reais + concluir até WORKDONE"]
    Step6 -->|Não| Promote
    FinishWo --> Promote["Etapa 7: Promover p/ OS normal #WoNo + registrar histórico"]
```

---

## 2. Roadmap Detalhado em 5 Ondas Incrementais

> **Protocolo de Segurança antes de cada Onda:** antes de editar qualquer arquivo existente na respectiva onda, gerar backup datado em `backup\` (`*_AAAA-MM-DD_v3_o<N>.*`).

### Onda 1 — Fundação Blindada, Hardening Android, Sessão Cifrada & Medidas RDS Alinhadas
**Arquivos criados:**
- `lib/core/logging/app_logger.dart`
- `lib/core/network/ifs_error.dart`
- `lib/core/network/ifs_gateway.dart`
- `lib/core/storage/secure_cookie_store.dart`
- `lib/core/ui/session_reauth_sheet.dart`
- `lib/app/bootstrap.dart`
- Config local fora de código público: `android/key.properties` + keystore local `.jks` gerada via `keytool` (e adicionada ao `.gitignore`).

**Arquivos modificados:**
- `lib/main.dart`: extrair bootstrap c/ `runZonedGuarded`, `FlutterError.onError`, `PlatformDispatcher.instance.onError`, `ErrorWidget.builder`; trocar `_buildBodyModuloAtivo()` para `IndexedStack` preservando estado entre módulos; proteger `didChangeAppLifecycleState(resumed)`.
- `lib/core/network/ifs_client.dart`: implementar `IfsGateway`; tipar erros via `IfsError`; persistir cookies no `SecureCookieStore` (AES-256-GCM no `AndroidKeyStore`); adicionar `SessionGuard` (pausa automática ao detectar HTTP `401` ou HTML OIDC, sem perder estado); restringir `badCertificateCallback` a `host == 'erp.exemplo.com.br'`.
- `lib/features/medidas_rds/data/medidas_rds_service.dart` e `estacoes_primordiais.dart`:
  - Priorizar `MaintEngApp.svc/NewMeasurement` -> fallback único `TechPortalMeasurementHandling.svc/NewMeasurement`.
  - Remover as 32 tentativas cegas de `PATCH EquipmentObjectParamSet` e fallback `EquipmentObjectMeasSet`.
  - Gravar `Remark: 'Criado por <USUARIO>'` e `MeasurementNote: null` (exceto quando o usuário informar nota explícita).
  - Preservar `MeterId`, `MeterIdRequired` e `MeasurementParamType` nos parâmetros carregados e enviados; interromper em `400`/`Offline`/`SessaoExpirada`.
- `android/app/src/main/kotlin/br/com/msgas/app_ifs_flutter/MainActivity.kt`:
  - Adicionar canal `AndroidKeyStore` (`salvarSegredoCifrado` / `lerSegredoCifrado` / `removerSegredoCifrado`).
  - Mover compressão/gravação GZIP atômica para `Executors.newSingleThreadExecutor()` (zero travamento de UI).
  - Remover `StrictMode.VmPolicy` bypass e câmera legada (`Uri.fromFile`), unificando foto via `FileProvider` / `image_picker`.
- `android/app/src/main/AndroidManifest.xml`, `android/app/build.gradle`, `.gitignore`:
  - Remover `android:usesCleartextTraffic="true"`; configurar signing config via `android/key.properties` com fallback seguro caso ausente; garantir que `.jks` e `key.properties` estejam no `.gitignore`.
- `lib/features/configuracoes/presentation/configuracoes_screen.dart`: adicionar botão **Exportar Diagnóstico Técnico** (`AppLogger` + resumo do cofre, higienizado sem credenciais/cookies).
- Eliminar `catch (_) {}` silenciosos em todos os arquivos tocados na Onda 1.

**Validação da Onda 1:** `flutter analyze` + `flutter test` + testes unitários novos para `IfsError`, `AppLogger`, `SecureCookieStore` mock e payload de `MedidasRdsService` (`MaintEngApp` primeiro, `MeasurementNote: null`, `MeterId`, zero loop de 32 PATCHes).

---

### Onda 2 — Cache das Últimas OS, Motor Outbox, "OS Offline" Completa & Botão `"🔄 Sincronizar OS"`
**Arquivos criados:**
- `lib/core/storage/media_local_store.dart` (cópia segura para pasta privada + SHA-256).
- `lib/core/sync/sync_job.dart` e `lib/core/sync/sync_engine.dart` (outbox persistido, dependência entre jobs, retry, pause em sessão expirada).
- `lib/features/os_movel/domain/os_offline_models.dart` (`OsOfflineRegistro`, `SyncCheckpoint`, `FotoLocalPendente`).
- `lib/features/os_movel/data/os_queue_repository.dart` (snapshot automático últimas OS + `TecnicoMovel`).
- `lib/features/os_movel/data/os_offline_repository.dart` (persistência atômica de `os_offline_queue.json`).
- `lib/features/os_movel/data/os_offline_sync_orchestrator.dart` (pipeline idempotente de 7 etapas com checkpoint).
- `lib/features/os_movel/presentation/os_offline_card.dart` (card destacado `⚡ OS OFFLINE · NÃO SINCRONIZADA`, edição total, fotos, horários, tarefas, falhas painel, Teams, Concluir Offline e botão `🔄 Sincronizar OS`).
- `lib/core/ui/sync_status_bar.dart` (barra única de status Online/Offline + botão `🔄 Sincronizar OS (N)`).

**Arquivos modificados:**
- `lib/features/placas/presentation/ifs_login_webview.dart`: adicionar opção **"Entrar em Modo Offline (Usar últimas OS salvas / Abrir OS Offline)"** quando não há rede ou servidor cai, além de suporte ao `SessionReauthSheet`.
- `lib/features/os_movel/data/os_movel_service.dart` e `cofre_dispositivo_service.dart`:
  - Salvar automaticamente snapshot de `OrdemMovelItem` + `TecnicoMovel` em disco a cada carga online.
  - Desmembrar arquivo monolítico de cofre em leitura/escrita fatiada por arquivo (`os_queue_cache.json`, `os_offline_queue.json`, `sync_outbox.json`, `events.jsonl`) com mutex em Dart (mantendo compatibilidade automática com `cofre_dispositivo.json.gz` existente na migração inicial).
  - Enfileirar alterações offline em OSs existentes (pontos, notas, `InspectionNote`, fotos `JtTask`/`WorkOrder`, conclusões).
- `lib/features/os_movel/presentation/abrir_os_form.dart`: liberar criação sem rede/login quando offline usando último `TecnicoMovel` em cache ou configuração local, gerando `OsOfflineRegistro` com alerta explícito ao técnico.
- `lib/features/os_movel/presentation/os_movel_screen.dart`: substituir bloqueio total (`_erro != null`) por fallback imediato para últimas OS do cache + lista de `OsOfflineCard`s no topo + banner informativo + botão destacado **`🔄 Sincronizar OS`** quando rede/sessão retornarem.
- Zerar os `catch (_) {}` restantes nos módulos tocados.

**Validação da Onda 2:** testes comportamentais simulando queda de servidor, abertura offline de OS com 2 fotos + horários + falha em tarefa, retomada idempotente após falha na etapa 3 (sem duplicar OS nem foto 1) e sincronização de OS em cache modificada offline.

---

### Onda 3 — Desmembramento dos Monólitos, Estado Tipado & Unificação RDS
**Arquivos criados / reorganizados:**
- `assets/data/estacoes_base.json` (extrair o catálogo hardcoded de 72 estações de `estacoes_primordiais.dart` + registro em `pubspec.yaml`).
- `lib/features/placas/data/placas_service.dart` + `lib/features/placas/presentation/placas_screen.dart` (extrair toda lógica e UI de Placas de `ifs_client.dart` e `main.dart`).
- `lib/features/os_movel/domain/os_draft_models.dart` (rascunhos tipados `OsMovelDraft`, `OsRotaDraft` substituindo `Map<String, dynamic>`).
- `lib/features/os_movel/data/os_clock_repository.dart`, `os_fault_media_repository.dart` (fatiar `os_movel_service.dart` em repositórios coesos < 400 linhas).
- `lib/features/os_movel/application/os_movel_controller.dart`.
- `lib/features/medidas_rds/presentation/station_measurement_form.dart` (componente compartilhado entre `MedidasRdsScreen` e `OsRotaEstacaoScreen`).

**Arquivos modificados:**
- `main.dart` reduzido a bootstrap (< 150 linhas); `ifs_client.dart` sem nenhum import de `features/`.
- `os_movel_card.dart`, `os_movel_service.dart`, `medidas_rds_screen.dart` e `formatar_falha_campo.dart` modularizados respeitando limite de coesão por arquivo (~300–450 linhas máx.).
- `pubspec.yaml`: declarar asset `assets/data/estacoes_base.json` (sem adicionar dependências).

**Validação da Onda 3:** verificação estática de dependência (`core/` sem imports de `features/`, `presentation/` sem `IfsClient()`), suite completa de testes passando, `flutter analyze` zerado.

---

### Onda 4 — Design System `core/ui/` & UX Simples, Funcional e Bonita
**Arquivos criados / modificados:**
- `lib/core/ui/app_theme.dart` (evolução de `core/theme/app_theme.dart` com tokens consistentes, tipografia de alto contraste para uso no sol, botões `48–52dp`, estados visuais padronizados).
- `lib/features/os_movel/presentation/os_rota_card.dart` e nova **`os_rota_estacao_screen.dart`**:
  - No card da OS de Rota: progresso claro (`X de Y estações`), chips de filtro simples e lista limpa de estações (nome/TAG + badge de estado + setas ▲/▼).
  - Ao tocar em uma estação: abre tela dedicada focada (ponto em 1 botão principal grande `Iniciar Trabalho`/`Em Rota`/`Cheguei` -> `StationMeasurementForm` com **SIOP em cima** e **Corretor de Vazão (CV)** em cartão/aba destacada -> `BlocoFalhaTarefaPainel` opcional -> rodapé fixo `Salvar & Concluir Estação`).
- Simplificação visual de `os_movel_card.dart`, `os_offline_card.dart`, `abrir_os_form.dart` e `medidas_rds_screen.dart` (ocultar códigos internos como `TaskSeq`/`ExecSeq`/`TestPntSeq` em seção colapsável discreta).

**Validação da Onda 4:** testes de widget em tela pequena (`360x640`) e escala de fonte `1.3x`, garantindo zero overflow e todos os controles acessíveis.

---

### Onda 5 — Lint Estrito, Suíte Comportamental `FakeIfsGateway` & Release APK `v3.0.0+21`
**Arquivos modificados:**
- `analysis_options.yaml`: ativar regras `empty_catches`, `unawaited_futures`, `cancel_subscriptions`, `close_sinks`, `use_build_context_synchronously`, `avoid_dynamic_calls`.
- `test/`: atualizar e expandir testes para `FakeIfsGateway` (offline total, `401 HTML`, `403`, `412 ETag`, idempotência completa do `OsOfflineSyncOrchestrator`, fluxo RDS `MaintEngApp`, ordem física + CV, falha p/ painel, widget tests).
- Atualizar `pubspec.yaml` (`3.0.0+21`), `CHANGELOG.md`, `README.md` (conforme regra §6), `docs/TAREFAS_v3_arquitetura_offline.md`.
- Build final offline: `flutter build apk --release --no-pub` -> `dist\MSGAS_Placas_Flutter.apk`.

---

## 3. Riscos e Mitigações

| Risco | Impacto | Mitigação |
| :--- | :--- | :--- |
| Quebra de invariantes testados em `os_movel_test.dart` / `medidas_rds_test.dart` ao mover classes/arquivos | Alto | Preservar facades (`OsMovelService`, `IfsClient`, `CofreDispositivoService`, barrel exports em `formatar_falha_campo.dart` / `estacoes_primordiais.dart`) durante ondas 1–4 e migrar testes na Onda 5 mantendo todas as regras de negócio intactas |
| Perda de rascunhos ou dados locais existentes no celular ao mudar do cofre monolítico para arquivos fatiados | Alto | Migração automática na 1ª inicialização lendo `cofre_dispositivo.json.gz` (preservando o arquivo legado como `.bak` até confirmar gravação fatiada com sucesso) + Keystore fixa p/ upgrade por cima |
| Duplicação de OS/foto/medida ao sincronizar em 4G instável | Alto | Checkpoint persistido a cada etapa (`remoteWoNo`, `remoteTaskSeq`, `fotosEnviadasHashes`), chave idempotente por `SyncJob` e trava de concorrência (`_syncEmAndamento`) |
| Indisponibilidade de `pub.dev` no ambiente de build | Médio | Zero novas dependências externas; todo cripto/IO/GZIP/KeyStore novo implementado em Kotlin nativo (`MainActivity.kt`) + pacotes já cacheados em `pubspec.lock` |
| Estação abrir sem `TestPntSeq`/`MeterId` offline | Médio | Snapshot de parâmetros vivos (`rds_catalogo.json`) salvo junto ao cache de rotas e consultado offline como fallback automático |

---

## 4. Critério de Sucesso entre Fases
- Nenhuma onda termina com erro/warning no `flutter analyze --no-pub` ou teste quebrado.
- Após aprovação deste plano, será gerado o checklist detalhado (`docs\TAREFAS_v3_arquitetura_offline.md`) antes de iniciar os backups e a Onda 1.
