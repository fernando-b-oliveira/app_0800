import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app_ifs_flutter/core/logging/app_logger.dart';
import 'package:app_ifs_flutter/core/network/ifs_client.dart';
import 'package:app_ifs_flutter/core/network/ifs_error.dart';
import 'package:app_ifs_flutter/core/storage/cofre_dispositivo_service.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_movel_service.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_queue_repository.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/formatar_falha_campo.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/os_atribuicao_regras.dart';

import 'helpers/fake_ifs_gateway.dart';

class _FakeDioAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) responder;

  _FakeDioAdapter(this.responder);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      responder(options);

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    CofreDispositivoService().resetarParaTestes();
    AppLogger.i.limpar();
  });

  group('BUG-020 / CA-43 — Paridade Atribuição & Despacho (Extensão IFS2) vs App Móvel', () {
    test('Regras puras: limpeza de \\r\\n\\t, normalização PT-BR/DB IFS10, propriedade e prioridade de execução', () {
      expect(limparIdentificadorIfs('\rFERNANDOA\n\t '), 'FERNANDOA');
      expect(normalizarEstadoExecIfs('Atribuído'), 'ASSIGNED');
      expect(normalizarEstadoExecIfs('Em Rota'), 'ONROUTE');
      expect(normalizarEstadoExecIfs('No Local'), 'WAITINGATLOCATION');
      expect(normalizarEstadoExecIfs('Em Atendimento'), 'WORKSTARTED');
      expect(normalizarEstadoExecIfs('Iniciado'), 'WORKSTARTED');
      expect(normalizarEstadoExecIfs('Pendente'), 'PENDING');
      expect(normalizarEstadoExecIfs('Pausado'), 'ONHOLD');
      expect(normalizarEstadoExecIfs('Concluído'), 'COMPLETED');
      expect(normalizarEstadoExecIfs('Cancelado'), 'CANCELLED');
      expect(normalizarEstadoExecIfs('Incompleto'), 'INCOMPLETED');
      expect(normalizarEstadoTarefaIfs('Trabalho Concluído'), 'WORKDONE');
      expect(normalizarEstadoWoIfs('Finalizado'), 'FINISHED');

      expect(ehExecucaoEncerradaIfs('Concluído'), isTrue);
      expect(ehExecucaoCanceladaIfs('Cancelado'), isTrue);
      expect(ehExecucaoEncerradaIfs('Em Rota'), isFalse);
      expect(prioridadeEstadoExecIfs('ONROUTE'), greaterThan(prioridadeEstadoExecIfs('ASSIGNED')));
      expect(prioridadeEstadoExecIfs('WAITINGATLOCATION'), greaterThan(prioridadeEstadoExecIfs('ONROUTE')));
      expect(prioridadeEstadoExecIfs('WORKSTARTED'), greaterThan(prioridadeEstadoExecIfs('WAITINGATLOCATION')));

      const tec = TecnicoMovel(
        site: 'CGR',
        orgCode: 'OCGR',
        company: 'MSGAS',
        employeeId: 'FERNANDOA',
        resourceId: 'FERNANDO',
        resourceSeq: 300,
      );
      expect(pertenceAoTecnicoIfs(registro: {'ResourceSeq': 300}, tecnico: tec), isTrue);
      expect(pertenceAoTecnicoIfs(registro: {'ResourceSeq': 318}, tecnico: tec), isFalse);
      expect(pertenceAoTecnicoIfs(registro: {'UserId': 'FERNANDOA'}, tecnico: tec, exigirIdentificador: true), isTrue);
      expect(pertenceAoTecnicoIfs(registro: {'UserId': 'SERGIO'}, tecnico: tec, exigirIdentificador: true), isFalse);
      expect(pertenceAoTecnicoIfs(registro: {}, tecnico: tec, exigirIdentificador: true), isFalse);
    });

    test('identificarTecnicoLogado limpa \\r e resolve ResourceId via MaintEngApp.ResourceSet quando UserId vem null', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: '',
        onHttp: (metodo, ep, corpo) {
          if (ep.startsWith('TechPortalTaskExecution.svc/GetUserDefaults')) {
            return {'ok': false, 'status': 403, 'json': null, 'erro': 'Forbidden'};
          }
          if (ep.startsWith('MaintEngApp.svc/GetUserDefaults')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'EmployeeId': '\rFERNANDOA',
                'UserId': null,
                'ResourceId': null,
                'ResourceSeq': 300,
                'Site': 'CGR',
                'MaintOrg': 'OCGR',
                'CompanyId': 'MSGAS',
              },
            };
          }
          if (ep.startsWith('MaintEngApp.svc/ResourceSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {'ResourceSeq': 300, 'ResourceId': 'FERNANDO'},
                ],
              },
            };
          }
          return {'ok': true, 'status': 200, 'json': {'value': []}};
        },
      );

      final service = OsMovelService(ifs: gw);
      final tec = await service.identificarTecnicoLogado();

      expect(tec.employeeId, 'FERNANDOA');
      expect(tec.resourceId, 'FERNANDO');
      expect(tec.resourceSeq, 300);
      expect(gw.usuarioSessao, 'FERNANDO');
    });

    test('IfsClient.testavel trata HTTP 200 <ERROR>ODP_SERIALIZATION_ERROR</ERROR> como server5xx (nunca Ok({}) nem offline)', () async {
      var expirou = false;
      var falhouRede = false;
      var corpoStream = '<ERROR>{"error":{"code":"ODP_SERIALIZATION_ERROR","message":"Erro ao serializar conteúdo."}}</ERROR>';
      final dio = Dio(BaseOptions(
        baseUrl: IfsClient.baseProj,
        validateStatus: (s) => s != null && s < 600,
      ));
      dio.httpClientAdapter = _FakeDioAdapter((opts) async {
        return ResponseBody.fromString(
          corpoStream,
          200,
          headers: {Headers.contentTypeHeader: ['application/json']},
        );
      });

      final client = IfsClient.testavel(dioTeste: dio)
        ..onSessaoExpirada = () {
          expirou = true;
        }
        ..onFalhaRedeDetectada = () {
          falhouRede = true;
        };

      final resDireto = await client.requestTipado('GET', 'WorkOrderHandling.svc/WorkOrderSet');
      expect(resDireto.isErr, isTrue);
      expect(resDireto.errorOrNull?.kind, IfsErrorKind.server5xx);
      expect(resDireto.errorOrNull?.abortaCascata, isFalse);
      expect(resDireto.errorOrNull?.kind.permiteFallbackProjeccao, isTrue);
      expect(resDireto.errorOrNull?.message.contains('ODP_SERIALIZATION_ERROR'), isTrue);

      corpoStream =
          '{"value":[{"WoNo":1},<ERROR>{"error":{"code":"ODP_SERIALIZATION_ERROR","message":"Erro ao serializar conteúdo."}}</ERROR>';
      final resParcial = await client.requestTipado('GET', 'WorkOrderHandling.svc/WorkOrderSet');
      expect(resParcial.isErr, isTrue);
      expect(resParcial.errorOrNull?.kind, IfsErrorKind.server5xx);
      expect(resParcial.errorOrNull?.abortaCascata, isFalse);
      expect(resParcial.errorOrNull?.message.contains('ODP_SERIALIZATION_ERROR'), isTrue);
      expect(expirou, isFalse);
      expect(falhouRede, isFalse);
    });

    test('listarAtribuicoesMoveis replica exatamente os 6 servicos ativos do Fernando (#38397 e #36930), enriquece ErrDescrLo e respeita ONROUTE', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          if (ep.startsWith('WorkTaskHandling.svc/JtExecutionInstanceSet')) {
            final dec = Uri.decodeFull(ep);
            if (dec.contains("'COMPLETED'")) {
              return {'ok': true, 'status': 200, 'json': {'value': []}};
            }
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'WoNo': 36930,
                    'TaskSeq': 210988,
                    'ExecutionInstanceSeq': 2,
                    'ResourceSeq': 300,
                    'Objstate': 'ASSIGNED',
                    'TaskObjState': 'RELEASED',
                    'SentDate': '2026-12-02T08:06:00Z',
                  },
                  {
                    'WoNo': 36930,
                    'TaskSeq': 210991,
                    'ExecutionInstanceSeq': 2,
                    'ResourceSeq': 300,
                    'Objstate': 'ONROUTE',
                    'TaskObjState': 'WORKSTARTED',
                    'SentDate': '2026-12-02T08:06:00Z',
                  },
                  {
                    'WoNo': 36930,
                    'TaskSeq': 210996,
                    'ExecutionInstanceSeq': 4,
                    'ResourceSeq': 300,
                    'Objstate': 'ASSIGNED',
                    'TaskObjState': 'RELEASED',
                    'SentDate': '2026-12-02T08:06:00Z',
                  },
                  {
                    'WoNo': 36930,
                    'TaskSeq': 210997,
                    'ExecutionInstanceSeq': 4,
                    'ResourceSeq': 300,
                    'Objstate': 'ASSIGNED',
                    'TaskObjState': 'RELEASED',
                    'SentDate': '2026-12-02T08:06:00Z',
                  },
                  {
                    'WoNo': 36930,
                    'TaskSeq': 210998,
                    'ExecutionInstanceSeq': 4,
                    'ResourceSeq': 300,
                    'Objstate': 'ASSIGNED',
                    'TaskObjState': 'RELEASED',
                    'SentDate': '2026-12-02T08:06:00Z',
                  },
                  {
                    'WoNo': 38397,
                    'TaskSeq': 214676,
                    'ExecutionInstanceSeq': 1,
                    'ResourceSeq': 300,
                    'Objstate': 'ASSIGNED',
                    'TaskObjState': 'RELEASED',
                    'SentDate': '2026-12-02T10:00:00Z',
                  },
                  // Ruído 1: tarefa já encerrada com atribuição presa em ASSIGNED
                  {
                    'WoNo': 36930,
                    'TaskSeq': 210900,
                    'ExecutionInstanceSeq': 1,
                    'ResourceSeq': 300,
                    'Objstate': 'ASSIGNED',
                    'TaskObjState': 'WORKDONE',
                    'SentDate': '2026-11-30T08:00:00Z',
                  },
                  // Ruído 2: execução de outro técnico (SERGIO)
                  {
                    'WoNo': 39000,
                    'TaskSeq': 219000,
                    'ExecutionInstanceSeq': 1,
                    'ResourceSeq': 318,
                    'Objstate': 'ASSIGNED',
                    'TaskObjState': 'RELEASED',
                    'SentDate': '2026-12-02T09:00:00Z',
                  },
                ],
              },
            };
          }
          if (ep.startsWith('TechPortalTaskExecution.svc/MobileWorkOrderSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'WoNo': 38397,
                    'TaskSeq': 214676,
                    'ExecutionInstanceSeq': 1,
                    'UserId': 'FERNANDO',
                    'EiStatusDb': 'ASSIGNED',
                    'WoStatusDb': 'RELEASED',
                  },
                  // Ruído MWO: registro sem UserId (órfão de outro técnico / KeepReturn)
                  {
                    'WoNo': 37777,
                    'TaskSeq': 212000,
                    'ExecutionInstanceSeq': 1,
                    'UserId': null,
                    'EiStatusDb': 'ASSIGNED',
                    'WoStatusDb': 'RELEASED',
                  },
                  // Ruído MWO: outro técnico explícito
                  {
                    'WoNo': 39001,
                    'TaskSeq': 219001,
                    'ExecutionInstanceSeq': 1,
                    'UserId': 'SERGIO',
                    'EiStatusDb': 'ASSIGNED',
                    'WoStatusDb': 'RELEASED',
                  },
                ],
              },
            };
          }
          if (ep.startsWith('WorkOrderHandling.svc/WorkOrderSet')) {
            // Simula ODP_SERIALIZATION_ERROR -> força fallback em MaintEngApp/ActiveSeparateSet
            return {'ok': false, 'status': 500, 'json': null, 'erro': 'ODP_SERIALIZATION_ERROR'};
          }
          if (ep.startsWith('MaintEngApp.svc/ActiveSeparateSet')) {
            if (ep.contains('select=WoNo,ErrDescrLo')) {
              return {
                'ok': true,
                'status': 200,
                'json': {
                  'value': [
                    {'WoNo': 38397, 'ErrDescrLo': 'DETALHE COMPLETO DA OS 38397'},
                    {'WoNo': 36930, 'ErrDescrLo': 'INSPECAO DAS CAIXAS DO SETOR'},
                  ],
                },
              };
            }
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'WoNo': 38397,
                    'Objstate': 'RELEASED',
                    'Contract': 'CGR',
                    'OrgCode': 'CGR',
                    'ErrDescr': 'TRANSFERÊNCIA 0800',
                    'ErrDescrLo': null,
                    'MchCode': '0800',
                  },
                  {
                    'WoNo': 36930,
                    'Objstate': 'STARTED',
                    'Contract': 'CGR',
                    'OrgCode': 'OCGR',
                    'ErrDescr': 'ROTA DE INSPEÇÃO CGR',
                    'ErrDescrLo': null,
                    'MchCode': 'CGR',
                  },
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
                  {'TaskSeq': 214676, 'WoNo': 38397, 'Objstate': 'RELEASED', 'Description': 'TRANSFERÊNCIA 0800', 'OrganizationSite': 'CGR', 'OrganizationId': 'CGR'},
                  {'TaskSeq': 210997, 'WoNo': 36930, 'Objstate': 'RELEASED', 'Description': 'RMJA-030-01 - Inspecionar caixa de válvula'},
                  {'TaskSeq': 210998, 'WoNo': 36930, 'Objstate': 'RELEASED', 'Description': 'TCEN-001 - Inspecionar caixa de válvula'},
                  {'TaskSeq': 210991, 'WoNo': 36930, 'Objstate': 'WORKSTARTED', 'Description': 'RJNV-030-02 - Inspecionar caixa de válvula'},
                  {'TaskSeq': 210996, 'WoNo': 36930, 'Objstate': 'RELEASED', 'Description': 'TMP-003 - Inspecionar caixa de válvula'},
                  {'TaskSeq': 210988, 'WoNo': 36930, 'Objstate': 'RELEASED', 'Description': 'MJA-002 - Inspecionar caixa de válvula'},
                ],
              },
            };
          }
          return {'ok': true, 'status': 200, 'json': {'value': []}};
        },
      );

      const tec = TecnicoMovel(
        site: 'CGR',
        orgCode: 'OCGR',
        company: 'MSGAS',
        employeeId: 'FERNANDOA',
        resourceId: 'FERNANDO',
        resourceSeq: 300,
      );
      final service = OsMovelService(ifs: gw);
      final ordens = await service.listarAtribuicoesMoveis(tec);

      // Valida sanitização de URLs enviadas e paridade com despacho_servicos.js:171
      final urls = gw.chamadas.map((c) => c.endpoint).toList();
      final decUrls = urls.map(Uri.decodeFull).toList();
      expect(urls.any((u) => u.contains('%22')), isFalse);
      expect(urls.any((u) => u.contains('AssignedAssignmentsSet')), isFalse);
      expect(decUrls.any((u) => u.contains('WorkTaskHandling.svc/JtExecutionInstanceSet') && u.contains('TaskObjState') && u.contains('CreatedDate desc')), isTrue);
      expect(urls.where((u) => u.contains('WorkOrderSet')).every((u) => !u.contains('ErrDescrLo')), isTrue);
      expect(urls.any((u) => u.contains('MaintEngApp.svc/ActiveSeparateSet') && u.contains('select=WoNo,ErrDescrLo')), isTrue);

      // Exatamente as 2 OS do print ordenadas por woNo desc (#38397 primeiro, #36930 depois)
      expect(ordens.map((o) => o.woNo).toList(), [38397, 36930]);
      expect(ordens[0].objstate, 'ASSIGNED');
      expect(ordens[0].falhaOriginal, 'DETALHE COMPLETO DA OS 38397');
      expect(ordens[0].atribuicoes.map((t) => t.taskSeq).toList(), [214676]);
      expect(ordens[1].objstate, 'ONROUTE');
      expect(ordens[1].falhaOriginal, 'INSPECAO DAS CAIXAS DO SETOR');
      expect(
        ordens[1].atribuicoes.map((t) => t.taskSeq).toSet(),
        {210988, 210991, 210996, 210997, 210998},
      );
    });

    test('CompletedAssignmentsSet com Objstate null e State Concluido em PT-BR nao vira ASSIGNED e exclui outro tecnico', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          if (ep.startsWith('WorkTaskHandling.svc/JtExecutionInstanceSet')) {
            return {'ok': false, 'status': 403, 'json': null, 'erro': 'Forbidden'};
          }
          if (ep.startsWith('MaintEngApp.svc/CompletedAssignmentsSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'WoNo': 35001,
                    'TaskSeq': 199001,
                    'ExecutionInstanceSeq': 1,
                    'ResourceSeq': 300,
                    'Objstate': null,
                    'State': 'Concluído',
                  },
                  {
                    'WoNo': 35002,
                    'TaskSeq': 199002,
                    'ExecutionInstanceSeq': 1,
                    'ResourceSeq': 300,
                    'Objstate': null,
                    'State': 'Cancelado',
                  },
                  {
                    'WoNo': 35003,
                    'TaskSeq': 199003,
                    'ExecutionInstanceSeq': 1,
                    'ResourceSeq': 318,
                    'Objstate': null,
                    'State': 'Concluído',
                  },
                ],
              },
            };
          }
          if (ep.startsWith('MaintEngApp.svc/ActiveSeparateSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {'WoNo': 35001, 'Objstate': 'WORKDONE', 'ErrDescr': 'OS CONCLUIDA'},
                ],
              },
            };
          }
          return {'ok': true, 'status': 200, 'json': {'value': []}};
        },
      );

      const tec = TecnicoMovel(
        site: 'CGR',
        orgCode: 'OCGR',
        company: 'MSGAS',
        employeeId: 'FERNANDOA',
        resourceId: 'FERNANDO',
        resourceSeq: 300,
      );
      final ordens = await OsMovelService(ifs: gw).listarAtribuicoesMoveis(tec);

      expect(ordens.length, 1);
      expect(ordens.first.woNo, 35001);
      expect(ordens.first.objstate, 'COMPLETED');
      expect(filtrarAtribuicoesPorAba(ordens, 'celular'), isEmpty);
      expect(filtrarAtribuicoesPorAba(ordens, 'todas'), isEmpty);
      expect(filtrarAtribuicoesPorAba(ordens, 'concluidas').length, 1);
    });

    test('OsQueueRepository isola snapshot offline por usuarioEsperado impedindo cross-user cache bleed', () async {
      final repo = OsQueueRepository();
      const tecSergio = TecnicoMovel(
        site: 'CGR',
        orgCode: 'OCGR',
        company: 'MSGAS',
        employeeId: 'SERGIO',
        resourceId: 'SERGIO',
        resourceSeq: 318,
      );
      await repo.salvarSnapshot(
        tecnico: tecSergio,
        ordens: [
          OrdemMovelItem(
            chave: '99999:500001:1',
            woNo: 99999,
            taskSeq: 500001,
            executionInstanceSeq: 1,
            objstate: 'ASSIGNED',
            woObjstate: 'RELEASED',
            enviadaParaCelular: true,
            titulo: 'OS DO SERGIO',
            falhaOriginal: 'FALHA',
            mchCode: 'M1',
            mchDesc: 'D1',
            site: 'CGR',
            orgCode: 'OCGR',
            tarefas: const [],
          ),
        ],
      );

      final vazou = await repo.lerUltimoSnapshot(usuarioEsperado: 'FERNANDOA');
      expect(vazou, isNull);

      final proprioSergio = await repo.lerUltimoSnapshot(usuarioEsperado: 'SERGIO');
      expect(proprioSergio, isNotNull);
      expect(proprioSergio!.ordens.first.woNo, 99999);

      const tecFernando = TecnicoMovel(
        site: 'CGR',
        orgCode: 'OCGR',
        company: 'MSGAS',
        employeeId: 'FERNANDOA',
        resourceId: 'FERNANDO',
        resourceSeq: 300,
      );
      await repo.salvarSnapshot(tecnico: tecFernando, ordens: const []);
      expect(await repo.lerUltimoSnapshot(usuarioEsperado: 'FERNANDO'), isNotNull);
      expect(await repo.lerUltimoSnapshot(usuarioEsperado: 'FERNANDOA'), isNotNull);
    });
  });
}
