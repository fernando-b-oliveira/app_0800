# TAREFAS — Ordem Oficial das Estações + Personalização RDS na OS de Rota

- [x] **T1:** Adicionar ordens pré-definidas para `CGR1-UO`, `CGR2-ERS3`, `CGR2-ADM`, `CGR2-ADM02` e estações com `ME_OP` em `estacoes_primordiais.dart`, mantendo o CV separado (`CA-88`, `CA-89`, `CA-90`, `CA-92`).
- [x] **T2:** Abrir `RdsParamConfigSheet` direto para edição, exigindo `CONFIRMAR` ao salvar, e repassar `estacaoId` em `medidas_rds_screen.dart` e `StationMeasurementForm`.
- [x] **T3:** Aplicar `aplicarPersonalizacaoParametrosRds` com `_cofre.obterRdsConfigEstacao(est.chaveUnica)` e `estacaoId` em `os_rota_card.dart` e `os_rota_estacao_screen.dart` (`CA-91`).
- [x] **T4:** Adicionar testes `CA-88` a `CA-92` em `test/medidas_rds_test.dart` e executar `Executar-Validar-Projeto.bat --nopause`.
