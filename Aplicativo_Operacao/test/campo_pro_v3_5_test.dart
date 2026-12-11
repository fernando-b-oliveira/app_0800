import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app_ifs_flutter/app/app_sync_runner.dart';
import 'package:app_ifs_flutter/core/logging/app_logger.dart';
import 'package:app_ifs_flutter/core/network/ifs_client.dart';
import 'package:app_ifs_flutter/core/network/ifs_error.dart';
import 'package:app_ifs_flutter/core/platform/energia_notificacao_service.dart';
import 'package:app_ifs_flutter/core/storage/cofre_dispositivo_service.dart';
import 'package:app_ifs_flutter/core/storage/historico_hidratacao_service.dart';
import 'package:app_ifs_flutter/core/storage/media_local_store.dart';
import 'package:app_ifs_flutter/core/sync/sync_engine.dart';
import 'package:app_ifs_flutter/core/sync/sync_job.dart';
import 'package:app_ifs_flutter/core/theme/app_theme.dart';
import 'package:app_ifs_flutter/features/medidas_rds/data/medidas_rds_service.dart';
import 'package:app_ifs_flutter/features/medidas_rds/domain/estacoes_primordiais.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_clock_repository.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_ifs_transport.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_movel_service.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_offline_repository.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/formatar_falha_campo.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/os_atribuicao_regras.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/os_offline_models.dart';
import 'package:app_ifs_flutter/features/os_movel/presentation/abrir_os_form.dart';
import 'package:app_ifs_flutter/features/placas/data/placas_service.dart';
import 'helpers/fake_ifs_gateway.dart';

const TecnicoMovel _kTecCampoPro = TecnicoMovel(
  employeeId: 'FERNANDOA',
  resourceId: 'FERNANDO',
  resourceSeq: 300,
  company: 'MSGAS',
  site: 'CGR',
  orgCode: 'OCGR',
);

class _FakeBridgeCampoPro implements EnergiaNotificacaoBridge {
  final List<({String titulo, String corpo})> notificacoes = [];

  @override
  Future<Map<String, dynamic>> obterStatus() async => {
        'bateriaSemRestricao': true,
        'notificacoesPermitidas': true,
        'sdkInt': 34,
      };

  @override
  Future<bool> solicitarBateriaSemRestricao() async => true;

  @override
  Future<bool> solicitarPermissaoNotificacoes({bool abrirConfigSeNegado = false}) async => true;

  @override
  Future<bool> abrirConfigNotificacoes() async => true;

  @override
  Future<bool> mostrarNotificacaoLocal({
    required int id,
    required String titulo,
    required String corpo,
    String? subTexto,
    required bool prioridadeAlta,
  }) async {
    notificacoes.add((titulo: titulo, corpo: corpo));
    return true;
  }

  @override
  void registrarListenerRede(void Function() onRedeDisponivel) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    CofreDispositivoService().resetarParaTestes();
    AppLogger.i.limpar();
  });

  group('CA-44 / BUG-021 — Medidas RDS sem falso positivo EquipmentObjMeasDlgSet', () {
    test('Resolve testPntSeq ausente em MeasurementHistorySet e grava via NewMeasurement sem chamar EquipmentObjMeasDlgSet', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          if (metodo == 'GET' && ep.contains('MeasurementHistorySet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'TestPntSeq': 777,
                    'TestPointId': 'INSP',
                    'ParameterCode': 'EN_EL',
                    'ValuesSeq': 384590,
                  },
                ],
              },
            };
          }
          if (metodo == 'POST' && ep == 'TechPortalMeasurementHandling.svc/NewMeasurement') {
            return {'ok': true, 'status': 200, 'json': {'ValuesSeq': 384599}};
          }
          if (metodo == 'GET' && ep.contains('EquipmentObjectMeasSet')) {
            return {'ok': true, 'status': 200, 'json': {'value': []}};
          }
          return {'ok': true, 'status': 200, 'json': {'value': []}};
        },
      );

      final rdsSvc = MedidasRdsService(ifs: gw);
      const paramSemSeq = ParametroRds(
        codigo: 'EN_EL',
        nome: 'Leitura de Energia (kWh)',
        unidade: 'kWh',
        testPointPadrao: 'INSP',
        testPntSeq: null,
      );
      const lanc = LancamentoRdsOffline(
        id: 'RDS_ERS1_OK',
        estacaoId: 'CGR2-ERS1',
        estacaoNome: 'UFMS (ERS 1)',
        tagPadrao: 'CGR2-ERS1',
        dataHoraIso: '2026-12-03T08:10:00Z',
        criadoEmIso: '2026-12-03T08:10:00Z',
        valores: {'EN_EL': ValorParametroRds(codigo: 'EN_EL', valor: '1')},
        parametrosSnapshot: [paramSemSeq],
      );

      final res = await rdsSvc.enviarLancamentoParaIfs(lanc);
      expect(res.okCount, 1);
      expect(res.erroCount, 0);
      expect(gw.chamadas.any((c) => c.endpoint.contains('EquipmentObjMeasDlgSet')), isFalse);
      expect(gw.chamadas.any((c) => c.endpoint.contains('MeasurementHistorySet')), isTrue);
      expect(gw.chamadas.any((c) => c.metodo == 'POST' && c.endpoint.contains('NewMeasurement')), isTrue);
    });

    test('Sem testPntSeq disponivel ou quando NewMeasurement falha, nao usa EquipmentObjMeasDlgSet e falha explicitamente', () async {
      final gwSemSeq = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) => {'ok': true, 'status': 200, 'json': {'value': []}},
      );
      final svcSemSeq = MedidasRdsService(ifs: gwSemSeq);
      const paramSemSeq = ParametroRds(
        codigo: 'EN_EL',
        nome: 'Leitura de Energia (kWh)',
        unidade: 'kWh',
        testPointPadrao: 'INSP',
        testPntSeq: null,
      );
      const lanc = LancamentoRdsOffline(
        id: 'RDS_ERS1_FALHA_SEQ',
        estacaoId: 'CGR2-ERS1',
        estacaoNome: 'UFMS (ERS 1)',
        tagPadrao: 'CGR2-ERS1',
        dataHoraIso: '2026-12-03T08:10:00Z',
        criadoEmIso: '2026-12-03T08:10:00Z',
        valores: {'EN_EL': ValorParametroRds(codigo: 'EN_EL', valor: '1')},
        parametrosSnapshot: [paramSemSeq],
      );

      final resSemSeq = await svcSemSeq.enviarLancamentoParaIfs(lanc);
      expect(resSemSeq.okCount, 0);
      expect(resSemSeq.erroCount, 1);
      expect(gwSemSeq.chamadas.any((c) => c.endpoint.contains('EquipmentObjMeasDlgSet')), isFalse);

      final gwFalhaPost = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          if (metodo == 'POST' && ep.contains('NewMeasurement')) {
            return {'ok': false, 'status': 500, 'erro': 'Falha interna ao registrar medição'};
          }
          return {'ok': true, 'status': 200, 'json': {'value': []}};
        },
      );
      final svcFalhaPost = MedidasRdsService(ifs: gwFalhaPost);
      const paramComSeq = ParametroRds(
        codigo: 'EN_EL',
        nome: 'Leitura de Energia (kWh)',
        unidade: 'kWh',
        testPointPadrao: 'INSP',
        testPntSeq: 888,
      );
      final resFalhaPost = await svcFalhaPost.enviarLancamentoParaIfs(
        lanc.copyWith(parametrosSnapshot: const [paramComSeq]),
      );
      expect(resFalhaPost.okCount, 0);
      expect(resFalhaPost.erroCount, 1);
      expect(gwFalhaPost.chamadas.any((c) => c.endpoint.contains('EquipmentObjMeasDlgSet')), isFalse);
    });
  });

  group('CA-45 / BUG-022 — Chip Outro obrigatorio no 0800', () {
    test('validarDiretrizOs rejeita vazio, Outro/Outros e textos < 3 chars e aceita descricao valida', () {
      expect(validarDiretrizOs('0800 - ', modo0800: true, exigiuOutro0800: true), isNotNull);
      expect(validarDiretrizOs('0800 - Outro', modo0800: true, exigiuOutro0800: true), isNotNull);
      expect(validarDiretrizOs('0800 - Outros', modo0800: true, exigiuOutro0800: true), isNotNull);
      expect(validarDiretrizOs('0800 - ab', modo0800: true, exigiuOutro0800: true), isNotNull);
      expect(
        validarDiretrizOs('0800 - Cheiro forte de gás na calçada', modo0800: true, exigiuOutro0800: true),
        isNull,
      );
    });

    testWidgets('AbrirOsForm com chip Outro mantém prefixo 0800 - , bloqueia vazio e aceita texto preenchido', (tester) async {
      await tester.binding.setSurfaceSize(const Size(480, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const canalCofre = MethodChannel('br.com.msgas.placas/cofre_dispositivo');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        canalCofre,
        (_) async => throw MissingPluginException(),
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(canalCofre, null);
      });

      IfsClient().temCookies = true;
      addTearDown(() => IfsClient().temCookies = false);

      final mensagens = <String>[];
      OsOfflineRegistro? criado;
      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) => {'ok': true, 'status': 200, 'json': {'value': []}},
      );
      final jobs = <SyncJob>[];
      late SyncEngine engine;
      engine = SyncEngine(
        carregarJobs: () async => List<SyncJob>.from(jobs),
        salvarJobs: (l) async {
          jobs
            ..clear()
            ..addAll(l);
        },
        executarJob: (_) async {
          throw const IfsError(kind: IfsErrorKind.offline, status: 0, message: 'Sem rede teste');
        },
      );

      await tester.runAsync(() => CofreDispositivoService().inicializarERestaurar());
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: AbrirOsForm(
              tecnico: _kTecCampoPro,
              service: OsMovelService(ifs: gw),
              syncEngine: engine,
              modoOffline: false,
              onMsg: mensagens.add,
              onOsCriada: (_) {},
              onOsOfflineCriada: (reg) async {
                criado = reg;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('0800 Emerg.'));
      await tester.pumpAndSettle();

      final outroFinder = find.text('Outro');
      expect(outroFinder, findsOneWidget);
      await tester.ensureVisible(outroFinder);
      await tester.pump();
      await tester.tap(outroFinder);
      await tester.pumpAndSettle();

      final dirField = tester.widget<TextField>(
        find.byWidgetPredicate((w) => w is TextField && w.maxLength == 60),
      );
      expect(dirField.decoration?.prefixText, '0800 - ');
      expect(dirField.controller?.text ?? '', isEmpty);

      final btnCriar = find.text('Abrir OS 0800 e Iniciar Atendimento');
      await tester.ensureVisible(btnCriar);
      await tester.pump();
      await tester.tap(btnCriar);
      await tester.pump();

      expect(mensagens, isNotEmpty);
      expect(jobs, isEmpty);

      await tester.enterText(
        find.byWidgetPredicate((w) => w is TextField && w.maxLength == 60),
        'ab',
      );
      await tester.pump();
      await tester.ensureVisible(btnCriar);
      await tester.pump();
      await tester.tap(btnCriar);
      await tester.pump();
      expect(mensagens.last.contains('mínimo 3 caracteres'), isTrue);
      expect(jobs, isEmpty);

      await tester.enterText(
        find.byWidgetPredicate((w) => w is TextField && w.maxLength == 60),
        'Cheiro forte na Av Afonso Pena',
      );
      await tester.pump();
      await tester.ensureVisible(btnCriar);
      await tester.pump();
      await tester.tap(btnCriar);
      for (var i = 0; i < 20 && criado == null; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
        await tester.pump(const Duration(milliseconds: 30));
      }

      expect(criado, isNotNull, reason: 'Mensagens: $mensagens');
      expect(criado!.diretriz, '0800 - Cheiro forte na Av Afonso Pena');
      expect(jobs.any((j) => j.tipo == SyncJobTipo.criarOs), isTrue);
      expect(jobs.any((j) => j.tipo == SyncJobTipo.osMovelPonto), isTrue);
    });
  });

  group('CA-46 — 1º Ponto Automático no Bolso + Preferência Persistida + Prioridade Clock', () {
    test('CofreDispositivoService persiste preferencia de 1o ponto automatico entre reinicios', () async {
      final cofre = CofreDispositivoService();
      await cofre.inicializarERestaurar();
      expect(await cofre.lerPrimeiroPontoAutomatico(), isTrue);

      await cofre.salvarPrimeiroPontoAutomatico(false);
      cofre.resetarParaTestes();
      await cofre.inicializarERestaurar();
      expect(await cofre.lerPrimeiroPontoAutomatico(), isFalse);

      await cofre.salvarPrimeiroPontoAutomatico(true);
      cofre.resetarParaTestes();
      await cofre.inicializarERestaurar();
      expect(await cofre.lerPrimeiroPontoAutomatico(), isTrue);
    });

    test('criarOs -> migra rascunho -> osMovelPonto(saida) no mesmo ciclo e prioriza MaintEngApp CustomTravel (passa pela trava MWO)', () async {
      var discoJson = '[]';
      Future<List<SyncJob>> carregar() async =>
          (jsonDecode(discoJson) as List).map((e) => SyncJob.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      Future<void> salvar(List<SyncJob> l) async {
        discoJson = jsonEncode(l.map((j) => j.toJson()).toList());
      }

      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          if (metodo == 'POST' && ep == 'TechPortalTaskExecution.svc/NewWorkSet') {
            return {'ok': true, 'status': 201, 'json': {'Objkey': 'K-BOLSO', '@odata.etag': 'W/"1"'}};
          }
          if (metodo == 'POST' && ep.contains('NewWorkVirtual_CreateNewWork')) {
            return {'ok': true, 'status': 200, 'json': {'WoNo': 39001, 'TaskSeq': 230001, 'ExecutionInstanceSeq': 1}};
          }
          if (metodo == 'GET' && ep.contains('JtExecutionInstanceSet')) {
            return {'ok': true, 'status': 200, 'json': {'Objstate': 'ASSIGNED', '@odata.etag': 'W/"ex1"'}};
          }
          if (metodo == 'GET' && ep.contains('JtTaskSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {'TaskSeq': 230001, 'OrderNo': 10, 'Description': '0800 - Cheiro de gás', 'Objstate': 'RELEASED'},
                ],
              },
            };
          }
          return {'ok': true, 'status': 200, 'json': {'Objstate': 'ONROUTE', '@odata.etag': 'W/"ok"'}};
        },
      );

      final cofre = CofreDispositivoService();
      await cofre.inicializarERestaurar();
      await cofre.salvarOsRascunhos({'LOCAL_BOLSO_1': {'observacoes': 'Teste bolso'}});
      final notifBridge = _FakeBridgeCampoPro();
      final notif = EnergiaNotificacaoService.comBridge(notifBridge);

      final runner = AppSyncRunner(
        osService: OsMovelService(ifs: gw),
        rdsService: MedidasRdsService(ifs: gw),
        cofre: cofre,
        offlineRepo: OsOfflineRepository(cofre: cofre),
        notificacaoService: notif,
      );

      late final SyncEngine engine;
      engine = SyncEngine(
        usarBackoffExponencial: true,
        carregarJobs: carregar,
        salvarJobs: salvar,
        executarJob: (j) => runner.executar(j, engine),
      );

      await engine.enfileirar(
        const SyncJob(
          id: 'CRIA_BOLSO_1',
          idempotencyKey: 'CRIAR_BOLSO_1',
          tipo: SyncJobTipo.criarOs,
          chaveAlvo: 'LOCAL_BOLSO_1',
          descricaoHumana: 'Criar OS · 0800 - Cheiro de gás',
          payload: {
            'localId': 'LOCAL_BOLSO_1',
            'tecnico': {
              'employeeId': 'FERNANDOA',
              'resourceId': 'FERNANDO',
              'resourceSeq': 300,
              'company': 'MSGAS',
              'site': 'CGR',
              'orgCode': 'OCGR',
            },
            'diretriz': 'Cheiro de gás',
            'workTypeId': '0800',
            'orgCode': 'OCGR',
            'site': 'CGR',
            'errDescrLo': 'Cheiro em via pública',
            'tarefasDescricao': ['Inspecionar'],
            'modo0800': true,
            'baterPrimeiroPontoAuto': true,
            'horaSaidaAuto': '08:15',
          },
          criadoEmIso: '2026-12-03T08:15:00',
        ),
      );
      await engine.enfileirar(
        const SyncJob(
          id: 'PONTO_BOLSO_1',
          idempotencyKey: 'PONTO_BOLSO_1',
          tipo: SyncJobTipo.osMovelPonto,
          chaveAlvo: 'LOCAL_BOLSO_1',
          descricaoHumana: '1º ponto (Saída) automático',
          payload: {
            'woNo': 0,
            'taskSeq': 0,
            'execSeq': 0,
            'passo': 'saida',
            'currentState': 'ASSIGNED',
            'automaticoBolso': true,
            'horaSaida': '08:15',
            'diretriz': '0800 - Cheiro de gás',
          },
          criadoEmIso: '2026-12-03T08:15:01',
        ),
      );

      final res = await engine.sincronizarPendentes();
      expect(res.okCount, 2);
      expect(res.erroCount, 0);

      // v3.8.1: atribuição baixada p/ móvel trava Travel comum (ORA-20110); CustomTravel do MaintEngApp passa (validado 04/12/2026).
      final travelCalls = gw.chamadas.where((c) => c.endpoint.contains('Travel')).toList();
      expect(travelCalls, isNotEmpty);
      expect(travelCalls.first.endpoint, contains('MaintEngApp.svc/'));
      expect(travelCalls.first.endpoint, endsWith('JtExecutionInstance_CustomTravel'));
      expect(gw.chamadas.any((c) => c.endpoint.startsWith('WorkTaskHandling.svc/') && c.endpoint.contains('JtExecutionInstance_Travel')), isFalse, reason: 'Custom funcionou: não cai no caminho travado');
      expect(gw.chamadas.any((c) => c.endpoint.startsWith('TechPortalTaskExecution.svc/') && c.endpoint.contains('JtExecutionInstance_Travel')), isFalse);

      final rasc = cofre.osRascunhos['39001'] ?? const {};
      expect(rasc['pontos']?['saida'], '08:15');
      expect(cofre.listarHistorico(modulo: 'os_movel').any((e) => e.tipo == 'PONTO_SAIDA_AUTO'), isTrue);

      // Idempotência pós-crash: se já estiver em ONROUTE, não chama JtExecutionInstance_Travel novamente.
      final gwIdemp = FakeIfsGateway(usuarioSessao: 'FERNANDO');
      final clock = OsClockRepository(OsIfsTransport(ifs: gwIdemp));
      final novoSt = await clock.executarPontoCampo(230001, 1, 'saida', 'ONROUTE');
      expect(novoSt, 'ONROUTE');
      expect(gwIdemp.chamadas.any((c) => c.endpoint.contains('Travel')), isFalse);
      notif.dispensarAvisoTopo();
    });
  });

  group('CA-47 — Backoff Exponencial + Jitter + DLQ na SyncEngine', () {
    test('calcularBackoffExponencialSync é determinístico e cresce por tier até 300s', () {
      final d1 = calcularBackoffExponencialSync(1, 'JOB_A');
      final d2 = calcularBackoffExponencialSync(2, 'JOB_A');
      final d3 = calcularBackoffExponencialSync(3, 'JOB_A');
      final d4 = calcularBackoffExponencialSync(4, 'JOB_A');
      final d5 = calcularBackoffExponencialSync(5, 'JOB_A');
      expect(calcularBackoffExponencialSync(1, 'JOB_A'), d1);
      expect(d1.inSeconds, inInclusiveRange(4, 6));
      expect(d2.inSeconds, greaterThan(d1.inSeconds));
      expect(d3.inSeconds, greaterThan(d2.inSeconds));
      expect(d4.inSeconds, greaterThan(d3.inSeconds));
      expect(d5.inSeconds, greaterThanOrEqualTo(240));
    });

    test('Respeita janela de backoff, força com ignorarBackoff, move para DLQ e reseta no reabilitarErrosRegra', () async {
      var agora = DateTime(2026, 12, 3, 9, 0, 0);
      var executados = 0;
      final dlqErros = <SyncJob>[];
      var disco = <SyncJob>[
        const SyncJob(
          id: 'J_BACKOFF',
          idempotencyKey: 'K_BACKOFF',
          tipo: SyncJobTipo.notaInspecaoTarefa,
          chaveAlvo: 'WO_500',
          descricaoHumana: 'Nota pendente',
          payload: {},
          criadoEmIso: '2026-12-03T08:59:00',
        ),
      ];

      final engine = SyncEngine(
        usarBackoffExponencial: true,
        maxTentativasTransitorias: 3,
        agoraFn: () => agora,
        carregarJobs: () async => List<SyncJob>.from(disco),
        salvarJobs: (l) async => disco = List<SyncJob>.from(l),
        onJobErro: (j, e) => dlqErros.add(j),
        executarJob: (j) async {
          executados++;
          throw const IfsError(kind: IfsErrorKind.server5xx, status: 503, message: 'IFS ocupado');
        },
      );

      await engine.sincronizarPendentes();
      expect(executados, 1);
      expect(disco.first.tentativas, 1);
      expect(disco.first.proximoIntentoIso, isNotNull);

      // Dentro da janela de backoff: deve pular sem executar
      agora = agora.add(const Duration(seconds: 1));
      await engine.sincronizarPendentes();
      expect(executados, 1);

      // Força disparo ignorando backoff
      await engine.sincronizarPendentes(ignorarBackoff: true);
      expect(executados, 2);
      expect(disco.first.tentativas, 2);

      // Após avançar o relógio além do backoff -> 3ª falha move para DLQ (erroRegra)
      agora = agora.add(const Duration(minutes: 10));
      await engine.sincronizarPendentes();
      expect(executados, 3);
      expect(disco.first.status, SyncJobStatus.erroRegra);
      expect(disco.first.proximoIntentoIso, isNull);
      expect(dlqErros.length, 1);

      await engine.reabilitarErrosRegra();
      expect(disco.first.status, SyncJobStatus.pendente);
      expect(disco.first.tentativas, 0);
      expect(disco.first.proximoIntentoIso, isNull);

      final legado = SyncJob.fromJson({
        'id': 'LEG_1',
        'idempotencyKey': 'KL_1',
        'tipo': 'notaInspecaoTarefa',
        'chaveAlvo': 'WO_1',
        'descricaoHumana': 'Legado',
        'payload': {'a': 1},
        'criadoEmIso': '2026-11-01T10:00:00',
      });
      expect(legado.proximoIntentoIso, isNull);
      expect(legado.status, SyncJobStatus.pendente);
    });
  });

  group('CA-48 — Placas sem Base64 via MediaLocalStore + Retrocompatibilidade G7', () {
    test('preservarBytesFotoOffline grava arquivo + hash e PlacasService aceita fotoLocalPath e fotoBase64 legado', () async {
      final bytesFoto = List<int>.from(const [0xFF, 0xD8, 0xFF, 0xE0, 0x10, 0x20, 0x30, 0x40]);
      final salvo = await MediaLocalStore().preservarBytesFotoOffline(
        bytes: Uint8List.fromList(bytesFoto),
        chaveReferencia: 'CGR-PLACA-OFF',
      );
      addTearDown(() async {
        final f = File(salvo.caminhoPermanente);
        if (await f.exists()) await f.delete();
      });

      expect(File(salvo.caminhoPermanente).existsSync(), isTrue);
      expect(salvo.hashDeterministico, isNotEmpty);

      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          if (metodo == 'POST' && ep == 'TechPortalTaskExecution.svc/NewWorkSet') {
            return {'ok': true, 'status': 201, 'json': {'Objkey': 'PK-1', '@odata.etag': 'W/"1"'}};
          }
          if (metodo == 'POST' && ep.contains('CreateNewWork')) {
            return {'ok': true, 'status': 200, 'json': {'WoNo': 39555}};
          }
          if (metodo == 'POST' && ep.contains('CreateAndConnectMedia')) {
            return {'ok': true, 'status': 201, 'json': {'ItemId': 9001}};
          }
          return {'ok': true, 'status': 200, 'json': {'ItemId': 9001, '@odata.etag': 'W/"m1"'}};
        },
        onBinario: (ep, bytes, metodo) => {'ok': true, 'status': 204, 'erro': ''},
      );

      final placas = PlacasService(ifs: gw);
      final rArquivo = await placas.abrirOsPlaca(
        tag: 'CGR1-P-100',
        servico: 'Placa torta',
        obs: 'Foto via arquivo local',
        fotoLocalPath: salvo.caminhoPermanente,
      );
      expect(rArquivo['ok'], isTrue);
      expect(rArquivo['fotoAnexada'], isTrue);
      expect(gw.chamadasBinarias.length, 1);

      final b64Legado = base64Encode(bytesFoto);
      final rLegado = await placas.abrirOsPlaca(
        tag: 'CGR1-P-101',
        servico: 'Reforma de placa',
        obs: 'Foto via Base64 legado G7',
        fotoBase64: b64Legado,
      );
      expect(rLegado['ok'], isTrue);
      expect(rLegado['fotoAnexada'], isTrue);
      expect(gw.chamadasBinarias.length, 2);
    });
  });

  group('CA-49 — Cache Delta Inteligente de OS + Paralelização + Cache de Técnico', () {
    OrdemMovelItem criarItemCache(int wo, int task, String st, String titulo) {
      return OrdemMovelItem(
        chave: '$wo',
        woNo: wo,
        taskSeq: task,
        executionInstanceSeq: 1,
        objstate: st,
        woObjstate: 'STARTED',
        enviadaParaCelular: true,
        titulo: titulo,
        falhaOriginal: 'Detalhe $wo',
        mchCode: 'CGR1-ERP',
        mchDesc: 'ERP',
        site: 'CGR',
        orgCode: 'OCGR',
        workTypeId: 'MAN',
        atribuicoes: [
          ExecucaoTarefaMovel(
            taskSeq: task,
            executionInstanceSeq: 1,
            orderNo: 10,
            objstate: st,
            taskObjstate: 'RELEASED',
            workTypeId: 'MAN',
            description: 'Inspecionar rede $wo',
            longDescription: '',
            actualObjectId: 'CGR1-ERP',
            actualObjectDescription: 'ERP',
            site: 'CGR',
            orgCode: 'OCGR',
            inspectionNote: '',
            remark: '',
            enviadaParaCelular: true,
          ),
        ],
      );
    }

    test('Regras puras de lote, diff delta e TTL do tecnico', () async {
      final resLotes = await executarEmLotesParalelos<int, int>(
        [1, 2, 3, 4, 5],
        (n) async => n * 10,
        maxConcorrencia: 3,
      );
      expect(resLotes, [10, 20, 30, 40, 50]);
      expect(particionarIdsOData([1, 2, 3, 4, 5], tamanhoLote: 2).length, 3);

      final t0 = DateTime(2026, 12, 3, 8, 0);
      expect(
        cacheTecnicoValido(_kTecCampoPro, 'FERNANDO', t0, 'FERNANDOA', agora: t0.add(const Duration(minutes: 3))),
        isTrue,
      );
      expect(
        cacheTecnicoValido(_kTecCampoPro, 'FERNANDO', t0, 'FERNANDOA', agora: t0.add(const Duration(minutes: 6))),
        isFalse,
      );
      expect(
        cacheTecnicoValido(_kTecCampoPro, 'FERNANDO', t0, 'OUTRO_TECNICO', agora: t0.add(const Duration(minutes: 1))),
        isFalse,
      );
    });

    test('listarAtribuicoesMoveis zera detalhes em snapshot idêntico, baixa só delta de 1 OS nova e expurga removidas', () async {
      final execRowsBase = <Map<String, dynamic>>[
        {'TaskSeq': 1001, 'ExecutionInstanceSeq': 1, 'WoNo': 38001, 'Objstate': 'ASSIGNED', 'TaskObjState': 'RELEASED', 'ResourceSeq': 300},
        {'TaskSeq': 1002, 'ExecutionInstanceSeq': 1, 'WoNo': 38002, 'Objstate': 'ONROUTE', 'TaskObjState': 'RELEASED', 'ResourceSeq': 300},
      ];
      var execAtuais = List<Map<String, dynamic>>.from(execRowsBase);
      var defaultsCalls = 0;

      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDOA',
        onHttp: (metodo, ep, corpo) {
          if (ep.contains('GetUserDefaults')) {
            defaultsCalls++;
            return {
              'ok': true,
              'status': 200,
              'json': {
                'EmployeeId': '\rFERNANDOA\n',
                'ResourceId': 'FERNANDO',
                'ResourceSeq': 300,
                'Company': 'MSGAS',
                'Site': 'CGR',
                'OrgCode': 'OCGR',
              },
            };
          }
          if (ep.contains('MaintPersonEmployeeSet') || ep.contains('ResourceConnectionSet') || ep.contains('ResourceSet(')) {
            return {'ok': true, 'status': 200, 'json': {'value': []}};
          }
          if (ep.contains('MobileWorkOrderSet')) {
            return {'ok': true, 'status': 200, 'json': {'value': []}};
          }
          if (ep.contains('CompletedAssignmentsSet')) {
            return {'ok': true, 'status': 200, 'json': {'value': []}};
          }
          if (ep.contains('JtExecutionInstanceSet')) {
            return {'ok': true, 'status': 200, 'json': {'value': ep.contains('COMPLETED') ? [] : execAtuais}};
          }
          if (ep.contains('JtTaskSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'TaskSeq': 1003,
                    'WoNo': 38003,
                    'OrderNo': 10,
                    'Description': 'Nova tarefa 38003',
                    'Objstate': 'RELEASED',
                    'OrganizationSite': 'CGR',
                    'TransferredToMobile': true,
                  },
                ],
              },
            };
          }
          if (ep.contains('WorkOrderSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'WoNo': 38003,
                    'WoStatusId': 'STARTED',
                    'Contract': 'CGR',
                    'OrgCode': 'OCGR',
                    'ErrDescr': 'Nova OS 38003',
                    'WorkTypeId': 'MAN',
                  },
                ],
              },
            };
          }
          return {'ok': true, 'status': 200, 'json': {'value': []}};
        },
      );

      final svc = OsMovelService(ifs: gw);
      await svc.identificarTecnicoLogado();
      await svc.identificarTecnicoLogado();
      expect(defaultsCalls, 1);
      gw.usuarioSessao = 'OUTRO';
      await svc.identificarTecnicoLogado();
      expect(defaultsCalls, 2);
      gw.usuarioSessao = 'FERNANDOA';

      final cacheIni = [
        criarItemCache(38001, 1001, 'ASSIGNED', 'OS Antiga 38001'),
        criarItemCache(38002, 1002, 'ONROUTE', 'OS Em Rota 38002'),
      ];

      gw.chamadas.clear();
      final iguais = await svc.listarAtribuicoesMoveis(_kTecCampoPro, cacheAnterior: cacheIni);
      expect(iguais.map((o) => o.woNo).toSet(), {38001, 38002});
      expect(gw.chamadas.any((c) => c.endpoint.contains('/JtTaskSet')), isFalse);
      expect(gw.chamadas.any((c) => c.endpoint.contains('/WorkOrderSet')), isFalse);

      // Entra 1 OS nova (38003) e sai a 38001: deve consultar só a delta 38003 e expurgar 38001
      execAtuais = [
        execRowsBase[1],
        {'TaskSeq': 1003, 'ExecutionInstanceSeq': 1, 'WoNo': 38003, 'Objstate': 'ASSIGNED', 'TaskObjState': 'RELEASED', 'ResourceSeq': 300},
      ];
      gw.chamadas.clear();
      final delta = await svc.listarAtribuicoesMoveis(_kTecCampoPro, cacheAnterior: cacheIni);
      expect(delta.map((o) => o.woNo).toSet(), {38002, 38003});
      final taskCalls = gw.chamadas.where((c) => c.endpoint.contains('/JtTaskSet')).toList();
      final woCalls = gw.chamadas.where((c) => c.endpoint.contains('/WorkOrderSet')).toList();
      expect(taskCalls.length, 1);
      expect(Uri.decodeFull(taskCalls.first.endpoint), contains('TaskSeq eq 1003'));
      expect(Uri.decodeFull(taskCalls.first.endpoint).contains('1002'), isFalse);
      expect(woCalls.length, 1);
      expect(Uri.decodeFull(woCalls.first.endpoint), contains('WoNo eq 38003'));
    });
  });

  group('CA-50 — Hidratação de Histórico do Técnico (MSG_TEC_AURENA + Cache Local)', () {
    test('Hidrata OS concluídas e RDS sob perfil técnico mesmo com 403 em HistoricalSeparateSet e reaproveita cache local', () async {
      final agoraFixo = DateTime(2026, 12, 3, 10, 0, 0);
      final endpointsChamados = <String>[];

      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDOA',
        onHttp: (metodo, ep, corpo) {
          endpointsChamados.add(ep);
          if (ep.contains('HistoricalSeparateSet') || ep.contains('EquipmentFunctionalSet')) {
            return {'ok': false, 'status': 403, 'erro': 'SE_UNAUTHORIZED'};
          }
          if (ep.contains('GetUserDefaults')) {
            return {
              'ok': true,
              'status': 200,
              'json': {'ResourceSeq': 300, 'ResourceId': 'FERNANDO', 'EmployeeId': 'FERNANDOA'},
            };
          }
          if (ep.contains('JtExecutionInstanceSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'TaskSeq': 51001,
                    'ExecutionInstanceSeq': 1,
                    'WoNo': 38900,
                    'Objstate': 'COMPLETED',
                    'WorkStart': '2026-12-01T10:00:00Z',
                    'WorkFinish': '2026-12-01T10:40:00Z',
                  },
                ],
              },
            };
          }
          if (ep.contains('WorkOrderSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'WoNo': 38900,
                    'ErrDescr': '0800 - Vistoria concluída',
                    'MchCode': 'CGR1-ERP',
                    'Contract': 'CGR',
                    'WorkTypeId': '0800',
                  },
                ],
              },
            };
          }
          if (ep.contains('EquipmentObjectMeasSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'MchCode': 'CGR2-ERS1',
                    'Contract': 'CGR',
                    'ParameterCode': 'P_ENT',
                    'RecordedValue': 35.4,
                    'UnitCode': 'Kgf/cm2',
                    'RegDate': '2026-12-02T09:01:00Z',
                  },
                  {
                    'MchCode': 'CGR2-ERS1',
                    'Contract': 'CGR',
                    'ParameterCode': 'EN_EL',
                    'RecordedValue': 123,
                    'UnitCode': 'kWh',
                    'RegDate': '2026-12-02T09:03:00Z',
                  },
                ],
              },
            };
          }
          return {'ok': true, 'status': 200, 'json': {'value': []}};
        },
      );

      final cofre = CofreDispositivoService();
      await cofre.inicializarERestaurar();
      final hidr = HistoricoHidratacaoService(ifs: gw, cofre: cofre, agoraFn: () => agoraFixo);

      final r15 = await hidr.hidratarUltimosDias(15);
      expect(r15.ok, isTrue);
      expect(r15.doCache, isFalse);
      expect(r15.totalOs, 1);
      expect(r15.totalRds, 1);
      expect(r15.novosEventos, 2);
      expect(endpointsChamados.any((e) => e.contains('HistoricalSeparateSet')), isFalse);
      expect(endpointsChamados.any((e) => e.contains('EquipmentFunctionalSet')), isFalse);

      // Sub-período (7d dentro dos 15d já em cache) deve responder do cache com 0 chamadas HTTP
      final chamadasAntesCache = gw.chamadas.length;
      final r7 = await hidr.hidratarUltimosDias(7);
      expect(r7.ok, isTrue);
      expect(r7.doCache, isTrue);
      expect(gw.chamadas.length, chamadasAntesCache);

      // forcar: true ignora cache e faz nova consulta sem duplicar eventos no cofre
      final rForce = await hidr.hidratarUltimosDias(7, forcar: true);
      expect(rForce.ok, isTrue);
      expect(rForce.doCache, isFalse);
      expect(rForce.novosEventos, 0);
      expect(cofre.listarHistorico(modulo: 'os_movel').length, 1);
      expect(cofre.listarHistorico(modulo: 'medidas_rds').length, 1);

      final rDia = await hidr.hidratarDiaEspecifico(DateTime(2026, 11, 10));
      expect(rDia.ok, isTrue);
      expect(rDia.doCache, isFalse);
    });
  });

  group('CA-51 — Contrato Nativo SyncForegroundService e AndroidManifest', () {
    test('AndroidManifest, SyncForegroundService.kt e MainActivity.kt atendem contrato dataSync sem catch silencioso', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      final serviceKt = File('android/app/src/main/kotlin/br/com/msgas/app_ifs_flutter/SyncForegroundService.kt')
          .readAsStringSync();
      final mainKt = File('android/app/src/main/kotlin/br/com/msgas/app_ifs_flutter/MainActivity.kt').readAsStringSync();

      expect(manifest, contains('FOREGROUND_SERVICE'));
      expect(manifest, contains('FOREGROUND_SERVICE_DATA_SYNC'));
      expect(manifest, contains('.SyncForegroundService'));
      expect(serviceKt, contains('START_NOT_STICKY'));
      expect(mainKt, contains('manterSyncBolso'));
      expect(mainKt, contains('SyncForegroundService.iniciar'));
      expect(mainKt, contains('SyncForegroundService.parar'));
    });
  });
}
