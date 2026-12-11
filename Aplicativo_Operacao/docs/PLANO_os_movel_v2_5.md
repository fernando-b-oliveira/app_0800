# PLANO — Módulo OS Dispositivo Móvel v2.5.0

## 1. Arquitetura e Arquivos Alterados
- `pubspec.yaml`: atualizar versão para `2.5.0+6`.
- `lib/main.dart`: remover barra fixa inferior do `AppBar` (`PreferredSize` e `_pilulaModuloRapido`) mantendo a troca de módulo limpa no `PopupMenuButton` do título com indicação de módulo ativo e badges de pendências.
- `lib/features/os_movel/domain/formatar_falha_campo.dart`:
  - `OrdemMovelItem.titulo` mutável;
  - Nomenclatura `Diagnóstico` em `proximoPontoSequencial`, `validarFinalizacaoOsCampo` e `montarTextoFalhaCampo`;
  - Remoção de `Local / Regional` da validação e da `ErrDescrLo`, além de separação `\r\n\r\n` com texto anterior;
  - `contemPalavraTeste` e `validarDiretrizOs`;
  - `EntradaLancamentoPonto` e `montarEntradasLancamentoPontos`.
- `lib/features/os_movel/data/os_movel_service.dart`:
  - Remover `ActiveSeparate_Finish` e `JtTask_Finish`;
  - Helpers `_lerEstadoAtualTarefa` e `_lerEstadoAtualOs`;
  - `registrarPontosNoLancamentoIFS` usando `POST MaintEngApp.svc/AddJournalEntry`;
  - `sincronizarHorariosEConcluirNoIFS` em 5 etapas limpas parando em `WORKDONE` sem vai-e-volta;
  - `atualizarDiretrizOsNoIFS` e `cancelarOsCriadaNoAppNoIFS`.
- `lib/features/os_movel/presentation/abrir_os_form.dart`: validar diretriz com `validarDiretrizOs`.
- `lib/features/os_movel/presentation/os_movel_screen.dart`: persistência `_wosCriadasNoApp` (`os_movel_criadas_app_<RESOURCE_ID>`), callbacks `onDiretrizAlterada` e `onCancelada`, e KPI `'Serv. Concl.'`.
- `lib/features/os_movel/presentation/os_movel_card.dart`: `Diagnóstico`, remoção de `Local / Regional`, ações `Editar Diretriz` e `Cancelar OS` restritas a `criadaNoApp`, badge `APP`, e fluxo de conclusão `Serviço Concluído (WORKDONE)`.
- `test/os_movel_test.dart`: atualizar asserts legados e cobrir CA01..CA07.
- `CHANGELOG.md`: documentar versão `2.5.0`.

## 2. Riscos e Mitigações
- **Risco:** `AddJournalEntry` rejeitar algum campo opcional (como `ExecutionSeq` ou `TransactionNote`) dependendo do estado da atribuição.
  - **Mitigação:** Fallback automático com payload reduzido (`WoNo`, `TaskSeq`, `NewValue`, `JournalText`, `DateTimeStamp`) e captura segura para nunca bloquear o `WORKDONE`.
- **Risco:** `ActiveSeparate_WorkDone` em `PrepareWorkOrderHandling.svc` exigir `ActiveSeparate_StartOrder` antes.
  - **Mitigação:** Verificar `_lerEstadoAtualOs` antes; se ainda não estiver `WORKDONE`/`REPORTED`/`FINISHED`, tentar `ActiveSeparate_WorkDone` e, se falhar, avançar com `ActiveSeparate_StartOrder` + `ActiveSeparate_WorkDone`.
- **Risco:** Bloqueio de arquivos do Gradle no Windows entre `flutter test` e `flutter build apk`.
  - **Mitigação:** Parar daemon Gradle quando necessário antes do build/teste.
