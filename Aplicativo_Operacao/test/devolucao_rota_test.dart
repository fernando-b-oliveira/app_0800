import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_ifs_flutter/features/os_movel/data/os_clock_repository.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_ifs_transport.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_movel_service.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/formatar_falha_campo.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/os_atribuicao_regras.dart';

import 'helpers/fake_ifs_gateway.dart';

ExecucaoTarefaMovel _exec({
  required int taskSeq,
  required int execSeq,
  required String objstate,
  String? downloadedDateIso,
  bool enviadaParaCelular = true,
  int orderNo = 10,
}) =>
    ExecucaoTarefaMovel(
      taskSeq: taskSeq,
      executionInstanceSeq: execSeq,
      orderNo: orderNo,
      objstate: objstate,
      taskObjstate: 'RELEASED',
      description: 'CGR1-ERP',
      actualObjectId: 'CGR1-ERP',
      downloadedDateIso: downloadedDateIso,
      enviadaParaCelular: enviadaParaCelular,
    );

void main() {
  group('CA-72 / CA-73 — Consolidação de instâncias por TaskSeq', () {
    test('CA-72: duas instâncias ativas do mesmo TaskSeq viram 1 card priorizando ONROUTE', () {
      final lista = consolidarAtribuicoesPorTaskSeq([
        _exec(taskSeq: 214174, execSeq: 2, objstate: 'ASSIGNED'),
        _exec(
          taskSeq: 214174,
          execSeq: 1,
          objstate: 'ONROUTE',
          downloadedDateIso: '2026-12-07T09:41:29Z',
        ),
        _exec(taskSeq: 214175, execSeq: 1, objstate: 'ASSIGNED', orderNo: 20),
      ]);
      expect(lista.length, 2);
      final t214174 = lista.firstWhere((e) => e.taskSeq == 214174);
      expect(t214174.executionInstanceSeq, 1);
      expect(t214174.objstate, 'ONROUTE');
    });

    test('CA-73: instância ativa ASSIGNED vence instância encerrada COMPLETED na mesma TaskSeq', () {
      final porWo = <int, OrdemMovelItem>{
        38187: OrdemMovelItem(
          chave: '38187',
          woNo: 38187,
          taskSeq: 214174,
          executionInstanceSeq: 2,
          objstate: 'ASSIGNED',
          woObjstate: 'STARTED',
          enviadaParaCelular: true,
          titulo: 'Inspeção de Odorante',
          falhaOriginal: '',
          mchCode: 'CGR1-ERP',
          mchDesc: 'ERP',
          site: 'CGR',
          orgCode: 'OCGR',
        ),
      };
      final atribPorWo = <int, List<ExecucaoTarefaMovel>>{
        38187: [
          _exec(taskSeq: 214174, execSeq: 1, objstate: 'COMPLETED'),
          _exec(taskSeq: 214174, execSeq: 2, objstate: 'ASSIGNED'),
        ],
      };
      final res = finalizarListaOrdensMoveisIfs(porWo, atribPorWo);
      expect(res.single.atribuicoes.length, 1);
      expect(res.single.atribuicoes.single.executionInstanceSeq, 2);
      expect(res.single.atribuicoes.single.objstate, 'ASSIGNED');
    });

    test('CA-79: execução ativa no MWO (ONROUTE) com JtTask WORKDONE permanece na rota (caso 214177:2)', () {
      final porWo = <int, OrdemMovelItem>{
        38187: OrdemMovelItem(
          chave: '38187',
          woNo: 38187,
          taskSeq: 214175,
          executionInstanceSeq: 2,
          objstate: 'ASSIGNED',
          woObjstate: 'STARTED',
          enviadaParaCelular: true,
          titulo: 'Inspeção de Odorante',
          falhaOriginal: '',
          mchCode: 'CGR1-ERP',
          mchDesc: 'ERP',
          site: 'CGR',
          orgCode: 'OCGR',
        ),
      };
      final atribPorWo = <int, List<ExecucaoTarefaMovel>>{
        38187: [
          _exec(taskSeq: 214175, execSeq: 2, objstate: 'ASSIGNED'),
          const ExecucaoTarefaMovel(
            taskSeq: 214177,
            executionInstanceSeq: 2,
            orderNo: 40,
            objstate: 'ONROUTE',
            taskObjstate: 'WORKDONE',
            description: 'POSTO BRITO',
            actualObjectId: 'CGR2-BR',
            enviadaParaCelular: true,
          ),
        ],
      };
      final res = finalizarListaOrdensMoveisIfs(porWo, atribPorWo);
      expect(res.single.atribuicoes.length, 2);
      expect(res.single.atribuicoes.any((a) => a.taskSeq == 214177), isTrue);
    });
  });

  group('CA-74..CA-77 — Devolução automática SetReturnWA e fechamento WORKDONE', () {
    test('CA-74 + CA-77: concluirTarefaRotaNoIfs encerra irmã do mesmo técnico, chama SetReturnWA e confirma WORKDONE', () async {
      final estadosExec = <int, String>{1: 'WORKSTARTED', 2: 'ASSIGNED', 3: 'ONROUTE'};
      final resourcePorExec = <int, int>{1: 300, 2: 300, 3: 999}; // exec 3 é outro técnico
      var estadoOs = 'STARTED';
      final devolucoes = <int>[];

      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (m, ep, c) {
          if (m == 'GET' && ep.contains("TaskSeq%20eq%20214174")) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  for (final e in estadosExec.entries)
                    {
                      'TaskSeq': 214174,
                      'ExecutionInstanceSeq': e.key,
                      'ResourceSeq': resourcePorExec[e.key],
                      'Objstate': e.value,
                    }
                ],
              },
            };
          }
          if (m == 'GET' && ep.contains('ExecutionInstanceSeq=')) {
            final match = RegExp(r'ExecutionInstanceSeq=(\d+)').firstMatch(ep);
            final seq = int.tryParse(match?.group(1) ?? '1') ?? 1;
            return {
              'ok': true,
              'status': 200,
              'json': {'TaskSeq': 214174, 'ExecutionInstanceSeq': seq, 'Objstate': estadosExec[seq] ?? 'ASSIGNED', '@odata.etag': 'W/"1"'},
            };
          }
          if (m == 'GET' && ep.contains('JtTaskSet(TaskSeq=214174)')) {
            return {'ok': true, 'status': 200, 'json': {'TaskSeq': 214174, 'Objstate': 'WORKDONE', '@odata.etag': 'W/"1"'}};
          }
          if (m == 'GET' && ep.contains('ActiveSeparateSet(WoNo=38187)')) {
            return {'ok': true, 'status': 200, 'json': {'WoNo': 38187, 'Objstate': estadoOs, '@odata.etag': 'W/"1"'}};
          }
          if (m == 'POST' && ep.contains('JtExecutionInstance_CustomCompleteWork')) {
            final match = RegExp(r'ExecutionInstanceSeq=(\d+)').firstMatch(ep);
            final seq = int.tryParse(match?.group(1) ?? '1') ?? 1;
            estadosExec[seq] = 'COMPLETED';
            return {'ok': true, 'status': 204, 'json': <String, dynamic>{}};
          }
          if (m == 'POST' && ep.endsWith('MaintEngApp.svc/SetReturnWA')) {
            final seq = (c as Map)['ExecutionInstanceSeq'] as int;
            devolucoes.add(seq);
            return {'ok': true, 'status': 204, 'json': <String, dynamic>{}};
          }
          if (m == 'POST' && ep.contains('ActiveSeparate_Work')) {
            estadoOs = 'WORKDONE';
            return {'ok': true, 'status': 204, 'json': <String, dynamic>{}};
          }
          return {'ok': true, 'status': 204, 'json': <String, dynamic>{}};
        },
      );

      final repo = OsClockRepository(OsIfsTransport(ifs: gw));
      final concluiuOs = await repo.concluirTarefaRotaNoIfs(
        woNo: 38187,
        taskSeq: 214174,
        execSeq: 1,
        gravarNotaInspecaoFn: ({required taskSeq, required nota}) async => nota,
        listarTarefasFn: (woNo) async => const [
          TarefaMovel(
            taskSeq: 214174,
            orderNo: 10,
            description: 'CGR1-ERP',
            objstate: 'WORKDONE',
            actualObjectId: 'CGR1-ERP',
            actualObjectDescription: 'ERP',
            organizationId: 'OCGR',
            organizationSite: 'CGR',
            remark: '',
          ),
        ],
      );

      expect(concluiuOs, isTrue);
      expect(estadosExec[1], 'COMPLETED');
      expect(estadosExec[2], 'COMPLETED'); // irmã do mesmo ResourceSeq 300 concluída
      expect(estadosExec[3], 'ONROUTE'); // outro técnico (999) preservado
      expect(devolucoes, containsAll([1, 2]));
      expect(devolucoes.contains(3), isFalse);
    });

    test('CA-75: erro em SetReturnWA não quebra conclusão principal', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (m, ep, c) {
          if (m == 'GET' && ep.contains('JtExecutionInstanceSet')) {
            return {'ok': true, 'status': 200, 'json': {'Objstate': 'WORKSTARTED', '@odata.etag': 'W/"1"'}};
          }
          if (m == 'POST' && ep.endsWith('MaintEngApp.svc/SetReturnWA')) {
            return {'ok': false, 'status': 404, 'erro': 'ODP_RESOURCE_NOTFOUND'};
          }
          return {'ok': true, 'status': 204, 'json': <String, dynamic>{}};
        },
      );

      final st = await OsClockRepository(OsIfsTransport(ifs: gw))
          .executarPontoCampo(214866, 1, 'finalizar', 'WORKSTARTED');
      expect(st, 'COMPLETED');
      expect(
        gw.chamadas.any((c) => c.metodo == 'POST' && c.endpoint == 'MaintEngApp.svc/SetReturnWA'),
        isTrue,
      );
    });

    test('CA-76: se ActiveSeparate permanecer STARTED, concluirTarefaRotaNoIfs retorna false', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (m, ep, c) {
          if (m == 'GET' && ep.contains('ExecutionInstanceSeq=')) {
            return {'ok': true, 'status': 200, 'json': {'TaskSeq': 214866, 'ExecutionInstanceSeq': 1, 'Objstate': 'COMPLETED', '@odata.etag': 'W/"1"'}};
          }
          if (m == 'GET' && ep.contains('JtTaskSet(TaskSeq=214866)')) {
            return {'ok': true, 'status': 200, 'json': {'TaskSeq': 214866, 'Objstate': 'WORKDONE', '@odata.etag': 'W/"1"'}};
          }
          if (m == 'GET' && ep.contains('ActiveSeparateSet(WoNo=38456)')) {
            return {'ok': true, 'status': 200, 'json': {'WoNo': 38456, 'Objstate': 'STARTED', '@odata.etag': 'W/"1"'}};
          }
          if (m == 'POST' && ep.contains('ActiveSeparate_')) {
            return {'ok': false, 'status': 403, 'erro': 'SE_UNAUTHORIZED'};
          }
          return {'ok': true, 'status': 200, 'json': {'value': []}};
        },
      );

      final repo = OsClockRepository(OsIfsTransport(ifs: gw));
      final concluiuOs = await repo.concluirTarefaRotaNoIfs(
        woNo: 38456,
        taskSeq: 214866,
        execSeq: 1,
        gravarNotaInspecaoFn: ({required taskSeq, required nota}) async => nota,
        listarTarefasFn: (woNo) async => const [
          TarefaMovel(
            taskSeq: 214866,
            orderNo: 10,
            description: 'POSTO BRITO',
            objstate: 'WORKDONE',
            actualObjectId: 'CGR2-BR',
            actualObjectDescription: 'BR',
            organizationId: 'OCGR',
            organizationSite: 'CGR',
            remark: '',
          ),
        ],
      );

      expect(concluiuOs, isFalse);
    });

    test('CA-78: marcarTarefaIncompletaNoIfs encerra e devolve irmãs do mesmo ResourceSeq', () async {
      final incompletadas = <int>[];
      final devolvidas = <int>[];

      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (m, ep, c) {
          if (m == 'GET' && ep.contains('TaskSeq%20eq%20214174')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {'TaskSeq': 214174, 'ExecutionInstanceSeq': 1, 'ResourceSeq': 300, 'Objstate': 'ONROUTE'},
                  {'TaskSeq': 214174, 'ExecutionInstanceSeq': 2, 'ResourceSeq': 300, 'Objstate': 'ASSIGNED'},
                  {'TaskSeq': 214174, 'ExecutionInstanceSeq': 3, 'ResourceSeq': 300, 'Objstate': 'INCOMPLETED'},
                  {'TaskSeq': 214174, 'ExecutionInstanceSeq': 4, 'ResourceSeq': 999, 'Objstate': 'ASSIGNED'},
                ],
              },
            };
          }
          if (m == 'POST' && ep.endsWith('TechPortalTaskExecution.svc/ClockOutAndIncomplete')) {
            incompletadas.add((c as Map)['ExecutionInstanceSeq'] as int);
            return {'ok': true, 'status': 204, 'json': <String, dynamic>{}};
          }
          if (m == 'POST' && ep.endsWith('MaintEngApp.svc/SetReturnWA')) {
            devolvidas.add((c as Map)['ExecutionInstanceSeq'] as int);
            return {'ok': true, 'status': 204, 'json': <String, dynamic>{}};
          }
          return {'ok': true, 'status': 204, 'json': <String, dynamic>{}};
        },
      );

      final res = await OsClockRepository(OsIfsTransport(ifs: gw)).marcarTarefaIncompletaNoIfs(
        taskSeq: 214174,
        execSeq: 1,
        causeId: 'REM',
      );
      expect(res, 'INCOMPLETED');
      expect(incompletadas, containsAll([1, 2]));
      expect(incompletadas.contains(3), isFalse);
      expect(incompletadas.contains(4), isFalse);
      expect(devolvidas, containsAll([1, 2]));
    });
  });

  group('CA-80 — Fluxo completo OsMovelService.listarAtribuicoesMoveis (OS #38187 real)', () {
    test('CA-80: OS #38187 com 214174 (3 instâncias) e 214177 (WORKDONE/ONROUTE) retorna exatamente 5 tarefas únicas', () async {
      SharedPreferences.setMockInitialValues({});
      const tecFernando = TecnicoMovel(
        site: 'CGR',
        orgCode: 'OCGR',
        company: '10',
        employeeId: '300',
        resourceId: 'FERNANDO',
        resourceSeq: 300,
      );

      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (m, ep, c) {
          final dec = Uri.decodeFull(ep);
          if (ep.startsWith('MaintEngApp.svc/MobileWorkOrderSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {'MobileWorkOrderSeq': 45472, 'WoNo': 38187, 'TaskSeq': 214174, 'ExecutionInstanceSeq': 1, 'UserId': 'FERNANDO', 'KeepReturn': 'Keep'},
                  {'MobileWorkOrderSeq': 45584, 'WoNo': 38187, 'TaskSeq': 214174, 'ExecutionInstanceSeq': 2, 'UserId': 'FERNANDO', 'KeepReturn': 'Keep'},
                  {'MobileWorkOrderSeq': 45591, 'WoNo': 38187, 'TaskSeq': 214174, 'ExecutionInstanceSeq': 3, 'UserId': 'FERNANDO', 'KeepReturn': 'Keep'},
                  {'MobileWorkOrderSeq': 45583, 'WoNo': 38187, 'TaskSeq': 214175, 'ExecutionInstanceSeq': 2, 'UserId': 'FERNANDO', 'KeepReturn': 'Keep'},
                  {'MobileWorkOrderSeq': 45589, 'WoNo': 38187, 'TaskSeq': 214176, 'ExecutionInstanceSeq': 3, 'UserId': 'FERNANDO', 'KeepReturn': 'Keep'},
                  {'MobileWorkOrderSeq': 45587, 'WoNo': 38187, 'TaskSeq': 214177, 'ExecutionInstanceSeq': 2, 'UserId': 'FERNANDO', 'KeepReturn': 'Keep'},
                  {'MobileWorkOrderSeq': 45590, 'WoNo': 38187, 'TaskSeq': 214178, 'ExecutionInstanceSeq': 3, 'UserId': 'FERNANDO', 'KeepReturn': 'Keep'},
                ],
              },
            };
          }
          if (ep.startsWith('WorkTaskHandling.svc/JtExecutionInstanceSet')) {
            if (dec.contains("JtExecutionInstanceState'COMPLETED'")) {
              return {
                'ok': true,
                'status': 200,
                'json': {
                  'value': [
                    {'TaskSeq': 214174, 'ExecutionInstanceSeq': 3, 'WoNo': 38187, 'Objstate': 'INCOMPLETED', 'TaskObjState': 'RELEASED', 'ResourceSeq': 300, 'ResourceId': 'FERNANDO', 'SentDate': '2026-12-07T16:34:47Z'},
                  ],
                },
              };
            }
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {'TaskSeq': 214174, 'ExecutionInstanceSeq': 1, 'WoNo': 38187, 'Objstate': 'ONROUTE', 'TaskObjState': 'RELEASED', 'ResourceSeq': 300, 'ResourceId': 'FERNANDO', 'SentDate': '2026-12-04T16:34:19Z', 'DownloadedDate': '2026-12-07T09:41:29Z'},
                  {'TaskSeq': 214174, 'ExecutionInstanceSeq': 2, 'WoNo': 38187, 'Objstate': 'ASSIGNED', 'TaskObjState': 'RELEASED', 'ResourceSeq': 300, 'ResourceId': 'FERNANDO', 'SentDate': '2026-12-07T16:34:28Z'},
                  {'TaskSeq': 214175, 'ExecutionInstanceSeq': 2, 'WoNo': 38187, 'Objstate': 'ASSIGNED', 'TaskObjState': 'RELEASED', 'ResourceSeq': 300, 'ResourceId': 'FERNANDO', 'SentDate': '2026-12-07T16:34:28Z', 'DownloadedDate': '2026-12-07T16:41:58Z'},
                  {'TaskSeq': 214176, 'ExecutionInstanceSeq': 3, 'WoNo': 38187, 'Objstate': 'ASSIGNED', 'TaskObjState': 'RELEASED', 'ResourceSeq': 300, 'ResourceId': 'FERNANDO', 'SentDate': '2026-12-07T16:34:47Z', 'DownloadedDate': '2026-12-07T16:41:59Z'},
                  {'TaskSeq': 214177, 'ExecutionInstanceSeq': 2, 'WoNo': 38187, 'Objstate': 'ONROUTE', 'TaskObjState': 'WORKDONE', 'ResourceSeq': 300, 'ResourceId': 'FERNANDO', 'SentDate': '2026-12-07T16:34:47Z', 'DownloadedDate': '2026-12-07T16:41:59Z'},
                  {'TaskSeq': 214178, 'ExecutionInstanceSeq': 3, 'WoNo': 38187, 'Objstate': 'ASSIGNED', 'TaskObjState': 'RELEASED', 'ResourceSeq': 300, 'ResourceId': 'FERNANDO', 'SentDate': '2026-12-07T16:34:47Z', 'DownloadedDate': '2026-12-07T16:41:59Z'},
                ],
              },
            };
          }
          if (ep.startsWith('WorkTaskHandling.svc/JtTaskSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {'TaskSeq': 214174, 'OrderNo': 10, 'WoNo': 38187, 'Description': 'CGR1-ERP', 'Objstate': 'RELEASED', 'ActualObjectId': 'CGR1-ERP', 'TransferredToMobile': true},
                  {'TaskSeq': 214175, 'OrderNo': 20, 'WoNo': 38187, 'Description': 'CGR2-ADM', 'Objstate': 'RELEASED', 'ActualObjectId': 'CGR2-ADM', 'TransferredToMobile': true},
                  {'TaskSeq': 214176, 'OrderNo': 30, 'WoNo': 38187, 'Description': 'CGR3-ECPS', 'Objstate': 'RELEASED', 'ActualObjectId': 'CGR3-ECPS', 'TransferredToMobile': true},
                  {'TaskSeq': 214177, 'OrderNo': 40, 'WoNo': 38187, 'Description': 'POSTO BRITO', 'Objstate': 'WORKDONE', 'ActualObjectId': 'CGR2-BR', 'TransferredToMobile': true},
                  {'TaskSeq': 214178, 'OrderNo': 50, 'WoNo': 38187, 'Description': 'CGR2-ERS3', 'Objstate': 'RELEASED', 'ActualObjectId': 'CGR2-ERS3', 'TransferredToMobile': true},
                ],
              },
            };
          }
          if (ep.startsWith('ReportInWorkOrderHandling.svc/ActiveSeparateSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {'WoNo': 38187, 'Objstate': 'STARTED', 'ErrDescr': 'Inspeção de Concentração de Odorante', 'RounddefId': 'ODOPERIF', 'Contract': 'CGR', 'OrgCode': 'OCGR'},
                ],
              },
            };
          }
          return {'ok': true, 'status': 200, 'json': {'value': []}};
        },
      );

      final lista = await OsMovelService(ifs: gw).listarAtribuicoesMoveis(tecFernando, ignorarCacheDelta: true);
      final os38187 = lista.firstWhere((o) => o.woNo == 38187);
      expect(os38187.atribuicoes.map((a) => a.taskSeq).toList(), [214174, 214175, 214176, 214177, 214178]);
      final t214174 = os38187.atribuicoes.firstWhere((a) => a.taskSeq == 214174);
      expect(t214174.executionInstanceSeq, 1);
      expect(t214174.objstate, 'ONROUTE');
      final t214177 = os38187.atribuicoes.firstWhere((a) => a.taskSeq == 214177);
      expect(t214177.objstate, 'ONROUTE');
    });
  });
}
