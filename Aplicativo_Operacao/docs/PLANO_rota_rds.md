# PLANO — OS de Rota com Ponto Real por Tarefa (`WorkflowConfigId = 2`), Ordem Física, Aba Corretor de Vazão e Medidas RDS (`v2.11.0`)

Especificação de referência: [SPEC_rota_rds.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/SPEC_rota_rds.md)

---

## 1. Arquitetura e Fluxo de Dados

Reaproveitamento direto da camada validada em [`MedidasRdsService`](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/data/medidas_rds_service.dart), [`estacoes_primordiais.dart`](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/domain/estacoes_primordiais.dart), [`IfsClient`](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/network/ifs_client.dart) (`patchBinarioIfs` / `verificarBinarioIfs`) e [`CofreDispositivoService`](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/storage/cofre_dispositivo_service.dart).

```text
Minhas OS (OsMovelScreen)
  ├─ listarAtribuicoesMoveis() ─► WorkAssignments/MaintEngApp + WorkOrderSet (c/ RounddefId, sem 403)
  │
  ├─ ehOsDeRota == false (0800 / Acomp. Emerg. / Genérica)
  │     └─► OsMovelCard (botão principal: foto WorkOrder; "Tarefas da OS": Apontar Falha p/ Painel JtTask.InspectionNote + foto JtTask -> 🔍 Triar Falhas)
  │
  └─ ehOsDeRota == true (RounddefId != null ou 2+ tarefas com ActualObjectId)
        └─► OsRotaCard (progresso X/N, filtro pendentes, alerta >12h aberto, reordenação ▲/▼ livre salva por WoNo)
              └─ EstacaoRotaTile (ao expandir qualquer estação escolhida)
                    ├─ 1. Ponto da tarefa (WorkflowConfigId=2):
                    │     Em Rota (ONROUTE) ─► Cheguei (WAITINGATLOCATION) ─► Serviço Iniciado (WORKSTARTED)
                    │     [+ atalho direto Serviço Iniciado | Pausar/Retomar ONHOLD | Incompleta (11 motivos)]
                    ├─ 2. Trava WORKSTARTED: só libera preenchimento (inclusive Telemetria e CV) após WORKSTARTED
                    ├─ 3. Bloco Principal na ORDEM FÍSICA (NUNCA alfabética):
                    │     EN_EL -> P_ENT/T_ENT -> M_MED/%NO -> XVTA/XVTB -> SIOP EM CIMA (S_A/S_B/SOP)
                    │     -> P_TA/P_TB -> PSAI/T_SAI -> ... -> TELEM
                    ├─ 4. Aba Clicável Separada "Corretor de Vazão (CV)" (quando houver CV, isolada do bloco acima):
                    │     1) Volume Corrigido -> 2) Volume Não Corrigido -> 3) Pressão CV -> 4) Temp. CV -> 5) Bateria
                    └─ 5. Em TODA tarefa (opcional): Apontar Falha p/ Painel (JtTask.InspectionNote, texto limpo 1/linha)
                          + Foto na Tarefa (JtTask / TASK_SEQ=<TaskSeq>^) -> chega pronto em 🔍 Triar Falhas do Extensao_IFS2
                          + Etapas (se >0) + Enviar Medidas e Concluir Estação (ou Salvar Offline)
```

---

## 2. Organização Física e Separação do Corretor de Vazão (`estacoes_primordiais.dart`)

Em vez de exibir parâmetros em ordem alfabética retornada pelo IFS (`%NO`, `M_MED`, `PMED`, `P_ENT`, `PSAI`, `TB`, `T_MED`...), criar uma função pura compartilhada `organizarParametrosEstacaoRds(List<ParametroRds> params)` usada tanto na **OS de Rota (`OsRotaCard`)** quanto no **Medidas RDS avulso (`MedidasRdsScreen`)**, devolvendo `{ principais, corretorVazao }`:

1. **Identificação de parâmetro do Corretor de Vazão (`ehParametroCorretorVazao`):**
   - `V_COR`, `21COR`, `22COR`, `VC-TA`, `VC-TB` → **Prioridade 1 (Volume Corrigido)**
   - `V_NCO`, `21NCO`, `22NCO`, `V_NCA`, `V_NCB` → **Prioridade 2 (Volume Não Corrigido)**
   - `PMED`, `21PME`, `22PME` → **Prioridade 3 (Pressão CV)**
   - `T_MED`, `21TCV`, `22TCV` → **Prioridade 4 (Temperatura CV)**
   - `TB`, `21TV`, `22TV` → **Prioridade 5 (Bateria)**
   *(Quando houver prefixos distintos `21*` e `22*` como na `CGR2-ADM02`, ordena o conjunto `ADM21` 1..5 e depois `ADM22` 1..5 nessa exata sequência; **SIOP nunca entra aqui!**)*
2. **Ordem física fixa do Bloco Principal (`_ordemFisicaPrincipal`):**
   1. `EN_EL` (KW)
   2. `P_ENT`, `21PEN`, `22PEN` → `T_ENT`
   3. `M_MED`, `2-1LM`, `2-2LM`, `%NO`, `ME_OP` (medidores e nível de óleo de clientes)
   4. `XVTA`, `XVTB`, `21XVA`, `22XVB`
   5. **`S_A`, `S_B`, `SOP` (SIOP sempre no bloco principal em cima, junto às válvulas / antes de saída!)**
   6. `P_TA`, `P_TB`, `P_AÇ`, `WAFE1`, `WAFE2`
   7. `PSAI`, `21PS`, `22PS`, `T_SAI`, `21TS`, `22TS`, `MTER`
   8. Campos específicos UO/Odorante/Inspeção/SPC (`NIVEL`, `P_TAN`, `P_NIT`, `P_BOM`, `M_INS`, `POTY`, `A_EE`, `C_TBM`, `C_THT`, `ODOR`, `IOG`, `PTMAX`..`PTCA`, `CADEA`, `COE`, `LIMPE`, `VAZE`, `VAZG`)
   9. `TELEM` (sempre por último no bloco principal).

---

## 3. Sequência Exata de Ações IFS10 (`WorkflowConfigId = 2` / `$openapi` Verificado no `ADEMIR`)

1. **Ponto por Tarefa (`WorkflowConfigId = 2`):**
   - **Aceitar:** `MyAssignmentEntity_AcceptAssignment` / `_Accept` / `JtExecutionInstance_Accept`.
   - **Em Rota (`ONROUTE`):** `MyAssignmentEntity_StartTravelAssignment` (`{'WorkflowConfigId': cfg}`) / `_Travel`.
   - **Chegada (`WAITINGATLOCATION`):** `MyAssignmentEntity_ArrivedAssignment` (`{'WorkflowConfigId': cfg}`) / `_Arrived`.
   - **Serviço Iniciado (`WORKSTARTED`):** `MyAssignmentEntity_StartAssignment` (`{'WorkflowConfigId': cfg}`) / `_StartWork`.
   - **Pausar / Retomar (`ONHOLD`):** `PauseTravelAssignment` / `ContinueTravelAssignment` / `PauseStartedAssignment` / `ContinuePausedAssignment` (`WorkflowConfigId: 2`).
   - **Concluir Estação:** [`_concluirExecucaoNoIfs`](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_movel_service.dart#L470-L541) + `JtTaskWorkDone` / `WorkTaskEntity_EndWork` (nunca `JtTask_Finish` nem `ActiveSeparate_Finish`).
   - **Incompleta (`INCOMPLETED`):** motivos vivos de `TechPortalTaskExecution.svc/IncompletionCauseSet` (11 códigos) + `ClockOutAndIncomplete` / `IncompleteWorkAssignmentWithoutSignOffReq` / `MyAssignmentEntity_Incomplete`.
2. **Apontar Falha p/ Painel (`JtTask.InspectionNote`) e Anexar Foto na Tarefa (`JtTask`):**
   - **Gravação em `JtTask.InspectionNote` (`gravarNotaInspecaoNoIfs`):** cascata validada no `$openapi` para `MSG_TEC_AURENA`:
     1. `PATCH WorkTaskHandling.svc/JtTaskSet(TaskSeq=$taskSeq)` (`If-Match: <etag>`, `{'InspectionNote': nota}`)
     2. `PATCH TechPortalTaskExecution.svc/WorkTaskSet(TaskSeq=$taskSeq)` (`If-Match: <etag>`, `{'InspectionNote': nota}`)
     3. `PATCH MaintEngApp.svc/JtTaskSet(TaskSeq=$taskSeq)` (`If-Match: <etag>`, `{'InspectionNote': nota}`)
     4. `POST TechPortalTaskExecution.svc/ModifyInspectionNote` (`{'GenerateNote': false, 'InspectionNote': nota, 'TaskSeq': taskSeq}` — **sem enviar `TaskStepSeq: 0`** quando for nota de tarefa, pois `TaskStepSeq` é `nullable` apenas para `JtTaskStep`).
   - **Formatação limpa (`formatarNotaInspecaoPainel`):** converte a lista de falhas em **1 falha limpa por linha (`\n`)**, sem prefixos artificiais (`[FALHA SINALIZADA...]`), sem duplicar linhas já existentes na tarefa e respeitando o limite de `2000` caracteres do IFS — 100% compatível com `fragmentarNotaEmFalhas` e `sugerirSintomaParaTexto` do `Extensao_IFS2`. Quando não houver falha, mantém vazio.
   - **Unificação de `sinalizarFalhaParaAnalise`:** passa a gravar texto limpo em **`JtTask.InspectionNote`** em vez de `Remark`, para que falhas apontadas nas OSs comuns (`OsMovelCard`) também caiam automaticamente em `🔍 Triar Falhas` no painel do escritório (mantendo `abrirOsDeFalha` como opção secundária).
   - **Foto exclusiva na Tarefa (`enviarFotoParaTarefaRota`):** método separado posicionado **após** `abrirOsDeFalha`, criando vínculo em **`LogicalUnitName: 'JtTask'`, `KeyRef: 'TASK_SEQ=$taskSeq^'`** com `_ifs.patchBinarioIfs` + `X-IFS-Content-Disposition` (Base64URL com `=`) + `_verificarMidiaGravadaNoIfs` + cópia local em `filesDir/fotos_os/` — **sem modificar [`enviarFotoParaOsETarefa`](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_movel_service.dart#L1063-L1175)**, mantendo o botão principal das OSs comuns (`0800`/`Acomp.`) 100% em `WorkOrder`.
3. **Etapas (`JtTaskStepSet` / `StepsSet`):** `TaskStepEntity_Complete`/`InComplete` e `JtTaskStep_Complete`/`InComplete`.

---

## 4. Arquivos que Serão Criados ou Modificados

1. **[estacoes_primordiais.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/domain/estacoes_primordiais.dart):**
   - `ultimaLeitura`, `ultimaData` e `chaveParametro` em `ParametroRds`; atualização retrocompatível de `itensProntosParaEnvio` e `encontrarCorrespondenciaParamIfs`.
   - Funções puras `ehParametroCorretorVazao(ParametroRds p)` e `organizarParametrosEstacaoRds(List<ParametroRds> params)` retornando `({List<ParametroRds> principais, List<ParametroRds> corretorVazao})` com SIOP sempre no bloco principal em cima e CV isolado na ordem exata `V_COR -> V_NCO -> PMED -> T_MED -> TB`.
2. **[formatar_falha_campo.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/domain/formatar_falha_campo.dart):**
   - `inspectionNote` em `TarefaMovel`, `ExecucaoTarefaMovel`, `EtapaTarefaMovel`, `rounddefId` e `atribuicoes` em `OrdemMovelItem`, `kMotivosIncompletoOficiais`, `ehOsDeRota`, `ordenarAtribuicoesRotaLivre`, `classificarFamiliaRota`, `filtrarParametrosPorFamiliaRota`, `formatarNotaInspecaoPainel` (1 falha limpa por linha `\n`, deduplicada, máx. 2000 chars), `montarPayloadModifyInspectionNote` (sem `TaskStepSeq: 0`, só inclui `TaskStepSeq` quando `> 0`), `calcularHorasEmAtendimento`, `permitirPreenchimentoEstacaoRota`.
3. **[cofre_dispositivo_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/storage/cofre_dispositivo_service.dart):**
   - Persistência de `ordemTarefasRota` (`Map<String, List<String>>` por `WoNo`) no cofre GZIP + `mesclarCofres`.
4. **[medidas_rds_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/data/medidas_rds_service.dart):**
   - Priorização `MSG_TEC_AURENA` (`MaintEngApp.svc/EquipmentObjectParamSet`, `MeasurementsForObjectHandling.svc`) eliminando dependência de endpoints `403`, diferenciação por `TestPntSeq` (`CGR2-ADM02` / `CGR1-WA`), preenchimento de `ultimaLeitura`/`ultimaData` e `Remark: 'Criado por <USUARIO>'`.
5. **[medidas_rds_screen.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/presentation/medidas_rds_screen.dart):**
   - Usar `organizarParametrosEstacaoRds` também no módulo avulso (mantendo livre sem trava `WORKSTARTED`) com a aba clicável **`Corretor de Vazão (CV)`** separada e **SIOP em cima** no bloco principal.
6. **[os_movel_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_movel_service.dart):**
   - `listarAtribuicoesMoveis` preservando todas as atribuições por `WoNo` + `RounddefId` sem endpoints `403`; `listarTarefasDaOS` selecionando `InspectionNote`; ponto por tarefa (`WorkflowConfigId: 2`, incluindo `pausar`/`retomar`); `listarMotivosIncompleto`, `marcarTarefaIncompletaNoIfs`, `listarEtapasDaTarefa`, `atualizarEtapaTarefaNoIfs`, `gravarNotaInspecaoNoIfs` (cascata `PATCH JtTaskSet` -> `WorkTaskSet` -> `MaintEngApp` -> `ModifyInspectionNote`), `sinalizarFalhaParaAnalise` unificado gravando texto limpo em `InspectionNote` (substituindo `Remark`), `concluirTarefaRotaNoIfs` e `enviarFotoParaTarefaRota` (`JtTask`, fora do trecho de `enviarFotoParaOsETarefa`).
7. **[os_rota_card.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/os_rota_card.dart) [NOVO], [os_movel_card.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/os_movel_card.dart) e [os_movel_screen.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/os_movel_screen.dart):**
   - `OsRotaCard`: fila com ▲ / ▼, barra de ponto da tarefa, trava até `WORKSTARTED`, bloco principal em ordem física (**SIOP em cima**, `TELEM` no final), aba expansível separada **`⚙️ Corretor de Vazão (CV)`**, bloco opcional **`⚠️ Apontar Falha p/ Painel & 📷 Foto na Tarefa`** (lista/linhas limpas sem carimbos em `JtTask.InspectionNote` + `enviarFotoParaTarefaRota` -> `JtTask`), etapas (se > 0) e modo offline.
   - Em `OsMovelCard` (seção `"Tarefas da OS"`): ação principal **`Apontar Falha p/ Painel`** (texto limpo em `JtTask.InspectionNote`) + foto vinculada na **`JtTask`** selecionada (`enviarFotoParaTarefaRota`), mantendo `abrirOsDeFalha` como secundária e o botão principal de foto de `0800`/`Acomp.` exclusivamente em `WorkOrder`.
   - Em `OsMovelScreen`: seleciona `OsRotaCard` quando `ehOsDeRota(...) == true`.
8. **[os_movel_test.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/test/os_movel_test.dart) e [medidas_rds_test.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/test/medidas_rds_test.dart):**
   - Testes unitários de `CA01`..`CA10`, incluindo ordem física de ERS/Cliente, separação de `Corretor de Vazão (CV)` vs. `SIOP` acima, trava `WORKSTARTED`, `formatarNotaInspecaoPainel` (1 falha por linha, sem prefixo `[FALHA SINALIZADA]`, deduplicação, limite `2000` chars), `montarPayloadModifyInspectionNote` (sem `TaskStepSeq: 0`), e asserção garantindo gravação em `InspectionNote` + envio de foto por tarefa (`JtTask`) preservando `enviarFotoParaOsETarefa` (`WorkOrder`).

---

## 5. Bibliotecas, Riscos e Prontidão para Execução
- **Dependências:** nenhuma nova biblioteca em `pubspec.yaml` (compatível com `--no-pub`).
- **Riscos e Mitigações:** preservar todas as asserções estáticas de `os_movel_test.dart` mantendo `enviarFotoParaTarefaRota` isolado após `abrirOsDeFalha` e sem `WorkAssignmentsHandling.svc` nos métodos de execução; manter retrocompatibilidade completa de JSON no `CofreDispositivoService`.
- **Status:** Documentação concluída e aderente às anotações reais de campo do `ADEMIR` (`26/11/2026`). Aguardando sua aprovação explícita (**"pode executar"**) para criar `TAREFAS_rota_rds.md` e iniciar a implementação.
