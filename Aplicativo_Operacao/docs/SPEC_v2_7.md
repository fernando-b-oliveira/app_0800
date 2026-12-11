# SPEC — MSGÁS Serviço de Campo v2.7.0

## 1. Problema
1. **Medidas RDS com risco de falha silenciosa ou rejeição de data:** `formatarDataODataSemMs` usava `.toUtc()` (`+4h` à frente em `MSPRD10`), e `medidas_rds_service.dart` usava nomes de parâmetros desatualizados em `NewMeasurement` (`TestPntSeq` / `NewRecordedValue` / `RegDate` em vez de `TestPointSeq` / `NewReadValue` / `NewReadDate` do `$openapi`), além de consultar `EquipmentObjectMeasSet` em `MeasurementsForObjectHandling.svc` (que retorna HTTP 500) e ordenar `MeasurementHistorySet` por `RegDate` (em vez de `RegistrationDate`).
2. **Placas:** `abrirOsPlaca` e `_dispararAberturaOsProblema` usavam `.toUtc()` no `RegDate`, e `anexarFotoIfs` dependia apenas de `MediaPanel.svc` / `MediaItemHandling.svc` (restritos para perfis `MSG_TEC_AURENA`).
3. **Cancelamento de OS Móvel:** tarefas transferidas ao dispositivo móvel exigem cancelamento explícito via `TransferredTasksWorkAssignmentsHandling.svc/CancelAssignment` (`CancelTaskCause: 'MOB'`, `CancelletionCmnt`).
4. **Regra de Ponto e Descrição:** o técnico precisa registrar o ponto em tempo real no apontamento do IFS ao tocar no botão sequencial, mas se editar qualquer horário manualmente antes de concluir, todos os 4 horários continuam aparecendo na `Descrição da Falha` (`ErrDescrLo`) acrescidos de uma observação orientando considerar os horários informados na descrição (inclusive chegada) e não os da aba `Lançamento`.
5. **Consistência Visual:** os módulos `Placas`, `Medidas RDS` e `Abrir OS` não seguiam integralmente a estética **"Field Ops Pro"** do módulo `Minhas OS`.

## 2. Auditoria & Teste Real Controlado da API RDS (`CGR2-ERS1` / `TELEM`)
- **Teste realizado em produção com imediato cancelamento:**
  - Gravação via `MeasurementsForObjectHandling.svc` (`PATCH ValuesArray(TestPntSeq=3709,ParameterCode='TELEM')`) -> **HTTP `200 OK`**, `ValuesSeq = 383414`, `RegDate = "2026-11-25T08:36:38Z"`, `MeasuredValue = 1`, `MeasurementType = "RecordedReading"`.
  - Cancelamento imediato (`POST MarkIncorrectAssistantVirtualSet` -> `201 Created` + `POST MarkReadingInCorrect` -> `204 No Content`, motivo `"Teste API App - Desconsiderar"`).
  - Prova pós-cancelamento (`GET` em `MaintEngApp.svc/EquipmentObjectMeasSet`, `TechPortalMeasurementHandling.svc/MeasurementHistorySet` e `MeasurementsHandling.svc/EquipmentObjectMeasSet`): `ValuesSeq = 383414` com **`MeasurementType: "IncorrectReading"`** e equipamento preservado (`LastRegistrationDate: "2026-11-23T10:24:04Z"`).
- **Descobertas do `$openapi` aplicadas nesta versão:**
  - `NewMeasurement` (`MaintEngApp.svc` e `TechPortalMeasurementHandling.svc`) usa `TestPointSeq`, `TestSeqId`, `NewReadValue`, `NewReadDate`.
  - `MeasurementsForObjectHandling.svc` / `MeasurementsHandling.svc` aceitam `POST EquipmentObjMeasDlgSet` (`TestPntSeq`, `TestPointId`, `TestSequenceId`, `ParameterCode`, `NewReadingValue`, `RegDate`, `Remark`, `MeasurementNote`).
  - `TechPortalMeasurementHandling.svc/MeasurementHistorySet` ordena por `RegistrationDate`.

## 3. Objetivo
Corrigir todas as integrações de API (`Medidas RDS`, `Placas`, `Cancelamento OS Móvel`), reativar batida de ponto em tempo real com detecção de ajuste manual e aviso automático na `Descrição da Falha`, e unificar visualmente todos os módulos do aplicativo **MSGÁS SERVIÇO DE CAMPO** no padrão **"Field Ops Pro"**.

## 4. Casos de Aceite
| Caso | Entrada / Condição | Saída Esperada |
|---|---|---|
| CA01 | `formatarDataODataSemMs('2026-11-25T08:30:15.000')` | Retorna `'2026-11-25T08:30:15Z'` sem deslocamento UTC `+4h`. |
| CA02 | `medidas_rds_service.dart` | Usa `NewReadValue`, `NewReadDate`, `TestPointSeq`, `RegistrationDate` e `EquipmentObjMeasDlgSet` (sem `MeasurementsForObjectHandling.svc/EquipmentObjectMeasSet`). |
| CA03 | `montarTextoFalhaCampo` **sem** edição manual (`pontos == pontosBatidos`, `pontosEditadosManual` vazio) | Contém os 4 horários e **não** contém `OBSERVAÇÃO DE HORÁRIOS`. |
| CA04 | `montarTextoFalhaCampo` **com** edição manual (ex.: `chegada` alterada de `08:15` para `08:10`) | Mantém todos os 4 horários **e** inclui `OBSERVAÇÃO DE HORÁRIOS` orientando considerar os horários da descrição e não os da aba Lançamento. |
| CA05 | `os_movel_service.dart` (`cancelarOsCriadaNoAppNoIFS`) | Inclui `TransferredTasksWorkAssignmentsHandling.svc/CancelAssignment` e `CancelletionCmnt` com motivo `'MOB'`. |
| CA06 | `ifs_client.dart` (`abrirOsPlaca` e `anexarFotoIfs`) | Não usa `.toUtc()` em `abrirOsPlaca` e inclui fallback `MaintEngApp.svc/CreateAndConnectMedia`. |
| CA07 | Telas `Placas`, `Medidas RDS` e `Abrir OS` | Seguem a paleta `#07111C` / `#101F34` / `#233650` / `#38BDF8` ("Field Ops Pro") sem regressão de `widget_test.dart`. |
