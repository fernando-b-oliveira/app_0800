# HANDOFF — continuar v3.5.2 (app Flutter MSGÁS Serviço de Campo)

Pasta: C:\Projetos\Aplicativo_Operacao\Flutter | Git: C:\Projetos (main, último commit 86fa61c = v3.5.1+33)
IFS10: https://erp.exemplo.com.br:48080/main/ifsapplications/projection/v1/

## Regras (resumo)
- PT-BR. Ler AGENTS.md e docs/ARQUITETURA_E_SEGURANCA.md antes de editar.
- SDD: atualizar SPEC.md (CA-xx), PLANO.md, TAREFAS.md, AGENTS.md (BUG-xxx), CHANGELOG.md, pubspec.yaml. +1 teste por bug (test/campo_hotfix_v3_5_1_test.dart) e atualizar test/meta_auditoria_e_mutacao_test.dart.
- flutter: C:\Automacao\Ferramentas\flutter\bin\flutter.bat. Sem catch (_), sem print(), sem fix_*.dart.
- Tetos ARQ-03: os_movel_card<=2700, medidas_rds_screen<=1380, os_movel_service<=1670.
- invokeMethod('x') em lib exige case "x" -> em MainActivity.kt.
- Nunca $select em ReportInWorkOrderHandling.svc/ActiveSeparateSet.
- Gate: Executar-Validar-Projeto.bat --nopause ; build: Executar-Compilar-Flutter.bat --nopause.

## Problema aberto
Enviar RDS (módulo Medidas RDS e dentro da OS) não grava no IFS10. Última medição CGR2-ERS2 = 2026-12-03T10:20:19Z; nada depois.
Investigar: lib/features/medidas_rds/data/medidas_rds_service.dart (_gravarParametroNoIfs, POST MaintEngApp.svc/NewMeasurement: Contract, MchCode, TestPointSeq, TestPointId, TestSeqId='*', ParameterCode, NewReadValue, NewReadDate, MeasurementNote, Remark, MeterId);
lib/features/os_movel/presentation/os_rota_card.dart (~686-760); lib/app/app_sync_runner.dart; lib/core/sync/sync_engine.dart (backoff/erroRegra).
Pedir ao usuário o log do botão Diagnóstico. Obs: EN_EL (kWh) vira PreliminaryReading no IFS; testar com P_ENT/T_ENT.
Depois: bump 3.5.2+34, validar, compilar, commit.

## Dados de teste no IFS10 (limpar no fim, só com FERNANDOA.ESTAGIO logado)
- OS 38462 (rota): tarefas 214901 (CGR3-PS) e 214904 (CGR3-TX), exec 1, MobileWorkOrderSeq 45291/45290. Cancelar e remover medições de teste criadas por FERNANDOA.ESTAGIO/FERNANDO.
- Placa CGR-PRO-0481 (autorizado apagar tudo): EquipmentFunctionalSet(CGR,CGR-PRO-0481) [PATCH LocationId=null antes], LocationPartyAddressSet AddressInfoId=6799, LocationSet(CGR-PRO-0481), MapPositionSet PositionId=49681, MediaLibrarySet LibraryId='13998' (+ itens). DELETE com If-Match=etag.
- Não tocar em nenhum outro dado de produção.

## Fechamento
Resumo: caso | esperado | obtido | status; arquivos alterados; caminho do APK (dist\MSGAS_Servico_de_Campo.apk); pendências.
