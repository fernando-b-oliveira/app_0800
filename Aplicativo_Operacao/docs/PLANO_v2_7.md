# PLANO — MSGÁS Serviço de Campo v2.7.0

1. **Etapa 1:** Backups datados `_2026-11-25_v2_7` e documentos `SPEC_v2_7.md`, `PLANO_v2_7.md`, `TAREFAS_v2_7.md`.
2. **Etapa 2 (APIs):**
   - `estacoes_primordiais.dart`: `formatarDataODataSemMs` sem `.toUtc()`.
   - `medidas_rds_service.dart`: `$orderby=RegistrationDate desc` no histórico `TechPortal`, `TestPointSeq`/`NewReadValue`/`NewReadDate`/`TestSeqId` em `NewMeasurement`, `POST EquipmentObjMeasDlgSet` em `MeasurementsForObjectHandling.svc`/`MeasurementsHandling.svc`, e `PATCH EquipmentObjectParamSet`.
   - `ifs_client.dart` e `main.dart`: `RegDate` local em `abrirOsPlaca` e `_dispararAberturaOsProblema`; `CreateAndConnectMedia` em `MaintEngApp.svc`/`TechPortalTaskExecution.svc` no `anexarFotoIfs`.
   - `os_movel_service.dart`: adicionar `TransferredTasksWorkAssignmentsHandling.svc/CancelAssignment` e `CancelPoolTask` com motivo `'MOB'` e `CancelletionCmnt` em `cancelarOsCriadaNoAppNoIFS`.
3. **Etapa 3 (Pontos em Tempo Real + Aviso de Edição Manual):**
   - `formatar_falha_campo.dart`: `listarPontosEditadosManualmente` + bloco `OBSERVAÇÃO DE HORÁRIOS` em `montarTextoFalhaCampo`.
   - `os_movel_screen.dart`: persistência de `pontosBatidos` e `pontosEditadosManual`.
   - `os_movel_card.dart`: batida em tempo real via `service.executarPontoCampo(...)`, detecção automática de edição manual e aviso visual no card.
4. **Etapa 4 (Redesign Visual "Field Ops Pro"):**
   - `abrir_os_form.dart`, `medidas_rds_screen.dart` e `main.dart` (Portão Inicial + 5 abas de `Placas`).
5. **Etapa 5:** `pubspec.yaml` (`2.7.0+9`), `test/medidas_rds_test.dart`, `test/os_movel_test.dart`, `CHANGELOG.md`, `flutter analyze`, `flutter test` e APK em `dist\MSGAS_Placas_Flutter.apk`.
