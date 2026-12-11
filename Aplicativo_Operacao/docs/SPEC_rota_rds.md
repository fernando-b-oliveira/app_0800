# SPEC — OS de Rota com Ponto Real por Tarefa (`WorkflowConfigId = 2`), Ordem Física da Estação, Aba Corretor de Vazão e Medidas RDS

Data: 27/11/2026 · Projeto: `C:\Projetos\Aplicativo_Operacao\Flutter` · Perfil alvo: `MSG_TEC_AURENA` (`ADEMIR`)

---

## 1. Problema
1. **80,1% das execuções em campo são OS de Rota não suportadas pela UI atual:** Na operação de campo de 2026 (`ADEMIR`: `883` de `1.102` execuções; `OCGR`: `688` OSs de Rota com `RounddefId != null`), as OSs abertas automaticamente pelo PM (`CENTRAL`, `CENTRAL2 #38184`, `PERIF #38188`, `PERIF #38086`, `PERIF2`, `RDSSAB`, `INSP-14`, `ODOPERIF`, `CATOCGR*`, `PEQ*`) chegam com **6 a 14 tarefas**, onde **cada tarefa representa uma estação/local específico (`ActualObjectId`)**.
2. **Colapso em card único, ausência de ordem livre e parâmetros embaralhados:**
   - Hoje [`listarAtribuicoesMoveis`](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_movel_service.dart#L215-L363) colapsa todas as tarefas do mesmo `WoNo` em 1 card único. Na prática (`38086` e `38184`), o técnico **escolhe a ordem das estações no dia**, **bate ponto individual em cada tarefa** (Em Rota → Chegada → Serviço Iniciado → Concluído/Incompleto) e precisa que os campos daquela estação só liberem após **Serviço Iniciado (`WORKSTARTED`)** — inclusive Telemetria.
   - O IFS10 (`EquipmentObjectParamSet`) devolve os parâmetros em **ordem alfabética**, misturando campos da estação com parâmetros do **Corretor de Vazão (CV)** e jogando itens como **SIOP** fora da sequência física em que o técnico caminha e lê na estação (documentado em campo nas anotações de Rita Vieira `CGR2-ERS2`, UFMS `CGR2-ERS1`, Semalo `CGR2-SM` e Posto Mil `CGR2-MI`).
3. **Bloqueios `403` no perfil `MSG_TEC_AURENA`, compatibilidade com o painel de triagem (`Extensao_IFS2`) e chave duplicada:**
   - Em `medidas_rds_service.dart`, `FunctionalObjectHandling.svc` e `EquipmentObjectNavigatorHandling.svc` dão **`403 SE_UNAUTHORIZED`** no `ADEMIR`.
   - Em `os_movel_service.dart`, `TransferredTasksWorkAssignmentsHandling.svc` e `HistoricalWorkOrderHandling.svc` dão **`403`** no `ADEMIR`.
   - Todas as tarefas precisam ter ação direta para **apontar problema** e **anexar foto na própria tarefa (`JtTask` / `TASK_SEQ=<TaskSeq>^`)** e **não na Ordem de Serviço (`WorkOrder`)**, como comprovado nas OSs `38188` e `37936`.
   - O painel desktop (`Extensao_IFS2\modulos\os\`) lê exclusivamente **`JtTask.InspectionNote`** (1 falha por linha, texto limpo) + fotos em **`LuName: 'JtTask'` (`TASK_SEQ=<TaskSeq>^`)** para alimentar a **Triagem de Falhas (`🔍 Triar Falhas`)** quando a OS entra em `WORKDONE`; a sinalização anterior do app gravava em `JtTask.Remark` com prefixo `[FALHA SINALIZADA - ANALISAR | ...]`, ficando 100% invisível no painel.
   - Estações com 2 pontos (`CGR2-ADM02`, `CGR1-WA`) repetem códigos e precisam de chave `(TestPntSeq, ParameterCode)`.

---

## 2. Objetivo
Dado uma OS de Rota (ou com múltiplas tarefas de estação/objeto), permitir ao técnico escolher e executar livremente cada tarefa seguindo o mesmo ciclo real de ponto da OS (`WorkflowConfigId = 2`), travar a edição até **Serviço Iniciado (`WORKSTARTED`)**, abrir automaticamente a estação exata (`ActualObjectId`) na **ordem física usada pelo técnico em campo** (com **SIOP no bloco principal acima** e **Corretor de Vazão (CV) em aba/seção separada** na ordem exata), além de permitir em **toda tarefa** apontar falhas com texto limpo (1 falha por linha) em **`JtTask.InspectionNote`** e **anexar foto diretamente na Tarefa (`JtTask`)** para cair automaticamente na triagem do painel desktop (`🔍 Triar Falhas`).

---

## 3. Entradas e Saídas
- **Entradas (leitura IFS10 validada em `MSG_TEC_AURENA` + ações do técnico):**
  - Atribuições móveis do técnico (`WorkAssignmentsHandling.svc/JtExecutionInstanceSet`, fallback `MaintEngApp.svc/JtExecutionInstanceSet`, e `MaintEngApp.svc/MobileWorkOrderSet`).
  - Cabeçalho da OS via `WorkOrderHandling.svc/WorkOrderSet` (`WoNo`, `ErrDescr`, `Objstate`, `WorkTypeId`, `RounddefId`, `Contract`, `OrgCode`, `MchCode`, `MchCodeDescription`).
  - Tarefas da OS via `WorkTaskHandling.svc/JtTaskSet` (`TaskSeq`, `OrderNo`, `Description`, `LongDescription`, `Objstate`, `ActualObjectId`, `ActualObjectDescription`, `OrganizationId`, `OrganizationSite`, `InspectionNote`, `Remark`).
  - Motivos oficiais de incompleto (`TechPortalTaskExecution.svc/IncompletionCauseSet`) e etapas da tarefa (`WorkTaskHandling.svc/JtTaskStepSet` / `TechPortalTaskExecution.svc/StepsSet`).
  - Parâmetros vivos e última leitura de cada estação via `MaintEngApp.svc/EquipmentObjectParamSet` (fallback `MeasurementsForObjectHandling.svc/EquipmentObjectParamSet` / `TechPortalMeasurementHandling.svc/Reference_EquipmentObjectParam`): `TestPntSeq`, `TestPointId`, `ParameterCode`, `UnitCode`, `LatestRecordValue`, `LastRegistrationDate`.
  - Pontos batidos em cada tarefa, ordem personalizada ▲ / ▼, leituras RDS digitadas (ou `Não tem`), problema/nota da tarefa, etapas e fotos.
- **Saídas:**
  - Transições reais de ponto por tarefa com `WorkflowConfigId: 2`: `Accept`, `StartTravelAssignment`/`Travel` (`ONROUTE`), `ArrivedAssignment`/`Arrived` (`WAITINGATLOCATION`), `StartAssignment`/`StartWork` (`WORKSTARTED`), `Pause*`/`Continue*` (`ONHOLD`), `_concluirExecucaoNoIfs` (`COMPLETED`/`WORKDONE`), e `ClockOutAndIncomplete` / `IncompleteWorkAssignmentWithoutSignOffReq` (`INCOMPLETED`).
  - Medições gravadas em `POST TechPortalMeasurementHandling.svc/NewMeasurement` (fallback `MaintEngApp.svc/NewMeasurement` e fallbacks validados) com `Remark: 'Criado por <USUARIO>'`.
  - Problema/Nota gravados na própria tarefa: **`JtTask.InspectionNote`** (1 falha limpa por linha `\n`, sem prefixos de metadados, máx. `2000` chars) via `PATCH WorkTaskHandling.svc/JtTaskSet` (fallbacks `PATCH TechPortalTaskExecution.svc/WorkTaskSet`, `PATCH MaintEngApp.svc/JtTaskSet` e `POST TechPortalTaskExecution.svc/ModifyInspectionNote` sem `TaskStepSeq: 0`), alimentando automaticamente o painel desktop (`🔍 Triar Falhas`) quando a OS chegar em `WORKDONE` (mantendo `abrirOsDeFalha` vinculada à `TaskSeq` como opção secundária direta quando necessário).
  - Foto da tarefa anexada em **`LuName: 'JtTask'`, `KeyRef: 'TASK_SEQ=<TaskSeq>^'`** (via upload binário `patchBinarioIfs` + `X-IFS-Content-Disposition` com `=`). *(Obs.: botão principal de foto de OSs comuns `0800`/`Acomp.` permanece exclusivo na `WorkOrder`.)*
  - Etapas marcadas (`TaskStepEntity_Complete`/`InComplete`, `JtTaskStep_Complete`/`InComplete`).
  - Persistência offline incremental no `CofreDispositivoService` e histórico completo no dispositivo.

---

## 4. Regras de Negócio
- **RN01 — Detecção de OS de Rota (`ehOsDeRota`):**
  - Toda OS com `RounddefId` preenchido (não nulo/vazio) **ou** com 2 ou mais tarefas possuindo `ActualObjectId` preenchido abre automaticamente no modo **OS de Rota (`OsRotaCard`)**.
  - OSs comuns (`0800`, `Acomp. Emergencial`, genérica) permanecem no `OsMovelCard` existente.
- **RN02 — Estação automática e ordem livre escolhida pelo técnico:**
  - `OrderNo` vem `null` nas OSs de rota reais do IFS10 (`38184`, `38086`), portanto a lista inicial ordena por `(orderNo > 0 ? orderNo : taskSeq)`, **e o técnico escolhe e executa qualquer estação em qualquer ordem**, podendo reordenar com **▲ / ▼** (ordem salva por `WoNo` no `CofreDispositivoService`) e manter mais de uma tarefa aberta em paralelo (`MULTIPLE_WORK_ASSIGNMENTS = true`).
  - Ao expandir qualquer tarefa, o app resolve automaticamente a estação por `(tarefa.organizationSite, tarefa.actualObjectId)` via catálogo local + `MaintEngApp.svc/EquipmentObjectParamSet`, sem seleção manual.
- **RN03 — Ordem física real de inspeção da estação & Separação obrigatória de Corretor de Vazão (CV) vs. SIOP:**
  - Baseado nas anotações reais de campo (`CGR2-ERS2` Rita Vieira, `CGR2-ERS1` UFMS, `CGR2-SM` Semalo, `CGR2-MI` Posto Mil), os parâmetros da estação **não** devem aparecer em ordem alfabética do IFS nem misturados com o Corretor de Vazão:
  - **1) Bloco Principal (sempre visível em cima, na ordem física da estação):**
    1. Energia (`EN_EL` — kWh)
    2. Entrada (`P_ENT` / `21PEN` / `22PEN` → `T_ENT`)
    3. Medidor / Óleo / Operação de cliente (`M_MED`, `2-1LM`, `2-2LM`, `%NO`, `ME_OP`) — quando a estação possuir
    4. Válvulas e **SIOP EM CIMA** (`XVTA`, `XVTB`, `21XVA`, `22XVB`, **`S_A`**, **`S_B`**, **`SOP`**) — **SIOP sempre fica aqui no bloco principal em cima, NUNCA na aba do Corretor de Vazão**
    5. Tramos e Saída (`P_TA`, `P_TB`, `P_AÇ`, `T_SAI`, `PSAI`, `21PS`/`21TS`/`22PS`/`22TS`, `MTER`)
    6. Campos específicos de UO / Odorante / Inspeção / SPC quando ativos (`NIVEL`, `P_TAN`, `P_NIT`, `P_BOM`, `M_INS`, `POTY`, `A_EE`, `WAFE1`/`WAFE2`, `C_TBM`/`C_THT`/`ODOR`/`IOG`, `PTMAX`/`PTMIN`/`PTPRE`/`PTCA`)
    7. Telemetria (`TELEM`) ao final do bloco principal (igualmente bloqueada até `WORKSTARTED`).
  - **2) Aba / Seção Clicável Separada `Corretor de Vazão (CV)` (isolada do bloco principal):**
    - Aparece automaticamente somente quando a estação possuir parâmetros de CV (`V_COR`, `V_NCO`, `PMED`, `T_MED`, `TB` e variantes `21*`/`22*`, `V_NCA`/`V_NCB`, `VC-TA`/`VC-TB`).
    - Não fica misturada ao bloco principal: ao clicar para abrir `Corretor de Vazão (CV)`, exibe os campos **rigorosamente nesta ordem** (ou agrupado por ADM21 / ADM22 nesta mesma ordem quando houver dois medidores):
      1. **Volume Corrigido** (`V_COR`, `21COR`, `22COR`, `VC-TA`, `VC-TB`)
      2. **Volume Não Corrigido** (`V_NCO`, `21NCO`, `22NCO`, `V_NCA`, `V_NCB`)
      3. **Pressão CV** (`PMED`, `21PME`, `22PME`)
      4. **Temperatura CV** (`T_MED`, `21TCV`, `22TCV`)
      5. **Bateria** (`TB`, `21TV`, `22TV`)
  - **3) Filtro por família de rota (`TestPointId`):** rotas RDS pré-selecionam `RDS_PRES*` (chips para `COG`, `I.ODOR`, `INSP`, `Todos`); rotas `ODO*` pré-selecionam `COG`/`I.ODOR`; rotas `CATO*` pré-selecionam SPC.
- **RN04 — Chave única `(TestPntSeq, ParameterCode)` e última leitura:**
  - Suporta múltiplos `TestPointId` com código repetido (`CGR2-ADM02`, `CGR1-WA`) usando `chaveParametro`, mantém compatibilidade retroativa com lançamentos antigos apenas por `codigo`, e exibe `LatestRecordValue` + `LastRegistrationDate` como referência ao lado de cada campo.
- **RN05 — Ciclo completo de ponto por tarefa (`WorkflowConfigId = 2`) + Trava `WORKSTARTED`:**
  - Cada tarefa da rota tem os botões de ponto em tempo real (`WorkflowConfigId: 2`):
    1. **Aceitar** (automático se `ASSIGNED`)
    2. **`1. Em Rota` (`ONROUTE`)**: `MyAssignmentEntity_StartTravelAssignment` / `_Travel`
    3. **`2. Cheguei` (`WAITINGATLOCATION`)**: `MyAssignmentEntity_ArrivedAssignment` / `_Arrived`
    4. **`3. Serviço Iniciado` (`WORKSTARTED`)**: `MyAssignmentEntity_StartAssignment` / `_StartWork` (e atalho 1 toque *"Já estou no local · Serviço Iniciado"*) → grava `WorkStart` e **DESTRAVA** Medidas RDS (principal + Corretor de Vazão + Telemetria), Apontar Problema, Etapas e Fotos daquela tarefa
    5. **Pausar / Retomar (`ONHOLD`, opcional)**: `PauseTravelAssignment` / `ContinueTravelAssignment` / `PauseStartedAssignment` / `ContinuePausedAssignment` (`STOP_TIME` não é exibido pois é `false` em `WorkflowConfigId = 2`)
    6. **`4. Concluir Estação` (`COMPLETED`/`WORKDONE`)**: envia medidas RDS + nota + conclui tarefa
    7. **`Marcar Incompleta` (`INCOMPLETED`)**: `ClockOutAndIncomplete` / `IncompleteWorkAssignmentWithoutSignOffReq` com os **11 motivos oficiais** (`REM`, `NFI`, `REP`, `HOR`, `ROT`, `FMA`, `EME`, `CNF`, `TOM`, `CAU`, `OUT`).
  - **Regra explícita (comprovada na anotação de campo):** enquanto a tarefa NÃO estiver em `WORKSTARTED` (ou `COMPLETED`), todos os campos da estação (inclusive Telemetria e Corretor de Vazão) permanecem **travados** com aviso *"Toque em Serviço Iniciado na tarefa para liberar o preenchimento"*. O módulo avulso **Medidas RDS** (menu principal) permanece 100% livre.
- **RN06 — Etapas/Checklists (`JtTaskStepSet`):**
  - Exibidas apenas quando `steps.isNotEmpty`, permitindo marcar `DONE` ou `NOTDONE`.
- **RN07 — Apontar Falha p/ Painel (`InspectionNote`) e Anexar Foto na PRÓPRIA TAREFA (`JtTask`):**
  - **Todas as tarefas** (cada estação do `OsRotaCard` **e** cada tarefa listada em `"Tarefas da OS & Reportar Falha Extra"` do `OsMovelCard`) possuem:
    1. **Ação principal (opcional — só preencher quando houver problema): `Apontar Falha p/ Painel`**: permite incluir 1 ou mais problemas (1 por linha `\n`, texto limpo sem colchetes/carimbos artificiais como `[FALHA SINALIZADA - ANALISAR | ...]`, máx. `2000` chars) e grava diretamente em **`JtTask.InspectionNote`**. No painel desktop (`Extensao_IFS2\modulos\os\`), `fragmentarNotaEmFalhas` gera 1 card por linha já com equipamento (`ActualObjectId`), sintoma sugerido automaticamente (`sugerirSintomaParaTexto`), `Org. Manut. = MCGR`, `Descoberta = 02 (Durante inspeção)`, `Prioridade = 2` e badge **`🎯 PACOTE MESMO LOCAL`** quando houver 2 ou mais falhas na mesma estação. Se não houver problema na estação/tarefa, `InspectionNote` permanece vazio para não gerar falso alerta de triagem no painel.
    2. **Foto da tarefa (`JtTask`):** anexada exclusivamente em **`LuName: 'JtTask'`, `KeyRef: 'TASK_SEQ=<TaskSeq>^'`** — **e não na Ordem de Serviço (`WorkOrder`)** — via método dedicado `enviarFotoParaTarefaRota` (`patchBinarioIfs` + `X-IFS-Content-Disposition` com `=` + `_verificarMidiaGravadaNoIfs` + cópia local em `filesDir/fotos_os/`), para aparecer automaticamente nos checkboxes de fotos daquele card na triagem do painel (`fotos.js`).
    3. **Compatibilidade nas OSs comuns (`OsMovelCard`):** o antigo botão `"Só Sinalizar"` (que gravava em `Remark`, invisível no painel) é substituído por **`Apontar Falha p/ Painel`** gravando em **`JtTask.InspectionNote`**; `abrirOsDeFalha` permanece como opção secundária caso o técnico precise abrir OS direta em campo, e o botão principal de foto no topo das OSs comuns (`0800` / `Acomp. Emergencial`) continua chamando `enviarFotoParaOsETarefa` exclusivamente na `WorkOrder` (`WO_NO=<woNo>^`) para manter compatibilidade com o Teams e a regra já validada.
- **RN08 — Alerta de ponto aberto (> 12h):**
  - Tarefas em `WORKSTARTED` ou `ONROUTE` abertas há > 12h exibem alerta visual destacado.
- **RN09 — Blindagem `MSG_TEC_AURENA` (`ADEMIR`):**
  - Priorizar `WorkOrderHandling.svc/WorkOrderSet`, `MaintEngApp.svc/MobileWorkOrderSet` e `MaintEngApp.svc/EquipmentObjectParamSet` (`200` no `ADEMIR`), eliminando dependência de endpoints `403`.
- **RN10 — Governança preservada:**
  - `Editar Diretriz` e `Cancelar OS` exclusivos de `criadaNoApp == true`; conclusão máxima em `WORKDONE` (nunca `FINISHED`).

---

## 5. Casos de Aceite

| Caso | Entrada | Saída Esperada |
|---|---|---|
| **CA01** | Carregar fila com OS de Rota `38184` (`CENTRAL2`, 10 tarefas) ou `38188` (`PERIF`, 14 tarefas) | `ehOsDeRota` retorna `true`; preserva todas as tarefas da OS mesmo com `OrderNo = null`, exibindo `OsRotaCard` com progresso `X/10` ou `X/14` |
| **CA02** | Reordenar tarefas da rota com **▲ / ▼** e iniciar tarefas fora de sequência / em paralelo | Ordem salva por `WoNo` no `CofreDispositivoService`; permite iniciar qualquer tarefa e manter múltiplas em `WORKSTARTED` |
| **CA03** | Abrir estação em estado `ASSIGNED`, `ONROUTE` ou `WAITINGATLOCATION` | Telemetria, medidas principais, Corretor de Vazão, problema/nota e foto da tarefa ficam **travados** até clicar em **`Serviço Iniciado` (`WORKSTARTED`)**; `Medidas RDS` avulso segue livre |
| **CA04** | Tocar em `Em Rota` → `Cheguei` → `Serviço Iniciado` (ou atalho direto `Serviço Iniciado`) | Executa ações `WorkflowConfigId: 2`, transiciona para `WORKSTARTED` e destrava imediatamente os campos da estação `ActualObjectId` |
| **CA05** | Abrir estação ERS (`CGR2-ERS2` Rita Vieira / `CGR2-ERS1` UFMS) | Campos principais na ordem física (`EN_EL` → `P_ENT` → `T_ENT` → `XVTA`/`XVTB` → `SIOP` se existir → `P_TA`/`P_TB` → `PSAI`/`T_SAI` → `TELEM`), sem mistura alfabética |
| **CA06** | Abrir estação cliente com Corretor de Vazão e SIOP (`CGR2-MI` Posto Mil, `CGR2-BR`, `CGR2-SM`, `CGR2-ADM02`) | **SIOP (`S_A`/`S_B`/`SOP`) aparece no bloco principal EM CIMA**; **`Corretor de Vazão (CV)` aparece em aba/botão clicável separado** abrindo exclusivamente na ordem `Volume Corrigido` → `Volume Não Corrigido` → `Pressão CV` → `Temperatura CV` → `Bateria`; `CGR2-ADM02` diferencia os 2 pontos |
| **CA07** | Abrir rota `CENTRAL2` (`RDS`), `ODOPERIF` (`ODO`) e `CATOCGR3` (`CATO`) | Pré-filtra `RDS_PRES*`, `COG`/`I.ODOR` ou SPC conforme a rota e exibe `LatestRecordValue` e `LastRegistrationDate` como referência |
| **CA08** | Em qualquer tarefa, apontar 1 ou 2 falhas p/ painel, anexar foto na tarefa ou concluir sem falhas | Grava texto limpo (1 falha por linha `\n`, sem prefixo `[FALHA SINALIZADA...]`, `<= 2000` chars) em **`JtTask.InspectionNote`** (`PATCH JtTaskSet` / fallback `ModifyInspectionNote` sem `TaskStepSeq: 0`) e anexa foto exclusivamente em **`LuName: 'JtTask'` (`TASK_SEQ=<TaskSeq>^`)** via `enviarFotoParaTarefaRota` (`X-IFS-Content-Disposition` com `=`), nunca na `WorkOrder`; ao chegar em `WORKDONE`, cai automaticamente em **`🔍 Triar Falhas`** no painel `Extensao_IFS2` com 1 card por falha e fotos da tarefa carregadas; se nenhuma falha for apontada, `InspectionNote` permanece vazio; `enviarFotoParaOsETarefa` segue intacto (`WorkOrder` em `0800`/`Acomp.`) |
| **CA09** | Pausar/retomar estação (`ONHOLD`), marcar incompleta (`11` motivos `IncompletionCauseSet`), rodar offline e testar alerta > 12h | Tudo funciona online e offline com `CofreDispositivoService`; tarefa aberta > 12h mostra alerta; `Medidas RDS` avulso busca/sincroniza no `ADEMIR` sem erro `403` |
| **CA10** | OSs comuns (`0800` / `Acomp. Emergencial`) + `flutter analyze` + `flutter test` | `OsMovelCard` principal preservado com Teams e `criadaNoApp`; `flutter analyze` com 0 erros/warnings e 100% dos testes passando |

---

## 6. Fora de Escopo
- Requisição/baixa de materiais (`0` registros feitos por técnicos em 2026).
- `TimeTypeId`, ferramentas ou despesas (`0` de `10.347` transações em 2026).
- Obrigatoriedade de `ErrCause`, `PerformedActionId` ou `ActionTaken`.
- Surveys (`SurveyAnswersSet` — erro `ORA-00904` no IFS10).

---

## 7. Ambiente
- Flutter SDK (`C:\Automacao\Ferramentas\flutter\bin\flutter.bat`, `--no-pub`), JDK 17 e Android SDK sem novas dependências em `pubspec.yaml`.
