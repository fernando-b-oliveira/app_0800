# TAREFAS — MSGÁS Serviço de Campo `v3.0.0+21` (Arquitetura Blindada, Offline Total & OS Offline)

- **Especificação:** [SPEC_v3_arquitetura_offline.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/SPEC_v3_arquitetura_offline.md)
- **Plano:** [PLANO_v3_arquitetura_offline.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/PLANO_v3_arquitetura_offline.md)

## Onda 1 — Fundação Blindada, Hardening Android, Sessão Cifrada & Medidas RDS Alinhadas
- [x] **O1.1:** Backups datados (`*_2026-11-30_v3_o1.*`) dos arquivos da Onda 1 em `backup\`.
- [x] **O1.2:** Criar núcleo `AppLogger`, `IfsError`, `IfsGateway`, `SecureCookieStore`, `SessionReauthSheet` e `bootstrap.dart` (`runZonedGuarded` + `ErrorWidget`).
- [x] **O1.3:** Hardening Android (`MainActivity.kt` com `AndroidKeyStore` AES-GCM, IO em `SingleThreadExecutor`, remoção de `StrictMode`/`Uri.fromFile` para `FileProvider`; `AndroidManifest.xml` sem `usesCleartextTraffic`; Keystore local `msgas_release.jks` + `key.properties` no `.gitignore`).
- [x] **O1.4:** `IfsClient implements IfsGateway`, TLS restrito a `erp.exemplo.com.br`, cookies persistidos cifrados, `SessionGuard` (`onSessaoExpirada`) e substituição de catches mudos.
- [x] **O1.5:** Alinhamento oficial de Medidas RDS (`MaintEngApp.svc/NewMeasurement` primeiro, `MeasurementNote: null` padrão, `MeterId`/`MeterIdRequired`/`MeasurementParamType`, fim dos 32 PATCHes cegos, `IfsGateway` injetável).
- [x] **O1.6:** Integrar `executarAppBlindado` e `IndexedStack` em `main.dart`, conectar `SessionReauthSheet` e adicionar **Exportar Diagnóstico Técnico** em `configuracoes_screen.dart`.
- [x] **O1.7:** Gate Onda 1 (`flutter analyze` + `flutter test` + testes unitários novos).

## Onda 2 — Cache das Últimas OS, Outbox Único, "OS Offline" Completa & `"🔄 Sincronizar OS"`
- [x] **O2.1:** Backups datados (`*_2026-11-30_v3_o2.*`) em `backup\`.
- [x] **O2.2:** Modelos serializáveis (`TecnicoMovel`, `OrdemMovelItem`, `OsOfflineRegistro`, `SyncJob`, `OsFilaSnapshot`), `MediaLocalStore` (hash SHA-256/FNV-1a sem dep extra) e `SyncEngine`.
- [x] **O2.3:** Persistência fatiada com mutex Dart + escrita atômica Kotlin em background (`os_queue_cache.json`, `os_offline_queue.json`, `sync_outbox.json`).
- [x] **O2.4:** Criar `OsOfflineSyncOrchestrator` transacional e idempotente (7 etapas com checkpoint em disco).
- [x] **O2.5:** Integrar fallback de últimas OS offline em `os_movel_screen.dart` e `ifs_login_webview.dart`, criação completa em `abrir_os_form.dart`, card `OsOfflineCard`, `SyncStatusBar` com **`🔄 Sincronizar OS`** e suporte offline de fotos/pontos/notas em `os_movel_card.dart` e `os_rota_card.dart`.
- [x] **O2.6:** Gate Onda 2 (`flutter analyze` + `flutter test` + testes comportamentais offline e idempotência).

## Onda 3 — Desmembramento dos Monólitos, Estado Tipado & Unificação RDS
- [x] **O3.1:** Backups datados (`*_2026-11-30_v3_o3.*`) em `backup\`.
- [x] **O3.2:** Desacoplar `core/` de `features/` (`PlacasService` fora de `IfsClient`, `cofre_dispositivo_service` desacoplado de `features/`).
- [x] **O3.3:** Extrair `PlacasScreen` e `AppShell` de `main.dart` (reduzir `main.dart` para `< 120` linhas).
- [x] **O3.4:** Extrair catálogo base para `assets/data/estacoes_base.json` e criar `StationMeasurementForm` compartilhado entre `MedidasRdsScreen` e Rota.
- [x] **O3.5:** Fatiar `os_movel_service.dart` (`OsQueueRepository`, `OsClockRepository`, `OsFaultMediaRepository`), criar `os_draft_models.dart` tipado e modularizar `os_movel_card.dart`.
- [x] **O3.6:** Gate Onda 3 (`flutter analyze` + `flutter test` 100%).

## Onda 4 — Design System `core/ui/` & UX Simples, Funcional e Bonita
- [x] **O4.1:** Criar componentes padronizados em `lib/core/ui/field_components.dart` (`FieldPrimaryButton` 52dp, `FieldStatusPill`, `FieldSectionCard`, alto contraste sob sol).
- [x] **O4.2:** Criar tela dedicada por estação `OsRotaEstacaoScreen` usando `StationMeasurementForm` e `BlocoFalhaTarefaPainel`.
- [x] **O4.3:** Simplificação visual de `OsRotaCard`, `OsMovelCard`, `OsOfflineCard` e `MedidasRdsScreen` (ocultar IDs técnicos em expansão discreta).
- [x] **O4.4:** Gate Onda 4 (`flutter analyze` + `flutter test`).

## Onda 5 — Lint Estrito, Suíte Comportamental `FakeIfsGateway` & Release APK `v3.0.0+21`
- [x] **O5.1:** Ativar lints estritos em `analysis_options.yaml` (`empty_catches`, `unawaited_futures`, `cancel_subscriptions`, `close_sinks`, `use_build_context_synchronously`), zerar 100% dos `catch (_)` e zerar todos os alertas.
- [x] **O5.2:** Criar `FakeIfsGateway`, expandir testes comportamentais (`CA01`–`CA16`) e Widget tests em `test/widget_test.dart` (`360x640`, fonte `1.3x`).
- [x] **O5.3:** Atualizar `pubspec.yaml` (`3.0.0+21`), `Executar-Compilar-Flutter.bat`, `CHANGELOG.md`, `README.md` (links Obsidian e `.bat`) e fechar checkboxes em `TAREFAS_v3_arquitetura_offline.md`.
- [x] **O5.4:** Verificação final `flutter analyze --no-pub lib test` + `flutter test --no-pub --reporter expanded` (`0` falhas).
- [ ] **O5.5:** Build Release APK assinado em `dist\MSGAS_Placas_Flutter.apk` *(pausado por solicitação explícita do usuário até autorização para compilar)*.
