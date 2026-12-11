# SPEC — Devolução Automática MWO, Consolidação de Instâncias na Rota e Fechamento da OS (`WORKDONE`)

## 1. Problema
1. Ao concluir uma tarefa ou OS de Rota no aplicativo **MSGÁS Serviço de Campo**, a execução (`JtExecutionInstance`) mudava para `COMPLETED` e a `JtTask` para `WORKDONE`, **mas** o registro no `MobileWorkOrderSet` (`MaintEngApp.svc`) permanecia com `KeepReturn = Keep`. Por causa disso, o técnico precisava abrir o aplicativo oficial **IFS MWO Service 10**, entrar em **Trabalho Concluído** e clicar em **Devolução** para encerrar o vínculo móvel e liberar a OS como Serviço Concluído.
2. Na tela de rota (ex.: tarefa `214174` / `CGR1-ERP` da OS `38187`), quando uma mesma `TaskSeq` possui mais de uma `ExecutionInstanceSeq` ativa para o mesmo técnico (`seq=1 ONROUTE`, `seq=2 ASSIGNED`), o app exibe cards duplicados para a mesma estação e conclui apenas uma instância, deixando a outra aberta (`ActiveWorkAssignments = true`).
3. Em OSs de Rota que possuem tarefas com atribuição cancelada (`JtExecutionInstance = CANCELLED`, `JtTask = RELEASED` — ex.: `214864`, `214873`, `214875` da OS `38456`), a regra atual exigia 100% das `JtTask` em `WORKDONE` antes de tentar transicionar o cabeçalho `ActiveSeparate` para `WORKDONE`.
4. Na listagem de `MobileWorkOrderSet`, `TransferredTasksWorkAssignmentsHandling.svc` retorna `403 Forbidden` para o perfil técnico (`FERNANDO`).

## 2. Objetivo
Dado que o técnico conclua uma tarefa ou OS pelo aplicativo, devolver automaticamente a atribuição móvel via `MaintEngApp.svc/SetReturnWA`, consolidar instâncias duplicadas por `TaskSeq` e avançar a OS pai para `WORKDONE` (`Serviço Concluído`) sem exigir abertura do aplicativo oficial IFS MWO.

## 3. Entradas e Saídas
- **Entradas:**
  - `MaintEngApp.svc/MobileWorkOrderSet` (GET 200 no perfil técnico)
  - `WorkTaskHandling.svc/JtExecutionInstanceSet` (GET 200 no perfil técnico)
  - `ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=...)` (GET 200 sem `$select` no perfil técnico)
  - Ação do técnico de concluir tarefa da rota, concluir OS avulsa ou marcar tarefa como incompleta.
- **Saídas:**
  - `POST MaintEngApp.svc/SetReturnWA` com `{"TaskSeq": <int>, "ExecutionInstanceSeq": <int>}` após conclusão/incompletude da execução.
  - Lista `atribuicoes` da rota consolidada com **no máximo 1 item por `TaskSeq`**.
  - Encerramento de todas as `ExecutionInstanceSeq` ativas do técnico naquela `TaskSeq` ao concluir a estação.
  - Transição da `ActiveSeparate` para `WORKDONE` via `ReportInWorkOrderHandling.svc` confirmada por leitura posterior (`lerEstadoAtualOs`).

## 4. Regras de Negócio
1. **Consolidação por `TaskSeq` (`finalizarListaOrdensMoveisIfs`):**
   - Ao montar `atribuicoes` de uma `OrdemMovelItem`, agrupar por `taskSeq`.
   - Se houver múltiplas `ExecutionInstanceSeq` para a mesma `taskSeq`, priorizar instâncias não encerradas; escolher a de maior `prioridadeEstadoExecIfs(objstate)`, desempatando por `enviadaParaCelular == true` (`downloadedDateIso` preenchido) e menor `executionInstanceSeq`.
2. **Devolução automática MWO (`devolverAtribuicaoMovelNoIfs`):**
   - Após concluir (`_concluirExecucaoNoIfs`) ou marcar como incompleta (`marcarTarefaIncompletaNoIfs`), invocar `POST MaintEngApp.svc/SetReturnWA` com `{"TaskSeq": taskSeq, "ExecutionInstanceSeq": execSeq}`.
   - Falhas de "recurso não encontrado" / registro já devolvido (ex.: OS criada fora do MWO ou já devolvida) são registradas em log de debug e **não** devem impedir a conclusão principal.
3. **Encerramento de instâncias irmãs do mesmo técnico (`concluirTarefaRotaNoIfs`):**
   - Ao concluir uma `taskSeq` da rota, consultar `JtExecutionInstanceSet?$filter=TaskSeq eq $taskSeq&$select=TaskSeq,ExecutionInstanceSeq,ResourceSeq,Objstate` e concluir/devolver todas as instâncias ativas pertencentes ao mesmo `ResourceSeq` da instância principal (nunca tocar em instâncias de outros técnicos).
4. **Fechamento da OS pai para `WORKDONE`:**
   - Após `garantirTarefaWorkDone(taskSeq, '')`, se `todasFinais` nas `JtTask` da OS **ou** se todas as tarefas atribuídas/ativas estiverem finalizadas e o usuário estiver na última tarefa da rota, tentar `garantirOsWorkDone(woNo, '')` (que usa `ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=woNo)/IfsApp.ReportInWorkOrderHandling.ActiveSeparate_Work`).
   - Só retornar `true` em `concluirTarefaRotaNoIfs` quando `lerEstadoAtualOs(woNo, '')` confirmar que a OS está em `kEstadosOsConcluidos` (`WORKDONE`, `REPORTED`, `FINISHED`, etc.).

## 5. Casos de Aceite
| Caso | Entrada | Saída Esperada |
|---|---|---|
| CA-72 | `atribPorWo` com `TaskSeq=214174` (`execSeq=1 ONROUTE` e `execSeq=2 ASSIGNED`) | `item.atribuicoes` contém apenas 1 entrada para `214174` (`execSeq=1 ONROUTE`) |
| CA-73 | `atribPorWo` com `TaskSeq=214174` (`execSeq=1 COMPLETED` e `execSeq=2 ASSIGNED`) | `item.atribuicoes` exibe `execSeq=2 ASSIGNED` (ativa vence encerrada) |
| CA-74 | Conclusão de execução (`concluirTarefaRotaNoIfs` / `executarPontoCampo('finalizar')` / `sincronizarHorariosEConcluirNoIFS` / `marcarTarefaIncompletaNoIfs`) | Dispara `POST MaintEngApp.svc/SetReturnWA` com `TaskSeq` e `ExecutionInstanceSeq` |
| CA-75 | `SetReturnWA` retorna 404/erro porque tarefa não está no MWO | Conclusão principal continua com sucesso sem lançar exceção ao usuário |
| CA-76 | OS com todas as tarefas `WORKDONE` e `garantirOsWorkDone` falhando ao mudar estado | `concluirTarefaRotaNoIfs` lê estado da OS e retorna `false` (não exibe falso positivo de OS concluída) |
| CA-77 | OS com todas as tarefas `WORKDONE` e `ActiveSeparate_Work` bem-sucedido | `lerEstadoAtualOs` confirma `WORKDONE` e `concluirTarefaRotaNoIfs` retorna `true` |
| CA-78 | `marcarTarefaIncompletaNoIfs` em tarefa com instâncias irmãs (`214174:1` e `214174:2` do mesmo `ResourceSeq`) | Marca ambas como `INCOMPLETED` e chama `SetReturnWA` para ambas, preservando instâncias de outro técnico |
| CA-79 | OS `STARTED` com `JtTask = WORKDONE` mas execução ainda ativa no MWO (`214177:2 ONROUTE` com `KeepReturn = Keep`) | Atribuição continua listada na rota para bater 1:1 com "Meu Serviço" do MWO e permitir conclusão/devolução |

## 6. Fora de Escopo
- Alteração de layout visual das telas ou compilação de APK nesta etapa.
- Encerramento definitivo (`FINISHED`) de OS pelo campo — o teto continua sendo `WORKDONE` (`Serviço Concluído`).

## 7. Ambiente
- Flutter / Dart (`C:\Projetos\Aplicativo_Operacao\Flutter`)
- Validação com `flutter analyze` e `flutter test` (`Executar-Validar-Projeto.bat --nopause`).
