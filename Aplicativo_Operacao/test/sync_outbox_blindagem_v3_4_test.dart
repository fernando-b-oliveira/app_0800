import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app_ifs_flutter/app/app_sync_runner.dart';
import 'package:app_ifs_flutter/core/logging/app_logger.dart';
import 'package:app_ifs_flutter/core/network/ifs_client.dart';
import 'package:app_ifs_flutter/core/network/ifs_error.dart';
import 'package:app_ifs_flutter/core/platform/energia_notificacao_service.dart';
import 'package:app_ifs_flutter/core/storage/cofre_dispositivo_service.dart';
import 'package:app_ifs_flutter/core/sync/sync_engine.dart';
import 'package:app_ifs_flutter/core/sync/sync_job.dart';
import 'package:app_ifs_flutter/features/medidas_rds/data/medidas_rds_service.dart';
import 'package:app_ifs_flutter/features/medidas_rds/domain/estacoes_primordiais.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_movel_service.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_offline_repository.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_offline_sync_orchestrator.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/formatar_falha_campo.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/os_offline_models.dart';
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

class _FakeNotifBridge implements EnergiaNotificacaoBridge {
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
  }) async =>
      true;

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

  group('CA-28 & CA-29 — Outbox Mutex, Pull-Next e Proteção de Execução', () {
    test('CA-28a: 1.000 iterações concorrentes de enfileirar + atualizarJobsDependentes durante sync sem perda', () async {
      var discoJson = '[]';

      Future<List<SyncJob>> carregar() async {
        await Future<void>.delayed(Duration.zero);
        final list = jsonDecode(discoJson) as List;
        return list.map((e) => SyncJob.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      }

      Future<void> salvar(List<SyncJob> jobs) async {
        await Future<void>.delayed(Duration.zero);
        discoJson = jsonEncode(jobs.map((j) => j.toJson()).toList());
      }

      final executados = <String>{};
      late final SyncEngine engine;
      engine = SyncEngine(
        carregarJobs: carregar,
        salvarJobs: salvar,
        executarJob: (job) async {
          await Future<void>.delayed(Duration.zero);
          executados.add(job.id);
        },
      );

      await engine.inicializar();

      const totalJobs = 500;
      const totalUpdates = 500; // 1.000 operações concorrentes com ciclos ativos de sync
      final futuros = <Future<void>>[];
      for (var i = 0; i < totalJobs; i++) {
        futuros.add(
          engine.enfileirar(
            SyncJob(
              id: 'J_$i',
              idempotencyKey: 'KEY_$i',
              tipo: SyncJobTipo.notaInspecaoTarefa,
              chaveAlvo: 'ALVO_${i % 20}',
              descricaoHumana: 'Nota $i',
              payload: {'v': i},
              criadoEmIso: '2026-12-02T08:00:${(i % 60).toString().padLeft(2, '0')}',
            ),
          ),
        );
        if (i < totalUpdates) {
          futuros.add(
            engine.atualizarJobsDependentes(
              chaveAlvoOrigem: 'ALVO_${i % 20}',
              transformarPayload: (j) => {...j.payload, 'tocado': true},
            ),
          );
        }
        if (i % 50 == 0) {
          futuros.add(engine.sincronizarPendentes().then((_) {}));
        }
      }

      await Future.wait(futuros);
      await engine.sincronizarPendentes();

      expect(executados.length, totalJobs);
      final restantes = await carregar();
      expect(restantes, isEmpty);
    });

    test('CA-28b: criarOs -> atualizarJobsDependentes -> fotoOs e fotoTarefa sobem com WoNo real no mesmo ciclo', () async {
      final tmp = await Directory.systemTemp.createTemp('outbox_mesmo_ciclo_');
      try {
        final arqFotoOs = File('${tmp.path}/foto_os.jpg');
        final arqFotoTar = File('${tmp.path}/foto_tar.jpg');
        await arqFotoOs.writeAsBytes(const [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);
        await arqFotoTar.writeAsBytes(const [0xFF, 0xD8, 0xFF, 0xE1, 0x00, 0x12]);

        var discoJson = '[]';
        Future<List<SyncJob>> carregar() async =>
            (jsonDecode(discoJson) as List).map((e) => SyncJob.fromJson(Map<String, dynamic>.from(e as Map))).toList();
        Future<void> salvar(List<SyncJob> jobs) async {
          discoJson = jsonEncode(jobs.map((j) => j.toJson()).toList());
        }

        final gw = FakeIfsGateway(
          usuarioSessao: 'FERNANDO',
          onHttp: (metodo, ep, corpo) {
            if (metodo == 'POST' && ep == 'TechPortalTaskExecution.svc/NewWorkSet') {
              return {'ok': true, 'status': 201, 'json': {'Objkey': 'K-99', '@odata.etag': 'W/"1"'}};
            }
            if (metodo == 'POST' && ep.contains('NewWorkVirtual_CreateNewWork')) {
              return {'ok': true, 'status': 200, 'json': {'WoNo': 39100, 'TaskSeq': 220100, 'ExecutionInstanceSeq': 7}};
            }
            if (metodo == 'GET' && ep == 'ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=39100)') {
              return {'ok': true, 'status': 200, 'json': {'WoNo': 39100, '@odata.etag': 'W/"os1"'}};
            }
            if (metodo == 'GET' && ep.contains('JtTaskSet')) {
              return {
                'ok': true,
                'status': 200,
                'json': {
                  'value': [
                    {'TaskSeq': 220100, 'OrderNo': 10, 'Description': '0800 - Vazamento', 'Objstate': 'RELEASED'},
                  ],
                },
              };
            }
            if (metodo == 'POST' && ep == 'TechPortalTaskExecution.svc/CreateAndConnectMedia') {
              return {'ok': true, 'status': 201, 'json': {'ItemId': 888}};
            }
            if (metodo == 'GET' && ep.contains('MediaItemSet(ItemId=888)')) {
              return {'ok': true, 'status': 200, 'json': {'ItemId': 888, '@odata.etag': 'W/"m8"'}};
            }
            return {'ok': true, 'status': 200, 'json': <String, dynamic>{}};
          },
          onBinario: (ep, bytes, metodo) => {'ok': true, 'status': 204, 'erro': ''},
        );

        final cofre = CofreDispositivoService();
        final repo = OsOfflineRepository(cofre: cofre);
        final notif = EnergiaNotificacaoService.comBridge(_FakeNotifBridge());
        final runner = AppSyncRunner(
          osService: OsMovelService(ifs: gw),
          rdsService: MedidasRdsService(ifs: gw),
          cofre: cofre,
          offlineRepo: repo,
          notificacaoService: notif,
        );

        late final SyncEngine engine;
        engine = SyncEngine(
          carregarJobs: carregar,
          salvarJobs: salvar,
          executarJob: (job) => runner.executar(job, engine),
        );

        await engine.enfileirar(
          const SyncJob(
            id: 'CRIAR_OFF_99',
            idempotencyKey: 'CRIAROS_OFF_99',
            tipo: SyncJobTipo.criarOs,
            chaveAlvo: 'OFF-SYNC-99',
            descricaoHumana: 'Criar OS · 0800 - Vazamento',
            payload: {
              'localId': 'OFF-SYNC-99',
              'tecnico': {
                'employeeId': 'FERNANDO',
                'resourceId': 'FERNANDO',
                'resourceSeq': 300,
                'company': 'MSGAS',
                'site': 'CGR',
                'orgCode': 'OCGR',
              },
              'diretriz': '0800 - Vazamento',
              'workTypeId': '0800',
              'orgCode': 'OCGR',
              'site': 'CGR',
              'errDescrLo': 'Detalhe',
              'tarefasDescricao': ['Inspecionar'],
              'modo0800': true,
            },
            criadoEmIso: '2026-12-02T08:00:00',
          ),
        );
        await engine.enfileirar(
          SyncJob(
            id: 'FOTO_OS_99',
            idempotencyKey: 'FOTOOS_OFF_99',
            tipo: SyncJobTipo.fotoOs,
            chaveAlvo: 'OFF-SYNC-99',
            descricaoHumana: 'Foto OS pendente',
            payload: {'woNo': 0, 'taskSeq': 0, 'localPath': arqFotoOs.path},
            criadoEmIso: '2026-12-02T08:00:01',
          ),
        );
        await engine.enfileirar(
          SyncJob(
            id: 'FOTO_TAR_99',
            idempotencyKey: 'FOTOTAR_OFF_99',
            tipo: SyncJobTipo.fotoTarefa,
            chaveAlvo: 'OFF-SYNC-99',
            descricaoHumana: 'Foto Tarefa pendente',
            payload: {'woNo': 0, 'taskSeq': 0, 'localPath': arqFotoTar.path},
            criadoEmIso: '2026-12-02T08:00:02',
          ),
        );

        final res = await engine.sincronizarPendentes(filtrarChaveAlvo: 'OFF-SYNC-99');
        expect(res.okCount, 3);
        expect(res.erroCount, 0);
        expect(await carregar(), isEmpty);

        final medias = gw.chamadas
            .where((c) => c.endpoint == 'TechPortalTaskExecution.svc/CreateAndConnectMedia')
            .toList();
        expect(medias.length, 2);
        expect(medias.any((m) => (m.corpo as Map)['KeyRef'] == 'WO_NO=39100^'), isTrue);
        expect(medias.any((m) => (m.corpo as Map)['KeyRef'] == 'TASK_SEQ=220100^'), isTrue);
        notif.dispensarAvisoTopo();
      } finally {
        await tmp.delete(recursive: true);
      }
    });

    test('CA-29: job emExecucao não é sobrescrito por enfileirar — nova versão vira sucessor e roda depois', () async {
      var filaMem = <SyncJob>[];
      final iniciadoJ1 = Completer<void>();
      final liberarJ1 = Completer<void>();
      final executados = <String>[];

      final engine = SyncEngine(
        carregarJobs: () async => List<SyncJob>.from(filaMem),
        salvarJobs: (jobs) async {
          filaMem = List<SyncJob>.from(jobs);
        },
        executarJob: (job) async {
          executados.add('${job.id}_v${job.payload['versao']}');
          if (job.id == 'J_V1') {
            iniciadoJ1.complete();
            await liberarJ1.future;
          }
        },
      );

      await engine.enfileirar(const SyncJob(
        id: 'J_V1',
        idempotencyKey: 'SAME_KEY',
        tipo: SyncJobTipo.notaInspecaoTarefa,
        chaveAlvo: 'WO_10',
        descricaoHumana: 'Nota v1',
        payload: {'versao': 1},
        criadoEmIso: '2026-12-02T08:00:00',
      ));

      final syncFuture = engine.sincronizarPendentes();
      await iniciadoJ1.future;

      expect(filaMem.single.status, SyncJobStatus.emExecucao);

      await engine.enfileirar(const SyncJob(
        id: 'J_V2',
        idempotencyKey: 'SAME_KEY',
        tipo: SyncJobTipo.notaInspecaoTarefa,
        chaveAlvo: 'WO_10',
        descricaoHumana: 'Nota v2',
        payload: {'versao': 2},
        criadoEmIso: '2026-12-02T08:00:05',
      ));

      expect(filaMem.single.id, 'J_V1');
      expect(filaMem.single.sucessor?.id, 'J_V2');
      expect(filaMem.single.sucessor?.payload['versao'], 2);

      liberarJ1.complete();
      final res = await syncFuture;

      expect(res.okCount, 2);
      expect(executados, ['J_V1_v1', 'J_V2_v2']);
      expect(filaMem, isEmpty);
    });
  });

  group('CA-30 & CA-31 — Crash Recovery, Reconciliação IFS10 & Retrocompatibilidade', () {
    test('CA-30a: inicializar() restaura job emExecucao para pendente com possivelmenteEnviado = true', () async {
      var disco = [
        const SyncJob(
          id: 'J_CRASH',
          idempotencyKey: 'CRIAR_1',
          tipo: SyncJobTipo.criarOs,
          chaveAlvo: 'OFF_1',
          descricaoHumana: 'OS interrompida',
          payload: {'diretriz': 'Teste'},
          criadoEmIso: '2026-12-02T08:00:00',
          status: SyncJobStatus.emExecucao,
          iniciadoEmIso: '2026-12-02T08:01:00',
        ).toJson(),
      ];

      final engine = SyncEngine(
        carregarJobs: () async => disco.map(SyncJob.fromJson).toList(),
        salvarJobs: (jobs) async {
          disco = jobs.map((e) => e.toJson()).toList();
        },
        executarJob: (_) async {},
      );

      await engine.inicializar();
      final restaurado = SyncJob.fromJson(disco.single);
      expect(restaurado.status, SyncJobStatus.pendente);
      expect(restaurado.iniciadoEmIso, isNull);
      expect(restaurado.possivelmenteEnviado, isTrue);
    });

    test('CA-30b..e: reconciliarOsPosCrash trata 1 match (0800 sem MchCode), 0 matches, >=2 ambíguo e erro no GET', () async {
      const tec = TecnicoMovel(
        employeeId: 'FERNANDO',
        resourceId: 'FERNANDO',
        resourceSeq: 300,
        company: 'MSGAS',
        site: 'CGR',
        orgCode: 'OCGR',
      );
      final basePayload = {
        'localId': 'OFF-0800-REC',
        'tecnico': {
          'employeeId': 'FERNANDO',
          'resourceId': 'FERNANDO',
          'resourceSeq': 300,
          'company': 'MSGAS',
          'site': 'CGR',
          'orgCode': 'OCGR',
        },
        'diretriz': 'Cheiro de gás na esquina',
        'workTypeId': '0800',
        'orgCode': 'OCGR',
        'site': 'CGR',
        'mchCode': '',
        'errDescrLo': 'Obs',
        'tarefasDescricao': ['Atender 0800'],
        'modo0800': true,
      };

      // (1) 1 OS encontrada -> adota WoNo e NÃO chama NewWorkSet
      final gw1 = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          if (metodo == 'GET' && ep.startsWith('WorkOrderHandling.svc/WorkOrderSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'WoNo': 39200,
                    'ErrDescr': '0800 - Cheiro de gás na esquina',
                    'Objstate': 'RELEASED',
                    'RegDate': '2026-12-02T08:05:00Z',
                    'ReportedBy': 'FERNANDO',
                  },
                ],
              },
            };
          }
          if (metodo == 'GET' && ep.contains('JtTaskSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {'TaskSeq': 221200, 'OrderNo': 10, 'Description': 'Atender 0800', 'Objstate': 'RELEASED'},
                ],
              },
            };
          }
          return {'ok': true, 'status': 200, 'json': {'value': []}};
        },
      );

      var fila1 = [
        SyncJob(
          id: 'J_REC_1',
          idempotencyKey: 'CRIAR_REC_1',
          tipo: SyncJobTipo.criarOs,
          chaveAlvo: 'OFF-0800-REC',
          descricaoHumana: 'Criar OS',
          payload: basePayload,
          criadoEmIso: '2026-12-02T08:00:00',
          possivelmenteEnviado: true,
        ),
      ];
      final runner1 = AppSyncRunner(
        osService: OsMovelService(ifs: gw1),
        cofre: CofreDispositivoService(),
        offlineRepo: OsOfflineRepository(),
        notificacaoService: EnergiaNotificacaoService.comBridge(_FakeNotifBridge()),
      );
      late final SyncEngine eng1;
      eng1 = SyncEngine(
        carregarJobs: () async => List<SyncJob>.from(fila1),
        salvarJobs: (jobs) async {
          fila1 = List<SyncJob>.from(jobs);
        },
        executarJob: (job) => runner1.executar(job, eng1),
      );
      final r1 = await eng1.sincronizarPendentes();
      expect(r1.okCount, 1);
      expect(gw1.chamadas.any((c) => c.endpoint.contains('NewWorkSet')), isFalse);
      expect(CofreDispositivoService().osCriadasApp.contains(39200), isTrue);

      // (2) >= 2 OS na janela -> erroRegra sem criar nova OS
      final gwAmb = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          if (metodo == 'GET' && ep.startsWith('WorkOrderHandling.svc/WorkOrderSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'WoNo': 39201,
                    'ErrDescr': '0800 - Cheiro de gás na esquina',
                    'Objstate': 'RELEASED',
                    'RegDate': '2026-12-02T08:05:00Z',
                    'ReportedBy': 'FERNANDO',
                  },
                  {
                    'WoNo': 39202,
                    'ErrDescr': '0800 - Cheiro de gás na esquina',
                    'Objstate': 'RELEASED',
                    'RegDate': '2026-12-02T08:06:00Z',
                    'ReportedBy': 'FERNANDO',
                  },
                ],
              },
            };
          }
          return {'ok': false, 'status': 404, 'erro': 'nao esperado'};
        },
      );
      var filaAmb = [
        SyncJob(
          id: 'J_REC_AMB',
          idempotencyKey: 'CRIAR_REC_AMB',
          tipo: SyncJobTipo.criarOs,
          chaveAlvo: 'OFF-0800-AMB',
          descricaoHumana: 'Criar OS ambígua',
          payload: basePayload,
          criadoEmIso: '2026-12-02T08:00:00',
          possivelmenteEnviado: true,
        ),
      ];
      final runnerAmb = AppSyncRunner(
        osService: OsMovelService(ifs: gwAmb),
        cofre: CofreDispositivoService(),
        offlineRepo: OsOfflineRepository(),
        notificacaoService: EnergiaNotificacaoService.comBridge(_FakeNotifBridge()),
      );
      late final SyncEngine engAmb;
      engAmb = SyncEngine(
        carregarJobs: () async => List<SyncJob>.from(filaAmb),
        salvarJobs: (jobs) async {
          filaAmb = List<SyncJob>.from(jobs);
        },
        executarJob: (job) => runnerAmb.executar(job, engAmb),
      );
      final rAmb = await engAmb.sincronizarPendentes();
      expect(rAmb.erroCount, 1);
      expect(filaAmb.single.status, SyncJobStatus.erroRegra);
      expect(gwAmb.chamadas.any((c) => c.endpoint.contains('NewWorkSet')), isFalse);

      // (3) GET de reconciliação retorna 500 -> interrompe mantendo possivelmenteEnviado = true, sem duplicar
      final gw500 = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) => {'ok': false, 'status': 500, 'erro': 'Timeout gateway'},
      );
      var fila500 = [
        SyncJob(
          id: 'J_REC_500',
          idempotencyKey: 'CRIAR_REC_500',
          tipo: SyncJobTipo.criarOs,
          chaveAlvo: 'OFF-0800-500',
          descricaoHumana: 'Criar OS erro GET',
          payload: basePayload,
          criadoEmIso: '2026-12-02T08:00:00',
          possivelmenteEnviado: true,
        ),
      ];
      final runner500 = AppSyncRunner(
        osService: OsMovelService(ifs: gw500),
        cofre: CofreDispositivoService(),
        offlineRepo: OsOfflineRepository(),
        notificacaoService: EnergiaNotificacaoService.comBridge(_FakeNotifBridge()),
      );
      late final SyncEngine eng500;
      eng500 = SyncEngine(
        carregarJobs: () async => List<SyncJob>.from(fila500),
        salvarJobs: (jobs) async {
          fila500 = List<SyncJob>.from(jobs);
        },
        executarJob: (job) => runner500.executar(job, eng500),
      );
      final r500 = await eng500.sincronizarPendentes();
      expect(r500.interrompidoPorRede, isTrue);
      expect(fila500.single.status, SyncJobStatus.pendente);
      expect(fila500.single.possivelmenteEnviado, isTrue);
      expect(gw500.chamadas.any((c) => c.endpoint.contains('NewWorkSet')), isFalse);

      // (4) Etapa 1 do OsOfflineSyncOrchestrator recupera OS pós-crash sem duplicar
      const regCrash = OsOfflineRegistro(
        localId: 'OFF-ORCH-1',
        criadoEmIso: '2026-12-02T08:00:00',
        atualizadoEmIso: '2026-12-02T08:00:00',
        modoAbertura: ModoAberturaOs.chamado0800,
        workTypeId: '0800',
        diretriz: 'Cheiro de gás na esquina',
        obsInicial: 'Relato inicial',
        orgCode: 'OCGR',
        site: 'CGR',
        tecnico: tec,
        checkpoint: OsSyncCheckpoint(etapaAtual: 1, ultimaEtapaNome: '1/7 · Criando OS...'),
      );
      final orch = OsOfflineSyncOrchestrator(
        osService: OsMovelService(ifs: gw1),
        repo: OsOfflineRepository(),
        rdsService: MedidasRdsService(ifs: gw1),
        cofre: CofreDispositivoService(),
      );
      final resOrch = await orch.sincronizarUma(regCrash, tecnicoOnline: tec);
      expect(resOrch.sincronizada, isTrue);
      expect(resOrch.remoteWoNo, 39200);
      expect(gw1.chamadas.any((c) => c.endpoint.contains('NewWorkSet')), isFalse);
    });

    test('CA-30f: MedidasRdsService com verificarDuplicidadeRecente pula NewMeasurement quando já gravada no IFS10', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          if (metodo == 'GET' && ep.startsWith('MaintEngApp.svc/EquipmentObjectParamSet')) {
            return {'ok': true, 'status': 200, 'json': {'value': []}};
          }
          if (metodo == 'GET' && ep.startsWith('MaintEngApp.svc/EquipmentObjectMeasSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'ParameterCode': 'P_ENT',
                    'RecordedValue': 16.4,
                    'RegDate': '2026-12-02T08:10:20Z',
                  },
                ],
              },
            };
          }
          if (metodo == 'POST' && ep.contains('NewMeasurement')) {
            return {'ok': true, 'status': 204, 'json': <String, dynamic>{}};
          }
          return {'ok': false, 'status': 404, 'erro': 'nao esperado'};
        },
      );

      final svc = MedidasRdsService(ifs: gw);
      const pEnt = ParametroRds(
        codigo: 'P_ENT',
        nome: 'Pressão Entrada',
        unidade: 'Kgf/cm²',
        testPointPadrao: 'RDS_PRES',
        testPntSeq: 12,
      );
      final lanc = LancamentoRdsOffline(
        id: 'RDS-CRASH-1',
        estacaoId: 'CENTRAL',
        estacaoNome: 'CENTRAL',
        tagPadrao: 'CENTRAL',
        site: 'CGR',
        dataHoraIso: '2026-12-02T08:10:00',
        criadoEmIso: '2026-12-02T08:10:00',
        valores: {
          pEnt.chaveParametro: const ValorParametroRds(codigo: 'P_ENT', valor: '16,4'),
        },
        parametrosSnapshot: const [pEnt],
      );

      final res = await svc.enviarLancamentoParaIfs(lanc, verificarDuplicidadeRecente: true);
      expect(res.okCount, 1);
      expect(res.erroCount, 0);
      expect(gw.chamadas.any((c) => c.metodo == 'POST' && c.endpoint.contains('NewMeasurement')), isFalse);
    });

    test('CA-31: retrocompatibilidade v3.3.1 <-> v3.4.0 no parser de SyncJob', () {
      final jsonV331 = <String, dynamic>{
        'id': 'JOB_OLD',
        'idempotencyKey': 'KEY_OLD',
        'tipo': 'fotoOs',
        'chaveAlvo': 'WO_55',
        'descricaoHumana': 'Foto legada',
        'payload': {'woNo': 55},
        'criadoEmIso': '2026-12-01T10:00:00',
        'tentativas': 2,
        'status': 'pendente',
      };
      final lido = SyncJob.fromJson(jsonV331);
      expect(lido.possivelmenteEnviado, isFalse);
      expect(lido.sucessor, isNull);
      expect(lido.status, SyncJobStatus.pendente);

      final v340 = const SyncJob(
        id: 'J_V34',
        idempotencyKey: 'KEY_V34',
        tipo: SyncJobTipo.criarOs,
        chaveAlvo: 'OFF_V34',
        descricaoHumana: 'OS em voo',
        payload: {'x': 1},
        criadoEmIso: '2026-12-02T08:00:00',
        status: SyncJobStatus.emExecucao,
        iniciadoEmIso: '2026-12-02T08:01:00',
        possivelmenteEnviado: true,
      ).toJson();

      // Simulação do parser v3.3.1 que desconhece 'emExecucao' e faz orElse -> pendente
      const nomesV331 = {'pendente', 'erroRegra', 'concluido'};
      final stCompatV331 = nomesV331.contains(v340['status']) ? v340['status'] : 'pendente';
      expect(stCompatV331, 'pendente');
    });
  });

  group('CA-32 & CA-33 — IfsClient.testavel: Result<T>, Erros TLS e Single-Flight', () {
    test('CA-32: requestTipado/httpIfs retornam Err/ok=false em 4xx/5xx/HTML e classificam TLS separado de offline', () async {
      var modo = '400';
      final dio = Dio(BaseOptions(
        baseUrl: IfsClient.baseProj,
        validateStatus: (s) => s != null && s < 600,
      ));
      dio.httpClientAdapter = _FakeDioAdapter((opts) async {
        switch (modo) {
          case '400':
            return ResponseBody.fromString(
              jsonEncode({'error': {'message': 'Parâmetro inválido'}}),
              400,
              headers: {Headers.contentTypeHeader: ['application/json']},
            );
          case '401':
            return ResponseBody.fromString('{"error":{"message":"Unauthorized"}}', 401,
                headers: {Headers.contentTypeHeader: ['application/json']});
          case '403':
            return ResponseBody.fromString('{"error":{"message":"Insufficient privileges."}}', 403,
                headers: {Headers.contentTypeHeader: ['application/json']});
          case '404':
            return ResponseBody.fromString('{"error":{"message":"Not Found"}}', 404,
                headers: {Headers.contentTypeHeader: ['application/json']});
          case '500':
            return ResponseBody.fromString('{"error":{"message":"Falha interna"}}', 500,
                headers: {Headers.contentTypeHeader: ['application/json']});
          case 'html':
            return ResponseBody.fromString('<html><body>Login OIDC</body></html>', 200,
                headers: {Headers.contentTypeHeader: ['text/html; charset=utf-8']});
          case 'tls':
            throw DioException(
              requestOptions: opts,
              type: DioExceptionType.connectionError,
              error: const HandshakeException('CERTIFICATE_VERIFY_FAILED'),
            );
          default:
            return ResponseBody.fromString('{"WoNo":1}', 200,
                headers: {Headers.contentTypeHeader: ['application/json']});
        }
      });

      final client = IfsClient.testavel(dioTeste: dio);

      for (final st in ['400', '401', '403', '404', '500', 'html']) {
        modo = st;
        final tipado = await client.requestTipado('GET', 'WorkOrderHandling.svc/WorkOrderSet');
        expect(tipado.isErr, isTrue);
        final rawMap = await client.httpIfs('GET', 'WorkOrderHandling.svc/WorkOrderSet');
        expect(rawMap['ok'], isFalse);
      }

      modo = 'tls';
      final resTls = await client.requestTipado('GET', 'MaintEngApp.svc/GetUserDefaults()');
      expect(resTls.isErr, isTrue);
      expect(resTls.errorOrNull?.kind, IfsErrorKind.tls);
      expect(resTls.errorOrNull?.mensagemAmigavel.contains('troque para 4G'), isTrue);
    });

    test('CA-33: single-flight dispara apenas 1 seed XSRF e 1 sonda verificarSessaoDetalhada em rajadas paralelas', () async {
      var seedsCount = 0;
      var sondasCount = 0;
      var postsCount = 0;

      final dio = Dio(BaseOptions(
        baseUrl: IfsClient.baseProj,
        validateStatus: (s) => s != null && s < 600,
      ));
      dio.httpClientAdapter = _FakeDioAdapter((opts) async {
        await Future<void>.delayed(const Duration(milliseconds: 25));
        if (opts.path.contains('GetUserDefaults()') && opts.path.contains('MaintEngApp')) {
          seedsCount++;
          sondasCount++;
          return ResponseBody.fromString(
            jsonEncode({'ResourceId': 'FERNANDO'}),
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
              'set-cookie': ['XSRF-TOKEN=xsrf_unico_123; Path=/'],
            },
          );
        }
        if (opts.method == 'POST') {
          postsCount++;
          expect(opts.headers['X-XSRF-TOKEN'], 'xsrf_unico_123');
          return ResponseBody.fromString('{"ok":true}', 200,
              headers: {Headers.contentTypeHeader: ['application/json']});
        }
        return ResponseBody.fromString('{}', 404);
      });

      final client = IfsClient.testavel(dioTeste: dio);

      // Fase 1: 5 escritas simultâneas sem XSRF prévio => 1 único GET de seed
      final resPosts = await Future.wait(
        List.generate(5, (i) => client.requestTipado('POST', 'MaintEngApp.svc/NewMeasurement', corpo: {'v': i})),
      );
      expect(resPosts.every((r) => r.isOk), isTrue);
      expect(seedsCount, 1);
      expect(postsCount, 5);

      // Fase 2: 5 verificações de sessão simultâneas => 1 única sonda em voo
      sondasCount = 0;
      final resSess = await Future.wait(
        List.generate(5, (_) => client.verificarSessaoDetalhada()),
      );
      expect(sondasCount, 1);
      expect(resSess.every((r) => r['estado'] == 'ok' && r['usuario'] == 'FERNANDO'), isTrue);
    });
  });
}
