# PLANO — v3.1.0+22: Segurança, Acesso Rápido (Biometria/PIN Offline), Sessão Persistente & Guardrails

- **Especificação:** [SPEC_v3_1_seguranca_acesso.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/SPEC_v3_1_seguranca_acesso.md)
- **Diretriz Normativa:** [ARQUITETURA_E_SEGURANCA.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/ARQUITETURA_E_SEGURANCA.md)

## 1. Arquitetura da Solução

```text
[Abertura do App]
       │
       ▼
AppLockService (AndroidKeyStore AES-GCM)
  ├── Tem usuário vinculado?
  │     ├── SIM -> AppLockScreen (Digital / Senha do Celular OU PIN livre >= 4 chars)
  │     │            ├── Sucesso (funciona 100% OFFLINE!)
  │     │            │     ├── Restaura usuarioSessao + SecureCookieStore -> Dio + WebView CookieManager
  │     │            │     ├── Se online: valida/renova sessão silenciosamente + inicia SessionKeepAlive (10 min)
  │     │            │     └── Se offline/servidor fora: entra direto no Cache das Últimas OS + OS Offline (NUNCA expulsa)
  │     │            └── 5 erros de PIN -> bloqueio local -> exige login completo IFS10
  │     └── NÃO -> Fluxo normal (Login IFS10 ou Modo Offline se houver cache)
  │                  └── Após login IFS10 bem-sucedido:
  │                        ├── Se mudou de usuário -> revoga vínculo do usuário anterior automaticamente
  │                        └── Oferece ativar Acesso Rápido (Digital + PIN livre)
```

## 2. Arquivos a Criar e Modificar

### A. Acesso Rápido (Biometria / Credencial do Celular + PIN Livre) & Sessão Persistente
- **Modificar:** `android/app/src/main/kotlin/br/com/msgas/app_ifs_flutter/MainActivity.kt`
  - Adicionar métodos no canal nativo `msgas/cofre`: `biometriaDisponivel` e `autenticarDispositivo` usando `BiometricPrompt` (Android 9+/11+ com `BIOMETRIC_WEAK | DEVICE_CREDENTIAL`) e fallback `KeyguardManager.createConfirmDeviceCredentialIntent` (Android 6–8), sem novas dependências Gradle/Pub.
- **Criar:** `lib/core/security/app_lock_service.dart`
  - Gerencia vínculo único (`AppLockConfig`: `usuario`, `pinHash`, `pinSalt`, `biometriaAtiva`, `tentativasFalhas`, `bloqueado`), hash SHA-256 puro em Dart (reaproveitando algoritmo SHA-256/criptografia local sem pacote extra) + cifragem via `SecureStorageChannel` (`AndroidKeyStore` AES-GCM).
  - Regras: mínimo 4 caracteres (qualquer caractere), revogação automática ao trocar de usuário (`vincularOuRevogarPorUsuario`), bloqueio após 5 erros consecutivos.
- **Criar:** `lib/core/ui/app_lock_screen.dart`
  - Tela limpa e de alto contraste com botão principal **"Desbloquear com Digital / Senha do Celular"** (quando disponível/ativo) + campo de **PIN / Senha rápida livre** + ação "Entrar com outra conta IFS".
- **Criar:** `lib/core/network/session_keep_alive.dart`
  - `WidgetsBindingObserver` + timer de 10 minutos que mantém a sessão viva enquanto o app está em primeiro plano e online, salvando cookies atualizados no `SecureCookieStore` e nunca limpando sessão em erro de rede.
- **Modificar:** `lib/core/network/ifs_client.dart`
  - Sincronizar cookies restaurados com `WebView CookieManager`, salvar novos cookies após requisições bem-sucedidas, adicionar validação opcional de pin SHA-256 no `badCertificateCallback` (mantendo restrição a `erp.exemplo.com.br`).
- **Modificar:** `lib/app/app_shell.dart` e `lib/features/configuracoes/presentation/configuracoes_screen.dart`
  - Integrar `AppLockScreen` na abertura e opção de configurar/alterar/desativar PIN livre e Biometria nas Configurações (e sugestão opcional pós-login).
  - Integrar `SessionKeepAlive` no ciclo de vida do `AppShell`.

### B. Blindagem Android, Dados Cifrados em Repouso & WebView
- **Criar:** `android/app/src/main/res/xml/network_security_config.xml` (`cleartextTrafficPermitted="false"`).
- **Criar:** `android/app/proguard-rules.pro` (regras seguras para Flutter, `flutter_inappwebview`, Dio e `MainActivity`).
- **Modificar:** `android/app/src/main/AndroidManifest.xml` (`allowBackup="false"`, `fullBackupContent="false"`, `networkSecurityConfig="@xml/network_security_config"`).
- **Modificar:** `android/app/build.gradle` (remover fallback silencioso de `release` para `signingConfigs.debug`; ativar `minifyEnabled true`, `shrinkResources true` e `proguardFiles`).
- **Modificar:** `lib/core/storage/cofre_dispositivo_service.dart` (wrapper de persistência cifrada `escreverTextoCifrado` / `lerTextoCifradoComFallbackLegado` usando `AndroidKeyStore` AES-GCM para `os_queue_cache.json`, `os_offline_queue.json`, `sync_outbox.json`).
- **Modificar:** `lib/features/placas/presentation/ifs_login_webview.dart` (whitelist de domínios corporativos + `allowFileAccess: false`, `allowUniversalAccessFromFileURLs: false`).

### C. Vincular OS Offline a OS Real & Regra de Tela Offline
- **Criar:** `lib/features/os_movel/domain/os_offline_linker.dart`
  - Função pura `mesclarOsOfflineNoRascunhoReal(...)`: transfere todos os campos (`dados0800`, `dadosAcomp`, `relatoCampo`, `semRelato`, `pontos`, `pontosNaoTem`, `falhasPainel`) para o rascunho da OS Real `#woNo`, marcando automaticamente `pontosEditadosManual[campo] = true` para que os horários batidos offline vão **somente para a Descrição (`ErrDescrLo`)** (com a observação padrão de desconsiderar o Lançamento).
- **Modificar:** `lib/features/os_movel/data/os_offline_sync_orchestrator.dart`
  - Adicionar `vincularESincronizarEmOsReal(...)`: recebe `OrdemMovelItem destino` + `OsOfflineRegistro origem`, preenche `remoteWoNo = destino.woNo` e `remoteTaskSeqPrincipal = destino.taskSeq` no checkpoint (pulando criação de OS nova), sobe fotos e falhas na OS/tarefa real e grava `ErrDescrLo` (com opção de concluir em `WORKDONE` ou deixar no rascunho para revisão).
- **Modificar:** `lib/features/os_movel/presentation/abrir_os_form.dart`
  - Exibir o botão/opção explícita de criar **OS Offline** **somente quando `modoOffline == true`** (mantendo o fallback automático silencioso em caso de queda de rede no meio do envio online).
- **Modificar:** `lib/features/os_movel/presentation/os_offline_card.dart` e `lib/features/os_movel/presentation/os_movel_screen.dart`
  - Adicionar botão **"🔗 Vincular a OS que chegou"** em `OsOfflineCard` abrindo sheet de seleção das OS ativas em `"No Celular"`, com escolha entre **"Carregar no rascunho da OS para revisar"** ou **"Enviar fotos/dados e concluir agora"**.

### D. Arquitetura, Injeção & Guardrails Executáveis
- **Criar:** `lib/app/app_dependencies.dart` (container leve centralizando `IfsClient`, `CofreDispositivoService`, `AppLockService`, `SyncEngine`, `OsQueueRepository`, `OsOfflineRepository`).
- **Criar:** `test/arquitetura_seguranca_guard_test.dart` (validação automática de `SEC-01..08` e `ARQ-01..05`).
- **Criar:** `test/app_lock_session_test.dart` (testes unitários `CA01`–`CA09`: PIN livre, 1 usuário por vez, 5 erros, desbloqueio offline, keep-alive sem expulsão em queda de rede, migração cifrada).
- **Criar:** `Executar-Validar-Projeto.bat` (roda `flutter analyze --no-pub lib test` + `flutter test --no-pub`).
- **Modificar:** `Executar-Compilar-Flutter.bat` (chamar `Executar-Validar-Projeto.bat` antes do build + adicionar `--obfuscate --split-debug-info=build/symbols` no comando de build — **sem executar a compilação APK** até autorização).

## 3. Dependências
- **Zero dependências novas** no `pubspec.yaml` (100% compatível com build offline `--no-pub`).
- Android SDK nativo já disponível (`compileSdk 34`, `minSdk 22`).

## 4. Riscos e Mitigações
1. **R8 / ProGuard removendo classes do WebView ou MethodChannel:** criar `proguard-rules.pro` com `-keep` explícito para `br.com.msgas.app_ifs_flutter.**`, `com.pichillilorenzo.flutter_inappwebview.**` e plugins Flutter.
2. **Aparelhos Android antigos (API 22–27) sem `BiometricPrompt` nativo:** `MainActivity.kt` checa `Build.VERSION.SDK_INT` e faz fallback seguro para `KeyguardManager` ou informa indisponibilidade para o app usar o PIN livre sem crash.
3. **Migração de filas offline já existentes em texto puro:** `lerTextoCifradoComFallbackLegado` detecta prefixo cifrado (`ENC1:`); se for JSON legado em texto puro, lê normalmente e cifra automaticamente na próxima gravação.
4. **Certificado TLS corporativo renovado no futuro:** `badCertificateCallback` mantém validação estrita de host `erp.exemplo.com.br` + lista configurável de pins SHA-256 (quando a lista estiver preenchida, exige match exato do pin; se vazia, valida host oficial enquanto o pin atual é capturado).

---
> **Aguardando sua aprovação explícita deste plano para iniciar a implementação (Fase 4).**
