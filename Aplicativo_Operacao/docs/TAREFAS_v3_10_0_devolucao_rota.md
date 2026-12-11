# TAREFAS — Devolução Automática MWO e Consolidação por `TaskSeq`

- [x] **T1:** Criar `consolidarAtribuicoesPorTaskSeq` em `lib/features/os_movel/domain/os_atribuicao_regras.dart` e integrá-la em `finalizarListaOrdensMoveisIfs` (CA-72, CA-73).
- [x] **T2:** Implementar `devolverAtribuicaoMovelNoIfs(taskSeq, execSeq)` (`POST MaintEngApp.svc/SetReturnWA`) em `lib/features/os_movel/data/os_clock_repository.dart` e integrá-la em `_concluirExecucaoNoIfs` e `marcarTarefaIncompletaNoIfs` (CA-74, CA-75).
- [x] **T3:** Encerrar instâncias irmãs do mesmo `ResourceSeq` na mesma `TaskSeq` e validar o estado real da OS após `concluirOsRotaParaWorkdoneNoIfs` em `concluirTarefaRotaNoIfs` (CA-76, CA-77).
- [x] **T4:** Criar testes unitários em `test/devolucao_rota_test.dart` cobrindo CA-72 a CA-77.
- [x] **T5:** Executar `Executar-Validar-Projeto.bat --nopause` (`flutter analyze` + `flutter test`) e atualizar `CHANGELOG.md`.
