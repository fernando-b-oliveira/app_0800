# PLANO — Onda 0 + Onda 1a (`v3.4.0+28`): Fundação Forward-Fix, Outbox Blindada, Tipagem IFS10 & Lock de Sessão

- **Plano Macro de Referência:** [PLANO_BLINDAGEM.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/PLANO_BLINDAGEM.md) (v1.3)
- **Especificação SDD (Fase 1):** [SPEC_v3_4_0_onda0_1a.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/SPEC_v3_4_0_onda0_1a.md) · [SPEC.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/SPEC.md) (`CA-27`–`CA-34`)
- **Constituição & Diretrizes:** [AGENTS.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/AGENTS.md) · [ARQUITETURA_E_SEGURANCA.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/ARQUITETURA_E_SEGURANCA.md)
- **Escopo:** Entregar `Onda 0` + `Onda 1a` (`v3.4.0+28`) com **zero alteração de UI/TLS** (mudanças de rede TLS ficam isoladas para a `v3.4.1` na `Onda 1b`, conforme garantia `G8`).

---

## 1. Arquitetura da Solução e Fluxos

### 1.1 Máquina de Estados & Ciclo `pull-next` da Outbox (`SyncEngine`)

```mermaid
flowchart TD
    Boot["inicializar() sob SerialAsyncLock"] --> Heal{"Job com status == emExecucao?"}
    Heal -- Sim --> MarkCrash["Regrava status = pendente + possivelmenteEnviado = true + iniciadoEmIso = null"]
    Heal -- Nao --> Ready["Outbox pronta"]
    MarkCrash --> Ready

    Enq["enfileirar(novo) sob SerialAsyncLock"] --> Exists{"Existe mesma idempotencyKey?"}
    Exists -- "concluido" --> Ignore["Ignora (idempotente)"]
    Exists -- "emExecucao" --> QueueSucc["Anexa novo em sucessor (nao altera job em voo)"]
    Exists -- "pendente / erroRegra / ausente" --> SaveNew["Insere ou substitui na fila e salva"]

    SyncStart["sincronizarPendentes() -> Loop pull-next"] --> PickLock["Adquire lock -> relê disco -> escolhe 1o job elegivel"]
    PickLock --> Any{"Ha job pendente elegivel?"}
    Any -- Nao --> EndLoop["Libera lock e emite SyncBatchResult"]
    Any -- Sim --> MarkRun["Marca emExecucao + iniciadoEmIso -> salva -> libera lock"]
    MarkRun --> Exec["Executa job fora do lock (ex.: reconciliacao + POST + atualizarJobsDependentes)"]
    Exec --> DeltaLock["Readquire lock -> relê lista FRESCA do disco"]
    DeltaLock --> OkOrErr{"Execucao OK?"}
    OkOrErr -- OK --> RemovePromote["Remove job concluido; se tiver sucessor, promove para pendente"]
    RemovePromote --> PickLock
    OkOrErr -- "sessionExpired / offline / server5xx / tls" --> KeepPend["Retorna pendente (preserva possivelmenteEnviado se aplicavel) e pausa lote"]
    OkOrErr -- "businessRule400" --> Mark400["Marca erroRegra + tentativas++ e continua proximo elegivel"]
    KeepPend --> EndLoop
    Mark400 --> PickLock
```

### 1.2 Pipeline HTTP Tipado e Lock Single-Flight (`IfsClient`)

```mermaid
sequenceDiagram
    participant Caller as Chamadores Concorrentes
    participant Client as IfsClient (Single-Flight + Result)
    participant Dio as Dio HTTP IFS10

    par 5 chamadas simultaneas sem XSRF ou sessao
        Caller->>Client: requestTipado / verificarSessaoDetalhada
    end
    Client->>Client: Verifica _seedXsrfEmVoo / _verificacaoSessaoEmVoo
    Note over Client: Completer compartilhado garante 1 unica operacao em voo
    Client->>Dio: GET GetUserDefaults() (unica sonda/seed)
    Dio-->>Client: Headers XSRF-TOKEN + UserId / Status HTTP
    Client-->>Caller: Libera todas as coroutines aguardando

    Caller->>Client: requestTipado(metodo, endpoint)
    Client->>Dio: HTTP Request (validateStatus < 600)
    alt DioException (HandshakeException / TlsException / badCertificate)
        Client-->>Caller: Err(IfsError(kind: tls))
    else DioException (timeout / socket)
        Client-->>Caller: Err(IfsError(kind: offline))
    else status >= 400 ou 200 HTML de login
        Client-->>Caller: Err(classificarErroIfs(...))
    else status 200..299 JSON ou 204
        Client-->>Caller: Ok(IfsResponse(status, json, ms))
    end
    Note over Client: Adaptador legado httpIfs() deriva ok = result.isOk (status >= 400 nunca ok: true)
```

---

## 2. Arquivos a Criar e Modificar (Plano Cirúrgico)

### 2.1 Novos Arquivos

| Arquivo | Finalidade | Observação |
|---|---|---|
| `lib/core/sync/serial_async_lock.dart` | Lock assíncrono FIFO (`run<T>(Future<T> Function())`) sem reentrância interna | ≤ 45 linhas; garante `ARQ-13` |
| `lib/core/network/ifs_result.dart` | `sealed class Result<T>` (`Ok<T>`, `Err<T>`) e `IfsResponse<T>` | ≤ 70 linhas; base para `ARQ-12` |
| `.editorconfig` | Padronização UTF-8, `indent_size = 2`, `lf` em código e `crlf` em `.bat` | Previne mojibake (`F25`) |
| `releases/ultimo_version_code.txt` | Registra o maior `versionCode` liberado (`27` inicial → `28` no build) | Pasta `releases/` ignorada no Git |
| `test/caracterizacao_ifs_v3_3_test.dart` | Onda 0.5: testes de caracterização dos payloads IFS10 atuais (OS, mídia `'WorkOrder'`, RDS `NewMeasurement`, Placas `MSG_TEC_AURENA`) | Congela comportamento homologado antes da refatoração |
| `test/sync_outbox_blindagem_v3_4_test.dart` | Onda 1.10: suíte completa para `CA-28` a `CA-33` (1.000 iterações concorrentes, `WoNo` no mesmo ciclo, sucessor, crash recovery, reconciliação OS/RDS, `Result<T>`/`tls`, single-flight, schema `v3.3.1` ↔ `v3.4.0`) | Regressão permanente acumulada |

### 2.2 Arquivos Modificados

1. **`lib/core/sync/sync_job.dart`** *(hoje 115 linhas)*:
   - Adicionar `SyncJobStatus.emExecucao`.
   - Adicionar `enum SyncJobEstrategiaReconciliacao { consultarOsPorChaveNatural, consultarMedicaoPorTimestamp, idempotentePorEstadoAtual, idempotentePorEtapaOuNota }` e `SyncJobEstrategiaReconciliacao get estrategiaReconciliacao` em `SyncJobTipoX` (`sync_job.dart:14-38`).
   - Adicionar em `SyncJob`: `final String? iniciadoEmIso;`, `final bool possivelmenteEnviado;`, `final SyncJob? sucessor;`.
   - Atualizar `copyWith`, `toJson()` e `fromJson()` mantendo defaults seguros (`possivelmenteEnviado: false`, `sucessor: null`) para ler JSONs de `v3.3.1` sem perda.

2. **`lib/core/sync/sync_engine.dart`** *(hoje 246 linhas)*:
   - Encapsular toda operação de leitura→mutação→salvamento em `_lock.run(...)` (`inicializar`, `enfileirar`, `atualizarJobsDependentes`, `reabilitarErrosRegra`, `removerPorAlvo`, seleção/delta em `sincronizarPendentes`), sem chamar `_lock.run` recursivamente de dentro de método já travado.
   - `inicializar()` (Onda 1.4): converter todo `emExecucao` persistido em `pendente` com `possivelmenteEnviado = true` e `iniciadoEmIso = null`.
   - `enfileirar(novo)` (Onda 1.3): se a mesma `idempotencyKey` estiver `emExecucao`, anexar `novo` em `sucessor` em vez de substituir o job em voo; se estiver `concluido`, manter retorno silencioso; caso contrário, inserir/atualizar.
   - `sincronizarPendentes()` (Onda 1.2): substituir o snapshot `fila` + `for (final job in ordenados)` por loop `pull-next` sob `_lock`:
     - Seleção do próximo elegível respeitando `tipo.prioridadeDependencia` e `criadoEmIso` (evitando rodar `fotoOs`/`fotoTarefa` antes de `criarOs` ou reprocessar job já falho neste lote `tentadosNoLote`).
     - Execução fora do lock, mantendo atualização em disco feita por `atualizarJobsDependentes` intacta.
     - No bloco de delta pós-execução (sob lock, relendo do disco): em sucesso, remove `job.id` e promove `sucessor` (limpando flags de execução); em erro `sessionExpired`/`offline`/`server5xx`/`tls`, volta para `pendente` mantendo `possivelmenteEnviado = true` caso a estratégia do tipo seja de criação (`consultarOsPorChaveNatural`/`consultarMedicaoPorTimestamp`) ou já estivesse marcado; em `businessRule400`, marca `erroRegra` (se houver `sucessor` mais novo, promove `sucessor` para `pendente` substituindo o payload rejeitado).

3. **`lib/app/app_sync_runner.dart`** *(hoje 280 linhas)*:
   - Em `case SyncJobTipo.rotaMedida:` (`L79-87`): se `res.erroCount > 0`, lançar `IfsError` tipado (preservando `offline`/`tls`/`sessionExpired`/`businessRule400`) em vez de `Exception` genérica; passar `verificarDuplicidadeRecente: job.possivelmenteEnviado`.
   - Em `case SyncJobTipo.rdsAvulso:` (`L88-112`): passar `verificarDuplicidadeRecente: job.possivelmenteEnviado` para `rdsService.enviarLancamentoParaIfs(...)`.
   - Em `_executarCriarOs` (`L155-196`): acionar reconciliação sempre que `job.possivelmenteEnviado || job.tentativas > 0`, chamando `osService.reconciliarOsPosCrash(...)` (deixando `IfsError` propagar sem criar 2ª OS quando o GET de reconciliação falhar ou encontrar ambiguidade).

4. **`lib/features/os_movel/data/os_movel_service.dart`** *(hoje 1.651 linhas — teto `ARQ-03` = `1.670`!)* & **`lib/features/os_movel/data/os_ifs_transport.dart`** *(hoje 167 linhas)*:
   - **Atenção ao teto `ARQ-03`:** `os_movel_service.dart` tem apenas 19 linhas de margem até o teto `1.670`. Portanto, a lógica de montagem/filtragem da reconciliação pós-crash será colocada em método dedicado em `OsIfsTransport` (ou helper `reconciliarOsPosCrash` enxuto em `os_movel_service.dart` delegando a query/checagem ao `_transport`), mantendo `os_movel_service.dart <= 1.660` linhas e dentro de `ARQ-03`!
   - Regras do `reconciliarOsPosCrash`:
     - Busca por `WorkOrderHandling.svc/WorkOrderSet?$filter=...&$select=WoNo,ErrDescr,Objstate,RegDate,MchCode,ReportedBy&$orderby=WoNo desc&$top=10` (compatível com `MSG_TEC_AURENA`) e fallback em `MaintEngApp.svc/ActiveSeparateSet` / `ReportInWorkOrderHandling.svc/ActiveSeparateSet` (**sem `$select`** conforme `SEC-08`).
     - `MchCode` entra como filtro adicional **apenas** quando informado e não vazio (preservando compatibilidade com chamados `0800`).
     - Filtra candidatos por `ReportedBy` (quando retornado pela projeção) e janela temporal de ±15 min contra `RegDate` em torno de `referenciaTemporal` (quando disponível).
     - Se nenhuma projeção responder `200 OK`, relança `IfsError` (jamais engole exceção nem assume "não existe").
     - `0` matches em resposta `200 OK` → `null`.
     - `1` match → resolve `taskSeq`/`execSeq` e retorna.
     - `≥ 2` matches → lança `IfsError(kind: IfsErrorKind.businessRule400, status: 400, message: 'Encontradas múltiplas OS semelhantes no IFS10 — verifique antes de reenviar.')`.
   - `buscarOsRecenteAntiDuplicidade` existente (`L1628`) passa a delegar para `reconciliarOsPosCrash` capturando apenas no uso informativo de UI não-crítico, se aplicável.

5. **`lib/features/os_movel/data/os_offline_sync_orchestrator.dart`** *(hoje 422 linhas)*:
   - Na Etapa 1 (`L67-131`), se `woNo <= 0 && cp.etapaAtual >= 1`, executar `osService.reconciliarOsPosCrash(...)` antes de `criarNovaOsComTarefas`; ao encontrar 1 OS existente, adotar `woNo`/`taskSeq`, salvar checkpoint imediatamente em disco e avançar para Etapa 2; se ambíguo ou erro de rede, interromper sem chamar `criarNovaOsComTarefas`.

6. **`lib/features/medidas_rds/data/medidas_rds_service.dart`** *(hoje 1.009 linhas)*:
   - Adicionar `{bool verificarDuplicidadeRecente = false}` em `enviarLancamentoParaIfs` (`L923`) e `_gravarParametroNoIfs` (`L788`).
   - Quando `verificarDuplicidadeRecente == true`, antes de chamar `NewMeasurement` (`L860`), consultar `MaintEngApp.svc/EquipmentObjectMeasSet` (fallback `TechPortalMeasurementHandling.svc/MeasurementHistorySet`) para `(Contract, MchCode, ParameterCode)`:
     - Se GET falhar com erro recuperável (`offline`/`sessionExpired`/`server5xx`/`tls`), lançar `IfsError` abortando sem disparar `NewMeasurement`.
     - Se existir registro com diferença absoluta de timestamp ≤ 120s de `regDateSemMs` e mesmo valor numérico (`(RecordedValue - valor).abs() < 0.0001`), considerar já gravado (pular `NewMeasurement` e registrar no `enviadosCodigos`).

7. **`lib/core/network/ifs_error.dart`** *(hoje 119 linhas)*:
   - Adicionar `tls` ao enum `IfsErrorKind`.
   - Atualizar `abortaCascata` (incluindo `tls`), `mensagemAmigavel` (*"Rede bloqueando conexão segura TLS — troque para 4G ou verifique o Wi-Fi."*) e `classificarErroIfs` para detectar `HandshakeException`, `TlsException`, `CertificateException` e `badCertificate`.

8. **`lib/core/network/ifs_gateway.dart`**, **`lib/core/network/ifs_client.dart`** e **`test/helpers/fake_ifs_gateway.dart`**:
   - Adicionar `requestTipado(String metodo, String endpoint, {dynamic corpo, Map<String, String>? extraHeaders})` retornando `Future<Result<IfsResponse<Map<String, dynamic>>>>` em `IfsGateway`, `IfsClient` e `FakeIfsGateway`.
   - Implementar `_executarSeedXsrfSingleFlight()` (`_seedXsrfEmVoo`) e `_verificacaoSessaoEmVoo` em `verificarSessaoDetalhada()` (`ifs_client.dart:736-777`).
   - No adaptador `httpIfs`, delegar a `requestTipado` convertendo `Ok` → `{'ok': true, ...}` e `Err` → `{'ok': false, ...}` (eliminando qualquer possibilidade de status `>= 400` retornar `ok: true` e detectando exceções TLS no `DioException.error is HandshakeException || TlsException || CertificateException`).

9. **`test/arquitetura_seguranca_guard_test.dart`** *(hoje 224 linhas)*:
   - Adicionar guardrail **`ARQ-13`**: valida que `salvarSyncJobsBrutos(` / `.salvarJobs(` só são invocados em `SyncEngine` e nos adapters declarados (`app_shell.dart`, `os_movel_screen.dart`, `cofre_dispositivo_service.dart`, `test/`).
   - Adicionar guardrail **`ARQ-14`**: valida que `SyncJobTipoX.estrategiaReconciliacao` cobre todos os valores de `SyncJobTipo` no `switch` e que todas as construções `SyncJob(` na `lib/` informam `idempotencyKey:`.

10. **Build, Segurança do Keystore e Governança:**
    - Movimentação fisica (após backup duplo fora da árvore): `android/msgas_release.jks` → `%USERPROFILE%\.msgas_keys\msgas_release.jks` e ajuste de `android/key.properties` com `storeFile=C:/Users/usuario/.msgas_keys/msgas_release.jks`.
    - `Executar-Compilar-Flutter.bat`: adicionar bloco `[0.5/2]` que extrai `versionName` e `versionCode` de `pubspec.yaml`, valida `versionCode > ultimo_version_code.txt` (abortando se menor ou igual), e ao fim copia APK + `build\app\outputs\mapping\release\mapping.txt` + arquivo `.sha256` + `NOTAS.txt` para `releases\v<versao>\`, gravando o novo `versionCode` em `releases\ultimo_version_code.txt`.
    - `Flutter/.gitignore` e `C:\Projetos\.gitignore`: garantir bloqueio para `**/releases/`, `**/*.jks`, `**/*.keystore`, `**/key.properties`.
    - `pubspec.yaml`: `version: 3.4.0+28`.
    - `AGENTS.md` (`BUG-016` concorrência/pull-next `SyncEngine`, `BUG-017` reconciliação pós-crash e tipagem IFS10), `CHANGELOG.md` e `README.md` (documentando política de **Rollback Forward-Fix** + links Obsidian `[[Aplicativo_Operacao]]` · `[[GUIA_MESTRE_DE_AUTOMACAO_E_MUDANCA_DE_NOMES]]`).

---

## 3. Dependências

- **Zero dependências novas** no `pubspec.yaml` (`dio`, `dio_cookie_manager`, `cookie_jar`, `flutter_inappwebview`, `geolocator`, `image_picker`, `shared_preferences` permanecem intocadas).
- 100% compatível com `flutter analyze --no-pub`, `flutter test --no-pub` e `flutter build apk --release --no-pub`.

---

## 4. Riscos Específicos da Entrega & Plano de Volta Segura (`G7`)

| Risco | Prob. | Impacto | Mitigação |
|---|---|---|---|
| Reentrância acidental no `SerialAsyncLock` causar deadlock (ex.: `sincronizarPendentes` chamando `atualizarJobsDependentes` dentro do mesmo lock) | Média | Crítico | `sincronizarPendentes` **sempre libera o lock** antes de chamar `executarJob(job)`; `atualizarJobsDependentes` e `enfileirar` são sempre locks de nível raiz. Validado em teste de estresse (1.000 iterações) |
| Estouro do teto `ARQ-03` em `os_movel_service.dart` (`1651 / 1670` linhas) | Alta se ignorado | Médio (trava build) | Concentrar a lógica pesada de query/filtro de reconciliação em `os_ifs_transport.dart` (167 → ~250 linhas), deixando `os_movel_service.dart` abaixo de `1.665` linhas |
| `Workaround`/crash em `reconciliarOsPosCrash` bloquear abertura legítima de 2ª OS rápida no mesmo minuto | Baixa | Alto | Só aciona reconciliação quando `possivelmenteEnviado == true` ou `tentativas > 0` (nunca em envio limpo inicial de primeira tentativa sem crash), e só considera match com diretriz + técnico + janela temporal |
| Keystore movido quebrar `gradle assembleRelease` por `\` no Windows `Properties` | Alta se ignorado | Alto | Escrever `storeFile` com barras normais `/` (`C:/Users/...`) e rodar `Executar-Compilar-Flutter.bat --nopause` imediatamente após mover |
| Necessidade de rollback em campo após piloto da `v3.4.0+28` | Baixa | Crítico | **Forward-Fix `G7`:** compilar a tag `flutter-v3.3.1` alterando apenas `pubspec.yaml` para `3.4.0+29` (mesma chave `.jks`, versão > 28). O parser `SyncJob.fromJson` da `v3.3.1` já converte `emExecucao` para `pendente` sem perder nenhum dado (`§5.3`) |

---

> [!IMPORTANT]
> > **Gate de Aprovação SDD (Fase 2 → Fase 4):** Conforme o método Spec Driven Development, nenhum código-fonte ou arquivo `.bat`/`.gradle` será alterado até sua confirmação explícita (**"aprovado"**). Ao aprovar, executarei o checklist do [TAREFAS.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/TAREFAS.md) tarefa por tarefa.

---

## Iteração Atual (`v3.5.0+32`) — Campo Pro (RDS Confiável, 0800 Outro, 1º Ponto no Bolso, Cache Delta OS, Histórico do Técnico, Backoff/DLQ & Placas em Arquivo)

- **Especificação:** [SPEC_v3_5_0_campo_pro.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/SPEC_v3_5_0_campo_pro.md) (`CA-44..CA-51`, `BUG-021`, `BUG-022`).
- **Arquitetura em 5 Frentes (validada ao vivo em `MSG_FULL` e `MSG_TEC_AURENA`):**
  1. **`BUG-021` (RDS):** Remover fallback `MeasurementsForObjectHandling.svc/EquipmentObjMeasDlgSet` em `medidas_rds_service.dart` (diálogo virtual que devolve HTTP 201 sem gravar em `EquipmentObjectMeasSet`), tentar resolver `TestPntSeq` em `MeasurementHistorySet` e lançar erro explícito quando não houver persistência real.
  2. **`BUG-022` + 1º Ponto Automático no Bolso:** Incluir chip `Outro` obrigatório em `AbrirOsForm`/`validarDiretrizOs`, persistir preferência do 1º ponto automático (`pref_os_primeiro_ponto_auto_v1`), encadear `criarOs → semearOuMigrarRascunhoOs → osMovelPonto('saida')` no `AppSyncRunner`, priorizar `WorkTaskHandling`/`MaintEngApp` em `OsClockRepository` e manter envio em segundo plano via `SyncForegroundService.kt` (`dataSync`).
  3. **Leveza & Cache Delta de OS:** `executarEmLotesParalelos` (`maxConcorrencia: 3`), `calcularDiffCacheOrdensIfs` e expurgo em `os_atribuicao_regras.dart`, cache de `TecnicoMovel` na sessão e abertura imediata do snapshot na `OsMovelScreen`.
  4. **Hidratação de Histórico (`7d/15d/30d/Data`):** Novo `HistoricoHidratacaoService` (`lib/core/storage/`, zero import de `features/`) com cache de cobertura em `historico_hidratacao_cache.json` e controles em `HistoricoDispositivoView`, consultando exclusivamente endpoints aceitos pelo `MSG_TEC_AURENA`.
  5. **Resiliência Outbox & Mídia:** Backoff exponencial determinístico + DLQ em `SyncEngine`/`SyncJob`, e fotos de Placas migradas para `MediaLocalStore` (`fotoLocalPath`) com retrocompatibilidade `G7` para `fotoBase64`.

---

## Iteração Atual (`v3.5.1+33`) — Hotfix de Campo (`BUG-023` a `BUG-026`)

- **Especificação:** [SPEC.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/SPEC.md) (`CA-52..CA-56`).
- **Frentes Corrigidas:**
  1. **`BUG-023` (`placas_service.dart`):** Reuso de `montarPayloadNovaOsTechPortal` e `montarPayloadNovaOsMaintEngApp` em `abrirOsPlaca`, além de `excluirMidiasObjetoIfs` integrado em `excluirPlacaCompletaIfs`.
  2. **`BUG-024` (`MainActivity.kt`, `media_local_store.dart`, `os_fault_media_repository.dart`):** Leitura de tag EXIF `Orientation` (`0x0112`) e rotação física dos pixels via `ExifInterface` + `Matrix` antes de salvar/enviar.
  3. **`BUG-025` (`os_clock_repository.dart`, `ifs_error.dart`):** Priorização de `MaintEngApp.svc/JtExecutionInstance_Complete` para atribuições MWO baixadas e classificação precisa de `ORA-20110`/`ODP_RESOURCE_NOTFOUND`/`Insufficient privileges` em `status == 0`.
  4. **`BUG-026` (`medidas_rds_screen.dart`):** Atualização automática de `_dataHora` para hoje quando o rascunho restaurado é de dia anterior ou ao trocar de estação.

## Iteração Atual (`v3.5.2+34`) — Hotfix RDS (`BUG-027`)

- **Causa:** `MaintEngApp.svc/NewMeasurement` responde 204 mesmo recusando a medição; a recusa real (`ORA-20105 WRONGDATE`, data futura) só aparece no TechPortal.
- **Arquitetura:** TechPortal primário → MaintEngApp fallback; cada 2xx exige confirmação de leitura em `EquipmentObjectMeasSet` (2 tentativas/800 ms); sem confirmação, erro de regra e a medição permanece na fila.
- **Arquivos:** `medidas_rds_service.dart`, `estacoes_primordiais.dart`, `test/helpers/fake_ifs_gateway.dart`, testes de caracterização.
- **Riscos:** +1 GET por parâmetro enviado (aceitável); filas antigas reprocessam normalmente.

## Proposta (`v3.6.0+35`) — Lançamentos RDS: Pendentes × Enviados + Cancelar no IFS10 (aprovado e implementado em 04/12/2026)

**Problema:** a aba Lançamentos mistura offline e enviados; a lixeira só apaga do celular (a medição continua contando no IFS10) e não há como desfazer um envio errado.

**Arquitetura:**
1. **Guardar o `ValuesSeq` no envio:** o read-after-write do BUG-027 já lê a linha gravada; `LancamentoRdsOffline` ganha `valuesSeqPorCodigo: Map<String,int>` (retrocompatível no `fromJson`). Para lançamentos antigos sem `ValuesSeq`, busca em `EquipmentObjectMeasSet` por MchCode+ParameterCode+RegDate.
2. **Serviço:** `MedidasRdsService.cancelarMedicoesNoIfs(lancamento, codigos)` → `TechPortalMeasurementHandling.svc/MarkAsIncorrect` (endpoint validado em produção com perfil técnico) + releitura confirmando `IncorrectReading`. Nada é apagado do IFS (rastro preservado).
3. **Sem rede:** cancelamento é ação online (interrompe sem marcar nada; técnico tenta de novo). Fila offline de cancelamento fica para iteração futura.
3b. **RDS de OS de estação:** `os_rota_card`/orquestrador gravam via `enviarLancamentoParaIfs`, que persiste em `rdsLancamentos` (id `ROTA_<WoNo>_<TaskSeq>`) — aparecem em Enviados e são canceláveis igual ao avulso.
3c. **Teste ao vivo (perfil técnico, 04/12/2026):** CGR3-PS P_ENT 1.23 → ValuesSeq 385201 → `MarkAsIncorrect` → `IncorrectReading`; última leitura válida permaneceu 20/06/2024. `DELETE` → 500 `ODP_ILLEGAL_STATE` (técnico não apaga).
4. **UI (`rds_lancamentos_list.dart`):** `SegmentedButton` Pendentes | Enviados.
   - Pendentes: como hoje (Lançar, Editar, Excluir local).
   - Enviados: sem Editar/Excluir; botão **Cancelar** abre folha com checkbox por parâmetro + "Cancelar tudo", e diálogo de confirmação listando os valores.
   - Lançamento parcial aparece em Pendentes (com o que falta) e as medidas já enviadas dele podem ser canceladas pela mesma folha.
5. **Histórico:** registra `RDS_CANCELADO` com quem/quando/quais parâmetros.

**Arquivos:** `estacoes_primordiais.dart` (modelo), `medidas_rds_service.dart`, `rds_lancamentos_list.dart`, novo `widgets/rds_cancelar_sheet.dart`, `medidas_rds_screen.dart` (só ligação; teto ARQ-03 de 1380 linhas — hoje 1362, lógica vai para widget/serviço), testes novos `test/rds_lancamentos_cancelar_v3_6_test.dart`.

**Riscos:** cancelar a medição errada (mitigado por confirmação + checkbox + ValuesSeq exato); `MaintEngApp.MarkAsIncorrect` dá 204 falso (por isso só TechPortal + releitura); permissão do técnico já comprovada no teste de 04/12/2026.

**Fora de escopo:** apagar fisicamente medição no IFS; cancelar RDS lançado fora do app.

## Proposta (`v3.7.0+36`) — Histórico IFS de RDS e Caixas de Válvula (todos os técnicos + busca por objeto) — aguardando aprovação

**Problema:** o técnico não consegue ver se uma estação/caixa de válvula já foi lançada hoje por outro colega; a aba Histórico atual mostra só o que saiu do próprio celular (e o "histórico IFS" puxa só o que tem `Criado por <eu>`).

**Validado ao vivo (perfil técnico, 04/12/2026):**
- `MaintEngApp.svc/EquipmentObjectMeasSet?$orderby=ValuesSeq desc` devolve lançamentos de **todos** (ADEMIR, MERIVAN, ALTAIR, FERNANDO…); autor vem em `Remark` = "Criado por X". 1000 linhas/7 dias em ~230 ms (70 objetos).
- Classificação do objeto por `MaintEngApp.svc/EquipmentObjectSet`: `ObjLevel` `ESTAÇÃO` (EMRP 709, EMRPCOM 339, EMRPRES 63, ODO 24, ERP 2…) e caixas de válvula `MchType` `VAL-*` (VAL-REG 555, VAL-BLOQ 506, VAL-CAL 418, VAL-ENT 325, VAL-MULT 75, VAL-ALV 68, VAL-RET 43, VAL-PIL 10).
- Busca `contains(MchName,'ZAHRAN')` funciona e responde rápido (código e nome/endereço).

**Arquitetura:**
1. **Novo serviço** `lib/features/medidas_rds/data/historico_ifs_rds_service.dart`:
   - `ultimosLancamentos({dias: 7, top: 300, filtro})` → `EquipmentObjectMeasSet` ordenado por `ValuesSeq desc`; resolve tipo dos objetos (1 GET em lote em `EquipmentObjectSet` com `MchCode in (...)`, cache em memória/cofre).
   - `buscarObjetos(texto)` → `EquipmentObjectSet` com `startswith(MchCode)` ou `contains(MchName)`, restrito a `ObjLevel eq 'ESTAÇÃO'` ou `startswith(MchType,'VAL')`, `$top=30`.
   - `historicoDoObjeto(mchCode, {pagina})` → `EquipmentObjectMeasSet` do objeto, 100 por página.
   - Agrupamento puro (domínio, testável): mesmas `MchCode` + autor + janela de 10 min = 1 "lançamento" com N parâmetros.
2. **Cache offline:** último feed e últimos 10 objetos consultados no `CofreDispositivoService` (chave nova, retrocompatível), com hora da consulta.
3. **UI** — nova sub-aba **Histórico IFS** no RDS (substitui a aba Histórico atual; o histórico só do celular continua acessível por um chip "Deste celular"):
   - Topo: campo de busca (código/nome/endereço) com sugestões.
   - Abaixo: chips `Todos` | `Estações RDS` | `Caixas de válvula` e feed "Últimos lançamentos no IFS".
   - Card: objeto + nome, tipo, quem lançou, quando, valores (cancelados riscados), toque abre o histórico do objeto.
   - Widget novo `widgets/rds_historico_ifs_view.dart`; `medidas_rds_screen.dart` só troca a sub-aba (teto ARQ-03 1380, hoje 1373).
4. **Somente leitura:** nenhuma escrita no IFS nesta tela.

**Arquivos:** novo serviço, novo widget, domínio de agrupamento (`estacoes_primordiais.dart` ou arquivo novo `historico_ifs_rds.dart`), `cofre_dispositivo_service.dart` (cache), `medidas_rds_screen.dart` (1 linha), testes `test/historico_ifs_rds_v3_7_test.dart`.

**Riscos:** volume (mitigado com `$top` e filtro por data); objetos sem `MchType` (36 estações `null` → classificados por `ObjLevel`); nome do catálogo local difere do IFS (ex.: CGR3-PS no IFS = "POSTO PALUDO & SORDI - PEGORARO") → a tela usa sempre o nome do IFS.

**Fora de escopo:** editar/cancelar lançamentos de outros técnicos; outros tipos de objeto (catódica, odorização fora de estação) — fácil incluir depois via filtro.

## Proposta (`v3.8.0+37`) — Troca de lacre em campo (CA-65..69) — aprovado e implementado em 04/12/2026

### Objetivo (curto)
Técnico troca o lacre pelo app em **4 toques**: `🔒 Trocar lacre` → equipamento → 2 fotos → número → **Confirmar**. Na inspeção de **caixa de válvula** é obrigatório para fechar; nas demais OS é opcional.

### Regras de negócio
| # | Regra |
|---|---|
| R1 | Caixa de válvula (objeto da tarefa com `MchType VAL-*`, OS de operação): concluir a tarefa exige responder **Trocou lacre?** — `Sim` = troca registrada; `Não` = foto do lacre atual. Demais OS: botão opcional, nunca bloqueia. |
| R2 | Tipos/códigos idênticos à extensão: 1/2 `0413759264059LCG`, 3/4 `0413759264311LCG`, Âncora `0400860265000LCG` (teste de paridade com `Extensao_IFS2/modulos/os/comum/lacres.js`). |
| R3 | Número novo: só dígitos, 1–8; duplicado = mesmo código **e** número já instalado/sucateado → bloqueia com mensagem. |
| R4 | Tipo sugerido pelo equipamento (âncora → reguladora/PSV; 1/2 e 3/4 → medidor) e pelo lacre atual; técnico pode trocar. |
| R5 | Nunca mostra ✅ sem **releitura** no IFS (lição BUG-027: `MaintEngApp` dá 204 falso). |
| R6 | Nada é apagado no IFS; antigo vai para **Fora de Operação** (igual à extensão). |
| R7 | Sem permissão (403) não é erro do técnico: a troca fica **"Aguardando escritório"** com fotos + número já na OS; o app conclui sozinho quando possível. |

### Pipeline da troca (cada etapa idempotente: relê antes de agir)
| Etapa | Chamada IFS | Perfil técnico hoje | Conferência |
|---|---|---|---|
| E1 Fotos antigo/novo na tarefa | `TechPortalTaskExecution.svc/CreateAndConnectMedia` (já usado) | ✅ | item na `MediaLibrary` |
| E2 Nota padrão na tarefa | `ModifyInspectionNote` (já usado): `LACRE TROCA <equip> RET <antigo> INST <novo> (<tipo>)` | ✅ | releitura da nota |
| E3 Baixa do novo na OS | requisição (`MaintenanceMaterialRequisitionHandling`, linha ✅) + `ManualIssueAssistantHandling` (fluxo da extensão `LACRE_BAIXAR`) | ❌ 403 → **permissão 1** | `Reference_PartSerialIssueForPlaceSerial` com `OrderNo = OS` |
| E4 Instalar no equipamento | `ReportInWorkOrderHandling.svc/SetOk {Contract, MchCode, ReplacePart, ReplaceSerial, ReplaceMchCode}` | ✅ (testado 99990002) | filho em `MaintEngApp.svc/EquipmentObjectSet` + `PartSerialSet.SuperiorAlternateId` |
| E5 Antigo Fora de Operação | `EquipmentObjectNavigatorHandling.svc/SetOutofOperationSerial` | ❌ 403 → **permissão 2** | `OperationalStatus = Fora de Operação` |

Pré-condição E3: tarefa `RELEASED` (senão ORA-20110) — o app só oferece a troca com a tarefa iniciada.
Ordem fixa E1→E5; parar na 1ª falha; ao retomar, etapas já confirmadas são puladas (estado salvo por etapa).

### Arquitetura (feature isolada, sem inchar telas existentes)
```
lib/features/lacres/
  domain/lacre_regras.dart        # tipos, códigos, validação, duplicado, sugestão de tipo, obrigatoriedade (puro, 100% testado)
  domain/troca_lacre.dart         # TrocaLacre (id, woNo, taskSeq, equip, antigo, tipo, novo, fotos, etapas{E1..E5: pendente|ok|bloqueado|erro}) + JSON retrocompatível
  data/lacres_ifs_service.dart    # leituras (lacres do equipamento, situação do serial) + E1..E5 com releitura; classifica 403 → bloqueado
  data/trocas_lacre_store.dart    # persistência no cofre (mesmo padrão rdsLancamentos)
  presentation/troca_lacre_sheet.dart   # fluxo 4 toques + checklist por etapa
  presentation/lacre_gate.dart          # pergunta "Trocou lacre?" usada no concluir
```
- **Fila offline:** novo `SyncJobTipo.trocaLacre` (prioridade 35: depois da nota, antes das fotos/conclusão), estratégia `idempotentePorEtapaOuNota`; usa mutex/backoff/DLQ existentes. Job `bloqueado` (403) não vai para DLQ: fica em espera e é re-tentado no login/refresh.
- **Gate de conclusão:** `os_rota_estacao_screen._concluir` e conclusão de OS móvel chamam `LacreGate.exigir(tarefa)` antes do job de concluir; retorna `ok` (não é caixa / já respondido) ou abre a pergunta. Mudança de ~5 linhas por tela (respeita ARQ-03).
- **Detecção de caixa de válvula:** `MchType` do objeto da tarefa (`VAL-*`) via `MaintEngApp.svc/EquipmentObjectSet`, com cache; fallback pelo código no início da descrição ("RJGC-030-01 - Inspeção Caixas de Válvula").
- **Lista de equipamentos:** objeto da tarefa + filhos (`SupMchCode`), lacres = filhos com `PartNo *LCG`; recomendação ⭐ = equipamento com lacre ativo do mesmo tipo (regra da extensão).
- **Histórico:** evento `LACRE_TROCADO`/`LACRE_CONFERIDO` no histórico do dispositivo; selo `🔒` no card da tarefa.

### Telas (curto e grosso)
1. Sheet "Trocar lacre": lista de equipamentos com lacre atual (⭐ no topo) → toque.
2. Câmera 2× ("Foto do lacre ANTIGO", "Foto do lacre NOVO").
3. Campo número (teclado numérico) + chips de tipo já marcados → **Confirmar troca**.
4. Checklist ao vivo: Fotos ✅ · Baixa ✅/⏳ escritório · Instalado ✅ · Antigo descartado ✅/⏳ escritório.
Gate (caixa de válvula): "Trocou lacre?" **Sim** → sheet acima · **Não** → 1 foto do lacre atual → conclui.

### Testes (`test/lacres_v3_8_test.dart`, +1 por regra)
Paridade de códigos com a extensão; validação/duplicado; sugestão de tipo; gate (caixa obriga, estação/0800 não; "Não" sem foto bloqueia); pipeline feliz E1..E5 com fake modelando releitura; 204 falso na baixa → não marca ✅; 403 → `bloqueado`, sem DLQ, retoma; retomada pula etapas confirmadas; offline → fila; JSON legado. Meta-auditoria `CA-27..69`.

### Teste ao vivo antes do commit
Repetir na OS 38472/RQJ-002 com o perfil técnico (lacre de teste 99990004+), conferir cada etapa e limpar no final.

### Riscos
| Risco | Mitigação |
|---|---|
| Permissões não liberadas | R7: funciona em modo "Aguardando escritório"; nada quebra |
| 204 falso / gravação parcial | Releitura por etapa + retomada idempotente |
| Lacre fora do estoque do técnico | E3 mostra o local onde o lacre está e orienta (transferência = permissão opcional `MoveInventoryPart`) |
| Caixa sem `MchType` | Fallback pela descrição; dúvida → opcional (nunca trava o técnico indevidamente) |
| Produção irreversível | Confirmação única antes de enviar; testes só com lacres 9999xxxx |

### Fora de escopo
Receber lacre novo no estoque e Nota Livre (escritório/extensão); OCR do número; transferência entre técnicos (fica para quando sair `MoveInventoryPart`).

### Pendências do teste de 04/12/2026
Limpar com login de escritório: 99990001/99990002 (RQJ-002) → Fora de Operação + sucatear; 99990003 (estoque FERNANDO) e linha 3 da requisição 4066; encerrar/cancelar OS 38472.

### Notas de implementação (04/12/2026)
- E1 (fotos) usa a fila `fotoTarefa` existente (foto salva no aparelho antes de enviar); o job `trocaLacre` faz E2..E5.
- Local da baixa igual à extensão: 1/2 e 3/4 no local fixo `RAFAEL`; âncora no local do técnico.
- "Aguardando escritório" usa `IfsErrorKind.aguardandoDependencia` (pula sem contar tentativa, nunca DLQ).
- A conclusão da tarefa mescla as linhas `LACRE ...` na nota, para não apagar o registro ao regravar a nota.
- Descarte do antigo só depois do novo instalado (nunca deixa o equipamento sem lacre ativo no IFS).
- Risco aceito: se a tarefa for concluída com a baixa "aguardando escritório", o escritório faz a baixa/vínculo pela extensão.

## v3.9.0 — Lacre na posse de outro técnico (CA-71) — ✅ aprovado 04/12 e implementado

**Validado ao vivo (login escritório, leitura):** `PartSerialHandling.svc/PartSerialCatalogSet(PartNo,SerialNo).LatestTransaction` = "Recebido no local FERNANDO"; estoque de lacre é quantidade por local (`InventoryPartInStockHandling`); `MoveInventoryPart.svc` com `NewPartLocArray` disponível (mesma chamada do `LACRE_TRANSFERIR` da extensão).

**Arquivos:**
- `lacre_regras.dart`: `posseDoLacre(latestTransaction)` (regex "local X"), `precisaTransferirPosse`.
- `troca_lacre.dart`: campo `posseAnterior` (JSON compatível) + nova `EtapaLacre.transferir` (entre nota e baixa); texto da nota livre com a posse.
- `lacres_ifs_service.dart`: `posseDoLacre(tipo, serial)`; etapa `transferir` = saldo antes → POST NewPartLocArray (1 un., lote do local de origem) → saldo depois (releitura R5); 403 → aguardando escritório.
- `troca_lacre_sheet.dart`: diálogo "Este lacre está na posse de X…" antes de enfileirar.
- Testes: posse própria (sem diálogo/etapa ok direto), posse de outro (transfere e relê), 204 falso (erro), 403 (aguardando), texto da nota.

**Riscos:** técnico precisa de permissão em `MoveInventoryPart` e `PartSerialHandling` (entram no pedido de liberação); sem permissão a troca segue e a etapa fica "Aguardando escritório".