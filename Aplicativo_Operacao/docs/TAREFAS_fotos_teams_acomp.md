# TAREFAS — `v2.10.0+18` (Fotos na OS, Teams e Acompanhamento Emergencial)

- [x] 1. Criar `SPEC`, `PLANO` e `TAREFAS` em `docs/` e backups datados em `backup/`
- [x] 2. Implementar `salvarFotoLocalOs` e `compartilharParaTeams` em `AndroidManifest.xml`, `MainActivity.kt` e `CofreDispositivoService`
- [x] 3. Atualizar `enviarFotoParaOsETarefa` (somente `WorkOrder` em `MSG_TEC_AURENA`) e suporte `modoAcompEmergencial` em `os_movel_service.dart`
- [x] 4. Atualizar `formatar_falha_campo.dart` (`ModoAberturaOs`, prefixo `Acomp. Emergencial - `, `detectarTipoAtendimentoInicial`)
- [x] 5. Atualizar `abrir_os_form.dart` (sem TAG, modo superior `Acomp. Emergencial`) e `os_movel_screen.dart`
- [x] 6. Atualizar `os_movel_card.dart` (modal pós-conclusão para o Teams, botão `Enviar Teams` em `Serv. Concl.` e anexo exclusivo na OS)
- [x] 7. Criar testes `CA01..CA07`, atualizar `pubspec.yaml` (`2.10.0+18`) e `CHANGELOG.md`, rodar `flutter analyze`, `flutter test` e compilar `dist/MSGAS_Placas_Flutter.apk`
