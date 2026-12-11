# PLANO — MSGÁS Serviço de Campo v2.6.0

- `android/app/src/main/AndroidManifest.xml` e `lib/main.dart`: atualizar nome para `MSGÁS SERVIÇO DE CAMPO`.
- `lib/features/os_movel/domain/formatar_falha_campo.dart`:
  - Adicionar `extrairRascunhoDeFalhaOriginal(String falhaOriginal)` para reconstruir `pontos`, `pontosNaoTem`, `is0800`, `isAcomp`, `dados0800`, `dadosAcomp`, `relatoCampo`, `semRelato`, `tecnicoNome` quando a OS vem do IFS10 já concluída.
  - Atualizar `filtrarAtribuicoesPorAba` para tratar `COMPLETED` com `woObjstate == ''` como concluída.
- `lib/features/os_movel/data/os_movel_service.dart`:
  - Remover `registrarPontosNoLancamentoIFS` / `AddJournalEntry` do fluxo `sincronizarHorariosEConcluirNoIFS` (4 etapas limpas: Tarefa -> Execução -> `ErrDescrLo` -> `WORKDONE`).
  - Em `listarAtribuicoesMoveis`: adicionar fallback `HistoricalWorkOrderHandling.svc/HistoricalSeparateSet` para `woNos` não encontrados em `ActiveSeparateSet`.
- `lib/features/os_movel/presentation/os_movel_screen.dart`:
  - Em `_rascunhoDe(it)`: se não existir rascunho local e `it.falhaOriginal` contiver `REGISTRO DE CAMPO (DISPOSITIVO MÓVEL)`, popular via `extrairRascunhoDeFalhaOriginal`.
  - Em `onFinalizada`: **não** apagar `_rascunhos[chave]`, preservando todos os campos preenchidos para consulta na aba `Serv. Concl.`.
- `lib/features/os_movel/presentation/os_movel_card.dart`:
  - Quando `!osAtiva` (`Serv. Concl.`), exibir banner informativo de OS concluída em modo somente leitura (`AbsorbPointer` apenas nos campos editáveis, mantendo `Copiar` e prévia dos campos preenchidos visíveis).
- `pubspec.yaml` (`2.6.0+7`), `test/os_movel_test.dart`, `CHANGELOG.md`, `flutter analyze`, `flutter test`, `flutter build apk --release`.
