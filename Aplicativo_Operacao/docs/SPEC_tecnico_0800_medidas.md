# SPEC — Correção Login Técnico (`MSG_TEC_AURENA`), Abertura de OS (`0800`/Genérica) e Módulo Offline de Medidas RDS

Data: 24/11/2026 · Projeto: `C:\Projetos\Aplicativo_Operacao\Flutter`

---

## 1. Problema
1. **Login de Técnicos com "No access":** Técnicos de campo (ex.: `SERGIO`, perfil `MSG_TEC_AURENA`) possuem acesso apenas às projeções móveis/de campo e não têm `FND_ADMIN` / `FND_WEBRUNTIME`. Ao logar no app, o WebView abre `/main/ifsapplications/web/` exibindo `"No access"` e `IfsClient.verificarSessaoDetalhada()` testa exclusivamente `ClientContext.svc/CompanyContexts?$top=1` (que devolve HTTP 403), bloqueando o técnico mesmo após autenticação OIDC válida. Além disso, `OsMovelService` dependia de projeções administrativas (`PrepareWorkOrderHandling`, `TransferredTasksWorkAssignmentsHandling`, `MediaPanel`) sem fallback para `MaintEngApp.svc` e `TechPortalTaskExecution.svc`.
2. **Falta de Abertura de OS pelo Celular (`0800` e Genérica):** Técnicos abrem OS de `0800` e precisam poder abrir qualquer OS diretamente no app, escolhendo diretriz, tipo de serviço e adicionando uma ou mais tarefas de trabalho, já caindo automaticamente no dispositivo móvel deles (conforme padrão IFS10 observado nas OS reais do `FERNANDO`: `37462`, `37460`, `36719`, `37965`, `38226`).
3. **Impossibilidade de lançar RDS quando o IFS está fora do ar ou sem internet:** Quando o IFS cai ou o técnico está offline em campo, não há tela mobile simples no app para coletar os parâmetros das **6 estações primordiais** (ERP, ERS 4, UFMS, RITA VIEIRA, UO, ERS 3), marcar `"Não tem"`, escolher data/hora, **pré-salvar localmente** e revisar/editar/enviar depois quando o IFS voltar.

---

## 2. Objetivo
Permitir que **qualquer técnico (`MSG_TEC_AURENA`) ou supervisor (`FND_ADMIN`)** autentique e opere no app Flutter, adicionar uma barra inferior no módulo `OS Dispositivo Móvel` com abertura rápida de OS (`0800` e genérica + tarefas de trabalho + envio automático ao celular) e criar um módulo mobile **offline-first de Medidas RDS** para as 6 estações primordiais com pré-salvamento local e envio posterior ao IFS10.

---

## 3. Entradas e Saídas
- **Entradas:**
  - Sessão autenticada via cookies OIDC / XSRF (`IfsClient`).
  - Formulário de Abertura de OS: modo (`0800` / `Genérica`), diretriz (<= 60 chars), tipo de serviço (`0800`, `ACOMP`, `CORR`, `PREV`, ou vazio), `OrgCode`, `Site`, objeto/TAG opcional, observação opcional, lista dinâmica de tarefas de trabalho (>= 1) e toggle *"Já enviar para meu celular"*.
  - Formulário de Medidas RDS: Data/Hora (default `agora`, editável), Estação Primordial (dropdown com 6 estações), valores por parâmetro (numérico ou botões rápidos de estado `0`/`1`/`2`) + checkbox `"Não tem"`.
- **Saídas:**
  - Persistência local offline em `SharedPreferences` (`medidas_rds_pre_salvos`).
  - Requisições OData v4 JSON no IFS10 compatíveis com `MSG_TEC_AURENA` e `FND_ADMIN`.

---

## 4. Regras de Negócio
1. **Validação de Sessão Multi-Perfil:** `IfsClient.verificarSessaoDetalhada()` testa em cascata: `MaintEngApp.svc/GetUserDefaults()` -> `TechPortalTaskExecution.svc/GetUserDefaults()` -> `ClientContext.svc/CompanyContexts?$top=1`. Qualquer retorno HTTP `200` com JSON válido confirma sessão ativa `'ok'`. No WebView, ao concluir o fluxo OIDC para `/main/ifsapplications/`, valida os cookies imediatamente e entra no app mesmo se a tela web mostrar `"No access"`.
2. **Projeções em Cascata no `OsMovelService`:** Consultas e mutações priorizam projeções liberadas em `MSG_TEC_AURENA` (`MaintEngApp.svc`, `TechPortalTaskExecution.svc`, `WorkTaskHandling.svc`, `WorkAssignmentsHandling.svc`) com fallback automático para projeções de supervisor (`TransferredTasksWorkAssignmentsHandling.svc`, `PrepareWorkOrderHandling.svc`, `MediaPanel.svc`).
3. **Abertura de OS `0800` / Genérica (compatível `MSG_TEC_AURENA` e `FND_ADMIN`):**
   - No modo `0800`, caso a diretriz não comece com `0800`, prefixar `"0800 - "` (truncado em 60 chars para `ErrDescr`) e selecionar `WorkTypeId = '0800'`.
   - Cabeçalho segue o padrão observado no IFS10 respeitando os schemas oficiais no `$openapi`:
     - **`MaintEngApp.svc/ActiveSeparateSet` (1ª tentativa, liberado em `MSG_TEC_AURENA`):** omite `Company` e `ConnectionType` (inexistentes no schema de insert dessa projeção) e envia `FaultRepFlag: 1` (numérico), junto com `Contract`, `OrgCode`, `ErrDescr`, `ReportedBy`, `AuthorizeCode: 'ANDREL'`, `OriginatingSystem: 'MWO'`, `RegDate` ISO sem milissegundos e campos opcionais (`WorkTypeId`, `MchCode`/`MchCodeContract`, `ErrDescrLo`, `PriorityId`).
     - **`TechPortalTaskExecution.svc/NewWorkSet` + `NewWorkVirtual_CreateNewWork` (2ª tentativa, fluxo nativo de técnico):** usa o assistente virtual de Novo Trabalho quando o insert direto em `MaintEngApp.svc/ActiveSeparateSet` falhar.
     - **`PrepareWorkOrderHandling.svc/ActiveSeparateSet` (fallback final supervisor `MSG_FULL`):** mantém o payload completo (`Company`, `ConnectionType`, `FaultRepFlag: true`).
   - Criação ou atualização da(s) tarefa(s) em `JtTaskSet` (`OrderNo = 10, 20, ...`) garantindo pelo menos 1 tarefa e suporte a tarefas extras com payloads específicos por projeção:
     - **`WorkTaskHandling.svc/JtTaskSet`:** inclui obrigatórios `ActualConnectionType: 'Equipment'`, `ReportedConnectionType: 'Equipment'`, `AllowMultipleVisitsDb: false`, `Handover: false`, `ExcludeFromScheduling: false` e `ActualObjectId`/`ActualObjectSite`.
     - **`MaintEngApp.svc/JtTaskSet`:** inclui obrigatório `GenerateNoteMobile: false`, `ExcludeFromScheduling: false` e usa `ObjectId`/`ObjectSite` (em vez de `ActualObjectId`/`ActualObjectSite`).
   - Relato transparente em cascata: `_reqCascata` e criação de OS acumulam os erros de **todos** os endpoints tentados (nunca escondendo a falha da 1ª tentativa atrás de um `Insufficient privileges.` do fallback) e limpam prefixos duplicados `Exception:`.
   - Com toggle ativo, atribui a tarefa ao `ResourceSeq` do usuário logado via `WorkTaskHandling.svc/TransferToMobileWithTaskSeq` (liberado em `MSG_TEC_AURENA`) com fallback de instância + `TransferToMobile`, para aparecer na aba `Minhas OS`.
4. **Medidas RDS Offline — 6 Estações Primordiais:**
   - Estações fixas: `ERP` (`CGR1-ERP`), `ERS 4` (`CGR2-ERS4`), `UFMS` (`CGR2-ERS1`), `RITA VIEIRA` (`CGR2-ERS2`), `UO / VO` (`CGR1-UO`), `ERS 3` (`CGR2-ERS3`).
   - Todo parâmetro possui checkbox `"Não tem"`; quando marcado ou vazio, é ignorado no envio ao IFS.
   - Valores numéricos aceitam vírgula ou ponto (`16,55` -> `16.55`); válvulas aceitam `1` (Aberta) / `0` (Fechada); binários `1` (Sim) / `0` (Não); Odor `0` (Fraco) / `1` (Mod) / `2` (Forte).
   - Data/hora do lançamento é convertida para formato OData v4 sem milissegundos (`yyyy-MM-ddTHH:mm:ssZ`).
   - Envio por item atualiza imediatamente `enviadosCodigos` para suportar retomada parcial sem duplicidade caso a rede caia no meio do lote.

---

## 5. Casos de Aceite
| Caso | Entrada | Saída Esperada |
|---|---|---|
| CA01 | Sessão de técnico `MSG_TEC_AURENA` (sem `FND_ADMIN`, HTTP 403 em `ClientContext.svc`) | `verificarSessaoDetalhada()` testa `MaintEngApp.svc/GetUserDefaults()` / `TechPortalTaskExecution.svc/GetUserDefaults()` e retorna `'ok'` |
| CA02 | WebView OIDC finaliza em página Aurena Web `"No access"` | WebView detecta cookies válidos e conclui login automaticamente |
| CA03 | Modo `0800` com diretriz `"Vazamento Rua A"` | Formata `ErrDescr = "0800 - Vazamento Rua A"` (`<= 60` chars), `WorkTypeId = "0800"` e payload compatível IFS10 |
| CA04 | Cadastro com 2 tarefas de trabalho | Gera lista de tarefas com `OrderNo` 10 e 20; payload válido para envio móvel |
| CA05 | Catálogo de Estações RDS | Contém exatamente as 6 estações primordiais (`CGR1-ERP`, `CGR2-ERS4`, `CGR2-ERS1`, `CGR2-ERS2`, `CGR1-UO`, `CGR2-ERS3`) |
| CA06 | Lançamento RDS com `"16,55"`, um item marcado `"Não tem"` e um já em `enviadosCodigos` | `normalizarValorMedida("16,55") == 16.55`; fila de envio exclui item `"Não tem"`, vazios e códigos já enviados |
| CA07 | Serialização offline (`LancamentoRdsOffline`) | Round-trip `toJson()` -> `fromJson()` preserva estação, data/hora, valores, `"Não tem"` e `enviadosCodigos` |
| CA08 | Regressão Técnico `MSG_TEC_AURENA` sem `MSG_FULL` (`FERNANDO`) abrindo OS `0800`/Genérica | `POST MaintEngApp.svc/ActiveSeparateSet` sem `Company`/`ConnectionType` e com `FaultRepFlag: 1`, fallback nativo `TechPortalTaskExecution.svc/NewWorkSet` + `CreateNewWork`, `JtTaskSet` com obrigatórios por projeção e `_reqCascata` preservando todas as falhas sem `Exception: Exception:` |
| CA09 | Regressão `ORA-20111: WorkType.FND_RECORD_NOT_EXIST` ao selecionar `OS Genérica` | `AbrirOsForm` e `kTiposServicoIfsPadrao` usam apenas códigos reais do IFS10 (`0800`, `ACOMP`, `CONP`, `COPR`, `INSP`, `PREV`, etc.) com sincronização via `MaintEngApp.svc/WorkTypeSet` e `OrganizationSet`, nunca enviando `CORR` |
| CA10 | Regressão `ADEMIR` / `ORA-20110: JtTaskResourceUtil.RESOURCEGRPNULL` ao criar `0800` via `TechPortalTaskExecution` | `TecnicoMovel` resolve `ResourceGroupSeq` (`212`) e `ResourceParentId` (`'TEC'`) via `ResourceConnectionSet`/`ResourceSet`, prioriza `TechPortalTaskExecution.svc/NewWorkSet` antes de `MaintEngApp/ActiveSeparateSet`, nunca envia `ResourceId` sem `ResourceGroupSeq` (com retry `assignToMe: false` se ocorrer `RESOURCEGRPNULL`) e reaproveita `execSeqInicial` em `TransferToMobile` |
| CA11 | Regressão `ORA-20124: Field [START_TIME] is mandatory` no `TechPortalTaskExecution.svc/NewWorkSet` | `montarPayloadNovaOsTechPortal` envia `AllocatedStart`, `AllocatedFinish`, `EarliestStart` e `Duration: 1` (fallback automático `NewWorkOption: 'RequestWork'` sem `ResourceGroupSeq`/`ResourceId`), e `criarNovaOsComTarefas` garante `ErrDescr` via `PATCH MaintEngApp.svc/ActiveSeparateSet` |
| CA12 | Regressão `OS #38293` no perfil `ADEMIR` (`Insufficient privileges.` ao enviar/concluir e cancelar OS aberta no app) | Cabeçalho da OS (`_patchActiveSeparateNoIfs`, `_lerEstadoAtualOs`, `ActiveSeparate_Work`, `ActiveSeparate_Cancel`) prioriza `ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=...)` obtendo `@odata.etag` via `GET` **sem `$select`**, mensagens limpas sem `Exception: Exception:` e cancelamento restrito a OS `criadaNoApp` |
| CA13 | Regressão `OS #38298` no perfil `ADEMIR` (`MSG_TEC_AURENA`) ao marcar `4. Fim` / `Revisar Horários e Marcar Serviço Concluído` (`Insufficient privileges.`) | Conclusão da atribuição usa fluxo nativo `TechPortalTaskExecution.svc` (`MyAssignmentEntity_CompleteAssignment` com `WorkflowConfigId`, `MyAssignmentEntity_Complete`, `CompleteAssignmentWithoutSignOffReq`), `WorkTaskHandling.svc` (`CompleteAssignmentWithoutSignOffReq` / `JtExecutionInstance_Complete`), sem `WorkAssignmentsHandling.svc` (`403`) mascarando erros em `_invocarAcaoExecucaoComCorpo`/`_lerEstadoAtualExecucao`/`executarPontoCampo`/`sincronizarHorariosEConcluirNoIFS`, sem gravar `ActualStart`/`ActualFinish` antes da conclusão na Etapa 1/4 (`patchPreConclusao`) e tarefa `WORKDONE` com fallback `WorkTaskEntity_EndWork` e `ReportInWorkOrderHandling` |

---

## 6. Fora de Escopo
- Integração com estações periféricas fora das 6 primordiais da planilha/RDS nesta iteração.
- Reestruturação da regra de filtro `WORKDONE` já coberta em `test/os_movel_test.dart`.

---

## 7. Ambiente
- Flutter SDK em `C:\Automacao\Ferramentas\flutter\bin\flutter.bat`, Android SDK em `C:\Automacao\Ferramentas\android-sdk`.
- Build via `flutter build apk --release --no-pub` e saída em `dist\MSGAS_Placas_Flutter.apk`.
