# SPEC — v3.1.0+22: Diretriz de Segurança, Acesso Rápido (Biometria/PIN Offline), Sessão Persistente & Guardrails Executáveis

## 1. Problema
1. **Acesso em campo:** Toda vez que o técnico fecha o app ou perde sinal de internet, corre o risco de precisar digitar novamente usuário/senha corporativa no IFS10 ou ser barrado quando está sem rede, gerando atrito e atraso no atendimento.
2. **Sessão IFS10 expirando:** Cookies em memória/WebView podem perder sincronia após fechar o app ou expirar por inatividade no servidor (`erp.exemplo.com.br:48080`).
3. **Blindagem de segurança e governança:** Ainda existem lacunas concretas em Android/Build (`allowBackup` aberto, falta de `network_security_config.xml`, fallback de release para `signingConfigs.debug`, ausência de R8/ofuscação, JSONs offline em texto puro em `filesDir` e `badCertificateCallback` sem suporte a pin SHA-256), além da necessidade de transformar as regras de arquitetura e segurança em guardrails automáticos que travem o build em caso de violação.

## 2. Objetivo
Dado um técnico operando em campo (online ou sem internet), permitir desbloqueio rápido do aplicativo por **Biometria/Credencial do Celular** ou **PIN/senha livre** vinculado a **1 único usuário por vez**, com **restauração e renovação automática dos cookies de sessão** e **blindagem de segurança + guardrails executáveis**, sem precisar redigitar a senha do IFS a todo momento nem correr risco de regressão arquitetural.

## 3. Entradas e Saídas
- **Entradas:**
  - Sessão autenticada do técnico no IFS10 (`usuarioSessao` + cookies OAuth/Aurena).
  - Cadastro opcional (ou sugerido pós-login) de **PIN/senha rápida livre** (qualquer combinação de caracteres, `>= 4` chars) e/ou habilitação de **Biometria / Senha do Dispositivo**.
  - Configuração de segurança Android (`AndroidManifest.xml`, `network_security_config.xml`, `build.gradle`, `proguard-rules.pro`).
- **Saídas:**
  - Armazenamento cifrado (`AndroidKeyStore` AES-GCM) do vínculo de acesso rápido (`app_lock_v1.enc`) contendo `usuario`, `pinHash` (SHA-256 + salt), `biometriaAtiva`, `tentativasFalhas` e `atualizadoEmIso`.
  - Arquivos de fila/cache offline (`os_queue_cache.json`, `os_offline_queue.json`, `sync_outbox.json`) cifrados em repouso em `filesDir` com migração transparente de arquivos legados em texto puro.
  - Tela de desbloqueio rápido (`AppLockScreen`) funcional 100% offline.
  - Renovação periódica silenciosa de sessão (`SessionKeepAlive`) + restauração de cookies `SecureCookieStore` ↔ `Dio` ↔ `WebView CookieManager`.
  - Constituição [ARQUITETURA_E_SEGURANCA.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/ARQUITETURA_E_SEGURANCA.md), suíte `test/arquitetura_seguranca_guard_test.dart` e validador `Executar-Validar-Projeto.bat`.

## 4. Regras de Negócio
- **RN01 — Vínculo Único por Aparelho (`AUTH-01`):** Somente **1 usuário IFS** pode ter acesso rápido (Biometria/PIN) salvo no dispositivo por vez. Ao concluir login no IFS10 com um usuário diferente do vinculado, o vínculo antigo é revogado imediatamente e o app oferece vincular o novo usuário.
- **RN02 — PIN / Senha Livre (`AUTH-02`):** O PIN do aplicativo aceita **qualquer caractere** (números, letras ou símbolos), exigindo apenas mínimo de **4 caracteres** (sem espaços nas pontas). É armazenado exclusivamente como `salt + SHA-256` dentro do cofre cifrado `AndroidKeyStore`, nunca em texto puro.
- **RN03 — Biometria / Senha do Dispositivo (`AUTH-03`):** Usa autenticação nativa Android (`BiometricPrompt` com `BIOMETRIC_WEAK | DEVICE_CREDENTIAL` no Android 11+ e fallback `KeyguardManager.createConfirmDeviceCredentialIntent` no Android 6–10) via `MethodChannel` em `MainActivity.kt`, sem adicionar dependências pub externas. Se o aparelho não tiver bloqueio de tela configurado, o PIN livre do app funciona normalmente como único fator local.
- **RN04 — Bloqueio por Tentativas:** Após **5 tentativas erradas consecutivas** de PIN, o vínculo local é bloqueado temporariamente e o técnico deve autenticar novamente via login completo do IFS10 (ou usar Biometria do dispositivo, se ativa e suportada).
- **RN05 — Desbloqueio 100% Offline & Zero Expulsão (`AUTH-05`):** Ao desbloquear com Biometria ou PIN, o app restaura `usuarioSessao` e os cookies cifrados (`SecureCookieStore`) para `Dio` e `CookieManager`. Se não houver internet ou o servidor IFS10 falhar, **não limpa cookies nem volta para o login**: entra direto no app em modo offline com as últimas OS em cache e OS Offline.
- **RN06 — Persistência e Renovação Silenciosa de Sessão (`AUTH-04`):**
  - Na reabertura do app, restaura cookies cifrados antes de qualquer chamada de rede e tenta validar/renovar a sessão em background.
  - Enquanto o app estiver em primeiro plano (`resumed`) e online, um timer de keep-alive a cada **10 minutos** executa um GET leve no IFS10 e regrava os cookies atualizados no `SecureCookieStore`.
  - Se o servidor devolver 401/HTML de login estando online, tenta primeiro sincronizar cookies do `WebView CookieManager` (SSO ativo); só abre o `SessionReauthSheet` se realmente exigir nova senha.
- **RN07 — Blindagem Android & Dados em Repouso (`SEC-01`..`SEC-05`):**
  - `AndroidManifest.xml` com `allowBackup="false"`, `fullBackupContent="false"` e `networkSecurityConfig="@xml/network_security_config"`.
  - `network_security_config.xml` com `cleartextTrafficPermitted="false"`.
  - `IfsClient` com suporte a pin SHA-256 configurável no `badCertificateCallback` (além da restrição de host `erp.exemplo.com.br`).
  - `build.gradle` falha o build release se `key.properties` estiver ausente e ativa `minifyEnabled true` + `shrinkResources true` + `proguard-rules.pro`.
  - `IfsLoginWebView` com whitelist de domínios corporativos e `allowFileAccess: false`.
  - Repositórios de fila/cache offline gravam payload cifrado via `AndroidKeyStore` AES-GCM com fallback de leitura de JSON legado (migração transparente na próxima gravação).
- **RN08 — Governança Executável (`ARQ-01`..`ARQ-05`):**
  - `AppDependencies` centraliza instâncias do app.
  - `test/arquitetura_seguranca_guard_test.dart` valida automaticamente regras `SEC-*` e `ARQ-*` (incluindo teto anti-crescimento de linhas nos arquivos legados e `0` `print(` / `catch (_)`).
  - `Executar-Validar-Projeto.bat` é chamado automaticamente no início do `Executar-Compilar-Flutter.bat`.
- **RN09 — OS Offline somente quando em Modo Offline (`AbrirOsForm`):**
  - Na tela **Abrir OS** (`abrir_os_form.dart`), o botão/opção de criar **OS Offline (Provisória)** **só é exibido quando o app está em modo offline** (`modoOffline == true`), mantendo o fluxo online limpo e sem duplicidade. (Se o técnico tentar criar online e a rede/servidor cair no meio, o fallback offline continua protegendo os dados automaticamente.)
- **RN10 — Vincular OS Offline a uma OS Real que chegou (Pontos somente na Descrição):**
  - No card da OS Offline (`OsOfflineCard`), além de **"Criar OS Nova no IFS"**, o técnico possui o botão **"🔗 Vincular a OS que chegou"** (quando houver OS ativas na fila `"No Celular"`).
  - Ao escolher a OS Real (`#woNo`) da fila:
    - Transfere todos os dados preenchidos offline para o rascunho da OS Real (`dados0800`, `dadosAcomp`, `relatoCampo`, `semRelato`, `pontos`, `pontosNaoTem`, `falhasPainel`, `fotos` locais).
    - **Horários / Pontos somente na Descrição (`ErrDescrLo`):** os 4 pontos batidos offline são marcados como `pontosEditadosManual = true` (não tenta lançar ponto retroativo na aba Lançamento do IFS10), garantindo que todos os horários entrem formatados na Descrição da Falha (`ErrDescrLo`) com o aviso automático para considerar os horários da Descrição.
    - Fotos tiradas offline (OS ou tarefa) e falhas de tarefa são anexadas/enviadas (ou enfileiradas no `SyncEngine`) diretamente na OS `#woNo` / tarefa dela.
    - Permite escolher entre **"Transferir para revisar na OS #woNo"** (padrão seguro) ou **"Enviar tudo e já concluir (`WORKDONE`)"** (pulando criação de OS nova no orquestrador).
    - Após vínculo concluído, remove a OS Offline da fila provisória e grava auditoria `OS_OFFLINE_VINCULADA` no cofre local.

## 5. Casos de Aceite

| Caso | Entrada | Saída Esperada |
| :--- | :--- | :--- |
| **CA01** | Cadastro de PIN livre `"msg@2026"` para usuário `FERNANDO` | Hash com salt salvo cifrado; desbloqueia offline com `"msg@2026"` e rejeita `"errado"`. |
| **CA02** | PIN com menos de 4 caracteres (`"123"`) | Recusado na configuração com mensagem clara. |
| **CA03** | Usuário `FERNANDO` vinculado; depois `ADEMIR` faz login no IFS10 | Vínculo de `FERNANDO` é revogado automaticamente (apenas 1 usuário por vez). |
| **CA04** | 5 tentativas erradas consecutivas de PIN | Conta bloqueada localmente até novo login IFS10 (ou biometria válida). |
| **CA05** | Reabrir app sem internet após fechar completamente | Desbloqueia com Biometria ou PIN, restaura usuário + últimas OS em cache sem expulsar para login. |
| **CA06** | Reabrir app online com cookies anteriores válidos | Restaura cookies cifrados no `Dio` + `CookieManager` e entra direto sem pedir senha IFS. |
| **CA07** | Sessão aberta online por > 10 min | Keep-alive executa ping leve e persiste cookies renovados no `SecureCookieStore`. |
| **CA08** | Queda do servidor (timeout / SocketException) durante keep-alive ou abertura | Cookies preservados (não chamou `limparSessao`), app mantém modo offline. |
| **CA09** | Leitura/escrita de `os_queue_cache`, `os_offline_queue` e `sync_outbox` | Dados persistidos cifrados em repouso; JSON legado pré-existente é lido sem perda e migrado. |
| **CA10** | Auditoria automatizada (`arquitetura_seguranca_guard_test.dart`) | `0` `features/` em `core/`, `0` `catch (_)` e `0` `print(` em `lib/`, `allowBackup="false"`, sem fallback debug em release, `minifyEnabled true`, sem segredos hardcoded, tetos de linhas respeitados. |
| **CA11** | `IfsLoginWebView` recebe tentativa de navegação para domínio externo não corporativo | Navegação bloqueada com log em `AppLogger`. |
| **CA12** | Execução de `Executar-Validar-Projeto.bat` | `flutter analyze --no-pub lib test` = `0 issues` e `flutter test --no-pub` = `100%` passando. |
| **CA13** | Tela `AbrirOsForm` com `modoOffline = false` vs `modoOffline = true` | Opção explícita de criar OS Offline só é renderizada quando `modoOffline = true`. |
| **CA14** | Vincular `OsOfflineRegistro` (com 4 pontos, dados 0800, relato, 1 falha e 2 fotos) à `OS #38950` real | Rascunho da `OS #38950` recebe todos os campos, marca `pontosEditadosManual = true` (horários vão só para a Descrição `ErrDescrLo` sem Lançamento) e vincula fotos/falhas sem criar OS duplicada. |
| **CA15** | Orquestrador executa modo vínculo em OS Real (`remoteWoNo = 38950`) | Pula criação de OS nova (`POST ActiveSeparateSet` = 0 chamadas), sobe fotos/falhas e grava `ErrDescrLo` na `OS #38950`. |

## 6. Fora de Escopo
- Armazenar a senha corporativa do IFS10 em texto puro para auto-preenchimento (proibido por segurança — a renovação usa cookies/SSO oficiais + PIN/Biometria local para desbloqueio offline).
- Adicionar pacotes externos ao `pubspec.yaml` (tudo implementado com Dart + Android nativo).
- Compilar o APK Release automaticamente antes de autorização explícita do usuário.

## 7. Ambiente
- Windows + Flutter SDK (`C:\Automacao\Ferramentas\flutter\bin\flutter.bat`, sempre `--no-pub`).
- Android `minSdk 22`, `targetSdk 34`, Kotlin + `AndroidKeyStore` AES-GCM + `BiometricPrompt`/`KeyguardManager`.
