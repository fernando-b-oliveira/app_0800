# TAREFAS — v3.1.0+22: Segurança, Acesso Rápido (Biometria/PIN Offline), Sessão Persistente & Guardrails

- **Diretriz:** [ARQUITETURA_E_SEGURANCA.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/ARQUITETURA_E_SEGURANCA.md)
- **Especificação:** [SPEC_v3_1_seguranca_acesso.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/SPEC_v3_1_seguranca_acesso.md)
- **Plano:** [PLANO_v3_1_seguranca_acesso.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/PLANO_v3_1_seguranca_acesso.md)

## Fase 1 — Backups & Fundação Nativa de Segurança
- [x] **T1.1:** Criar backups datados (`*_2026-12-01_v3_1.*`) em `backup\` dos arquivos estruturais que serão alterados (`MainActivity.kt`, `AndroidManifest.xml`, `build.gradle`, `ifs_client.dart`, `app_shell.dart`, `cofre_dispositivo_service.dart`, `ifs_login_webview.dart`).
- [x] **T1.2:** Criar `android/app/src/main/res/xml/network_security_config.xml` (`cleartextTrafficPermitted="false"`) e `android/app/proguard-rules.pro`.
- [x] **T1.3:** Atualizar `AndroidManifest.xml` (`allowBackup="false"`, `fullBackupContent="false"`, `networkSecurityConfig`) e `android/app/build.gradle` (travar release sem `key.properties` + `minifyEnabled true` + `shrinkResources true`).
- [x] **T1.4:** Implementar `biometriaDisponivel` e `autenticarDispositivo` no `MethodChannel` em `MainActivity.kt` (Android `BiometricPrompt` / `KeyguardManager`, sem dep externa).

## Fase 2 — Acesso Rápido (Biometria + PIN Livre, 1 Usuário) & Cifragem em Repouso
- [x] **T2.1:** Criar `lib/core/security/app_lock_service.dart` (PIN livre `>= 4` chars com SHA-256 + salt em `AndroidKeyStore`, vínculo único por usuário, bloqueio após 5 tentativas, desbloqueio 100% offline).
- [x] **T2.2:** Criar `lib/core/ui/app_lock_screen.dart` (desbloqueio rápido com Biometria/Senha do Celular + PIN livre).
- [x] **T2.3:** Cifrar em repouso (`ENC1:` via AES-GCM) os arquivos `os_queue_cache.json`, `os_offline_queue.json` e `sync_outbox.json` em `MainActivity.kt` com leitura transparente de JSON legado.

## Fase 3 — Sessão Persistente, Keep-Alive, WebView Seguro, Vincular OS Offline & `AppDependencies`
- [x] **T3.1:** Criar `lib/core/network/session_keep_alive.dart` (ping silencioso a cada 10 min enquanto ativo e online, gravando cookies renovados sem expulsar em queda de rede).
- [x] **T3.2:** Atualizar `lib/core/network/ifs_client.dart` (sincronia de cookies `SecureCookieStore` ↔ `Dio` ↔ `WebView CookieManager` + suporte a pin SHA-256 no `badCertificateCallback`) e restringir `IfsLoginWebView` à whitelist corporativa.
- [x] **T3.3:** Criar `lib/app/app_dependencies.dart` e integrar `AppLockScreen`, `SessionKeepAlive` e revogação automática por troca de usuário em `lib/app/app_shell.dart` e `lib/features/configuracoes/presentation/configuracoes_screen.dart`.
- [x] **T3.4:** Criar `lib/features/os_movel/domain/os_offline_linker.dart` (pontos offline somente na Descrição `ErrDescrLo`), adicionar `vincularESincronizarEmOsReal` em `os_offline_sync_orchestrator.dart`, restringir botão de criar OS Offline em `abrir_os_form.dart` apenas para `modoOffline == true` e adicionar **`🔗 Vincular a OS que chegou`** em `os_offline_card.dart` + `os_movel_screen.dart`.

## Fase 4 — Guardrails Automatizados, Gate Pré-Build & Validação
- [x] **T4.1:** Criar `test/arquitetura_seguranca_guard_test.dart` (regras `SEC-01..08` e `ARQ-01..05`, incluindo teto anti-crescimento de linhas e varredura anti-segredos).
- [x] **T4.2:** Criar `test/app_lock_session_test.dart` validando `CA01`–`CA09`, `CA11`, `CA13`–`CA15`.
- [x] **T4.3:** Criar `Executar-Validar-Projeto.bat` e integrá-lo ao início do `Executar-Compilar-Flutter.bat` (com `--obfuscate --split-debug-info=build/symbols`, **sem executar build APK**).
- [x] **T4.4:** Atualizar `pubspec.yaml` (`3.1.0+22`), `CHANGELOG.md` e `README.md`.
- [x] **T4.5:** Executar `Executar-Validar-Projeto.bat` (`flutter analyze --no-pub lib test` = `0 issues` + `flutter test --no-pub --reporter expanded` = `100%` passando).
- [ ] **T4.6:** Build Release APK assinado *(pausado até autorização explícita do usuário)*.
