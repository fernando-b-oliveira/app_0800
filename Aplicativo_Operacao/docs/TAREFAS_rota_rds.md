# TAREFAS — OS de Rota com Ponto Real (`WorkflowConfigId = 2`), Ordem Física, Corretor de Vazão (CV), Falhas p/ Painel (`InspectionNote`) e Medidas RDS (`v2.11.0+20`)

- **Especificação:** [SPEC_rota_rds.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/SPEC_rota_rds.md)
- **Plano:** [PLANO_rota_rds.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/PLANO_rota_rds.md)

## Checklist de Execução
- [x] **T00:** Criar backups datados (`*_2026-11-27_rota_rds.*`) em `backup\` para todos os arquivos modificados.
- [x] **T01:** Criar `docs\TAREFAS_rota_rds.md`.
- [x] **T02:** Atualizar `lib\features\medidas_rds\domain\estacoes_primordiais.dart` (`ultimaLeitura`/`ultimaData`, `chaveParametro`, retrocompatibilidade em `itensProntosParaEnvio`/`encontrarCorrespondenciaParamIfs`, `ehParametroCorretorVazao` e `organizarParametrosEstacaoRds` com SIOP em cima e CV isolado).
- [x] **T03:** Atualizar `lib\features\os_movel\domain\formatar_falha_campo.dart` (`inspectionNote` em `TarefaMovel`, `ExecucaoTarefaMovel`, `EtapaTarefaMovel`, `kMotivosIncompletoOficiais`, `rounddefId`/`atribuicoes` em `OrdemMovelItem`, `ehOsDeRota`, `ordenarAtribuicoesRotaLivre`, `classificarFamiliaRota`, `filtrarParametrosPorFamiliaRota`, `permitirPreenchimentoEstacaoRota`, `calcularHorasEmAtendimento`, `extrairLinhasFalhaNotaInspecao`, `formatarNotaInspecaoPainel`, `montarPayloadModifyInspectionNote`).
- [x] **T04:** Atualizar `lib\core\storage\cofre_dispositivo_service.dart` (persistência e mesclagem de `ordemTarefasRota` por `WoNo`).
- [x] **T05:** Atualizar `lib\features\medidas_rds\data\medidas_rds_service.dart` (priorização `MSG_TEC_AURENA` sem bloqueio `403`, chave `(TestPntSeq, ParameterCode)` para `CGR2-ADM02`/`CGR1-WA`, `ultimaLeitura`/`ultimaData` e `Remark: 'Criado por <USUARIO>'`).
- [x] **T06:** Atualizar `lib\features\medidas_rds\presentation\medidas_rds_screen.dart` (usar `organizarParametrosEstacaoRds`, `SIOP` acima, aba clicável separada `Corretor de Vazão (CV)`, `Últ. leitura` e chaves `chaveParametro`).
- [x] **T07:** Atualizar `lib\features\os_movel\data\os_movel_service.dart` (preservar todas as tarefas em `listarAtribuicoesMoveis` + `RounddefId` via `WorkOrderHandling`/`MaintEngApp`, `InspectionNote` em `listarTarefasDaOS`, ponto `WorkflowConfigId=2` por tarefa, `IncompletionCauseSet`, etapas `StepsSet`/`JtTaskStepSet`, `gravarNotaInspecaoNoIfs`, `sinalizarFalhaParaAnalise` gravando em `InspectionNote` limpo, `concluirTarefaRotaNoIfs`/`concluirOsRotaParaWorkdoneNoIfs`, e `enviarFotoParaTarefaRota` para `JtTask`).
- [x] **T08:** Criar widget compartilhado `lib\features\os_movel\presentation\bloco_falha_tarefa_painel.dart` (`Apontar Falha p/ Painel` em texto limpo para `JtTask.InspectionNote` + `Foto na Tarefa (JtTask)`).
- [x] **T09:** Criar `lib\features\os_movel\presentation\os_rota_card.dart`, atualizar `os_movel_card.dart` e integrar em `os_movel_screen.dart` (qualquer tarefa em OS de rota ou OS comum com falha p/ painel e foto em `JtTask`, trava `WORKSTARTED`, ordem livre e offline).
- [x] **T10:** Atualizar `test\medidas_rds_test.dart` e `test\os_movel_test.dart`, atualizar `pubspec.yaml` (`2.11.0+20`) e `CHANGELOG.md`.
- [x] **T11:** Executar `flutter analyze`, `flutter test` (100% passando) e gerar release APK em `dist\MSGAS_Placas_Flutter.apk`.
