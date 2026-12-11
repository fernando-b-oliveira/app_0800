# PLANO — Devolução Automática MWO, Consolidação por `TaskSeq` e Fechamento `WORKDONE`

## 1. Arquitetura e Arquivos Impactados
1. **Domínio (`os_atribuicao_regras.dart`):**
   - Criar helper puro `consolidarAtribuicoesPorTaskSeq(List<ExecucaoTarefaMovel> atribs)` e integrá-lo em `finalizarListaOrdensMoveisIfs`.
   - Mantém `os_movel_service.dart` abaixo do teto `ARQ-03` (atualmente em 1656/1670 linhas).
2. **Repositório de Ponto e Conclusão (`os_clock_repository.dart`):**
   - Adicionar `devolverAtribuicaoMovelNoIfs(int taskSeq, int execSeq)` chamando `POST MaintEngApp.svc/SetReturnWA` de forma segura (best-effort quando a tarefa não existir no MWO).
   - Chamar `devolverAtribuicaoMovelNoIfs` após:
     - `_concluirExecucaoNoIfs` (cobre rota, conclusão offline/online e avulsa);
     - `marcarTarefaIncompletaNoIfs` (cobre incompleta).
   - Em `concluirTarefaRotaNoIfs`:
     - Consultar instâncias irmãs do mesmo `ResourceSeq` na mesma `TaskSeq` (`WorkTaskHandling.svc/JtExecutionInstanceSet?$filter=TaskSeq eq $taskSeq`) e encerrar/devolver eventuais duplicatas ativas antes de chamar `garantirTarefaWorkDone`.
     - Confirmar via `_t.lerEstadoAtualOs(woNo, '')` se a OS realmente atingiu `kEstadosOsConcluidos` antes de retornar `true`.
     - Quando `todasFinais` for `false`, verificar se todas as tarefas restantes não concluídas não possuem atribuições ativas (best-effort `concluirOsRotaParaWorkdoneNoIfs(woNo)` + verificação real de `lerEstadoAtualOs`).
3. **Testes (`test/devolucao_rota_test.dart`):**
   - Cobrir `CA-72` a `CA-77` com testes unitários usando `IfsHttpClient` mockado / fakes de transporte e testes de `consolidarAtribuicoesPorTaskSeq` + `finalizarListaOrdensMoveisIfs`.

## 2. Riscos e Mitigações
- **Risco:** `SetReturnWA` retornar erro quando a OS foi aberta direto no app (sem passar pelo MWO).
  - **Mitigação:** Capturar erro de `SetReturnWA` com log em `AppLogger.i.debug` para não bloquear a conclusão da tarefa/OS.
- **Risco:** Concluir instância de **outro** técnico em tarefa compartilhada.
  - **Mitigação:** Só encerrar instâncias irmãs na mesma `TaskSeq` quando `ResourceSeq` for idêntico ao da instância principal (e > 0).
- **Risco:** Estourar teto de linhas `ARQ-03` em `os_movel_service.dart` (1656/1670) ou `os_clock_repository.dart`.
  - **Mitigação:** Colocar a consolidação pura em `os_atribuicao_regras.dart` e manter os métodos em `os_clock_repository.dart` enxutos.
