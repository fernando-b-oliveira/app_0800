# MSGÁS Serviço de Campo (`app_ifs_flutter`)

Aplicativo móvel corporativo em **Flutter + Kotlin (Android)** integrado ao **IFS Applications 10 (Aurena OData v4)** para operação de campo offline-first: **OS Dispositivo Móvel (0800, Acompanhamento, OS de Rota)**, **Medidas RDS / SPC / Odorização** e **Radar de Placas**.

> Navegação Obsidian: [[Aplicativo_Operacao]] · [[GUIA_MESTRE_DE_AUTOMACAO_E_MUDANCA_DE_NOMES]]
> Governança Inquebrável (Regressão Acumulativa): [AGENTS.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/AGENTS.md)
> Constituição Normativa: [ARQUITETURA_E_SEGURANCA.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/ARQUITETURA_E_SEGURANCA.md)
> Plano de Blindagem (v4.0): [PLANO_BLINDAGEM.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/PLANO_BLINDAGEM.md)

---

## 1. Arquitetura do Sistema

```mermaid
flowchart TD
    UI["Camada de Apresentação (features/*/presentation)"] --> APP["AppShell + AppSyncRunner (lib/app/)"]
    APP --> SYNC["SyncEngine Outbox (lib/core/sync/)"]
    APP --> LOCK["AppLockService + KeepAlive (lib/core/security, network)"]
    SYNC --> COFRE["CofreDispositivoService (ENC1: AES-256-GCM / GZIP)"]
    UI --> GW["IfsGateway / IfsClient (Cookies + XSRF + Tipagem IfsError)"]
    COFRE --> ANDROID["MainActivity / Helpers Kotlin (AndroidKeyStore + BiometricPrompt + WakeLock)"]
```

### Camadas (`lib/`)
- **`lib/app/`**: `bootstrap.dart` (barreira global `runZonedGuarded`), `app_shell.dart` (navegação, ciclo de vida, auto-trava `> 5 min`, Terminal in-app), `app_sync_runner.dart` (executor único da fila), `app_dependencies.dart`.
- **`lib/core/`** *(100% desacoplado de `features/`, garantido pelo guardrail `ARQ-01`)*:
  - `auth/` e `security/`: `AppLockService` (Biometria/Credencial + PIN livre SHA-256 + salt, cooldown 30s).
  - `network/`: `IfsClient`, `IfsGateway`, `IfsError`, `SecureCookieStore`, `SessionKeepAlive`.
  - `storage/`: `CofreDispositivoService` (persistência atômica GZIP + `ENC1:`), `MediaLocalStore`.
  - `sync/`: `SyncEngine` (Outbox transacional ordenado por dependência + `idempotencyKey`), `SyncJob`.
  - `ui/` e `logging/`: `field_components.dart`, `SyncStatusBar`, `TerminalDiagnosticoSheet`, `AppLogger` (ring-buffer sanitizado).
- **`lib/features/`**:
  - `os_movel/`: Fila `"Meu Serviço"` IFS10, ciclo `WorkflowConfigId = 2`, OS de Rota (`OsRotaCard` / `OsRotaEstacaoScreen`), OS Offline + Vínculo em OS Real (`OsOfflineLinker`), Ponto e Criação de OS Otimistas.
  - `medidas_rds/`: Catálogo embarcado (`72` estações/pontos) + sync IFS10, ordem física + aba isolada `Corretor de Vazão (CV)` (1..5), SPC negativo, alertas de sanidade (`validacao_rds.dart`), idempotência em edição parcial e trava por `CONFIRMAR`.
  - `placas/`: Radar de placas, reposição, registro de problemas e fila offline.

---

## 2. Segurança e Conformidade (`OWASP MASVS`)
- **Cifragem em repouso (`SEC-02`):** Cookies, fila de sincronização (`sync_outbox.json`), cache de OS e cofre cifrados via `AndroidKeyStore` (`AES-256-GCM`, prefixo `ENC1:`).
- **Acesso Rápido Offline (`AUTH-01..05`):** Biometria/credencial nativa (`BiometricPrompt`/`KeyguardManager`) + PIN livre (`>= 4` chars) vinculado a 1 único usuário por aparelho, com cooldown de 30s após 5 erros e auto-trava após 5 min em segundo plano.
- **Hardening Android (`SEC-01`, `SEC-04`, `SEC-05`):** `allowBackup="false"`, `network_security_config.xml` (`cleartextTrafficPermitted="false"`), whitelist corporativa no `IfsLoginWebView`, R8/ProGuard (`minifyEnabled true`, `shrinkResources true`) e build release com `--obfuscate`.
- **Guardrails Executáveis (`SEC-01..08`, `ARQ-01..09`):** Suíte [arquitetura_seguranca_guard_test.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/test/arquitetura_seguranca_guard_test.dart) + [placas_regressao_test.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/test/placas_regressao_test.dart) garantem zero mojibake UTF-8 (`ARQ-06`), paridade 100% Dart ↔ Kotlin `MethodChannel` (`ARQ-07`), compatibilidade `MSG_TEC_AURENA` (`ARQ-08`) e Regressão Acumulativa via [AGENTS.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/AGENTS.md) (`ARQ-09`), falhando o build automaticamente em caso de regressão.

---

## 3. Como Validar e Compilar

| Tarefa | Script | Observação |
|---|---|---|
| **Validar arquitetura, lint estrito e testes** | [Executar-Validar-Projeto.bat](file:///C:/Projetos/Aplicativo_Operacao/Flutter/Executar-Validar-Projeto.bat) | Roda `flutter analyze --no-pub lib test` + `flutter test --no-pub` |
| **Compilar APK Release Ofuscado** | [Executar-Compilar-Flutter.bat](file:///C:/Projetos/Aplicativo_Operacao/Flutter/Executar-Compilar-Flutter.bat) | Valida trava `versionCode` (`G7`) + Gate antes de gerar `dist\MSGAS_Servico_de_Campo.apk` e arquivar `releases\v<versao>\` |

### Política de Rollback Forward-Fix (`G7`) & Keystore Externo
- **Nunca desinstalar em campo para fazer downgrade:** no Android, instalar um `versionCode` menor exige desinstalar o APK e apaga `filesDir/` (rascunhos, fotos e fila offline). Por isso, qualquer rollback de emergência em campo é feito via **Forward-Fix**: checkout da tag estável anterior no monorepo (`ex.: git checkout flutter-v3.3.1`), incremento apenas do `versionCode` em `pubspec.yaml` para um número maior que `releases\ultimo_version_code.txt` e compilação normal com a mesma chave.
- **Trava automática & Arquivo de Releases:** [Executar-Compilar-Flutter.bat](file:///C:/Projetos/Aplicativo_Operacao/Flutter/Executar-Compilar-Flutter.bat) recusa compilar se `versionCode <= releases\ultimo_version_code.txt` e arquiva automaticamente `APK + mapping.txt + symbols + SHA256SUMS.txt` em `releases\v<versao>\` (pasta ignorada pelo Git).
- **Assinatura Release:** `msgas_release.jks` permanece isolado fora da árvore de código em `%USERPROFILE%\.msgas_keys\msgas_release.jks` (referenciado com `/` em `android\key.properties`, também ignorado pelo Git).
