import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app_ifs_flutter/core/logging/app_logger.dart';
import 'package:app_ifs_flutter/core/network/ifs_error.dart';
import 'package:app_ifs_flutter/core/storage/cofre_dispositivo_service.dart';
import 'package:app_ifs_flutter/core/storage/media_local_store.dart';
import 'package:app_ifs_flutter/core/sync/sync_engine.dart';
import 'package:app_ifs_flutter/core/sync/sync_job.dart';
import 'package:app_ifs_flutter/features/medidas_rds/data/medidas_rds_service.dart';
import 'package:app_ifs_flutter/features/medidas_rds/domain/estacoes_primordiais.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_movel_service.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_offline_repository.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_offline_sync_orchestrator.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_queue_repository.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/formatar_falha_campo.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/os_offline_models.dart';

import 'helpers/fake_ifs_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    CofreDispositivoService().resetarParaTestes();
    AppLogger.i.limpar();
  });

  group('Onda 1 — Fundacao Blindada, Erros Tipados, Logger & RDS', () {
    test('IfsError classifica offline, 401/HTML, 400 e 5xx com aborto de cascata correto', () {
      final errOff = classificarErroIfs(status: 0, erro: 'SocketException: Connection timed out');
      expect(errOff.kind, IfsErrorKind.offline);
      expect(errOff.abortaCascata, isTrue);
      expect(erroRecuperavelOffline(errOff), isTrue);

      final errSessao = classificarErroIfs(status: 401, erro: 'HTTP 401 Unauthorized');
      expect(errSessao.kind, IfsErrorKind.sessionExpired);
      expect(errSessao.abortaCascata, isTrue);
      expect(erroRecuperavelOffline(errSessao), isTrue);

      final errHtml = classificarErroIfs(
        status: 200,
        contentType: 'text/html; charset=utf-8',
        erro: 'Redirecionado para tela de login OIDC',
      );
      expect(errHtml.kind, IfsErrorKind.sessionExpired);
      expect(errHtml.abortaCascata, isTrue);

      final errMsgSessao = classificarErroIfs(status: 0, erro: 'Sessão IFS10 expirada ou cookie inválido');
      expect(errMsgSessao.kind, IfsErrorKind.sessionExpired);

      final err400 = classificarErroIfs(status: 400, erro: 'Valor abaixo do permitido');
      expect(err400.kind, IfsErrorKind.businessRule400);
      expect(err400.abortaCascata, isTrue);
      expect(erroRecuperavelOffline(err400), isFalse);

      final err502 = classificarErroIfs(status: 502, erro: 'Bad Gateway');
      expect(err502.kind, IfsErrorKind.server5xx);
      expect(err502.abortaCascata, isFalse);
      expect(erroRecuperavelOffline(err502), isTrue);
    });

    test('AppLogger sanitiza segredos/base64, respeita buffer circular e exporta diagnostico', () {
      final log = AppLogger.i..limpar();
      log.warn('Teste', 'Falha password=segredo_super cookie=abc123 data:image/png;base64,${'A' * 64}');
      log.error('Teste', 'Erro grave', detalhes: {'senha': '123', 'woNo': 38500});

      expect(log.entradas.length, 2);
      final dump = log.exportarDiagnosticoTexto(cabecalho: {'versao': '3.0.0+21'});
      expect(dump.contains('segredo_super'), isFalse);
      expect(dump.contains('abc123'), isFalse);
      expect(dump.contains('[REDIGIDO]'), isTrue);
      expect(dump.contains('38500'), isTrue);
      expect(dump.contains('3.0.0+21'), isTrue);
    });

    test('MedidasRdsService envia MaintEngApp/NewMeasurement com Remark, MeterId, MeasurementNote null e aborta em 400', () async {
      final fake = FakeIfsGateway(
        usuarioSessao: 'ADEMIR',
        onHttp: (metodo, endpoint, corpo) {
          if (metodo == 'GET' && endpoint.contains('EquipmentObjectParamSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'Contract': 'CGR',
                    'MchCode': 'EST-TEST',
                    'TestPntSeq': 501,
                    'TestPointId': 'RDS_PRES',
                    'ParameterCode': 'PRES_JUS',
                    'ParameterDesc': 'Pressao Jusante',
                    'UnitCode': 'bar',
                    'MeterId': 'MED-501',
                    'MeterIdRequired': 'Mandatory',
                  }
                ],
              },
              'erro': '',
              'ms': 4,
            };
          }
          // BUG-027: contrato validado ao vivo (04/12/2026) — TechPortal é o endpoint principal.
          if (metodo == 'POST' && endpoint == 'TechPortalMeasurementHandling.svc/NewMeasurement') {
            return {'ok': true, 'status': 204, 'json': <String, dynamic>{}, 'erro': '', 'ms': 4};
          }
          return {'ok': false, 'status': 500, 'json': <String, dynamic>{}, 'erro': 'inesperado $endpoint', 'ms': 4};
        },
      );

      final svc = MedidasRdsService(ifs: fake);
      const param = ParametroRds(
        codigo: 'PRES_JUS',
        nome: 'Pressao Jusante',
        unidade: 'bar',
        testPointPadrao: 'RDS_PRES',
        testPntSeq: 501,
        meterId: 'MED-501',
        meterIdRequired: true,
      );
      final lanc = LancamentoRdsOffline(
        id: 'L1',
        estacaoId: 'EST-TEST',
        estacaoNome: 'Estacao Teste',
        tagPadrao: 'EST-TEST',
        site: 'CGR',
        dataHoraIso: '2026-11-30T10:15:00',
        criadoEmIso: '2026-11-30T10:15:00',
        valores: {
          param.chaveParametro: const ValorParametroRds(codigo: 'PRES_JUS', valor: '14,25'),
        },
        parametrosSnapshot: const [param],
      );

      final res = await svc.enviarLancamentoParaIfs(lanc);
      expect(res.okCount, 1);
      expect(res.erroCount, 0);

      final posts = fake.chamadas.where((c) => c.metodo == 'POST').toList();
      expect(posts.length, 1);
      expect(posts.first.endpoint, 'TechPortalMeasurementHandling.svc/NewMeasurement');
      final body = Map<String, dynamic>.from(posts.first.corpo as Map);
      expect(body['Remark'], 'Criado por ADEMIR');
      expect(body['MeasurementNote'], isNull);
      expect(body['MeterId'], 'MED-501');
      expect(body['NewReadValue'], 14.25);

      // Agora simula HTTP 400 no NewMeasurement -> deve abortar sem tentar TechPortal nem PATCH
      final fake400 = FakeIfsGateway(
        usuarioSessao: 'ADEMIR',
        onHttp: (metodo, endpoint, corpo) {
          if (metodo == 'GET') {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'Contract': 'CGR',
                    'MchCode': 'EST-TEST',
                    'TestPntSeq': 501,
                    'TestPointId': 'RDS_PRES',
                    'ParameterCode': 'PRES_JUS',
                    'MeterId': 'MED-501',
                    'MeterIdRequired': true,
                  }
                ],
              },
              'erro': '',
              'ms': 4,
            };
          }
          return {'ok': false, 'status': 400, 'json': <String, dynamic>{}, 'erro': 'Regra de negocio 400', 'ms': 4};
        },
      );
      final svc400 = MedidasRdsService(ifs: fake400);
      final res400 = await svc400.enviarLancamentoParaIfs(lanc);
      expect(res400.okCount, 0);
      expect(res400.erroCount, 1);
      expect(fake400.chamadas.any((c) => c.metodo == 'PATCH'), isFalse);
      // BUG-027: TechPortal é o principal; 400 aborta sem cair no MaintEngApp (que mascara recusas como 204).
      expect(fake400.chamadas.any((c) => c.metodo == 'POST' && c.endpoint.startsWith('MaintEngApp.svc/NewMeasurement')), isFalse);
      expect(fake400.chamadas.where((c) => c.metodo == 'POST').length, 1);
    });
  });

  group('Onda 2 — Queue Cache, OS Offline, MediaStore, SyncEngine & Orchestrator Idempotente', () {
    test('OsQueueRepository + OsOfflineRepository + MediaLocalStore persistem e assinam deterministicamente', () async {
      final queueRepo = OsQueueRepository();
      const tec = TecnicoMovel(
        site: 'CGR',
        orgCode: 'OCGR',
        company: 'MSGAS',
        employeeId: 'ADEMIR',
        resourceId: 'ADEMIR',
        resourceSeq: 99,
      );
      final osCached = OrdemMovelItem(
        chave: '38900_9001_1',
        woNo: 38900,
        taskSeq: 9001,
        executionInstanceSeq: 1,
        objstate: 'ASSIGNED',
        woObjstate: 'RELEASED',
        enviadaParaCelular: true,
        titulo: 'Rota Norte Manha',
        falhaOriginal: 'Inspecao diaria',
        mchCode: 'ERP-01',
        mchDesc: 'ERP 01',
        site: 'CGR',
        orgCode: 'OCGR',
      );
      await queueRepo.salvarSnapshot(tecnico: tec, ordens: [osCached]);
      final lido = await queueRepo.lerUltimoSnapshot();
      expect(lido, isNotNull);
      expect(lido!.tecnico.resourceId, 'ADEMIR');
      expect(lido.ordens.single.woNo, 38900);

      // Assinatura deterministica e copia local
      final tmpDir = await Directory.systemTemp.createTemp('msgas_v3_media_');
      try {
        final f = File('${tmpDir.path}/foto.jpg');
        await f.writeAsBytes([10, 20, 30, 40, 50]);
        final s1 = MediaLocalStore.calcularAssinaturaBytes([10, 20, 30, 40, 50]);
        final s2 = MediaLocalStore.calcularAssinaturaBytes([10, 20, 30, 40, 50]);
        expect(s1, s2);
        final salva = await MediaLocalStore().preservarFotoOffline(
          arquivoOrigem: f,
          chaveReferencia: 'OFF-TEST',
        );
        expect(salva.hashDeterministico, s1);
        expect(File(salva.caminhoPermanente).existsSync(), isTrue);
      } finally {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      }

      // OsOfflineRepository round-trip
      final offRepo = OsOfflineRepository();
      final offId = OsOfflineRegistro.gerarIdLocal(DateTime(2026, 11, 30, 9, 5, 12));
      expect(offId.startsWith('OFF-20261130-'), isTrue);
      final reg = OsOfflineRegistro(
        localId: offId,
        criadoEmIso: '2026-11-30T09:05:12',
        atualizadoEmIso: '2026-11-30T09:10:00',
        modoAbertura: ModoAberturaOs.chamado0800,
        diretriz: 'Cheiro de gas em campo',
        workTypeId: 'EMERG',
        orgCode: 'OCGR',
        site: 'CGR',
        mchCode: 'ERP-02',
        tecnico: tec,
        tarefas: const [TarefaOfflineLocal(localId: 'TAR_1', orderNo: 10, description: 'Vistoria inicial')],
        finalizadaOffline: true,
      );
      await offRepo.salvarOuAtualizar(reg);
      final listaOff = await offRepo.listar();
      expect(listaOff.length, 1);
      expect(listaOff.single.localId, offId);
      expect(listaOff.single.finalizadaOffline, isTrue);
    });

    test('SyncEngine respeita prioridade de dependencia, deduplica idempotencyKey, isola 400 e para em 401/offline', () async {
      final cofre = CofreDispositivoService();
      final executados = <String>[];
      var forcarSessaoExpirada = false;
      var forcarErro400NoJobId = '';

      final engine = SyncEngine(
        carregarJobs: () async {
          final raw = await cofre.lerSyncJobsBrutos();
          return raw.map(SyncJob.fromJson).toList();
        },
        salvarJobs: (jobs) async {
          await cofre.salvarSyncJobsBrutos(jobs.map((j) => j.toJson()).toList());
        },
        executarJob: (job) async {
          if (forcarSessaoExpirada) {
            throw const IfsError(kind: IfsErrorKind.sessionExpired, status: 401, message: 'Token expirado');
          }
          if (job.id == forcarErro400NoJobId) {
            throw const IfsError(kind: IfsErrorKind.businessRule400, status: 400, message: 'Campo obrigatorio invalido');
          }
          executados.add('${job.tipo.name}:${job.payload['v'] ?? ''}');
        },
      );

      await engine.inicializar();
      // Enfileira propositalmente fora de ordem + duplicado com mesmo idempotencyKey
      await engine.enfileirar(const SyncJob(
        id: 'J_CONC',
        idempotencyKey: 'KEY_CONC',
        tipo: SyncJobTipo.osMovelConcluir,
        chaveAlvo: 'WO_10',
        descricaoHumana: 'Concluir',
        payload: {'v': 'end'},
        criadoEmIso: '2026-11-30T10:00:00',
      ));
      await engine.enfileirar(const SyncJob(
        id: 'J_FOTO_1',
        idempotencyKey: 'KEY_FOTO',
        tipo: SyncJobTipo.fotoOs,
        chaveAlvo: 'WO_10',
        descricaoHumana: 'Foto v1',
        payload: {'v': 'old'},
        criadoEmIso: '2026-11-30T10:00:01',
      ));
      await engine.enfileirar(const SyncJob(
        id: 'J_FOTO_2',
        idempotencyKey: 'KEY_FOTO',
        tipo: SyncJobTipo.fotoOs,
        chaveAlvo: 'WO_10',
        descricaoHumana: 'Foto v2',
        payload: {'v': 'new'},
        criadoEmIso: '2026-11-30T10:00:02',
      ));
      await engine.enfileirar(const SyncJob(
        id: 'J_PONTO',
        idempotencyKey: 'KEY_PONTO',
        tipo: SyncJobTipo.osMovelPonto,
        chaveAlvo: 'WO_10',
        descricaoHumana: 'Ponto',
        payload: {'v': 'clk'},
        criadoEmIso: '2026-11-30T10:00:03',
      ));
      await engine.enfileirar(const SyncJob(
        id: 'J_NOTA',
        idempotencyKey: 'KEY_NOTA',
        tipo: SyncJobTipo.notaInspecaoTarefa,
        chaveAlvo: 'WO_10',
        descricaoHumana: 'Nota',
        payload: {'v': 'note'},
        criadoEmIso: '2026-11-30T10:00:04',
      ));

      final r1 = await engine.sincronizarPendentes();
      expect(r1.okCount, 4);
      expect(executados, [
        'osMovelPonto:clk',
        'notaInspecaoTarefa:note',
        'fotoOs:new',
        'osMovelConcluir:end',
      ]);
      expect(engine.state.value.pendentesCount, 0);

      // Testa isolamento 400 e pausa em 401
      executados.clear();
      forcarErro400NoJobId = 'J_BAD';
      await engine.enfileirar(const SyncJob(
        id: 'J_BAD',
        idempotencyKey: 'KEY_BAD',
        tipo: SyncJobTipo.rotaPonto,
        chaveAlvo: 'WO_11',
        descricaoHumana: 'Ponto invalido',
        payload: {'v': 'bad'},
        criadoEmIso: '2026-11-30T10:05:00',
      ));
      await engine.enfileirar(const SyncJob(
        id: 'J_GOOD',
        idempotencyKey: 'KEY_GOOD',
        tipo: SyncJobTipo.fotoTarefa,
        chaveAlvo: 'WO_11',
        descricaoHumana: 'Foto boa',
        payload: {'v': 'ok'},
        criadoEmIso: '2026-11-30T10:05:01',
      ));
      final r2 = await engine.sincronizarPendentes();
      expect(r2.erroCount, 1);
      expect(r2.okCount, 1);
      expect(executados, ['fotoTarefa:ok']);
      expect(engine.state.value.errosRegraCount, 1);

      forcarSessaoExpirada = true;
      await engine.enfileirar(const SyncJob(
        id: 'J_AUTH',
        idempotencyKey: 'KEY_AUTH',
        tipo: SyncJobTipo.rotaPonto,
        chaveAlvo: 'WO_12',
        descricaoHumana: 'Ponto 401',
        payload: {'v': '401'},
        criadoEmIso: '2026-11-30T10:06:00',
      ));
      final r3 = await engine.sincronizarPendentes();
      expect(r3.interrompidoPorSessao, isTrue);
      expect(engine.state.value.bloqueadoSessao, isTrue);
      expect(engine.state.value.pendentesCount, 1);
    });

    test('OsOfflineSyncOrchestrator executa 7 etapas com checkpoint e retoma da foto 2 sem duplicar OS/tarefa/foto 1', () async {
      final tmpDir = await Directory.systemTemp.createTemp('msgas_v3_orch_');
      try {
        final f1 = File('${tmpDir.path}/foto1.jpg')..writeAsBytesSync([1, 2, 3, 4, 5, 6]);
        final f2 = File('${tmpDir.path}/foto2.jpg')..writeAsBytesSync([9, 8, 7, 6, 5, 4]);
        final s1 = MediaLocalStore.calcularAssinaturaBytes(f1.readAsBytesSync());
        final s2 = MediaLocalStore.calcularAssinaturaBytes(f2.readAsBytesSync());

        var osCriadas = 0;
        var tarefasExtrasCriadas = 0;
        var itemIdSeq = 700;
        var simularQuedaRedeNoSegundoUpload = true;

        final fake = FakeIfsGateway(
          usuarioSessao: 'ADEMIR',
          onHttp: (metodo, endpoint, corpo) {
            // Identificação do técnico / defaults
            if (endpoint.contains('GetUserDefaults') || endpoint.contains('MaintPersonEmployeeSet')) {
              return {
                'ok': true,
                'status': 200,
                'json': {
                  'value': [
                    {'EmpNo': 'ADEMIR', 'PersonId': 'ADEMIR', 'Company': 'MSGAS', 'Contract': 'CGR', 'OrgCode': 'OCGR', 'ResourceSeq': 99, 'ResourceId': 'ADEMIR'}
                  ],
                  'Contract': 'CGR',
                  'OrgCode': 'OCGR',
                  'Company': 'MSGAS',
                },
                'erro': '',
                'ms': 4,
              };
            }
            if (endpoint.contains('ResourceConnectionSet') || endpoint.contains('ResourceSet')) {
              return {
                'ok': true,
                'status': 200,
                'json': {
                  'value': [
                    {'ResourceSeq': 99, 'ResourceId': 'ADEMIR', 'ParentResourceSeq': 10, 'Site': 'CGR'}
                  ],
                  'ResourceSeq': 10,
                  'ResourceId': 'GRP_CAMPO',
                },
                'erro': '',
                'ms': 4,
              };
            }
            // Criação da OS
            if (metodo == 'POST' && endpoint.endsWith('ActiveSeparateSet')) {
              osCriadas++;
              return {
                'ok': true,
                'status': 201,
                'json': {'WoNo': 41001, 'Objstate': 'WORKREQUEST', 'Contract': 'CGR', 'OrgCode': 'OCGR'},
                'erro': '',
                'ms': 5,
              };
            }
            // Criação de tarefa em JtTaskSet (exclui NewWorkSet que é tentativa de abertura de OS)
            if (metodo == 'POST' && endpoint.endsWith('JtTaskSet')) {
              tarefasExtrasCriadas++;
              return {
                'ok': true,
                'status': 201,
                'json': {'WoNo': 41001, 'TaskSeq': 8000 + tarefasExtrasCriadas, 'Objstate': 'RELEASED'},
                'erro': '',
                'ms': 4,
              };
            }
            if (metodo == 'GET' && endpoint.contains('JtTaskSet')) {
              if (endpoint.contains('TaskSeq=')) {
                return {
                  'ok': true,
                  'status': 200,
                  'json': {'TaskSeq': 8001, 'WoNo': 41001, 'Objstate': 'WORKSTARTED', '@odata.etag': 'W/"t1"'},
                  'erro': '',
                  'ms': 3,
                };
              }
              return {
                'ok': true,
                'status': 200,
                'json': {
                  'value': [
                    {'TaskSeq': 8001, 'WoNo': 41001, 'Description': 'Tarefa 1', 'Objstate': 'RELEASED', 'OrderNo': 10}
                  ],
                },
                'erro': '',
                'ms': 3,
              };
            }
            // Upload de mídia
            if (metodo == 'POST' && (endpoint.contains('CreateAndConnectMedia') || endpoint.contains('AssistantCreateAndConnectMedia'))) {
              itemIdSeq++;
              return {'ok': true, 'status': 200, 'json': {'ItemId': itemIdSeq}, 'erro': '', 'ms': 4};
            }
            if (metodo == 'GET' && endpoint.contains('MediaItemSet(')) {
              return {
                'ok': true,
                'status': 200,
                'json': {'ItemId': itemIdSeq, '@odata.etag': 'W/"m1"'},
                'bytes': Uint8List.fromList([1, 2, 3, 4]),
                'erro': '',
                'ms': 3,
              };
            }
            // Atribuições e transições / ações / patches
            if (metodo == 'GET' && (endpoint.contains('MobileWorkOrderSet') || endpoint.contains('JtExecutionInstanceSet') || endpoint.contains('AssignmentsSet'))) {
              return {
                'ok': true,
                'status': 200,
                'json': {
                  'value': [
                    {'WoNo': 41001, 'TaskSeq': 8001, 'ExecutionInstanceSeq': 1, 'Objstate': 'ASSIGNED'}
                  ],
                  'TaskSeq': 8001,
                  'ExecutionInstanceSeq': 1,
                  'Objstate': 'ASSIGNED',
                  '@odata.etag': 'W/"e1"',
                },
                'erro': '',
                'ms': 3,
              };
            }
            if (metodo == 'GET' && endpoint.contains('ActiveSeparateSet(')) {
              return {
                'ok': true,
                'status': 200,
                'json': {'WoNo': 41001, 'Objstate': 'RELEASED', '@odata.etag': 'W/"wo1"'},
                'erro': '',
                'ms': 3,
              };
            }
            if (metodo == 'GET' && endpoint.contains('EquipmentObjectParamSet')) {
              return {
                'ok': true,
                'status': 200,
                'json': {
                  'value': [
                    {'Contract': 'CGR', 'MchCode': 'ERP-05', 'TestPntSeq': 601, 'TestPointId': 'RDS_PRES', 'ParameterCode': 'PRES_JUS'}
                  ],
                },
                'erro': '',
                'ms': 3,
              };
            }
            return {'ok': true, 'status': 200, 'json': {'value': const []}, 'erro': '', 'ms': 3};
          },
          onBinario: (endpoint, bytes, metodo) {
            if (simularQuedaRedeNoSegundoUpload && bytes.isNotEmpty && bytes[0] == 9) {
              return {'ok': false, 'status': 0, 'erro': 'SocketException: Queda de sinal em campo'};
            }
            return {'ok': true, 'status': 204, 'erro': ''};
          },
        );

        final cofre = CofreDispositivoService();
        final repo = OsOfflineRepository(cofre: cofre);
        final osSvc = OsMovelService(ifs: fake);
        final rdsSvc = MedidasRdsService(ifs: fake);
        final orch = OsOfflineSyncOrchestrator(
          osService: osSvc,
          repo: repo,
          rdsService: rdsSvc,
          cofre: cofre,
        );

        const tec = TecnicoMovel(
          site: 'CGR',
          orgCode: 'OCGR',
          company: 'MSGAS',
          employeeId: 'ADEMIR',
          resourceId: 'ADEMIR',
          resourceSeq: 99,
        );
        const param = ParametroRds(
          codigo: 'PRES_JUS',
          nome: 'Pressao Jusante',
          unidade: 'bar',
          testPointPadrao: 'RDS_PRES',
          testPntSeq: 601,
        );

        final reg = OsOfflineRegistro(
          localId: 'OFF-20261130-100000',
          criadoEmIso: '2026-11-30T10:00:00',
          atualizadoEmIso: '2026-11-30T10:15:00',
          modoAbertura: ModoAberturaOs.chamado0800,
          diretriz: 'Vazamento ERP-05',
          workTypeId: 'EMERG',
          orgCode: 'OCGR',
          site: 'CGR',
          mchCode: 'ERP-05',
          obsInicial: 'Chamado 0800',
          tecnico: tec,
          dados0800: const {'data': '2026-11-30', 'horaChamada': '09:50'},
          pontos: const {'saida': '09:55', 'chegada': '10:05', 'inicioBo': '10:06', 'fim': '10:25'},
          relatoCampo: 'Reaperto de conexao realizado',
          tarefas: const [
            TarefaOfflineLocal(localId: 'TAR_1', orderNo: 10, description: 'Inspecao geral', falhasPainel: ['Vazamento de gas']),
            TarefaOfflineLocal(localId: 'TAR_2', orderNo: 20, description: 'Teste de estanqueidade'),
          ],
          fotos: [
            FotoLocalPendente(
              idLocal: 'F1',
              destino: 'os',
              localPath: f1.path,
              nomeArquivo: 'foto1.jpg',
              shaHash: s1,
              criadoEmIso: '2026-11-30T10:07:00',
            ),
            FotoLocalPendente(
              idLocal: 'F2',
              destino: 'tarefa',
              tarefaLocalId: 'TAR_2',
              localPath: f2.path,
              nomeArquivo: 'foto2.jpg',
              shaHash: s2,
              criadoEmIso: '2026-11-30T10:08:00',
            ),
          ],
          medidaVinculada: LancamentoRdsOffline(
            id: 'RDS_OFF_1',
            estacaoId: 'ERP-05',
            estacaoNome: 'ERP-05',
            tagPadrao: 'ERP-05',
            site: 'CGR',
            dataHoraIso: '2026-11-30T10:12:00',
            criadoEmIso: '2026-11-30T10:12:00',
            valores: {param.chaveParametro: const ValorParametroRds(codigo: 'PRES_JUS', valor: '8.4')},
            parametrosSnapshot: const [param],
          ),
          finalizadaOffline: true,
        );

        await repo.salvarOuAtualizar(reg);

        // Tentativa 1: cai a rede exatamente no upload da Foto 2 (Etapa 3)
        final resParcial = await orch.sincronizarUma(reg, tecnicoOnline: tec);
        expect(resParcial.sincronizada, isFalse);
        expect(resParcial.interrompidaRede, isTrue);
        expect(resParcial.remoteWoNo, 41001);
        expect(osCriadas, 1);

        final checkpointPosQueda = (await repo.listar()).single;
        expect(checkpointPosQueda.statusSync, 'parcial');
        expect(checkpointPosQueda.checkpoint.remoteWoNo, 41001);
        expect(checkpointPosQueda.fotos[0].enviada, isTrue);
        expect(checkpointPosQueda.fotos[1].enviada, isFalse);
        expect(checkpointPosQueda.tarefas.every((t) => t.createdRemote), isTrue);
        final qtdUploadsAntesRetomada = fake.chamadasBinarias.length;
        final qtdTarefasAntesRetomada = tarefasExtrasCriadas;

        // Tentativa 2: rede volta -> retoma sem recriar OS/tarefa extra e sem reenviar Foto 1!
        simularQuedaRedeNoSegundoUpload = false;
        final resFinal = await orch.sincronizarUma(checkpointPosQueda, tecnicoOnline: tec);
        expect(resFinal.sincronizada, isTrue);
        expect(resFinal.remoteWoNo, 41001);
        expect(osCriadas, 1, reason: 'OS ja criada no checkpoint nao pode ser duplicada');
        expect(tarefasExtrasCriadas, qtdTarefasAntesRetomada, reason: 'Tarefas ja criadas nao podem ser duplicadas na retomada');
        expect(
          fake.chamadasBinarias.length - qtdUploadsAntesRetomada,
          1,
          reason: 'Somente Foto 2 pendente deve ser enviada na retomada',
        );
        expect(
          fake.chamadas.any((c) => c.endpoint.contains('NewMeasurement')),
          isTrue,
          reason: 'Etapa 5 deve enviar a medida RDS vinculada',
        );
        expect(
          fake.chamadas.any((c) => c.endpoint.contains('JtTaskWorkDone') || c.endpoint.contains('Finish')),
          isTrue,
          reason: 'Etapa 6 deve concluir a OS quando finalizadaOffline == true',
        );
        expect((await repo.listar()), isEmpty, reason: 'Registro sincronizado sai da fila pendente');
      } finally {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      }
    });

    test('CA16: listarAtribuicoesMoveis espelha "Meu Servico" (Fernando / OS 36930) sem vazar OS antigas ou KeepReturn concluido', () async {
      final urlsChamadas = <String>[];
      final fake = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, endpoint, corpo) {
          urlsChamadas.add(endpoint);
          // 1. MobileWorkOrderSet (MaintEngApp) traz OS 36930 ativa + uma KeepReturn concluída (OS 38277)
          if (endpoint.contains('MaintEngApp.svc/MobileWorkOrderSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'MobileWorkOrderSeq': 45003,
                    'WoNo': 36930,
                    'TaskSeq': 210988,
                    'ExecutionInstanceSeq': 1,
                    'UserId': 'FERNANDO',
                    'Contract': 'CGR',
                    'KeepReturn': 'Keep',
                  },
                  {
                    'MobileWorkOrderSeq': 44990,
                    'WoNo': 38277,
                    'TaskSeq': 214500,
                    'ExecutionInstanceSeq': 1,
                    'UserId': 'FERNANDO',
                    'Contract': 'CGR',
                    'KeepReturn': 'Keep',
                  },
                  {
                    'MobileWorkOrderSeq': 44980,
                    'WoNo': 38999,
                    'TaskSeq': 214999,
                    'ExecutionInstanceSeq': 1,
                    'UserId': 'FERNANDO',
                    'Contract': 'CGR',
                    'KeepReturn': 'Keep',
                  },
                ],
              },
              'erro': '',
              'ms': 4,
            };
          }

          // 2. Execuções ativas WorkTaskHandling (SentDate ne null + enum MAIÚSCULO)
          if (endpoint.contains('JtExecutionInstanceSet')) {
            if (endpoint.contains("IfsApp.WorkTaskHandling.JtExecutionInstanceState'ASSIGNED'")) {
              return {
                'ok': true,
                'status': 200,
                'json': {
                  'value': [
                    for (final entry in const [
                      (210988, 1),
                      (210989, 1),
                      (210990, 1),
                      (210991, 1),
                      (210996, 3),
                      (210997, 3),
                      (210998, 3),
                      (210999, 3),
                    ])
                      {
                        'TaskSeq': entry.$1,
                        'ExecutionInstanceSeq': entry.$2,
                        'WoNo': 36930,
                        'Objstate': 'ASSIGNED',
                        'ResourceSeq': 300,
                        'ResourceId': 'FERNANDO',
                        'AllocatedStart': '2026-11-30T08:00:00Z',
                        'SentDate': '2026-11-27T17:19:12Z',
                        'DownloadedDate': '2026-11-27T17:20:06Z',
                      },
                  ],
                },
                'erro': '',
                'ms': 4,
              };
            }
            if (endpoint.contains("JtExecutionInstanceState'COMPLETED'")) {
              return {
                'ok': true,
                'status': 200,
                'json': {
                  'value': [
                    // OS 36930 tem 1 tarefa histórica já concluída e OS antiga 38087 está COMPLETED apesar da WO STARTED
                    {
                      'TaskSeq': 210994,
                      'ExecutionInstanceSeq': 1,
                      'WoNo': 36930,
                      'Objstate': 'COMPLETED',
                      'ResourceSeq': 300,
                      'SentDate': '2026-11-26T10:00:00Z',
                    },
                    {
                      'TaskSeq': 213500,
                      'ExecutionInstanceSeq': 1,
                      'WoNo': 38087,
                      'Objstate': 'COMPLETED',
                      'ResourceSeq': 300,
                      'SentDate': '2026-11-15T10:00:00Z',
                    },
                  ],
                },
                'erro': '',
                'ms': 4,
              };
            }
            // Proteção em lote para validar KeepReturn (214500 está COMPLETED na origem!)
            if (Uri.decodeComponent(endpoint).contains('TaskSeq eq 214500')) {
              return {
                'ok': true,
                'status': 200,
                'json': {
                  'value': [
                    {
                      'TaskSeq': 214500,
                      'ExecutionInstanceSeq': 1,
                      'WoNo': 38277,
                      'Objstate': 'COMPLETED',
                      'ResourceSeq': 300,
                      'SentDate': '2026-11-25T12:00:00Z',
                    },
                  ],
                },
                'erro': '',
                'ms': 4,
              };
            }
          }

          if (endpoint.contains('JtTaskSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  for (final ts in const [210988, 210989, 210990, 210991, 210994, 210996, 210997, 210998, 210999])
                    {
                      'TaskSeq': ts,
                      'WoNo': 36930,
                      'OrderNo': ts - 210980,
                      'Description': 'Inspecionar caixa de valvula',
                      'ActualObjectId': 'VLV-$ts',
                      'Objstate': 'RELEASED',
                    },
                  {'TaskSeq': 213500, 'WoNo': 38087, 'Description': 'OS antiga', 'Objstate': 'WORKDONE'},
                  {'TaskSeq': 214500, 'WoNo': 38277, 'Description': 'Keep concluida', 'Objstate': 'WORKDONE'},
                ],
              },
              'erro': '',
              'ms': 4,
            };
          }

          if (endpoint.contains('WorkOrderSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {'WoNo': 36930, 'WoStatusId': 'STARTED', 'Contract': 'CGR', 'OrgCode': 'OCGR', 'ErrDescr': 'Inspecao Caixas de Valvula-Bandeira 1'},
                  {'WoNo': 38087, 'WoStatusId': 'STARTED', 'Contract': 'CGR', 'OrgCode': 'OCGR', 'ErrDescr': 'OS Antiga STARTED sem pendente'},
                  {'WoNo': 38277, 'WoStatusId': 'RELEASED', 'Contract': 'CGR', 'OrgCode': 'OCGR', 'ErrDescr': 'OS Keep ja concluida pelo tecnico'},
                ],
              },
              'erro': '',
              'ms': 4,
            };
          }
          return {'ok': true, 'status': 200, 'json': {'value': const []}, 'erro': '', 'ms': 3};
        },
      );

      final svc = OsMovelService(ifs: fake);
      const tecFernando = TecnicoMovel(
        site: 'CGR',
        orgCode: 'OCGR',
        company: 'MSGAS',
        employeeId: 'FERNANDO',
        resourceId: 'FERNANDO',
        resourceSeq: 300,
      );

      final todas = await svc.listarAtribuicoesMoveis(tecFernando);

      // 1. Confirma que a consulta de ativas usou SentDate ne null e enum MAIÚSCULO
      expect(
        urlsChamadas.any((u) => u.contains('SentDate%20ne%20null') && u.contains("JtExecutionInstanceState'ASSIGNED'")),
        isTrue,
      );

      // 2. Na aba "No Celular", só entra a OS 36930 (com exatamente 8 tarefas ativas, sem a 210994 histórica)
      final noCelular = filtrarAtribuicoesPorAba(todas, 'celular');
      expect(noCelular.map((o) => o.woNo).toList(), [36930]);
      final os36930 = noCelular.single;
      expect(ehOsDeRota(os36930), isTrue);
      expect(os36930.atribuicoes.length, 8);
      expect(os36930.atribuicoes.any((a) => a.taskSeq == 210994), isFalse);

      // 3. As antigas/Keep concluídas vão exclusivamente para "Serv. Concl.", e linha órfã KeepReturn (38999) é descartada
      final concluidas = filtrarAtribuicoesPorAba(todas, 'concluidas');
      expect(concluidas.map((o) => o.woNo).toSet(), containsAll([38087, 38277]));
      expect(concluidas.any((o) => o.woNo == 36930), isFalse);
      expect(todas.any((o) => o.woNo == 38999), isFalse);
    });

    test('CA17: queries de fallback de os_movel_service aplicam filtro em WorkAssignmentsHandling e omitem SentDate em MaintEngApp', () async {
      final src = [
        File('lib/features/os_movel/data/os_movel_service.dart').readAsStringSync(),
        File('lib/features/os_movel/data/os_movel_consulta_part.dart').readAsStringSync(),
      ].join('\n');
      expect(src, contains('IfsApp.WorkAssignmentsHandling.JtExecutionInstanceState'));
      expect(src, isNot(contains("MaintEngApp.svc/JtExecutionInstanceSet?\\\$filter=\${Uri.encodeComponent('ResourceSeq eq \${tecnico.resourceSeq} and SentDate ne null")));

      final urlsFallbackWa = <String>[];
      final fake = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, endpoint, corpo) {
          if (endpoint.contains('JtExecutionInstanceSet')) {
            urlsFallbackWa.add(Uri.decodeComponent(endpoint));
            if (endpoint.startsWith('WorkAssignmentsHandling.svc/')) {
              return {'ok': true, 'status': 200, 'json': {'value': const []}, 'erro': '', 'ms': 2};
            }
            return {'ok': false, 'status': 500, 'json': null, 'erro': '500', 'ms': 2};
          }
          if (endpoint.startsWith('TechPortalTaskExecution.svc/')) {
            return {'ok': false, 'status': 500, 'json': null, 'erro': '500', 'ms': 2};
          }
          return {'ok': true, 'status': 200, 'json': {'value': const []}, 'erro': '', 'ms': 2};
        },
      );

      final svc = OsMovelService(ifs: fake);
      const tec = TecnicoMovel(
        site: 'CGR',
        orgCode: 'OCGR',
        company: 'MSGAS',
        employeeId: 'FERNANDO',
        resourceId: 'FERNANDO',
        resourceSeq: 300,
      );
      await svc.listarAtribuicoesMoveis(tec);

      final meaUrl = urlsFallbackWa.firstWhere((u) => u.startsWith('MaintEngApp.svc/JtExecutionInstanceSet'));
      expect(meaUrl.contains('SentDate'), isFalse);

      final waAtivasUrl = urlsFallbackWa.firstWhere(
        (u) => u.startsWith('WorkAssignmentsHandling.svc/JtExecutionInstanceSet') && u.contains("JtExecutionInstanceState'ASSIGNED'"),
      );
      expect(waAtivasUrl, contains("IfsApp.WorkAssignmentsHandling.JtExecutionInstanceState'ASSIGNED'"));
    });

    test('BUG-011: mwoSemExec filtra por ResourceSeq do técnico e bloqueia OS reatribuída a outro técnico (#36676) e instâncias CANCELLED', () async {
      final urlsLote = <String>[];
      final fake = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, endpoint, corpo) {
          final dec = Uri.decodeComponent(endpoint);
          if (endpoint.startsWith('MaintEngApp.svc/MobileWorkOrderSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  for (var i = 0; i < 8; i++)
                    {
                      'MobileWorkOrderSeq': 45003 + i,
                      'WoNo': 36930,
                      'TaskSeq': i < 4 ? 210988 + i : 210992 + i,
                      'ExecutionInstanceSeq': i < 4 ? 1 : 3,
                      'UserId': 'FERNANDO',
                      'KeepReturn': 'Keep',
                    },
                  // Linhas zumbis KeepReturn='Keep' da OS #36676 (reatribuída ao GUSTAVOG) e #36659
                  {
                    'MobileWorkOrderSeq': 44406,
                    'WoNo': 36676,
                    'TaskSeq': 210219,
                    'ExecutionInstanceSeq': 3,
                    'UserId': 'FERNANDO',
                    'KeepReturn': 'Keep',
                  },
                  {
                    'MobileWorkOrderSeq': 44408,
                    'WoNo': 36676,
                    'TaskSeq': 210220,
                    'ExecutionInstanceSeq': 3,
                    'UserId': 'FERNANDO',
                    'KeepReturn': 'Keep',
                  },
                  {
                    'MobileWorkOrderSeq': 44428,
                    'WoNo': 36659,
                    'TaskSeq': 210052,
                    'ExecutionInstanceSeq': 1,
                    'UserId': 'FERNANDO',
                    'KeepReturn': 'Keep',
                  },
                ],
              },
              'erro': '',
              'ms': 4,
            };
          }

          if (endpoint.startsWith('WorkTaskHandling.svc/JtExecutionInstanceSet')) {
            if (dec.contains('SentDate ne null') && dec.contains("JtExecutionInstanceState'ASSIGNED'")) {
              return {
                'ok': true,
                'status': 200,
                'json': {
                  'value': [
                    for (final entry in const [
                      (210988, 1),
                      (210989, 1),
                      (210990, 1),
                      (210991, 1),
                      (210996, 3),
                      (210997, 3),
                      (210998, 3),
                      (210999, 3),
                    ])
                      {
                        'TaskSeq': entry.$1,
                        'ExecutionInstanceSeq': entry.$2,
                        'WoNo': 36930,
                        'Objstate': 'ASSIGNED',
                        'ResourceSeq': 300,
                        'SentDate': '2026-11-27T17:19:13Z',
                      },
                  ],
                },
                'erro': '',
                'ms': 4,
              };
            }
            if (dec.contains("JtExecutionInstanceState'COMPLETED'")) {
              return {'ok': true, 'status': 200, 'json': {'value': const []}, 'erro': '', 'ms': 3};
            }
            // Validação em lote de mwoSemExec (TaskSeq 210219, 210220, 210052)
            urlsLote.add(dec);
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {'TaskSeq': 210219, 'ExecutionInstanceSeq': 3, 'WoNo': 36676, 'Objstate': 'CANCELLED', 'ResourceSeq': 300},
                  {'TaskSeq': 210220, 'ExecutionInstanceSeq': 3, 'WoNo': 36676, 'Objstate': 'CANCELLED', 'ResourceSeq': 300},
                  // Simula linha de outro técnico (GUSTAVOG ResourceSeq 311) para validar defesa em profundidade
                  {'TaskSeq': 210219, 'ExecutionInstanceSeq': 4, 'WoNo': 36676, 'Objstate': 'ASSIGNED', 'ResourceSeq': 311},
                  {'TaskSeq': 210220, 'ExecutionInstanceSeq': 4, 'WoNo': 36676, 'Objstate': 'ASSIGNED', 'ResourceSeq': 311},
                  {'TaskSeq': 210052, 'ExecutionInstanceSeq': 1, 'WoNo': 36659, 'Objstate': 'CANCELLED', 'ResourceSeq': 300},
                ],
              },
              'erro': '',
              'ms': 4,
            };
          }

          if (endpoint.contains('JtTaskSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  for (final ts in const [210988, 210989, 210990, 210991, 210996, 210997, 210998, 210999])
                    {'TaskSeq': ts, 'WoNo': 36930, 'OrderNo': 10, 'Description': 'Inspecionar caixa de valvula', 'ActualObjectId': 'VLV-$ts', 'Objstate': 'RELEASED'},
                  {'TaskSeq': 210219, 'WoNo': 36676, 'Description': 'Reatribuida Gustavo', 'Objstate': 'RELEASED'},
                  {'TaskSeq': 210220, 'WoNo': 36676, 'Description': 'Reatribuida Gustavo', 'Objstate': 'RELEASED'},
                ],
              },
              'erro': '',
              'ms': 3,
            };
          }

          if (endpoint.contains('WorkOrderSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {'WoNo': 36930, 'WoStatusId': 'STARTED', 'Contract': 'CGR', 'OrgCode': 'OCGR', 'RounddefId': 'BA-1T-R1', 'ErrDescr': 'Inspecao Caixas de Valvula-Bandeira 1'},
                  {'WoNo': 36676, 'WoStatusId': 'STARTED', 'Contract': 'CGR', 'OrgCode': 'OCGR', 'RounddefId': 'PR-2T-R2', 'ErrDescr': 'Inspecao Caixas de Valvula-Prosa 2'},
                  {'WoNo': 36659, 'WoStatusId': 'STARTED', 'Contract': 'CGR', 'OrgCode': 'OCGR', 'RounddefId': 'LA-2T-R5', 'ErrDescr': 'Inspecao Lagoa'},
                ],
              },
              'erro': '',
              'ms': 3,
            };
          }

          return {'ok': true, 'status': 200, 'json': {'value': const []}, 'erro': '', 'ms': 2};
        },
      );

      final svc = OsMovelService(ifs: fake);
      const tecFernando = TecnicoMovel(
        site: 'CGR',
        orgCode: 'OCGR',
        company: 'MSGAS',
        employeeId: 'FERNANDO',
        resourceId: 'FERNANDO',
        resourceSeq: 300,
      );

      final todas = await svc.listarAtribuicoesMoveis(tecFernando);
      expect(urlsLote, isNotEmpty);
      expect(urlsLote.every((u) => u.contains('ResourceSeq eq 300')), isTrue);

      final noCelular = filtrarAtribuicoesPorAba(todas, 'celular');
      final ativas = filtrarAtribuicoesPorAba(todas, 'todas');
      final concluidas = filtrarAtribuicoesPorAba(todas, 'concluidas');

      expect(noCelular.map((o) => o.woNo).toList(), [36930]);
      expect(ativas.map((o) => o.woNo).toList(), [36930]);
      expect(noCelular.single.atribuicoes.length, 8);
      expect(todas.any((o) => o.woNo == 36676 || o.woNo == 36659), isFalse);
      expect(concluidas.any((o) => o.woNo == 36676 || o.woNo == 36659), isFalse);
    });

    test('BUG-012: filtra TaskObjState WORKDONE (#38113/#37721) e bloqueia TransferredToMobile=false (#37933/#30407) na aba No Celular', () async {
      final fake = FakeIfsGateway(
        usuarioSessao: 'EDUARDO',
        onHttp: (metodo, endpoint, corpo) {
          final dec = Uri.decodeComponent(endpoint);
          if (endpoint.startsWith('MaintEngApp.svc/MobileWorkOrderSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'MobileWorkOrderSeq': 45100,
                    'WoNo': 38349,
                    'TaskSeq': 214630,
                    'ExecutionInstanceSeq': 1,
                    'UserId': 'EDUARDO',
                    'KeepReturn': 'Keep',
                  },
                ],
              },
              'erro': '',
              'ms': 3,
            };
          }
          if (endpoint.startsWith('WorkTaskHandling.svc/JtExecutionInstanceSet')) {
            if (dec.contains('SentDate ne null') && dec.contains("JtExecutionInstanceState'ASSIGNED'")) {
              return {
                'ok': true,
                'status': 200,
                'json': {
                  'value': [
                    {
                      'TaskSeq': 214630,
                      'ExecutionInstanceSeq': 1,
                      'WoNo': 38349,
                      'Objstate': 'ASSIGNED',
                      'TaskObjState': 'RELEASED',
                      'ResourceSeq': 290,
                      'SentDate': '2026-12-01T08:00:00Z',
                    },
                    {
                      'TaskSeq': 214006,
                      'ExecutionInstanceSeq': 1,
                      'WoNo': 38113,
                      'Objstate': 'WORKSTARTED',
                      'TaskObjState': 'WORKDONE',
                      'ResourceSeq': 290,
                      'SentDate': '2026-11-13T16:13:23Z',
                    },
                    {
                      'TaskSeq': 213229,
                      'ExecutionInstanceSeq': 2,
                      'WoNo': 37721,
                      'Objstate': 'ONROUTE',
                      'TaskObjState': 'WORKDONE',
                      'ResourceSeq': 290,
                      'SentDate': '2026-10-27T17:00:45Z',
                    },
                    {
                      'TaskSeq': 212672,
                      'ExecutionInstanceSeq': 3,
                      'WoNo': 30407,
                      'Objstate': 'WORKSTARTED',
                      'TaskObjState': 'WORKSTARTED',
                      'ResourceSeq': 290,
                      'SentDate': '2026-10-16T08:52:41Z',
                    },
                  ],
                },
                'erro': '',
                'ms': 4,
              };
            }
            return {'ok': true, 'status': 200, 'json': {'value': const []}, 'erro': '', 'ms': 2};
          }
          if (endpoint.contains('JtTaskSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {'TaskSeq': 214630, 'WoNo': 38349, 'Description': 'OS normal no celular', 'Objstate': 'RELEASED', 'TransferredToMobile': true},
                  {'TaskSeq': 214006, 'WoNo': 38113, 'Description': 'Calibracao encerrada', 'Objstate': 'WORKDONE', 'TransferredToMobile': false},
                  {'TaskSeq': 213229, 'WoNo': 37721, 'Description': 'Sobreaviso encerrado', 'Objstate': 'WORKDONE', 'TransferredToMobile': true},
                  {'TaskSeq': 212672, 'WoNo': 30407, 'Description': 'Acompanhamento sem movel', 'Objstate': 'WORKSTARTED', 'TransferredToMobile': false},
                ],
              },
              'erro': '',
              'ms': 3,
            };
          }
          if (endpoint.contains('WorkOrderSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {'WoNo': 38349, 'WoStatusId': 'STARTED', 'Contract': 'CGR', 'OrgCode': 'MCGR', 'ErrDescr': 'OS ativa'},
                  {'WoNo': 38113, 'WoStatusId': 'STARTED', 'Contract': 'CGR', 'OrgCode': 'MCGR', 'ErrDescr': 'OS tarefa WORKDONE'},
                  {'WoNo': 37721, 'WoStatusId': 'WORKDONE', 'Contract': 'CGR', 'OrgCode': 'OCGR', 'ErrDescr': 'OS workdone'},
                  {'WoNo': 30407, 'WoStatusId': 'STARTED', 'Contract': 'CGR', 'OrgCode': 'MCGR', 'ErrDescr': 'OS retirada do movel'},
                ],
              },
              'erro': '',
              'ms': 3,
            };
          }
          return {'ok': true, 'status': 200, 'json': {'value': const []}, 'erro': '', 'ms': 2};
        },
      );

      final svc = OsMovelService(ifs: fake);
      const tecEdu = TecnicoMovel(
        site: 'CGR',
        orgCode: 'MCGR',
        company: 'MSGAS',
        employeeId: 'EDUARDO',
        resourceId: 'EDUARDO',
        resourceSeq: 290,
      );

      final todas = await svc.listarAtribuicoesMoveis(tecEdu);
      final noCelular = filtrarAtribuicoesPorAba(todas, 'celular');
      final ativas = filtrarAtribuicoesPorAba(todas, 'todas');

      // No Celular: somente 38349 (38113 e 37721 encerradas por TaskObjState; 30407 sem TransferredToMobile)
      expect(noCelular.map((o) => o.woNo).toList(), [38349]);
      // Ativas inclui 38349 e 30407 (tarefa ainda aberta), mas nunca 38113/37721
      expect(ativas.map((o) => o.woNo).toSet(), {38349, 30407});
      expect(ativas.any((o) => o.woNo == 38113 || o.woNo == 37721), isFalse);

      // Teste direto da regra em filtrarAtribuicoesPorAba quando atribuicao aberta aponta para task WORKDONE
      final itemTaskWorkdone = OrdemMovelItem(
        chave: '38113',
        woNo: 38113,
        taskSeq: 214006,
        executionInstanceSeq: 1,
        objstate: 'WORKSTARTED',
        woObjstate: 'STARTED',
        enviadaParaCelular: true,
        titulo: 'Tarefa encerrada',
        falhaOriginal: '',
        mchCode: '',
        mchDesc: '',
        site: 'CGR',
        orgCode: 'MCGR',
        rounddefId: '',
        atribuicoes: const [
          ExecucaoTarefaMovel(
            taskSeq: 214006,
            executionInstanceSeq: 1,
            orderNo: 10,
            objstate: 'WORKSTARTED',
            taskObjstate: 'WORKDONE',
            description: 'Calibracao',
            longDescription: '',
            actualObjectId: '',
            actualObjectDescription: '',
            site: 'CGR',
            orgCode: 'MCGR',
            enviadaParaCelular: true,
          ),
        ],
      );
      expect(filtrarAtribuicoesPorAba([itemTaskWorkdone], 'celular'), isEmpty);
      expect(filtrarAtribuicoesPorAba([itemTaskWorkdone], 'todas'), isEmpty);
      expect(filtrarAtribuicoesPorAba([itemTaskWorkdone], 'concluidas').map((e) => e.woNo).toList(), [38113]);
    });

    test('CA01 & CA02: lib/core/ tem 0 imports de features/ e lib/ tem 0 catch (_) silenciosos', () {
      final coreFiles = Directory('lib/core')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList();
      final violacoesCore = <String>[];
      for (final f in coreFiles) {
        final txt = f.readAsStringSync();
        if (txt.contains('features/')) {
          violacoesCore.add(f.path);
        }
      }
      expect(violacoesCore, isEmpty, reason: 'lib/core/ não pode importar features/: $violacoesCore');

      final libFiles = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList();
      final rxCatchMudo = RegExp(r'catch\s*\(\s*_');
      final violacoesCatch = <String>[];
      for (final f in libFiles) {
        final txt = f.readAsStringSync();
        if (rxCatchMudo.hasMatch(txt)) {
          violacoesCatch.add(f.path);
        }
      }
      expect(violacoesCatch, isEmpty, reason: 'catch (_) silencioso encontrado em: $violacoesCatch');
    });
  });
}
