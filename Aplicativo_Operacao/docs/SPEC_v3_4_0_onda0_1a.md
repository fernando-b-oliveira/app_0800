# SPEC — Onda 0 + Onda 1a (`v3.4.0+30`): Fundação de Release, Outbox Blindada, Tipagem IFS10, Fila Viva & Campo Extremo

> **Referências Normativas:** [PLANO_BLINDAGEM.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/PLANO_BLINDAGEM.md) (v1.3) · [AGENTS.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/AGENTS.md) · [ARQUITETURA_E_SEGURANCA.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/ARQUITETURA_E_SEGURANCA.md)  
> **Versão Alvo:** `3.4.0+30` (invisível na UI do técnico — consolida Onda 0 + 1a `+28`, Fila Viva `+29` e Blindagem de Campo Extremo + Meta-Mutação `+30` via Forward-Fix `G7`)  
> **Escopo no Plano de Blindagem:** Onda 0 (`0.1`–`0.5`) + Onda 1a (`1.1`–`1.10`) + `BUG-018`/`BUG-019` (`CA-35`–`CA-42`), cobrindo `F04`, `F07`, `F12`, `F20`, `F22`, `F24`, `F27`, `F28`, `F29` (e `F25` como verificação preventiva).

---

## 1. Problema

A auditoria dupla do aplicativo (`v3.3.1+27`) identificou falhas estruturais graves na fila de sincronização offline, no contrato da camada de rede IFS10 e no processo de geração de releases:

1. **Perda silenciosa de jobs e quebra de vínculo de fotos na `SyncEngine` (`F04`):**
   - Em [sync_engine.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/sync/sync_engine.dart#L165-L184), `sincronizarPendentes()` carrega um snapshot `fila` no início do método, monta `ordenados` congelado em memória e grava o snapshot `fila` inteiro de volta em disco (`await salvarJobs(fila)`) após cada job concluído.
   - Qualquer job enfileirado concorrentemente (ex.: técnico lança nova medida ou foto enquanto outro job está no ar) é sobrescrito e perdido no próximo `salvarJobs(fila)`.
   - Quando `_executarCriarOs` ([app_sync_runner.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/app/app_sync_runner.dart#L246-L269)) obtém `WoNo`/`TaskSeq` reais e chama `engine.atualizarJobsDependentes(...)` para gravá-los nos jobs dependentes (`fotoOs`/`fotoTarefa`) em disco, duas falhas acontecem no mesmo lote: (a) a linha 183 imediatamente sobrescreve o disco com o snapshot `fila` antigo (apagando o `WoNo` recém-gravado); (b) a iteração seguinte de `for (final job in ordenados)` continua com a cópia congelada em memória (`woNo = 0`) e falha no mesmo ciclo.
2. **Sobrescrita de job em execução (`F07`):**
   - `enfileirar()` ([sync_engine.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/sync/sync_engine.dart#L108-L127)) substitui incondicionalmente qualquer item com mesma `idempotencyKey`, inclusive se ele estiver sendo transmitido na rede naquele instante — gerando remoção prematura, troca de payload ou envio duplicado.
3. **Ausência de recuperação e risco de duplicação após morte abrupta do processo (`F27`, `F28`):**
   - Introduzir o estado persistido `emExecucao` sem recuperação na inicialização faria um job ficar preso eternamente caso o Android mate o aplicativo durante o HTTP.
   - Por outro lado, recolocar o job como `pendente` após o servidor IFS10 já ter concluído a criação (`criarOs`, `rotaMedida`, `rdsAvulso` ou Etapa 1 de `OsOfflineSyncOrchestrator`) e o app ter morrido antes de salvar o retorno faria o próximo ciclo reenviar o POST às cegas, duplicando OS ou medições. Hoje `buscarOsRecenteAntiDuplicidade` ([os_movel_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_movel_service.dart#L1628-L1650)) só roda se `job.tentativas > 0`, ignora falhas com `catchError`, não filtra técnico/janela temporal/`MchCode` e não detecta ambiguidade.
4. **Contrato HTTP não tipado e sem distinção de erro TLS (`F12`):**
   - `IfsClient` ([ifs_client.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/network/ifs_client.dart#L67)) usa `validateStatus < 600` e devolve `Map<String, dynamic>` (`ok/status/json/erro`), abrindo brecha para erros `4xx`/`5xx` serem tratados como sucesso caso o chamador esqueça de checar `r['ok'] == true`. Além disso, `IfsErrorKind` ([ifs_error.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/network/ifs_error.dart#L1-L11)) não diferencia erro TLS/certificado (`IfsErrorKind.tls`) de ausência de rede (`offline`), contrariando a garantia `G5`.
5. **Corrida de seed XSRF e verificação de sessão (`F16`/sessão):**
   - Múltiplas chamadas simultâneas no arranque ou em lotes disparam vários GETs paralelos de seed de `XSRF-TOKEN` e várias sondas paralelas de `verificarSessaoDetalhada()`.
6. **Processo de release sem proteção forward-fix e exposição local de keystore/backups (`F29`, `F22`, `F24`):**
   - O Android não aceita downgrade de `versionCode` sem desinstalar o app (o que apaga `filesDir/` e os dados de campo). Sem trava automática de `versionCode` crescente e arquivo organizado de artefatos (`APK` + `mapping.txt` + `SHA-256`), um rollback de emergência fica arriscado (`G7`).
   - `msgas_release.jks` e `key.properties` permanecem dentro de `android/`, e `Flutter/backup/` acumula 168 arquivos antigos sem tag git formal da versão estável atual.

---

## 2. Objetivo

Dado um técnico operando em campo sob rede 4G/Wi-Fi instável ou quedas abruptas do aplicativo, garantir execução serializada, recuperável e sem duplicação da fila offline (`SyncEngine`), respostas IFS10 fortemente tipadas e processo de release com forward-fix auditável, sem alterar nenhuma tela ou fluxo operacional do técnico.

---

## 3. Entradas e Saídas

- **Entradas:**
  - Outbox persistida em `filesDir/dados_app/sync_outbox.json` (schema legado `v3.3.1` ou `v3.4.0`), fila `os_offline_queue.json` e lançamentos RDS (`CofreDispositivoService`).
  - Requisições/respostas HTTP/OData v4 do IFS10 (`https://erp.exemplo.com.br:48080/main/ifsapplications/projection/v1`) ou `FakeIfsGateway` em testes.
  - Metadados de build (`pubspec.yaml`, `releases/ultimo_version_code.txt`, `android/key.properties`, `android/msgas_release.jks`).
- **Saídas:**
  - Lock assíncrono serializado em `lib/core/sync/serial_async_lock.dart`, evolução de `SyncJob` / `SyncEngine` (`lib/core/sync/`), reconciliação pós-crash em `app_sync_runner.dart`, `os_movel_service.dart`, `os_offline_sync_orchestrator.dart` e `medidas_rds_service.dart`.
  - Tipagem `Result<T>` / `IfsResponse<T>` (`lib/core/network/ifs_result.dart`), `IfsErrorKind.tls` (`ifs_error.dart`) e single-flight de XSRF/sessão (`ifs_gateway.dart`, `ifs_client.dart`).
  - Keystore isolado em `%USERPROFILE%\.msgas_keys\` com backup duplo fora do projeto; `releases/ultimo_version_code.txt` e pasta `releases/<versao>/` fora do Git; trava automática no `Executar-Compilar-Flutter.bat`.
  - `.editorconfig` UTF-8, commit/tag `flutter-v3.3.1` no monorepo pai, `.gitignore` endurecido e limpeza segura de `backup/`.
  - Suítes permanentes `test/caracterizacao_ifs_v3_3_test.dart`, `test/sync_outbox_blindagem_v3_4_test.dart` e guardrails `ARQ-13` / `ARQ-14` em `test/arquitetura_seguranca_guard_test.dart`.

---

## 4. Regras de Negócio

- **RN01 — Política Forward-Fix e `versionCode` Estritamente Crescente (`G7` / `F29`):**
  - Todo rollback de APK em produção deve ser feito recompilando o commit/tag da versão estável anterior com um **`versionCode` estritamente maior** que o último distribuído (nunca desinstalar em campo).
  - `releases/ultimo_version_code.txt` armazena o maior `versionCode` já liberado (`27` para `v3.3.1+27`); `Executar-Compilar-Flutter.bat` lê `pubspec.yaml`, bloqueia a compilação se `versionCode <= ultimo_version_code` e, após build verde, arquiva `MSGAS_Servico_de_Campo.apk`, `build/app/outputs/mapping/release/mapping.txt` e o hash `SHA-256` em `releases/v<versao>/`, atualizando `releases/ultimo_version_code.txt`.
- **RN02 — Mutex Único em Toda Mutação da Outbox (`ARQ-13`):**
  - Toda operação de leitura→modificação→gravação da outbox (`enfileirar`, `atualizarJobsDependentes`, `removerPorAlvo`, `reabilitarErrosRegra`, `inicializar` e cada etapa do ciclo `sincronizarPendentes`) deve ocorrer dentro de `_lock.run(...)` (`SerialAsyncLock`, reentrância proibida dentro do mesmo método para evitar deadlock).
  - Chamadas diretas a `salvarJobs` fora de `SyncEngine` são proibidas por guardrail estático (`ARQ-13`), exceto nos testes que fornecem o adapter para o construtor de `SyncEngine`.
- **RN03 — Loop `pull-next` Fresco do Disco e Vínculo de `WoNo` no Mesmo Ciclo (`F04`):**
  - `sincronizarPendentes()` não utiliza snapshot `fila` nem itera sobre `for (final job in ordenados)` pré-carregado.
  - Em cada iteração do loop:
    1. Sob mutex: recarrega a lista atual do disco, seleciona o **próximo** job `status == pendente` elegível (ordenado por `tipo.prioridadeDependencia` e `criadoEmIso`), ignorando jobs com `woNo/taskSeq` dependentes ainda pendentes quando existir job `criarOs` anterior ou bloqueando corretamente por ordem; grava o job selecionado no disco com `status = emExecucao` e `iniciadoEmIso = now`.
    2. Libera o mutex e executa `executarJob(job)`.
    3. Reacquire o mutex, **relê a lista atualizada do disco** (preservando novos jobs enfileirados em paralelo e preservações feitas por `atualizarJobsDependentes`) e aplica somente o delta daquele `job.id`:
       - **Sucesso:** remove `job.id` concluído; se existir `job.sucessor != null`, promove o `sucessor` para job ativo com `status = pendente`, `tentativas = 0`, `possivelmenteEnviado = false`.
       - **Erro:** incrementa `tentativas`; se `sessionExpired` ou `offline` ou `server5xx` ou `tls`, volta para `status = pendente` (mantendo `possivelmenteEnviado` **true** caso o job já estivesse com essa flag ou seja de criação interrompida por queda de rede após início do envio) e interrompe o lote; se `businessRule400`, marca `status = erroRegra` (e se houver `sucessor`, descarta ou promove conforme regra explícita: preserva `sucessor` como `pendente` apenas se o sucessor substituir o payload inválido).
  - Durante a execução de `criarOs`, `AppSyncRunner` chama `engine.atualizarJobsDependentes(...)` após receber o `WoNo` real; na iteração seguinte do `pull-next`, o job `fotoOs`/`fotoTarefa` recém-atualizado é lido fresco do disco **no mesmo ciclo de sincronização**, já com `woNo` e `taskSeq` válidos.
- **RN04 — Proteção de Job `emExecucao` e Fila de `sucessor` (`F07`):**
  - Ao chamar `enfileirar(novo)` para uma `idempotencyKey` já existente na fila:
    - Se o job existente está `status == concluido`: ignora (idempotência).
    - Se o job existente está `status == emExecucao`: **não** o substitui nem o apaga; armazena `novo` no campo `sucessor` do job `emExecucao` (sobrescrevendo apenas eventual `sucessor` anterior ainda não iniciado). Assim que o job em execução terminar com sucesso sob o mutex, o `sucessor` é promovido a job `pendente` na fila e executado na próxima iteração (se em lote ativo) ou no próximo sync.
    - Se o job existente está `pendente` ou `erroRegra`: substitui pelo `novo` preservando a unicidade da chave.
- **RN05 — Recuperação Automática Pós-Crash no Arranque (`F27`):**
  - No método `SyncEngine.inicializar()`, sob mutex, qualquer job persistido com `status == SyncJobStatus.emExecucao` indica que o processo morreu antes da conclusão do ciclo. Ele é automaticamente convertido para `status = SyncJobStatus.pendente`, `iniciadoEmIso = null` e `possivelmenteEnviado = true` (persistindo a correção no disco antes de qualquer sincronização).
- **RN06 — Reconciliação Idempotente Pós-Crash no IFS10 (`F28`, `ARQ-14`, `MSG_TEC_AURENA` & `SEC-08`):**
  - Todo `SyncJobTipo` declara explicitamente sua estratégia de reconciliação (`SyncJobEstrategiaReconciliacao`):
    - `criarOs`: `consultarOsPorChaveNatural`.
    - `rotaMedida`, `rdsAvulso`: `consultarMedicaoPorTimestamp`.
    - `rotaPonto`, `osMovelPonto`, `notaInspecaoTarefa`, `rotaConcluirEstacao`, `osMovelConcluir`, `fotoOs`, `fotoTarefa`: idempotentes por leitura de estado atual no IFS (`_clockRepo.lerEstadoAtual*`) / sobrescrita de nota / verificação binária ou dedupe já existentes.
  - **Regra para `criarOs` com `job.possivelmenteEnviado == true` (e `OsOfflineSyncOrchestrator` Etapa 1 com `cp.etapaAtual >= 1 && (cp.remoteWoNo ?? 0) <= 0`):**
    1. Antes de enviar qualquer POST de criação, chama `osService.reconciliarOsPosCrash(...)` usando:
       - Diretriz exata formatada (`ErrDescr`);
       - Técnico (`ReportedBy` / `ResourceId` / `ResourceSeq`);
       - Janela temporal baseada no horário de criação/tentativa (`criadoEmIso` / `iniciadoEmIso`, margem de ±15 min contra `RegDate` quando disponível ou janela segura recente);
       - `MchCode` como **filtro opcional** (somente quando preenchido — em chamados `0800`, `MchCode` pode ser vazio!).
    2. Projeções usadas pela consulta GET de reconciliação (100% compatíveis com `MSG_TEC_AURENA` e `SEC-08`):
       - **1ª:** `WorkOrderHandling.svc/WorkOrderSet?$filter=...&$select=WoNo,ErrDescr,Objstate,RegDate,MchCode,ReportedBy&$orderby=WoNo desc&$top=10` (`$select` obrigatório aqui);
       - **Fallback:** `MaintEngApp.svc/ActiveSeparateSet` / `ReportInWorkOrderHandling.svc/ActiveSeparateSet` (**terminantemente SEM `$select`** em `ReportInWorkOrderHandling`, conforme `SEC-08`).
    3. Decisão determinística conforme retorno da reconciliação:
       - **Falha no GET (`offline`, `tls`, `sessionExpired`, `server5xx`, `forbidden403`):** **PROIBIDO** assumir que a OS não existe e prosseguir para `POST`. Deve relançar `IfsError` (ou interromper Etapa 1), mantendo `possivelmenteEnviado = true` para nova tentativa segura.
       - **`0` correspondências após GET `200 OK` confiável:** prossegue normalmente para criação da OS.
       - **`1` correspondência exata:** adota o `WoNo` (e resolve `TaskSeq`/`ExecutionInstanceSeq`), registra auditoria/notificação normalmente e dispara `atualizarJobsDependentes` — zero OS duplicada.
       - **`≥ 2` correspondências ambíguas na janela:** **não** escolhe aleatoriamente e **não** cria outra OS; falha com `IfsError(kind: IfsErrorKind.businessRule400)` orientando *"Encontradas múltiplas OS semelhantes no IFS10 — verifique antes de reenviar"* (transita para `erroRegra` / pausa visível).
  - **Regra para `rotaMedida` / `rdsAvulso` com `job.possivelmenteEnviado == true`:**
    1. Para cada parâmetro ainda pendente do lançamento, consulta `MaintEngApp.svc/EquipmentObjectMeasSet` (fallback `TechPortalMeasurementHandling.svc/MeasurementHistorySet`) para `(Contract, MchCode, ParameterCode)` buscando medição registrada próxima a `RegDate` (±120 s) com mesmo `RecordedValue`.
    2. Se o GET falhar por rede/`5xx`/`401`/`tls`, aborta e mantém `possivelmenteEnviado = true` sem disparar `NewMeasurement`.
    3. Se já constar no IFS10, marca o código em `enviadosCodigos` localmente sem reenviar; só envia `NewMeasurement` se GET `200 OK` confirmar ausência.
- **RN07 — Retrocompatibilidade Bidirecional de Outbox (`G7` / §5.3):**
  - `SyncJob.fromJson` v3.4.0 lê normalmente JSONs da v3.3.1 (campos novos assumem `iniciadoEmIso = null`, `possivelmenteEnviado = false`, `sucessor = null`).
  - No sentido inverso (forward-fix de emergência usando código v3.3.1), o `SyncJob.fromJson` da v3.3.1 já mapeia valores desconhecidos de `SyncJobStatus` (como `'emExecucao'`) para `SyncJobStatus.pendente` (`orElse: () => SyncJobStatus.pendente`) e ignora chaves extras (`iniciadoEmIso`, `possivelmenteEnviado`, `sucessor`).
- **RN08 — Resposta Tipada `Result<IfsResponse<T>, IfsError>` & Classificação `IfsErrorKind.tls` (`F12`, `G5`):**
  - Criar `sealed class Result<T>` (`Ok<T>` e `Err<T>`) e `IfsResponse<T>` contendo `statusCode`, `data`, `json`, `rawText`, `elapsedMs` e `endpoint`.
  - Adicionar `requestTipado(...)` no contrato `IfsGateway` e implementação em `IfsClient` (além de `FakeIfsGateway`).
  - Qualquer resposta HTTP com `status >= 400`, payload HTML de login (`200` `text/html`) ou erro de transporte retorna obrigatoriamente `Err(IfsError)` — **nunca** `Ok`. No adaptador legado `httpIfs`, `ok` é derivado exclusivamente de `result.isOk` (impossibilitando que status `>= 400` retorne `ok: true`).
  - Em `ifs_error.dart`, incluir `IfsErrorKind.tls` com mensagem amigável alinhada à `G5` (*"Rede bloqueando conexão segura TLS — troque para 4G ou verifique o Wi-Fi."*). Classificar `HandshakeException`, `TlsException`, `CertificateException` e `badCertificate` como `IfsErrorKind.tls` (sem apagar cookies locais e distinto de `offline`), com `abortaCascata == true`. Nota: `erroRecuperavelOffline(e)` deve manter `false` para `tls` para não ocultar aviso de proxy SSL ao técnico, enquanto o `SyncEngine` interrompe o lote preservando os jobs na fila como `pendente` (sem perda de dados).
- **RN09 — Lock Single-Flight de Seed XSRF e Verificação de Sessão (`IfsClient`):**
  - `IfsClient` mantém `_seedXsrfEmVoo: Completer<void>?` e `_verificacaoSessaoEmVoo: Completer<Map<String, dynamic>>?`.
  - Múltiplas chamadas simultâneas que precisem semear `XSRF-TOKEN` ou executar `verificarSessaoDetalhada()` aguardam a mesma operação em voo em vez de disparar requisições HTTP duplicadas ao IFS10, limpando o `Completer` em `finally`.
- **RN10 — Keystore Fora da Árvore de Código (`F22`):**
  - Fazer backup cifrado da chave `msgas_release.jks` + `key.properties` em **2 locais** fora do projeto antes de mover.
  - Mover `msgas_release.jks` de `android/` para `%USERPROFILE%\.msgas_keys\msgas_release.jks`.
  - Atualizar `android/key.properties` usando **barras normais (`/`)** no `storeFile` (`C:/Users/usuario/.msgas_keys/msgas_release.jks`) para compatibilidade exata com `java.util.Properties.load()` em `android/app/build.gradle` no Windows.
  - Validar `Executar-Compilar-Flutter.bat` completo após a movimentação.
- **RN11 — Higiene UTF-8, Commit/Tag Estável & Limpeza de `backup/` (`F24`, `F25`):**
  - Criar `.editorconfig` na raiz de `Flutter/` forçando `charset = utf-8` e finais de linha consistentes (`lf` para `.dart`/`.kt`/`.md`/`.xml`, `crlf` para `.bat`).
  - Endurecer `C:\Projetos\.gitignore` e `Flutter/.gitignore` incluindo `**/releases/`, `**/*.jks`, `**/*.keystore`, `**/key.properties`.
  - Antes de remover `Flutter/backup/`, realizar commit limpo do estado `v3.3.1+27` no monorepo `C:\Projetos\.git` e aplicar tag `flutter-v3.3.1`; só após a tag removem-se os arquivos antigos de `Flutter/backup/`.

---

## 5. Casos de Aceite

| Caso | Entrada / Ação | Saída Esperada |
| :--- | :--- | :--- |
| **CA-27** | Execução da Onda 0 (`ultimo_version_code.txt = 27`, tentativa de build com `versionCode <= 27`, tentativa válida com `28`, suíte `caracterizacao_ifs_v3_3_test.dart`) | Script de compilação recusa `versionCode <= 27`; após build válido com `28`, arquiva `APK + mapping.txt + SHA-256` em `releases/v3.4.0+28/` e atualiza contador para `28`. Testes de caracterização congelando payloads atuais de OS, mídia, RDS e Placas `MSG_TEC_AURENA` passam 100%. |
| **CA-28** | Teste de concorrência com 1.000 iterações alternando `enfileirar` + `atualizarJobsDependentes` enquanto `sincronizarPendentes` está executando em paralelo; e lote contendo `criarOs` (`WO_OFF_1`) + `fotoOs` (`woNo = 0`) | Zero jobs perdidos ou sobrescritos nas 1.000 iterações; no mesmo ciclo de `sincronizarPendentes`, após `criarOs` retornar `WoNo = 39100`, `fotoOs` lê o payload atualizado do disco e sobe para `WO_NO=39100` sem rodar com `woNo = 0`. |
| **CA-29** | `Job A` (`idempotencyKey = 'RDS_ST_1'`, payload v1) está `emExecucao` (simulado com `Completer`); enquanto isso `enfileirar` recebe `Job A v2` com mesma `idempotencyKey` | `Job A v1` conclui sem ter seu payload trocado no meio; `Job A v2` não é descartado nem duplica envio paralelo — fica salvo em `sucessor` e é promovido para `pendente` (rodando em seguida) assim que v1 conclui. |
| **CA-30** | Simulação de crash (`emExecucao` no disco ao chamar `inicializar()`) + 4 cenários pós-crash de `criarOs`/`rotaMedida`/`OsOfflineSyncOrchestrator`: (a) OS única encontrada no IFS10; (b) 0 OS encontradas (`200 OK`); (c) `≥ 2` OS ambíguas; (d) GET de reconciliação falha (`500`/`401`/`offline`) | `inicializar()` restaura `emExecucao` para `pendente` com `possivelmenteEnviado = true`. Na reconciliação: (a) adota `WoNo` existente (inclusive `0800` sem `MchCode`) e atualiza dependentes sem criar 2ª OS; (b) cria normalmente; (c) trava em `erroRegra` sem duplicar; (d) aborta com `IfsError` mantendo `possivelmenteEnviado = true` (zero duplicação); medições já presentes em `EquipmentObjectMeasSet` são marcadas localmente sem repetir `NewMeasurement`. |
| **CA-31** | Desserialização cruzada: JSON da outbox `v3.3.1` carregado pela `v3.4.0`, e JSON da outbox `v3.4.0` (`status: 'emExecucao'`, `possivelmenteEnviado: true`, `sucessor: {...}`) carregado pelo parser de `v3.3.1` | Zero exceções na migração nos dois sentidos; campo desconhecido `emExecucao` vira `SyncJobStatus.pendente` quando lido pelo algoritmo anterior (compatibilidade `G7`). |
| **CA-32** | Respostas simuladas com HTTP `400`, `403`, `404`, `500`, `200` com `text/html` e exceção `HandshakeException` / `TlsException` via `requestTipado` e adaptador `httpIfs` | `requestTipado` devolve `Err(IfsError)` em todos os casos `>= 400`, HTML e erro de rede; `httpIfs` nunca retorna `ok: true` para status `>= 400`; erro TLS classifica `IfsErrorKind.tls` com mensagem `G5`, sem confundir com `offline`. |
| **CA-33** | Disparo paralelo (`Future.wait`) de 5 chamadas `verificarSessaoDetalhada()` e 5 chamadas `httpIfs('POST', ...)` sem `xsrfToken` prévio | Gateway subjacente recebe exatamente **1** sonda de sessão e **1** requisição de seed XSRF em voo; todas as 5 chamadas recebem o resultado consistente da única execução. |
| **CA-34** | Auditoria de keystore, guardrails `ARQ-13`/`ARQ-14`, `.editorconfig` e limpeza de `backup/` após tag `flutter-v3.3.1` | `android/msgas_release.jks` ausente da árvore do repo; `storeFile` com `/` em `android/key.properties`; build release assinado passa 100%; `ARQ-13` e `ARQ-14` verdes no `Executar-Validar-Projeto.bat`; `.gitignore` cobre segredos e `releases/`; `Flutter/backup/` limpo após tag Git. |
| **CA-35** | Boot do app (`AppShell`) ou disparo antecipado de `sincronizarPendentes()` sem abrir a aba OS com job previamente preso em `emExecucao` após crash (`test/sync_engine_fila_viva_v3_4_test.dart`, teste `CA-34`) | `SyncEngine` executa recuperação pós-crash no boot e no início do primeiro sync mesmo sem montar a aba OS; job travado é reprocessado e concluído. |
| **CA-36** | Chamada de `SyncEngine.inicializar()` no meio de um envio ativo (`emExecucao`) após a aba OS ser montada (`test/sync_engine_fila_viva_v3_4_test.dart`, teste `CA-35`) | Recuperação pós-crash executa apenas 1x por instância do processo (`_recuperacaoPosCrashFeita`); job em execução real permanece `emExecucao` com `possivelmenteEnviado == false`. |
| **CA-37** | Lote com `criarOs` falhando em `erroRegra`, jobs dependentes (`fotoOs`, `osMovelConcluir`) ainda com `woNo == 0` e conclusão independente `CONCLUIR_Y` de outra OS (`test/sync_engine_fila_viva_v3_4_test.dart`, teste `CA-36`) | Dependentes sem `WoNo` lançam `IfsErrorKind.aguardandoDependencia`, são pulados apenas naquela rodada sem gastar tentativa (`tentativas == 0`) e sem bloquear `CONCLUIR_Y` (fim do bloqueio head-of-line). |
| **CA-38** | Dependente previamente marcado em `erroRegra` com `woNo == 0` após a criação bem-sucedida da OS no IFS10 (`test/sync_engine_fila_viva_v3_4_test.dart`, teste `CA-37`) | `atualizarJobsDependentes` injeta `WoNo` real e `novaChaveAlvo` (`WO_<id>`) inclusive em dependentes em `erroRegra`, zera `tentativas`/`ultimoErro` e devolve para `SyncJobStatus.pendente`. |
| **CA-39** | Campo extremo G1/G2 (`normalizarValorMedida` com `"12.345,67"`, `"- 0,850"`, `"NaN"`/`"Infinity"`, apóstrofos OData `"CAIXA D'ÁGUA"` e emojis UTF-16 em 2.000 chars) | `normalizarValorMedida` aceita formato PT-BR/US válido e rejeita não-finitos; `reconciliarOsPosCrash` (case-insensitive), RDS, Placas e `os_movel_service.dart` escapam `'` sem quebrar OData; `truncarTextoUtf16Seguro` preserva UTF-8 válido (`bateria_campo_extremo_caos_test.dart`). |
| **CA-40** | Foto apagada/inexistente ou de `0` bytes na fila ao lado de `rdsAvulso` e `osMovelConcluir` válidos (`G3`) | Pré-validação em `AppSyncRunner` + `classificarErroIfs` classificam `FileSystemException`/`TypeError`/`FormatException` como `businessRule400`, isolando as fotos inválidas em `erroRegra` sem travar os demais itens da fila. |
| **CA-41** | 5 cliques simultâneos de luva em `OsOfflineSyncOrchestrator.sincronizarUma`, 50 corridas em `OsOfflineRepository`, quedas nas etapas `1..6`, tormenta 4G (300 eventos) e fuzzing de 500 JSONs corrompidos (`G4..G6`) | Single-flight `_emVooPorId` cria apenas 1 OS; mutex + isolamento de item podre preservam os 50 itens válidos; `maiorEtapaAnterior` e `rethrow` de `abortaCascata` garantem retomada com zero duplicidade em todas as etapas; fuzzing com zero `TypeError`. |
| **CA-42** | Bateria de testes em cima dos testes (`test/meta_auditoria_e_mutacao_test.dart`): auditoria estrutural de todos os `*_test.dart` + 10 mutantes sabotados | Todos os arquivos `*_test.dart` possuem `expect >= test`, zero `skip:`, zero `Random()` sem seed e zero `catch (_)` executável; rastreabilidade completa `BUG-001..020` / `CA-27..43`; **10/10** mutantes sabotados detectados e reprovados. |
| **CA-43** | Paridade **Atribuição & Despacho (Extensão IFS2) vs App Móvel** (`BUG-020`): `FERNANDO` (`ResourceSeq: 300`, `\rFERNANDOA`, `UserId: null`), `<ERROR>ODP_SERIALIZATION_ERROR</ERROR>`, PT-BR `CompletedAssignmentsSet`, prioridade `ONROUTE > ASSIGNED` e cache por usuário | `identificarTecnicoLogado` resolve `\r`/`ResourceSet`; `IfsClient` converte `<ERROR>` HTTP 200 em `server5xx` acionando fallbacks; listagem replica exatas OS ativas (`#38397` e `#36930` com `ONROUTE`) em ordem `woNo desc` filtrando outros técnicos/encerradas; `OsQueueRepository` isola snapshot por usuário (`test/os_atribuicao_despacho_regra_test.dart`). |

---

## 6. Fora de Escopo

- **Mudanças de rede/TLS estrito (`Onda 1b` / `v3.4.1`):** remoção de `badCertificateCallback`, `ServerTrustAuthResponseAction.CANCEL` e remoção de `src="user"` (ficam estritamente para a `v3.4.1` após validação da §8 em Wi-Fi corporativo e 4G).
- **Permissões Android, SAF automático, fotos Placas base64 → arquivo, `minSdk 23`, remoção de `Documents/`:** ficam para a **Onda 2** (`v3.5.x`).
- **Banco SQLite (`sqflite`) e `SyncForegroundService`:** ficam para a **Onda 3** (`v4.0.0`).
- **Quebra de God Files, Controllers e remoção final de todos os `Map<String, dynamic>`:** ficam para a **Onda 4** (`v4.1+`).
- Adicionar novas dependências externas ao `pubspec.yaml` (`--no-pub` preservado).

---

## 7. Ambiente

- **Sistema Operacional:** Windows (PowerShell + scripts `.bat`).
- **Flutter / Dart SDK:** `Flutter 3.24.5` · `Dart 3.5.4` (`C:\Automacao\Ferramentas\flutter\bin\flutter.bat`, sempre `--no-pub`).
- **Android Build:** `compileSdk 34`, `targetSdk 34`, `minSdk 22` (inalterado na Onda 1a), Gradle + R8/ProGuard + `--obfuscate`.
- **Controle de Versão:** Monorepo Git em `C:\Projetos\.git` usando tags prefixadas (`flutter-v3.3.1`, `flutter-v3.4.0`).
