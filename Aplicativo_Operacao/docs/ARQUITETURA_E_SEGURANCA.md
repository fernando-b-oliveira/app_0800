# DIRETRIZ OFICIAL DE ARQUITETURA E SEGURANÇA — MSGÁS SERVIÇO DE CAMPO (Flutter)

> **Status:** Normativo e Obrigatório (`v3.1+`)  
> **Escopo:** Todo código Dart (`lib/`), Android nativo (`android/`), testes (`test/`) e scripts de build em `C:\Projetos\Aplicativo_Operacao\Flutter\`.  
> **Validação:** Aplicada automaticamente pela suíte `test/arquitetura_seguranca_guard_test.dart` e pelo gate `Executar-Validar-Projeto.bat` antes de qualquer compilação Release.

---

## 1. Regras de Segurança (`SEC`)

| ID | Regra Obrigatória | Verificação Automatizada |
| :--- | :--- | :--- |
| **SEC-01** | **TLS & Certificate Pinning:** Toda comunicação com `erp.exemplo.com.br:48080` deve usar HTTPS com `network_security_config.xml` (`cleartextTrafficPermitted="false"`). O `badCertificateCallback` **nunca** pode retornar `true` irrestrito (`=> true`); deve restringir ao host oficial e validar o fingerprint SHA-256 do certificado/CA quando configurado. | `arquitetura_seguranca_guard_test.dart` |
| **SEC-02** | **Proteção contra Backup/Extração Android:** `AndroidManifest.xml` deve declarar `android:allowBackup="false"`, `android:fullBackupContent="false"`, `android:networkSecurityConfig="@xml/network_security_config"` e **nunca** conter `android:usesCleartextTraffic="true"`. | `arquitetura_seguranca_guard_test.dart` |
| **SEC-03** | **Criptografia em Repouso (`AndroidKeyStore` AES-GCM):** Cookies de sessão (`SecureCookieStore`), credencial de desbloqueio rápido (`AppLockStore`) e dados sensíveis offline (`os_queue_cache.json`, `os_offline_queue.json`, `sync_outbox.json`) devem ser persistidos cifrados via `MainActivity.kt` (`AndroidKeyStore` AES-256-GCM) com escrita atômica em `SingleThreadExecutor`. | Testes unitários + `MainActivity.kt` |
| **SEC-04** | **Build Release Blindado & Ofuscado:** `android/app/build.gradle` deve falhar o build Release caso `android/key.properties` não exista (proibido fallback silencioso para `signingConfigs.debug`). Release deve habilitar `minifyEnabled true`, `shrinkResources true`, `proguard-rules.pro` e compilação com `--obfuscate --split-debug-info=build/symbols`. | `arquitetura_seguranca_guard_test.dart` |
| **SEC-05** | **WebView Restrito:** `IfsLoginWebView` deve restringir navegação à whitelist corporativa (`erp.exemplo.com.br` e provedor OpenID corporativo) e manter `allowFileAccess: false` e `allowUniversalAccessFromFileURLs: false`. | Revisão + testes |
| **SEC-06** | **Privilégio Mínimo e Exceção Documentada:** `MANAGE_EXTERNAL_STORAGE` permanece como exceção documentada exclusivamente para preservação do backup externo pós-reinstalação em `Downloads/`; dados sensíveis de sessão/PIN nunca saem do cofre privado cifrado (`filesDir`). | `ARQUITETURA_E_SEGURANCA.md` |
| **SEC-07** | **Zero Segredos Hardcoded & Sanitização de Logs:** Proibido commitar/gravar senhas, tokens, cookies ou chaves privadas no código-fonte. Todo log passa obrigatoriamente por `AppLogger`, que redige credenciais, cookies, tokens e payloads Base64. | `arquitetura_seguranca_guard_test.dart` + `arquitetura_offline_v3_test.dart` |
| **SEC-08** | **Regras Invioláveis de Operação IFS10:** Proibido invocar `ActiveSeparate_Finish`, `JtTask_Finish`, `AddJournalEntry` ou enviar `$select` em `ReportInWorkOrderHandling.svc/ActiveSeparateSet`. Limite operacional máximo de encerramento no app é `WORKDONE`. | `os_movel_test.dart` + `arquitetura_seguranca_guard_test.dart` |

---

## 2. Regras de Acesso Rápido, Biometria & Persistência de Sessão (`AUTH`)

| ID | Regra Obrigatória |
| :--- | :--- |
| **AUTH-01** | **Vínculo Único por Aparelho:** Apenas **1 usuário IFS** pode estar vinculado por vez ao acesso rápido (Biometria/Senha do Celular + PIN/Senha rápida do app). Se outro usuário fizer login com sucesso no IFS10, o vínculo do usuário anterior é automaticamente revogado e substituído. |
| **AUTH-02** | **PIN / Senha Rápida Flexível (qualquer texto):** O técnico pode cadastrar qualquer PIN/senha rápida (números, letras ou símbolos, mínimo de 4 caracteres, sem burocracia de formato), armazenado exclusivamente como hash SHA-256 com salt aleatório dentro do armazenamento cifrado (`AndroidKeyStore`). |
| **AUTH-03** | **Desbloqueio 100% Offline:** Tanto a **Biometria/Credencial do Dispositivo** (`BiometricPrompt` / `KeyguardManager` nativo Android) quanto o **PIN/Senha rápida** funcionam sem internet, liberando acesso imediato ao app (últimas OS em cache, criação/edição de OS Offline, medidas RDS, fotos e pontos). Após 5 tentativas inválidas consecutivas de PIN, exigir login completo no IFS10. |
| **AUTH-04** | **Restauração e Keep-Alive Silencioso de Cookies:** Ao reabrir o app (mesmo após fechamento completo), restaurar automaticamente os cookies cifrados (`SecureCookieStore`) para `Dio` e para o `CookieManager` do WebView. Enquanto o app estiver ativo e online, executar keep-alive leve periódico (a cada 10 minutos) gravando qualquer `Set-Cookie` renovado de volta no `SecureCookieStore`. |
| **AUTH-05** | **Nunca Expulsar em Queda de Sinal/Servidor:** Falha de rede, timeout ou indisponibilidade do servidor IFS10 **nunca** limpa os cookies salvos nem expulsa o técnico para a tela de login. O app entra em modo offline/cache preservando todo o trabalho em andamento; somente HTTP 401/HTML de login real (quando online) aciona tentativa de renovação silenciosa e, se necessário, `SessionReauthSheet`. |

---

## 3. Regras de Arquitetura (`ARQ`)

```text
lib/
├── app/                # Bootstrap, AppShell, AppDependencies (injeção centralizada)
├── core/               # Infraestrutura pura: network/, storage/, sync/, logging/, geo/, theme/, ui/
│                       # REGRA: lib/core/ NUNCA importa lib/features/
└── features/           # Módulos de negócio isolados (os_movel/, medidas_rds/, placas/, configuracoes/)
    └── <feature>/
        ├── domain/     # Regras puras, modelos tipados, validadores (sem Flutter/Dio)
        ├── data/       # Repositórios, transporte OData, cache local (recebe IfsGateway injetável)
        └── presentation/ # Telas e widgets (delegam regras a domain/ e IO a data/)
```

| ID | Regra Obrigatória | Verificação Automatizada |
| :--- | :--- | :--- |
| **ARQ-01** | **Direção Única de Dependência:** `lib/core/` **jamais** importa `lib/features/`. | `arquitetura_seguranca_guard_test.dart` |
| **ARQ-02** | **Sem Erros Mudos e Sem `print()`:** `0` ocorrências de `catch (_)` silencioso e `0` `print(` em `lib/`. Toda exceção é registrada via `AppLogger` ou convertida em `IfsError`. | `arquitetura_seguranca_guard_test.dart` + `analysis_options.yaml` |
| **ARQ-03** | **Teto Anti-Monólito (Ratchet):** `lib/main.dart <= 120` linhas. Todo arquivo **novo** deve respeitar `<= 450` linhas (`domain`/`data`) e `<= 650` linhas (`presentation`). Os 4 arquivos legados grandes (`placas_screen.dart`, `os_movel_card.dart`, `medidas_rds_screen.dart`, `os_movel_service.dart`) têm teto travado no tamanho atual — só podem diminuir, nunca crescer. | `arquitetura_seguranca_guard_test.dart` |
| **ARQ-04** | **Injeção Explícita (`AppDependencies`):** Serviços centrais (`IfsGateway`, `CofreDispositivoService`, `SyncEngine`, `AppLockService`, repositórios) devem ser centralizados em `lib/app/app_dependencies.dart` e injetados via construtor. | Revisão + testes com `FakeIfsGateway` |
| **ARQ-05** | **Gate Obrigatório Pré-Compilação:** Nenhum APK Release pode ser gerado sem passar 100% em `Executar-Validar-Projeto.bat` (`flutter analyze --no-pub lib test` com `0` issues + `flutter test --no-pub` com `0` falhas). | `Executar-Validar-Projeto.bat` + `Executar-Compilar-Flutter.bat` |
| **ARQ-06** | **Higiene UTF-8 (Zero Mojibake):** Todo arquivo `.dart` (`lib/`, `test/`) e `.kt` (`android/app/src/main/kotlin/`) deve estar em UTF-8 limpo, sem caracteres de dupla/tripla codificação (`Ã§`, `Ã£`, `Â±`, `ðŸ`, `âœ…`, `\uFFFD`). | `arquitetura_seguranca_guard_test.dart` |
| **ARQ-07** | **Paridade Dart ↔ Kotlin (`MethodChannel`):** Todo método invocado via `invokeMethod('<nome>')` em `lib/` deve possuir handler correspondente `"<nome>" ->` registrado em `MainActivity.kt`. | `arquitetura_seguranca_guard_test.dart` |
| **ARQ-08** | **Compatibilidade Obrigatória `MSG_TEC_AURENA` & Zero HTTP Cru em UI de Placas:** `PlacasService` e `MedidasRdsService` devem priorizar projeções liberadas aos técnicos (`MaintEngApp.svc`, `TechPortalTaskExecution.svc`, `ReportInWorkOrderHandling.svc`) com `LuName='WorkOrder'` para fotos de OS; `placas_screen.dart` e `placas_acoes_tabs.dart` não podem conter chamadas cruas `IfsClient().httpIfs(...)`. | `arquitetura_seguranca_guard_test.dart` + `placas_regressao_test.dart` |
| **ARQ-09** | **Governança `AGENTS.md` & Regressão Acumulativa Obrigatória:** O projeto deve manter `AGENTS.md` na raiz documentando o método de regressão acumulativa (`1 Bug Corrigido = +1 Teste Permanente`), blast-radius e catálogo `BUG-XXX`, com suíte dedicada `test/placas_regressao_test.dart`. | `arquitetura_seguranca_guard_test.dart` |
| **ARQ-13** | **Mutex Único na Outbox:** Toda leitura, mutação e gravação da outbox ocorre exclusivamente via `SyncEngine` sob `SerialAsyncLock` (`salvarSyncJobsBrutos` fora dos adapters autorizados é proibido). | `arquitetura_seguranca_guard_test.dart` |
| **ARQ-14** | **Idempotência e Estratégia de Reconciliação Pós-Crash:** Todo `SyncJobTipo` declara sua `SyncJobEstrategiaReconciliacao` e toda instanciação de `SyncJob` na `lib/` informa `idempotencyKey`. | `arquitetura_seguranca_guard_test.dart` |

---

## 4. Fluxo Obrigatório para Qualquer Alteração Futura

1. Ler obrigatoriamente `AGENTS.md` e `docs/ARQUITETURA_E_SEGURANCA.md`.
2. Criar/atualizar `SPEC.md` / `docs/SPEC_*.md`, `PLANO.md` / `docs/PLANO_*.md` e `TAREFAS.md` / `docs/TAREFAS_*.md` (SDD).
3. Executar backup datado em `backup/` antes de alterações estruturais.
4. Implementar respeitando `SEC-01..08`, `AUTH-01..05` e `ARQ-01..09`.
5. **Regra Inquebrável de Regressão:** Para todo bug corrigido, criar teste automatizado permanente + registrar novo `BUG-XXX` em `AGENTS.md` + caso de aceite no `SPEC.md`. Nunca apagar ou enfraquecer testes existentes.
6. Rodar `Executar-Validar-Projeto.bat` (`0` issues, `100%` dos testes passando).
7. Atualizar `CHANGELOG.md` e `README.md` (links Obsidian `[[Aplicativo_Operacao]]` ↔ `[[GUIA_MESTRE_DE_AUTOMACAO_E_MUDANCA_DE_NOMES]]`).
8. Compilar APK somente após validação integral (`Executar-Compilar-Flutter.bat`).
