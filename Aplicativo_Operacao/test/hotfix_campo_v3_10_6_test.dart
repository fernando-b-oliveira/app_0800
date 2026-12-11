import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_ifs_flutter/core/focus/modo_foco_bridge.dart';
import 'package:app_ifs_flutter/core/focus/modo_foco_controller.dart';
import 'package:app_ifs_flutter/core/storage/cofre_merge.dart';
import 'package:app_ifs_flutter/features/lacres/data/lacres_ifs_service.dart';
import 'package:app_ifs_flutter/features/lacres/domain/lacre_regras.dart';
import 'package:app_ifs_flutter/features/lacres/presentation/lacre_gate.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_movel_service.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/formatar_falha_campo.dart';

import 'helpers/fake_ifs_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('CA-75 (BUG-031) — Retomada de viagem após pausa e visibilidade ONHOLD', () {
    test('pausar quando PauseTravelAssignment dá 204 NOOP cai para JtExecutionInstance_Pending', () async {
      final chamadas = <({String metodo, String ep, dynamic corpo})>[];
      var estadoAtual = 'ONROUTE';
      final fake = FakeIfsGateway(
        onHttp: (metodo, ep, corpo) {
          chamadas.add((metodo: metodo, ep: ep, corpo: corpo));
          if (metodo == 'GET' && ep.contains('JtExecutionInstanceSet')) {
            return {'ok': true, 'status': 200, 'json': {'Objstate': estadoAtual, '@odata.etag': 'W/"1"'}};
          }
          if (metodo == 'POST' && ep.contains('PauseTravelAssignment')) {
            // Simula 204 NOOP sem trocar o estado no IFS10
            return {'ok': true, 'status': 204, 'json': <String, dynamic>{}};
          }
          if (metodo == 'POST' && ep.contains('JtExecutionInstance_Pending')) {
            estadoAtual = 'ONHOLD';
            return {'ok': true, 'status': 204, 'json': <String, dynamic>{}};
          }
          return {'ok': true, 'status': 200, 'json': <String, dynamic>{}};
        },
      );
      final svc = OsMovelService(ifs: fake);
      final st = await svc.executarPontoTarefaRota(
        taskSeq: 210459,
        execSeq: 1,
        acao: 'pausar',
        currentState: 'ONROUTE',
      );
      expect(st, 'ONHOLD');
      expect(chamadas.any((c) => c.ep.contains('PauseTravelAssignment')), isTrue);
      expect(chamadas.any((c) => c.ep.contains('JtExecutionInstance_Pending')), isTrue);
    });

    test('retomar com estadoAntesPausa vazio e WorkStart null no IFS10 infere ONROUTE e nunca inicia serviço', () async {
      final chamadas = <({String metodo, String ep, dynamic corpo})>[];
      var estadoAtual = 'ONHOLD';
      final fake = FakeIfsGateway(
        onHttp: (metodo, ep, corpo) {
          chamadas.add((metodo: metodo, ep: ep, corpo: corpo));
          if (metodo == 'GET' && ep.contains('JtExecutionInstanceSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {'Objstate': estadoAtual, 'WorkStart': null, 'AssignmentStart': '2026-12-10T08:28:44Z'},
            };
          }
          if (metodo == 'POST' && ep == 'TechPortalTaskExecution.svc/ContinueTravelAssignment') {
            estadoAtual = 'ONROUTE';
            return {'ok': true, 'status': 204, 'json': <String, dynamic>{}};
          }
          return {'ok': true, 'status': 200, 'json': <String, dynamic>{}};
        },
      );
      final svc = OsMovelService(ifs: fake);
      final st = await svc.executarPontoTarefaRota(
        taskSeq: 210459,
        execSeq: 1,
        acao: 'retomar',
        currentState: 'ONHOLD',
        estadoAntesPausa: '',
      );
      expect(st, 'ONROUTE');
      expect(chamadas.any((c) => c.ep == 'TechPortalTaskExecution.svc/ContinueTravelAssignment'), isTrue);
      expect(chamadas.any((c) => c.ep == 'TechPortalTaskExecution.svc/ContinuePausedAssignment'), isFalse);
      expect(chamadas.any((c) => c.ep.contains('StartWork') || c.ep.contains('StartAssignment')), isFalse);
    });

    test('ContinueTravelAssignment com 404 (trava MWO) estando ONHOLD aciona Travel e volta para ONROUTE', () async {
      final chamadas = <({String metodo, String ep, dynamic corpo})>[];
      var estadoAtual = 'ONHOLD';
      final fake = FakeIfsGateway(
        onHttp: (metodo, ep, corpo) {
          chamadas.add((metodo: metodo, ep: ep, corpo: corpo));
          if (metodo == 'GET' && ep.contains('JtExecutionInstanceSet')) {
            return {'ok': true, 'status': 200, 'json': {'Objstate': estadoAtual, '@odata.etag': 'W/"1"'}};
          }
          if (metodo == 'POST' && ep == 'TechPortalTaskExecution.svc/ContinueTravelAssignment') {
            return {'ok': false, 'status': 404, 'erro': 'ODP_RESOURCE_NOTFOUND'};
          }
          if (metodo == 'POST' && ep.contains('JtExecutionInstance_CustomTravel')) {
            estadoAtual = 'ONROUTE';
            return {'ok': true, 'status': 204, 'json': <String, dynamic>{}};
          }
          return {'ok': true, 'status': 200, 'json': <String, dynamic>{}};
        },
      );
      final svc = OsMovelService(ifs: fake);
      final st = await svc.executarPontoTarefaRota(
        taskSeq: 210459,
        execSeq: 1,
        acao: 'retomar',
        currentState: 'ONHOLD',
        estadoAntesPausa: 'ONROUTE',
      );
      expect(st, 'ONROUTE');
      expect(chamadas.any((c) => c.ep.contains('CustomTravel') || c.ep.contains('JtExecutionInstance_Travel')), isTrue);
      expect(chamadas.any((c) => c.ep.contains('StartWork') || c.ep.contains('StartAssignment')), isFalse);
    });

    test('consulta mantém ONHOLD visível e UI distingue Retomar Viagem de Retomar Serviço', () {
      final consultaSrc = File('lib/features/os_movel/data/os_movel_consulta_part.dart').readAsStringSync();
      final estacoesSrc = File('lib/features/os_movel/presentation/widgets/os_rota_card_estacoes_part.dart').readAsStringSync();
      final focoEstacaoSrc = File('lib/features/os_movel/presentation/os_rota_estacao_screen.dart').readAsStringSync();
      expect(consultaSrc.contains("'ONHOLD'"), isTrue);
      expect(estacoesSrc.contains('Retomar Viagem'), isTrue);
      expect(estacoesSrc.contains('Retomar Serviço'), isTrue);
      expect(focoEstacaoSrc.contains('Retomar Viagem'), isTrue);
      expect(focoEstacaoSrc.contains('Retomar Serviço'), isTrue);
    });
  });

  group('CA-76 (BUG-032) — Cancelamento de OS e tarefa de trabalho com motivo oficial', () {
    test('listarMotivosCancelamento lê CancelTaskCauseSet e faz fallback para kMotivosCancelamentoOficiais offline', () async {
      final fakeOnline = FakeIfsGateway(
        onHttp: (metodo, ep, corpo) {
          if (ep.contains('CancelTaskCauseSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {'CancelTaskCause': 'REPROG', 'Description': 'Reprogramação'},
                  {'CancelTaskCause': 'FPG', 'Description': 'FATURA PAGA'},
                  {'CancelTaskCause': 'MOB', 'Description': 'Teste Mobilidade'},
                ],
              },
            };
          }
          return {'ok': true, 'status': 200, 'json': <String, dynamic>{}};
        },
      );
      final online = await OsMovelService(ifs: fakeOnline).listarMotivosCancelamento();
      expect(online.map((m) => m.causeId), containsAll(['REPROG', 'MOB', 'OUTROS']));
      expect(online.any((m) => m.causeId == 'FPG'), isFalse);

      final fakeOff = FakeIfsGateway(
        onHttp: (metodo, ep, corpo) => {'ok': false, 'status': 0, 'erro': 'SocketException'},
      );
      final offline = await OsMovelService(ifs: fakeOff).listarMotivosCancelamento();
      expect(offline.length, kMotivosCancelamentoOficiais.length);
      expect(offline.any((m) => m.causeId == 'MOB'), isTrue);
      expect(offline.any((m) => m.causeId == 'OUTROS'), isTrue);
      expect(offline.any((m) => m.causeId == 'FPG'), isFalse);
    });

    test('cancelarTarefaNoIfs e cancelarOsNoIfs cancelam atribuições, tarefas e OS de desktop com motivo escolhido', () async {
      final chamadas = <({String metodo, String ep, dynamic corpo})>[];
      final fake = FakeIfsGateway(
        onHttp: (metodo, ep, corpo) {
          chamadas.add((metodo: metodo, ep: ep, corpo: corpo));
          if (metodo == 'GET' && ep.contains('JtTaskSet?')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {'TaskSeq': 210459, 'OrderNo': 10, 'Description': 'Caixa 1', 'Objstate': 'RELEASED'},
                  {'TaskSeq': 210460, 'OrderNo': 20, 'Description': 'Caixa 2', 'Objstate': 'RELEASED'},
                ],
              },
            };
          }
          return {'ok': true, 'status': 200, 'json': <String, dynamic>{}};
        },
      );
      final svc = OsMovelService(ifs: fake);
      await svc.cancelarTarefaNoIfs(
        taskSeq: 210459,
        execSeq: 1,
        causeId: 'REPROG',
        comentario: 'Chuva forte no trecho',
      );
      final callExec = chamadas.firstWhere((c) => c.ep.contains('CancelWorkAssignmentWithoutSignOffReq'));
      expect((callExec.corpo as Map)['CancelTaskCause'], 'REPROG');
      expect((callExec.corpo as Map)['CancelletionComment'], 'Chuva forte no trecho');
      expect(chamadas.any((c) => c.ep == 'WorkTaskHandling.svc/CancelTask'), isTrue);

      chamadas.clear();
      final osDesktop = OrdemMovelItem(
        chave: '36706',
        woNo: 36706,
        titulo: 'Inspeção Caixas de Válvula-Segredo 3',
        falhaOriginal: '',
        mchCode: 'RCHS-062-02',
        mchDesc: 'Caixa RCHS-062-02',
        site: 'CGR',
        orgCode: 'OCGR',
        enviadaParaCelular: true,
        woObjstate: 'STARTED',
        taskSeq: 210459,
        executionInstanceSeq: 1,
        objstate: 'ACCEPTED',
        atribuicoes: const [
          ExecucaoTarefaMovel(
            taskSeq: 210459,
            executionInstanceSeq: 1,
            objstate: 'WORKSTARTED',
            description: 'Caixa 1',
          ),
          ExecucaoTarefaMovel(
            taskSeq: 210460,
            executionInstanceSeq: 1,
            objstate: 'ASSIGNED',
            description: 'Caixa 2',
          ),
        ],
      );
      await svc.cancelarOsNoIfs(item: osDesktop, causeId: 'GED', comentario: 'OS duplicada');
      expect(chamadas.where((c) => c.ep.contains('CancelWorkAssignmentWithoutSignOffReq')).length, 2);
      expect(chamadas.where((c) => c.ep == 'WorkTaskHandling.svc/CancelTask').length, 2);
      expect(chamadas.any((c) => c.ep.contains('ActiveSeparate_Cancel')), isTrue);
    });

    test('UI libera Cancelar OS para qualquer OS ativa e expõe Cancelar tarefa na rota', () {
      final movelCard = File('lib/features/os_movel/presentation/os_movel_card.dart').readAsStringSync();
      final rotaCard = File('lib/features/os_movel/presentation/os_rota_card.dart').readAsStringSync() +
          File('lib/features/os_movel/presentation/widgets/os_rota_card_cancel_part.dart').readAsStringSync();
      final estacoes = File('lib/features/os_movel/presentation/widgets/os_rota_card_estacoes_part.dart').readAsStringSync();
      final telaFoco = File('lib/features/os_movel/presentation/os_rota_estacao_screen.dart').readAsStringSync();
      expect(movelCard.contains("label: 'Cancelar OS'"), isTrue);
      expect(rotaCard.contains("'Cancelar OS'"), isTrue);
      expect(estacoes.contains("label: Text('Cancelar'"), isTrue);
      expect(telaFoco.contains("label: 'Cancelar'"), isTrue);
    });
  });

  group('CA-77 (BUG-033) — Caixa tampa 60 cm / sem lacre não bloqueia conclusão', () {
    test('ehCaixaValvulaSemLacre e caixaValvulaExigeLacre tratam Tampa 60 cm e presença de lacre ativo', () {
      const descrReal = 'R. CARLOS HENRIQUE SPLENGER próx. R. Jaraucu (110 mm/Tampa 60 cm)';
      expect(ehCaixaValvulaSemLacre(descricao: descrReal), isTrue);
      expect(
        caixaValvulaExigeLacre(mchType: 'VAL-ENT', descricao: descrReal, possuiLacreAtivo: false),
        isFalse,
      );
      expect(
        caixaValvulaExigeLacre(mchType: 'VAL-ENT', descricao: descrReal, possuiLacreAtivo: true),
        isFalse,
      );
      expect(
        caixaValvulaExigeLacre(mchType: 'VAL-REG', descricao: 'Caixa comum tampa 80', possuiLacreAtivo: false),
        isFalse,
      );
      expect(
        caixaValvulaExigeLacre(mchType: 'VAL-ENT', descricao: 'R. X (110 mm / Tampa 30 cm)', possuiLacreAtivo: false),
        isTrue,
      );
      expect(
        caixaValvulaExigeLacre(mchType: 'VAL-ENT', descricao: 'AV. ALBERTO ARAUJO ARRADA (110 MM S/VENT)', possuiLacreAtivo: true),
        isFalse,
      );
      expect(ehCaixaValvulaPequena(descricao: 'R. X (Tampa 30cm)'), isTrue);
      expect(ehCaixaValvulaPequena(descricao: 'Caixa pequena sem detalhe'), isTrue);
      expect(ehCaixaValvulaPequena(descricao: 'R. X (Tampa 60 cm)'), isFalse);
      expect(
        textoNotaLivreNaoConformidadeLacre(
          objeto: 'RAAR-058-02',
          taskSeq: 210459,
          motivo: 'Caixa inundada',
          usuario: 'fernando',
          criadoEmIso: '2026-12-11T07:52:00',
        ),
        contains('Caixa inundada'),
      );
      expect(linhaNotaSemLacre('RCHS-062-02'), 'CAIXA SEM LACRE RCHS-062-02 (não aplicável)');
      expect(
        textoNotaLivreSemLacre(
          objeto: 'RCHS-062-02',
          taskSeq: 210459,
          usuario: 'fernando',
          criadoEmIso: '2026-12-10T09:56:00',
        ),
        contains('não possui lacre físico instalado'),
      );
    });

    test('LacreGate.tarefaExigeLacre com RCHS-062-02 real (VAL-ENT, Tampa 60 cm, 0 filhos) retorna false', () async {
      final fake = FakeIfsGateway(
        onHttp: (metodo, ep, corpo) {
          final dec = Uri.decodeComponent(ep);
          if (dec.contains("MchCode eq 'RCHS-062-02'")) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'MchCode': 'RCHS-062-02',
                    'MchName': 'R. CARLOS HENRIQUE SPLENGER próx. R. Jaraucu (110 mm/Tampa 60 cm)',
                    'MchType': 'VAL-ENT',
                  },
                ],
              },
            };
          }
          if (dec.contains("SupMchCode eq 'RCHS-062-02'")) {
            return {'ok': true, 'status': 200, 'json': {'value': []}};
          }
          return {'ok': true, 'status': 200, 'json': {'value': []}};
        },
      );
      final gate = LacreGate(service: LacresIfsService(ifs: fake));
      final exige = await gate.tarefaExigeLacre(
        objeto: 'RCHS-062-02',
        descricao: 'R. CARLOS HENRIQUE SPLENGER próx. R. Jaraucu (110 mm/Tampa 60 cm)',
      );
      expect(exige, isFalse);
      final gateSrc = File('lib/features/lacres/presentation/lacre_gate.dart').readAsStringSync();
      expect(gateSrc.contains('Não possui lacre'), isTrue);
    });
  });

  group('CA-78 (BUG-034) — Preservação de apontamentos, câmera/PiP e conclusão sem perder tela', () {
    test('scoreRascunhoOs pontua rascunho de rota e mesclarCofres preserva apontamentos preenchidos', () {
      final preenchido = <String, dynamic>{
        'atualizadoEmIso': '2026-12-10T10:00:00.000',
        'rdsValoresPorTask': {
          '210459': {
            '%LEL': {'codigo': '%LEL', 'valor': '0', 'naoTem': false},
            'ST': {'codigo': 'ST', 'valor': '1', 'naoTem': false},
          },
        },
        'falhasTarefas': {
          '210459': ['Caixa de válvula com brita suja.'],
        },
        'rotaEstados': {'210459': 'WORKSTARTED'},
      };
      final vazio = <String, dynamic>{
        'atualizadoEmIso': '2026-12-10T10:00:00.000',
        'rdsValoresPorTask': <String, dynamic>{},
        'falhasTarefas': <String, dynamic>{},
      };
      expect(scoreRascunhoOs(preenchido), greaterThan(scoreRascunhoOs(vazio)));

      final mesclado = mesclarCofres(
        {'osRascunhos': {'WO_36706': preenchido}},
        {'osRascunhos': {'WO_36706': vazio}},
      );
      final rasc = (mesclado['osRascunhos'] as Map)['WO_36706'] as Map;
      expect((rasc['falhasTarefas'] as Map)['210459'], ['Caixa de válvula com brita suja.']);
      expect(((rasc['rdsValoresPorTask'] as Map)['210459'] as Map)['ST']['valor'], '1');
    });

    test('ModoFocoController.suprimirProximoPip aciona bridge nativo e câmera de lacre não bloqueia 45s', () async {
      final bridge = NoopModoFocoBridge();
      final ctrl = ModoFocoController.teste(bridge: bridge);
      await ctrl.suprimirProximoPip();
      expect(bridge.chamadas.any((c) => c['suprimirProximoPip'] == true), isTrue);

      final trocaSrc = File('lib/features/lacres/presentation/troca_lacre_sheet.dart').readAsStringSync();
      final telaFocoSrc = File('lib/features/os_movel/presentation/os_rota_estacao_screen.dart').readAsStringSync();
      final operSrc = File('lib/features/os_movel/presentation/widgets/os_rota_card_operacoes_part.dart').readAsStringSync();
      expect(trocaSrc.contains('suprimirProximoPip()'), isTrue);
      expect(trocaSrc.contains('tirarFotoCameraNativa'), isTrue);
      expect(trocaSrc.contains('Duration(seconds: 45)'), isFalse);
      expect(telaFocoSrc.contains('if (concluiu && mounted) Navigator.pop(context, true);'), isTrue);
      expect(operSrc.contains('Future<bool> _enviarEConcluirEstacao('), isTrue);
    });
  });
}
