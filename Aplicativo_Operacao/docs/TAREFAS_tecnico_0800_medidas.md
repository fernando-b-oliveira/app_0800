# TAREFAS — Correção Login Técnico, Abertura OS 0800/Genérica e Medidas RDS Offline

- [x] Criar `SPEC_tecnico_0800_medidas.md`, `PLANO_tecnico_0800_medidas.md` e `TAREFAS_tecnico_0800_medidas.md`
- [x] Atualizar `IfsClient.verificarSessaoDetalhada()` e semeadura XSRF para técnicos `MSG_TEC_AURENA`
- [x] Atualizar `IfsLoginWebView` para concluir sessão mesmo quando Aurena Web renderizar `"No access"`
- [x] Atualizar `OsMovelService` com fallback de projeções `MSG_TEC_AURENA` (`MaintEngApp`, `TechPortalTaskExecution`, `WorkTaskHandling`)
- [x] Adicionar regras puras de abertura 0800/Genérica e `criarNovaOsComTarefas()` no `OsMovelService`
- [x] Criar `AbrirOsForm`, atualizar `OsMovelScreen` e adicionar barra inferior no módulo `OS Dispositivo Móvel`
- [x] Criar domínio `estacoes_primordiais.dart` das 6 estações primordiais + helpers offline
- [x] Criar serviço `medidas_rds_service.dart` (SharedPreferences + envio OData v4 em cascata com retomada parcial)
- [x] Criar tela `medidas_rds_screen.dart` (`Coletar` + `Lançamentos`) e integrar no menu e barra inferior do `main.dart`
- [x] Criar `test/medidas_rds_test.dart`, ampliar `test/os_movel_test.dart` e validar `flutter analyze` + `flutter test`
- [x] Compilar APK release (`dist/MSGAS_Placas_Flutter.apk`) e atualizar `CHANGELOG.md`
