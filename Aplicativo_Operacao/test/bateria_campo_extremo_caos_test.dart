import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_ifs_flutter/app/app_sync_runner.dart';
import 'package:app_ifs_flutter/core/logging/app_logger.dart';
import 'package:app_ifs_flutter/core/network/ifs_error.dart';
import 'package:app_ifs_flutter/core/storage/cofre_dispositivo_service.dart';
import 'package:app_ifs_flutter/core/storage/media_local_store.dart';
import 'package:app_ifs_flutter/core/sync/sync_engine.dart';
import 'package:app_ifs_flutter/core/sync/sync_job.dart';
import 'package:app_ifs_flutter/features/medidas_rds/data/medidas_rds_service.dart';
import 'package:app_ifs_flutter/features/medidas_rds/domain/estacoes_primordiais.dart';
import 'package:app_ifs_flutter/features/medidas_rds/domain/validacao_rds.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_movel_service.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_offline_repository.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_offline_sync_orchestrator.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/formatar_falha_campo.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/os_offline_models.dart';
import 'package:app_ifs_flutter/features/placas/data/placas_service.dart';

import 'helpers/fake_ifs_gateway.dart';

const TecnicoMovel _kTecCampo = TecnicoMovel(
  site: 'CGR',
  orgCode: 'OCGR',
  company: 'MSGAS',
  employeeId: '4120',
  resourceId: 'TECNICO_D\'CAMPO',
  resourceSeq: 77,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    CofreDispositivoService().resetarParaTestes();
    AppLogger.i.limpar();
  });

  group('G1 — Teclado de Campo PT-BR, Milhar, NaN/Infinity, SPC Negativo e Sanidade', () {
    test('normalizarValorMedida trata milhar PT-BR, sinal com espaco e rejeita NaN/Infinity/invalidos', () {
      expect(normalizarValorMedida('12.345,67'), 12345.67);
      expect(normalizarValorMedida('1.234.567,89'), 1234567.89);
      expect(normalizarValorMedida('-12.345,67'), -12345.67);
      expect(normalizarValorMedida('12,345.67'), 12345.67);
      expect(normalizarValorMedida('- 0,850'), -0.85);
      expect(normalizarValorMedida('+ 2,5'), 2.5);
      expect(normalizarValorMedida('0,0'), 0.0);
      expect(normalizarValorMedida('14.25'), 14.25);

      expect(normalizarValorMedida('NaN'), isNull);
      expect(normalizarValorMedida('Infinity'), isNull);
      expect(normalizarValorMedida('-Infinity'), isNull);
      expect(normalizarValorMedida('12,3,4'), isNull);
      expect(normalizarValorMedida('12..5'), isNull);
      expect(normalizarValorMedida('12.34.56,7'), isNull);
      expect(normalizarValorMedida(''), isNull);
      expect(normalizarValorMedida('   '), isNull);
      expect(normalizarValorMedida('abc'), isNull);
    });

    test('avaliarSanidadeMedidaRds valida SPC negativo, virada acumulador, discrepancia 5x e isolamento CV', () {
      const pSpc = ParametroRds(
        codigo: 'PTMAX',
        nome: 'Potencial On',
        unidade: 'V',
        ultimaLeitura: '-0,92',
      );
      expect(avaliarSanidadeMedidaRds(pSpc, '- 0,850'), isNull);

      const pPress = ParametroRds(
        codigo: 'P_ENT',
        nome: 'Pressao Entrada',
        unidade: 'bar',
        ultimaLeitura: '12,0',
      );
      expect(avaliarSanidadeMedidaRds(pPress, '-1,2')?.tipo, 'negativo_incomum');
      expect(avaliarSanidadeMedidaRds(pPress, '65,0')?.tipo, 'discrepancia_5x');

      const pAccum = ParametroRds(
        codigo: 'M_MED',
        nome: 'Indice Medidor',
        unidade: 'm3',
        ultimaLeitura: '12.345,67',
      );
      expect(avaliarSanidadeMedidaRds(pAccum, '12.350,00'), isNull);
      expect(avaliarSanidadeMedidaRds(pAccum, '12.100,00')?.tipo, 'acumulador_menor');

      // Estação dinâmica de Caixa de Válvula com 1 parâmetro real e placeholders RDS antigos contaminados
      const cvContaminada = EstacaoPrimordial(
        id: 'CV-MJA-002',
        nome: 'Caixa Valvula MJA-002',
        tagPadrao: 'MJA-002',
        descPadrao: 'CV MJA-002',
        categoria: 'ifs_dinamica',
        parametros: [
          ParametroRds(codigo: 'CADEA', nome: 'Cadeado ok?', unidade: 'UN', tipo: TipoCampoRds.binario, testPointPadrao: 'INSP', testPntSeq: 101),
          ParametroRds(codigo: 'P_ENT', nome: 'Pressao Entrada', unidade: 'bar', testPointPadrao: 'RDS_PRES'),
          ParametroRds(codigo: 'M_MED', nome: 'Medidor', unidade: 'm3', testPointPadrao: 'RDS_PRES'),
          ParametroRds(codigo: '%NO', nome: 'Nivel Oleo', unidade: '%', testPointPadrao: 'RDS_PRES'),
        ],
      );
      final limpa = sanitizarParametrosEstacaoDinamica(cvContaminada, removerFallbackRds: true);
      expect(limpa.parametros.map((p) => p.codigo).toList(), ['CADEA']);
    });
  });

  group('G2 — Strings Hostis OData, Truncamento UTF-16 Seguro c/ Emojis e Teams', () {
    test('Reconciliacao OS, RDS e Placas escapam apostrofos e caracteres especiais sem quebrar OData', () async {
      final fake = FakeIfsGateway(
        usuarioSessao: _kTecCampo.resourceId,
        onHttp: (metodo, endpoint, corpo) {
          if (endpoint.contains('WorkOrderSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'WoNo': 44001,
                    'ErrDescr': "CAIXA D'ÁGUA #10 & % RUA SANT'ANA",
                    'ReportedBy': "TECNICO_D'CAMPO",
                    'RegDate': '2026-12-02T10:02:00Z',
                  },
                ],
              },
              'erro': '',
            };
          }
          if (endpoint.contains('JtTaskSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {'value': [{'TaskSeq': 9101, 'WoNo': 44001, 'Description': 'OK', 'OrderNo': 10}]},
              'erro': '',
            };
          }
          if (endpoint.contains('JtExecutionInstanceSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {'value': [{'WoNo': 44001, 'TaskSeq': 9101, 'ExecutionInstanceSeq': 1}]},
              'erro': '',
            };
          }
          return {'ok': true, 'status': 200, 'json': {'value': const []}, 'erro': ''};
        },
      );

      final osSvc = OsMovelService(ifs: fake);
      final rec = await osSvc.reconciliarOsPosCrash(
        diretriz: "CAIXA D'ÁGUA #10 & % RUA SANT'ANA",
        tecnico: _kTecCampo,
        mchCode: "PLACA'01",
        referenciaTemporal: DateTime.utc(2026, 12, 2, 10, 0),
      );
      expect(rec?.woNo, 44001);

      final chamadasWo = fake.chamadas.where((c) => c.endpoint.contains('WorkOrderSet')).toList();
      final decodedFilter = Uri.decodeComponent(chamadasWo.first.endpoint);
      expect(decodedFilter.contains("CAIXA D''ÁGUA #10 & % RUA SANT''ANA"), isTrue);
      expect(decodedFilter.contains("PLACA''01"), isTrue);

      final rdsSvc = MedidasRdsService(ifs: fake);
      await rdsSvc.consultarParametrosEstacaoIfs(site: "CGR'1", tag: "EST'99");
      final epRds = Uri.decodeComponent(
        fake.chamadas.firstWhere((c) => c.endpoint.contains('EquipmentObjectParamSet')).endpoint,
      );
      expect(epRds.contains("Contract eq 'CGR''1'"), isTrue);
      expect(epRds.contains("MchCode eq 'EST''99'"), isTrue);

      final placasSvc = PlacasService(ifs: fake);
      await placasSvc.buscarOsDaPlaca("TAG'X");
      final epPlaca = Uri.decodeComponent(
        fake.chamadas.firstWhere((c) => c.endpoint.contains('WorkOrderSet') && c.endpoint.contains("TAG''X")).endpoint,
      );
      expect(epPlaca.contains("MchCode eq 'TAG''X'"), isTrue);
    });

    test('truncarTextoUtf16Seguro e formatarNotaInspecaoPainel nao partem surrogate pair nem quebram UTF-8', () {
      // Emoji 🔧 usa 2 code units UTF-16 (D83D DD27)
      for (final prefixLen in const [1997, 1998, 1999, 2000, 2001]) {
        final texto = '${'A' * prefixLen}🔧🔥fim';
        final truncado = truncarTextoUtf16Seguro(texto, 2000);
        expect(truncado.length, lessThanOrEqualTo(2000));
        expect(() => utf8.encode(truncado), returnsNormally);
        // Garante ausência de high surrogate órfão no fim da string
        if (truncado.isNotEmpty) {
          final last = truncado.codeUnitAt(truncado.length - 1);
          expect(last < 0xD800 || last > 0xDBFF, isTrue, reason: 'prefixLen=$prefixLen deixou high surrogate órfão');
        }
      }

      final nota = formatarNotaInspecaoPainel([
        '${'X' * 1999}⚠️ Vazamento',
      ]);
      expect(nota.length, lessThanOrEqualTo(2000));
      expect(() => utf8.encode(nota), returnsNormally);
    });

    test('removerObservacaoHorariosParaTeams remove bloco com CRLF ou sem acento preservando relato', () {
      const texto = 'TÉCNICO: FULANO\r\n'
          'RELATO DE CAMPO\r\n'
          'Vazamento sanado no cavalete.\r\n\r\n'
          'OBSERVACAO DE HORARIOS\r\n'
          'Saida ajustada manualmente\r\n\r\n'
          'CONCLUSÃO OK';
      final teams = removerObservacaoHorariosParaTeams(texto);
      expect(teams.contains('Vazamento sanado no cavalete.'), isTrue);
      expect(teams.contains('CONCLUSÃO OK'), isTrue);
      expect(teams.contains('OBSERVACAO DE HORARIOS'), isFalse);
      expect(teams.contains('Saida ajustada manualmente'), isFalse);
    });
  });

  group('G3 — Erro Local de Foto/Serializacao Nunca Trava a Fila Como Sem Rede', () {
    test('fotoOs ausente e fotoTarefa 0 bytes viram erroRegra sem impedir rdsAvulso e osMovelConcluir', () async {
      final tmp = await Directory.systemTemp.createTemp('msgas_g3_foto_');
      try {
        final fotoZero = File('${tmp.path}/vazia.jpg');
        await fotoZero.writeAsBytes(const <int>[]);
        final pathInexistente = '${tmp.path}/apagada_pelo_android.jpg';

        final fake = FakeIfsGateway(
          usuarioSessao: _kTecCampo.resourceId,
          onHttp: (metodo, endpoint, corpo) {
            if (metodo == 'GET' && endpoint.contains('EquipmentObjectParamSet')) {
              return {
                'ok': true,
                'status': 200,
                'json': {
                  'value': [
                    {
                      'Contract': 'CGR',
                      'MchCode': 'EST-10',
                      'TestPntSeq': 10,
                      'TestPointId': 'RDS_PRES',
                      'ParameterCode': 'P_ENT',
                    },
                  ],
                },
                'erro': '',
              };
            }
            if (metodo == 'GET' && endpoint.contains('JtTaskSet')) {
              return {
                'ok': true,
                'status': 200,
                'json': {'TaskSeq': 7001, 'WoNo': 39500, 'Objstate': 'RELEASED', '@odata.etag': 'W/"t"'},
                'erro': '',
              };
            }
            if (metodo == 'GET' && endpoint.contains('JtExecutionInstanceSet')) {
              return {
                'ok': true,
                'status': 200,
                'json': {'TaskSeq': 7001, 'ExecutionInstanceSeq': 1, 'Objstate': 'WORKSTARTED', '@odata.etag': 'W/"e"'},
                'erro': '',
              };
            }
            if (metodo == 'GET' && endpoint.contains('ActiveSeparateSet(')) {
              return {
                'ok': true,
                'status': 200,
                'json': {'WoNo': 39500, 'Objstate': 'RELEASED', '@odata.etag': 'W/"w"'},
                'erro': '',
              };
            }
            return {'ok': true, 'status': 200, 'json': {'value': const []}, 'erro': ''};
          },
        );

        final cofre = CofreDispositivoService();
        final osSvc = OsMovelService(ifs: fake);
        final rdsSvc = MedidasRdsService(ifs: fake);
        final runner = AppSyncRunner(osService: osSvc, rdsService: rdsSvc, cofre: cofre);

        final filaDisco = <SyncJob>[
          SyncJob(
            id: 'FOTO_SUMIU',
            idempotencyKey: 'KEY_FOTO_SUMIU',
            tipo: SyncJobTipo.fotoOs,
            chaveAlvo: 'WO_39500',
            descricaoHumana: 'Foto apagada',
            payload: {'woNo': 39500, 'localPath': pathInexistente},
            criadoEmIso: '2026-12-02T09:00:00',
          ),
          SyncJob(
            id: 'FOTO_ZERO',
            idempotencyKey: 'KEY_FOTO_ZERO',
            tipo: SyncJobTipo.fotoTarefa,
            chaveAlvo: 'WO_39500',
            descricaoHumana: 'Foto 0 bytes',
            payload: {'woNo': 39500, 'taskSeq': 7001, 'localPath': fotoZero.path},
            criadoEmIso: '2026-12-02T09:00:10',
          ),
          SyncJob(
            id: 'RDS_OK',
            idempotencyKey: 'KEY_RDS_OK',
            tipo: SyncJobTipo.rdsAvulso,
            chaveAlvo: 'RDS_EST10',
            descricaoHumana: 'Medida RDS valida',
            payload: {
              'lancamento': const LancamentoRdsOffline(
                id: 'RDS_LOCAL_OK',
                estacaoId: 'EST-10',
                estacaoNome: 'EST-10',
                tagPadrao: 'EST-10',
                site: 'CGR',
                dataHoraIso: '2026-12-02T09:05:00',
                criadoEmIso: '2026-12-02T09:05:00',
                valores: {'P_ENT': ValorParametroRds(codigo: 'P_ENT', valor: '12.5')},
                parametrosSnapshot: [
                  ParametroRds(codigo: 'P_ENT', nome: 'Pressao', unidade: 'bar', testPntSeq: 10),
                ],
              ).toJson(),
            },
            criadoEmIso: '2026-12-02T09:01:00',
          ),
          SyncJob(
            id: 'OS_CONCLUIR_OK',
            idempotencyKey: 'KEY_CONCLUIR_OK',
            tipo: SyncJobTipo.osMovelConcluir,
            chaveAlvo: 'WO_39500',
            descricaoHumana: 'Concluir OS 39500',
            payload: {
              'item': OrdemMovelItem(
                chave: '39500_7001_1',
                woNo: 39500,
                taskSeq: 7001,
                executionInstanceSeq: 1,
                objstate: 'ASSIGNED',
                woObjstate: 'RELEASED',
                enviadaParaCelular: true,
                titulo: 'OS Valida',
                falhaOriginal: 'Inspecao',
                mchCode: 'EST-10',
                mchDesc: 'Estacao 10',
                site: 'CGR',
                orgCode: 'OCGR',
              ).toJson(),
              'textoErrDescrLo': 'Concluida normal',
              'is0800': false,
              'isAcomp': false,
            },
            criadoEmIso: '2026-12-02T09:02:00',
          ),
        ];

        late SyncEngine engine;
        engine = SyncEngine(
          carregarJobs: () async => List<SyncJob>.from(filaDisco),
          salvarJobs: (l) async {
            filaDisco
              ..clear()
              ..addAll(l);
          },
          executarJob: (j) => runner.executar(j, engine),
        );

        final res = await engine.sincronizarPendentes();
        expect(res.interrompidoPorRede, isFalse);
        expect(res.interrompidoPorSessao, isFalse);
        expect(res.okCount, 2, reason: 'rdsAvulso + osMovelConcluir devem subir mesmo com fotos corrompidas');
        expect(res.erroCount, 2);

        final restantes = {for (final j in filaDisco) j.id: j};
        expect(restantes.keys, containsAll(['FOTO_SUMIU', 'FOTO_ZERO']));
        expect(restantes['FOTO_SUMIU']!.status, SyncJobStatus.erroRegra);
        expect(restantes['FOTO_ZERO']!.status, SyncJobStatus.erroRegra);
        expect(restantes.containsKey('RDS_OK'), isFalse);
        expect(restantes.containsKey('OS_CONCLUIR_OK'), isFalse);

        // Classificação direta também nunca trata FileSystemException / TypeError / FormatException como offline
        expect(classificarErroIfs(status: 0, erro: "FileSystemException: Cannot open file").kind, IfsErrorKind.businessRule400);
        expect(classificarErroIfs(status: 0, erro: "PathNotFoundException: No such file").kind, IfsErrorKind.businessRule400);
        expect(classificarErroIfs(status: 0, erro: "FormatException: Unexpected character").kind, IfsErrorKind.businessRule400);
        expect(classificarErroIfs(status: 0, erro: "type 'String' is not a subtype (TypeError)").kind, IfsErrorKind.businessRule400);
      } finally {
        if (tmp.existsSync()) tmp.deleteSync(recursive: true);
      }
    });
  });

  group('G4 — Luva Molhada, Corrida no Repositorio Offline e Tormenta 4G (300 Eventos)', () {
    test('5 toques simultaneos no Sincronizar OS Offline criam apenas 1 OS e repo preserva 50 corridas', () async {
      var postsCriarOs = 0;
      final fake = FakeIfsGateway(
        usuarioSessao: _kTecCampo.resourceId,
        onHttp: (metodo, endpoint, corpo) {
          if (metodo == 'POST' && endpoint.endsWith('NewWorkSet')) {
            return {
              'ok': true,
              'status': 201,
              'json': {'Objkey': 'OBJ_LUVA_1', '@odata.etag': 'W/"nw1"'},
              'erro': '',
            };
          }
          if (metodo == 'POST' && endpoint.contains('NewWorkVirtual_CreateNewWork')) {
            postsCriarOs++;
            return {
              'ok': true,
              'status': 200,
              'json': {'WoNo': 42010, 'TaskSeq': 9201, 'ExecutionInstanceSeq': 1},
              'erro': '',
            };
          }
          if (metodo == 'GET' && endpoint.contains('JtTaskSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {'value': [{'TaskSeq': 9201, 'WoNo': 42010, 'Description': 'OK', 'OrderNo': 10}]},
              'erro': '',
            };
          }
          if (metodo == 'GET' && endpoint.contains('ActiveSeparateSet(')) {
            return {
              'ok': true,
              'status': 200,
              'json': {'WoNo': 42010, 'Objstate': 'RELEASED', '@odata.etag': 'W/"w"'},
              'erro': '',
            };
          }
          return {'ok': true, 'status': 200, 'json': {'value': const []}, 'erro': ''};
        },
      );

      final cofre = CofreDispositivoService();
      final repo = OsOfflineRepository(cofre: cofre);
      final osSvc = OsMovelService(ifs: fake);
      final rdsSvc = MedidasRdsService(ifs: fake);
      final orch = OsOfflineSyncOrchestrator(osService: osSvc, repo: repo, rdsService: rdsSvc, cofre: cofre);

      const reg = OsOfflineRegistro(
        localId: 'OFF-LUVA-1',
        criadoEmIso: '2026-12-02T08:00:00',
        atualizadoEmIso: '2026-12-02T08:01:00',
        modoAbertura: ModoAberturaOs.chamado0800,
        diretriz: 'Clique repetido luva',
        workTypeId: 'EMERG',
        orgCode: 'OCGR',
        site: 'CGR',
        tecnico: _kTecCampo,
        tarefas: [TarefaOfflineLocal(localId: 'TAR_1', orderNo: 10, description: 'Inspecao')],
      );
      await repo.salvarOuAtualizar(reg);

      final resultados = await Future.wait(
        List.generate(5, (_) => orch.sincronizarUma(reg, tecnicoOnline: _kTecCampo)),
      );
      expect(resultados.every((r) => r.sincronizada && r.remoteWoNo == 42010), isTrue);
      expect(postsCriarOs, 1, reason: 'Single-flight deve impedir 5 criacoes simultaneas');

      // Corrida paralela de escrita no OsOfflineRepository (50 salvamentos simultâneos)
      await Future.wait(
        List.generate(
          50,
          (i) => repo.salvarOuAtualizar(
            reg.copyWith(
              diretriz: 'Corrida #$i',
            ).letCopyWithLocalId('OFF-PAR-$i'),
          ),
        ),
      );
      final todas = await repo.listar();
      expect(todas.length, 50);
    });

    test('Tormenta 4G deterministica (300 eventos): alterna offline/502/401 HTML/dependencia/sucessor sem perda', () async {
      final rng = Random(20261202);
      var discoJson = '[]';
      Future<List<SyncJob>> carregar() async => (jsonDecode(discoJson) as List)
          .map((e) => SyncJob.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      Future<void> salvar(List<SyncJob> jobs) async {
        discoJson = jsonEncode(jobs.map((j) => j.toJson()).toList());
      }

      final concluidosOk = <String>[];
      var modoTormenta = true;
      var woGerada = 45000;
      final woPorLocal = <String, int>{};

      late SyncEngine engine;
      engine = SyncEngine(
        carregarJobs: carregar,
        salvarJobs: salvar,
        executarJob: (job) async {
          if (modoTormenta) {
            final sorte = rng.nextInt(10);
            if (sorte < 2) {
              throw const IfsError(kind: IfsErrorKind.offline, status: 0, message: 'Tunel sem sinal');
            }
            if (sorte == 2) {
              throw const IfsError(kind: IfsErrorKind.server5xx, status: 502, message: 'Bad Gateway');
            }
            if (sorte == 3) {
              throw classificarErroIfs(
                status: 200,
                contentType: 'text/html; charset=utf-8',
                erro: 'Redirecionado para login OIDC',
              );
            }
          }
          if (job.tipo == SyncJobTipo.criarOs) {
            final wo = woPorLocal.putIfAbsent(job.chaveAlvo, () => ++woGerada);
            await engine.atualizarJobsDependentes(
              chaveAlvoOrigem: job.chaveAlvo,
              novaChaveAlvo: 'WO_$wo',
              transformarPayload: (dep) => {...dep.payload, 'woNo': wo},
            );
            concluidosOk.add('${job.id}:$wo');
            return;
          }
          if (job.tipo == SyncJobTipo.fotoOs) {
            final wo = int.tryParse('${job.payload['woNo'] ?? 0}') ?? 0;
            if (wo <= 0) {
              throw const IfsError(
                kind: IfsErrorKind.aguardandoDependencia,
                status: 0,
                message: 'Aguardando WoNo',
              );
            }
            concluidosOk.add('${job.id}:$wo');
            return;
          }
          concluidosOk.add(job.id);
        },
      );

      final chavesEsperadas = <String>{};
      for (var i = 0; i < 30; i++) {
        final offAlvo = 'OFF_STORM_$i';
        await engine.enfileirar(SyncJob(
          id: 'OS_$i',
          idempotencyKey: 'K_OS_$i',
          tipo: SyncJobTipo.criarOs,
          chaveAlvo: offAlvo,
          descricaoHumana: 'OS $i',
          payload: const {},
          criadoEmIso: '2026-12-02T07:${i.toString().padLeft(2, '0')}:00',
        ));
        chavesEsperadas.add('K_OS_$i');

        await engine.enfileirar(SyncJob(
          id: 'FT_$i',
          idempotencyKey: 'K_FT_$i',
          tipo: SyncJobTipo.fotoOs,
          chaveAlvo: offAlvo,
          descricaoHumana: 'Foto $i',
          payload: const {'woNo': 0},
          criadoEmIso: '2026-12-02T07:${i.toString().padLeft(2, '0')}:01',
        ));
        chavesEsperadas.add('K_FT_$i');
      }

      // 300 eventos de caos alternando crash/reinício, enfileiramento e syncs parciais
      for (var passo = 0; passo < 300; passo++) {
        final acao = rng.nextInt(4);
        if (acao == 0) {
          await engine.sincronizarPendentes();
        } else if (acao == 1) {
          final idx = rng.nextInt(20);
          await engine.enfileirar(SyncJob(
            id: 'RDS_$idx',
            idempotencyKey: 'K_RDS_$idx',
            tipo: SyncJobTipo.rdsAvulso,
            chaveAlvo: 'RDS_$idx',
            descricaoHumana: 'RDS $idx (rev $passo)',
            payload: {'rev': passo},
            criadoEmIso: '2026-12-02T08:00:${(passo % 60).toString().padLeft(2, '0')}',
          ));
          chavesEsperadas.add('K_RDS_$idx');
        } else if (acao == 2) {
          // Simula reboot recuperando fila do disco sem perder nada
          final cur = await carregar();
          if (cur.isNotEmpty) {
            final idxCrash = rng.nextInt(cur.length);
            cur[idxCrash] = cur[idxCrash].copyWith(status: SyncJobStatus.emExecucao);
            await salvar(cur);
          }
          await SyncEngine(
            carregarJobs: carregar,
            salvarJobs: salvar,
            executarJob: (j) => engine.executarJob(j),
          ).inicializar();
        } else {
          await engine.enfileirar(SyncJob(
            id: 'NOTA_$passo',
            idempotencyKey: 'K_NOTA_${passo % 25}',
            tipo: SyncJobTipo.notaInspecaoTarefa,
            chaveAlvo: 'WO_NOTA_${passo % 5}',
            descricaoHumana: 'Nota $passo',
            payload: {'nota': 'N$passo'},
            criadoEmIso: '2026-12-02T09:00:${(passo % 60).toString().padLeft(2, '0')}',
          ));
          chavesEsperadas.add('K_NOTA_${passo % 25}');
        }
      }

      // Rede estabiliza: drena 100% da fila
      modoTormenta = false;
      for (var d = 0; d < 10; d++) {
        await engine.sincronizarPendentes();
        if ((await carregar()).isEmpty) break;
      }

      expect(await carregar(), isEmpty, reason: 'Apos 4G estabilizar, toda a outbox deve zerar sem perdas');
      for (var i = 0; i < 30; i++) {
        final wo = woPorLocal['OFF_STORM_$i']!;
        expect(concluidosOk.where((e) => e == 'OS_$i:$wo').length, 1, reason: 'OS_$i nao pode duplicar');
        expect(concluidosOk.contains('FT_$i:$wo'), isTrue, reason: 'FT_$i deve subir vinculada ao WoNo $wo');
      }
      expect(chavesEsperadas.length, greaterThanOrEqualTo(60));
    });
  });

  group('G5 — Queda de Bateria em Cada Uma das 7 Etapas do OsOfflineSyncOrchestrator', () {
    Future<void> rodarQuedaNaEtapa(int etapaAlvo) async {
      final tmp = await Directory.systemTemp.createTemp('msgas_g5_etapa${etapaAlvo}_');
      try {
        final f1 = File('${tmp.path}/foto1.jpg');
        final f2 = File('${tmp.path}/foto2.jpg');
        await f1.writeAsBytes(Uint8List.fromList([1, 2, 3, 4]));
        await f2.writeAsBytes(Uint8List.fromList([9, 8, 7, 6]));

        var falhaAtiva = true;
        var postCriarOs = 0;
        var postTarefaExtra = 0;
        var uploadsBin = 0;
        var patchErrDescrLo = 0;
        var patchNotaInspecao = 0;
        var postNewMeas = 0;
        var acaoConcluir = 0;
        var osCriadaNoServer = false;
        var rdsGravadaNoServer = false;
        var itemId = 200;

        final fake = FakeIfsGateway(
          usuarioSessao: _kTecCampo.resourceId,
          onHttp: (metodo, endpoint, corpo) {
            // Etapa 1 — Reconciliação ou criação OS
            if (metodo == 'GET' && endpoint.contains('WorkOrderSet')) {
              return {
                'ok': true,
                'status': 200,
                'json': {
                  'value': osCriadaNoServer
                      ? [
                          {
                            'WoNo': 43001,
                            'ErrDescr': '0800 - VAZAMENTO ETA $etapaAlvo',
                            'MchCode': 'ERP-07',
                            'ReportedBy': _kTecCampo.resourceId,
                            'RegDate': '2026-12-02T10:00:00Z',
                          }
                        ]
                      : const [],
                },
                'erro': '',
              };
            }
            if (metodo == 'POST' && endpoint.endsWith('NewWorkSet')) {
              return {
                'ok': true,
                'status': 201,
                'json': {'Objkey': 'OBJ_ETA_$etapaAlvo', '@odata.etag': 'W/"nw$etapaAlvo"'},
                'erro': '',
              };
            }
            if (metodo == 'POST' && (endpoint.contains('NewWorkVirtual_CreateNewWork') || endpoint.endsWith('ActiveSeparateSet'))) {
              if (etapaAlvo == 1 && falhaAtiva) {
                // Caso mais hostil: IFS10 recebeu e criou a OS #43001, mas resposta caiu no 4G!
                osCriadaNoServer = true;
                postCriarOs++;
                return {'ok': false, 'status': 0, 'erro': 'SocketException: Timeout pos-POST etapa 1'};
              }
              osCriadaNoServer = true;
              postCriarOs++;
              return {
                'ok': true,
                'status': 201,
                'json': {'WoNo': 43001, 'TaskSeq': 9301, 'ExecutionInstanceSeq': 1},
                'erro': '',
              };
            }
            // Etapa 2 — Tarefa extra
            if (metodo == 'POST' && (endpoint.contains('NewTask') || endpoint.contains('CreateWorkTask') || (endpoint.contains('JtTaskSet') && !endpoint.contains('JtTaskSet(')))) {
              if (etapaAlvo == 2 && falhaAtiva) {
                return {'ok': false, 'status': 503, 'erro': 'HTTP 503 etapa 2'};
              }
              postTarefaExtra++;
              return {'ok': true, 'status': 201, 'json': {'WoNo': 43001, 'TaskSeq': 9302, 'Objstate': 'RELEASED'}, 'erro': ''};
            }
            if (metodo == 'GET' && endpoint.contains('JtTaskSet')) {
              if (endpoint.contains('TaskSeq=')) {
                return {
                  'ok': true,
                  'status': 200,
                  'json': {'TaskSeq': 9301, 'WoNo': 43001, 'Objstate': 'WORKSTARTED', '@odata.etag': 'W/"t"'},
                  'erro': '',
                };
              }
              return {
                'ok': true,
                'status': 200,
                'json': {'value': [{'TaskSeq': 9301, 'WoNo': 43001, 'Description': 'T1', 'Objstate': 'RELEASED', 'OrderNo': 10}]},
                'erro': '',
              };
            }
            // Etapa 3 — CreateMedia
            if (metodo == 'POST' && (endpoint.contains('CreateAndConnectMedia') || endpoint.contains('AssistantCreateAndConnectMedia'))) {
              itemId++;
              return {'ok': true, 'status': 200, 'json': {'ItemId': itemId}, 'erro': ''};
            }
            if (metodo == 'GET' && endpoint.contains('MediaItemSet(')) {
              return {'ok': true, 'status': 200, 'json': {'ItemId': itemId, '@odata.etag': 'W/"m"'}, 'erro': ''};
            }
            // Etapa 4 — PATCH ErrDescrLo & Nota Inspeção
            if (metodo == 'PATCH' && endpoint.contains('ActiveSeparateSet(')) {
              if (etapaAlvo == 4 && falhaAtiva) {
                return {'ok': false, 'status': 500, 'erro': 'HTTP 500 etapa 4'};
              }
              patchErrDescrLo++;
              return {'ok': true, 'status': 204, 'json': <String, dynamic>{}, 'erro': ''};
            }
            if (metodo == 'PATCH' && endpoint.contains('JtTaskSet(') && corpo is Map && corpo.containsKey('InspectionNote')) {
              patchNotaInspecao++;
              return {'ok': true, 'status': 204, 'json': <String, dynamic>{}, 'erro': ''};
            }
            // Etapa 5 — RDS
            if (metodo == 'GET' && endpoint.contains('EquipmentObjectParamSet')) {
              return {
                'ok': true,
                'status': 200,
                'json': {'value': [{'Contract': 'CGR', 'MchCode': 'ERP-07', 'TestPntSeq': 701, 'TestPointId': 'RDS_PRES', 'ParameterCode': 'P_ENT'}]},
                'erro': '',
              };
            }
            if (metodo == 'GET' && (endpoint.contains('EquipmentObjectMeasSet') || endpoint.contains('MeasurementHistorySet'))) {
              return {
                'ok': true,
                'status': 200,
                'json': {
                  'value': rdsGravadaNoServer
                      ? [
                          {'ParameterCode': 'P_ENT', 'RecordedValue': 11.5, 'RegDate': '2026-12-02T10:12:00Z'}
                        ]
                      : const [],
                },
                'erro': '',
              };
            }
            if (metodo == 'POST' && endpoint.contains('NewMeasurement')) {
              postNewMeas++;
              if (etapaAlvo == 5 && falhaAtiva) {
                rdsGravadaNoServer = true;
                return {'ok': false, 'status': 0, 'erro': 'SocketException: Queda pos-NewMeasurement'};
              }
              rdsGravadaNoServer = true;
              return {'ok': true, 'status': 201, 'json': <String, dynamic>{}, 'erro': ''};
            }
            // Etapa 6 — Atribuições e conclusão
            if (metodo == 'GET' && (endpoint.contains('MobileWorkOrderSet') || endpoint.contains('JtExecutionInstanceSet') || endpoint.contains('AssignmentsSet'))) {
              return {
                'ok': true,
                'status': 200,
                'json': {
                  'value': [{'WoNo': 43001, 'TaskSeq': 9301, 'ExecutionInstanceSeq': 1, 'Objstate': 'ASSIGNED'}],
                  'TaskSeq': 9301,
                  'ExecutionInstanceSeq': 1,
                  'Objstate': 'ASSIGNED',
                  '@odata.etag': 'W/"e"',
                },
                'erro': '',
              };
            }
            if (metodo == 'GET' && endpoint.contains('ActiveSeparateSet(')) {
              return {'ok': true, 'status': 200, 'json': {'WoNo': 43001, 'Objstate': 'RELEASED', '@odata.etag': 'W/"w"'}, 'erro': ''};
            }
            if (metodo == 'POST' && (endpoint.contains('Complete') || endpoint.contains('JtTaskWorkDone') || endpoint.contains('WorkDone'))) {
              if (etapaAlvo == 6 && falhaAtiva) {
                return {'ok': false, 'status': 502, 'erro': 'Bad Gateway etapa 6'};
              }
              acaoConcluir++;
              return {'ok': true, 'status': 204, 'json': <String, dynamic>{}, 'erro': ''};
            }
            return {'ok': true, 'status': 200, 'json': {'value': const []}, 'erro': ''};
          },
          onBinario: (endpoint, bytes, metodo) {
            if (etapaAlvo == 3 && falhaAtiva && bytes.isNotEmpty && bytes[0] == 9) {
              return {'ok': false, 'status': 0, 'erro': 'SocketException: Queda upload foto 2'};
            }
            uploadsBin++;
            return {'ok': true, 'status': 204, 'erro': ''};
          },
        );

        SharedPreferences.setMockInitialValues({});
        CofreDispositivoService().resetarParaTestes();
        final cofre = CofreDispositivoService();
        final repo = OsOfflineRepository(cofre: cofre);
        final osSvc = OsMovelService(ifs: fake);
        final rdsSvc = MedidasRdsService(ifs: fake);
        final orch = OsOfflineSyncOrchestrator(osService: osSvc, repo: repo, rdsService: rdsSvc, cofre: cofre);

        final reg = OsOfflineRegistro(
          localId: 'OFF-ETAPA-$etapaAlvo',
          criadoEmIso: '2026-12-02T10:00:00',
          atualizadoEmIso: '2026-12-02T10:15:00',
          modoAbertura: ModoAberturaOs.chamado0800,
          diretriz: 'Vazamento ETA $etapaAlvo',
          workTypeId: 'EMERG',
          orgCode: 'OCGR',
          site: 'CGR',
          mchCode: 'ERP-07',
          tecnico: _kTecCampo,
          dados0800: const {'data': '2026-12-02', 'horaChamada': '09:50'},
          pontos: const {'saida': '09:55', 'chegada': '10:05', 'inicioBo': '10:06', 'fim': '10:25'},
          relatoCampo: 'Atendimento OK',
          tarefas: const [
            TarefaOfflineLocal(localId: 'TAR_1', orderNo: 10, description: 'T1', falhasPainel: ['Vazamento ETA']),
            TarefaOfflineLocal(localId: 'TAR_2', orderNo: 20, description: 'T2'),
          ],
          fotos: [
            FotoLocalPendente(
              idLocal: 'F1',
              destino: 'os',
              localPath: f1.path,
              nomeArquivo: 'f1.jpg',
              shaHash: MediaLocalStore.calcularAssinaturaBytes([1, 2, 3, 4]),
              criadoEmIso: '2026-12-02T10:07:00',
            ),
            FotoLocalPendente(
              idLocal: 'F2',
              destino: 'tarefa',
              tarefaLocalId: 'TAR_2',
              localPath: f2.path,
              nomeArquivo: 'f2.jpg',
              shaHash: MediaLocalStore.calcularAssinaturaBytes([9, 8, 7, 6]),
              criadoEmIso: '2026-12-02T10:08:00',
            ),
          ],
          medidaVinculada: const LancamentoRdsOffline(
            id: 'RDS_ETAPA',
            estacaoId: 'ERP-07',
            estacaoNome: 'ERP-07',
            tagPadrao: 'ERP-07',
            site: 'CGR',
            dataHoraIso: '2026-12-02T10:12:00',
            criadoEmIso: '2026-12-02T10:12:00',
            valores: {'P_ENT': ValorParametroRds(codigo: 'P_ENT', valor: '11.5')},
            parametrosSnapshot: [ParametroRds(codigo: 'P_ENT', nome: 'Pressao', unidade: 'bar', testPntSeq: 701)],
          ),
          finalizadaOffline: true,
        );
        await repo.salvarOuAtualizar(reg);

        final res1 = await orch.sincronizarUma(reg, tecnicoOnline: _kTecCampo);
        expect(res1.sincronizada, isFalse, reason: 'Etapa $etapaAlvo deveria falhar na 1a tentativa');

        final salvoParcial = (await repo.listar()).single;
        falhaAtiva = false;
        final res2 = await orch.sincronizarUma(salvoParcial, tecnicoOnline: _kTecCampo);

        expect(res2.sincronizada, isTrue, reason: 'Etapa $etapaAlvo deve concluir na retomada: ${res2.mensagem}');
        expect(res2.remoteWoNo, 43001);
        expect(postCriarOs, 1, reason: 'Etapa $etapaAlvo nao pode duplicar OS');
        expect(postTarefaExtra, 1, reason: 'Etapa $etapaAlvo nao pode duplicar tarefa extra');
        expect(uploadsBin, 2, reason: 'Etapa $etapaAlvo deve enviar exatamente as 2 fotos');
        expect(patchErrDescrLo, greaterThanOrEqualTo(1));
        expect(patchNotaInspecao, 1, reason: 'Etapa $etapaAlvo nao pode duplicar InspectionNote');
        expect(postNewMeas, 1, reason: 'Etapa $etapaAlvo nao pode duplicar NewMeasurement RDS');
        expect(acaoConcluir, greaterThanOrEqualTo(1));
        expect(await repo.listar(), isEmpty, reason: 'Etapa 7 deve limpar fila local');
      } finally {
        if (tmp.existsSync()) tmp.deleteSync(recursive: true);
      }
    }

    test('Queda e retomada nas etapas 1, 2, 3, 4, 5 e 6 concluem etapa 7 com zero duplicidade', () async {
      for (final etapa in const [1, 2, 3, 4, 5, 6]) {
        await rodarQuedaNaEtapa(etapa);
      }
    });
  });

  group('G6 — Fuzzing Deterministico (500 Mutacoes JSON) e Isolamento de Item Corrompido', () {
    test('500 payloads com tipos trocados nao causam TypeError em modelos, mesclarCofres, Repo e Runner', () async {
      final rng = Random(42);
      dynamic valorHostil() {
        switch (rng.nextInt(8)) {
          case 0:
            return null;
          case 1:
            return 'texto_errado';
          case 2:
            return 12345;
          case 3:
            return true;
          case 4:
            return const ['a', 2, null, {'k': 'v'}];
          case 5:
            return const {'nested': 99, 'flag': 'true', 'list': 'nao_lista'};
          case 6:
            return -999.5;
          default:
            return const <dynamic>[];
        }
      }

      const chavesSuspeitas = [
        'id',
        'idempotencyKey',
        'tipo',
        'chaveAlvo',
        'descricaoHumana',
        'payload',
        'criadoEmIso',
        'atualizadoEmIso',
        'tentativas',
        'status',
        'sucessor',
        'localId',
        'modoAbertura',
        'tecnico',
        'dados0800',
        'dadosAcomp',
        'pontos',
        'pontosNaoTem',
        'pontosBatidos',
        'pontosEditadosManual',
        'tarefas',
        'fotos',
        'medidaVinculada',
        'checkpoint',
        'falhasPainel',
        'atribuicoes',
        'ordens',
        'valores',
        'parametrosSnapshot',
        'enviadosCodigos',
        'escalaFonte',
        'placasRaio',
        'historico',
        'osRascunhos',
        'osCriadasApp',
        'osOrdem',
        'ordemTarefasRota',
        'rdsLancamentos',
        'rdsRascunhoColeta',
        'rdsCatalogoIfs',
        'placasFilaOffline',
        'placasLixeira',
        'preferencias',
        'woNo',
        'taskSeq',
        'execSeq',
        'item',
        'lancamento',
        'tarefasDescricao',
      ];

      final runner = AppSyncRunner(
        osService: OsMovelService(ifs: FakeIfsGateway()),
        rdsService: MedidasRdsService(ifs: FakeIfsGateway()),
        cofre: CofreDispositivoService(),
      );
      final engineVazia = SyncEngine(
        carregarJobs: () async => const [],
        salvarJobs: (_) async {},
        executarJob: (_) async {},
      );

      for (var i = 0; i < 500; i++) {
        final j = <String, dynamic>{};
        for (var k = 0; k < 12; k++) {
          final chave = chavesSuspeitas[rng.nextInt(chavesSuspeitas.length)];
          j[chave] = valorHostil();
        }

        expect(() => SyncJob.fromJson(j), returnsNormally);
        expect(() => OsOfflineRegistro.fromJson(j), returnsNormally);
        expect(() => TarefaOfflineLocal.fromJson(j), returnsNormally);
        expect(() => FotoLocalPendente.fromJson(j), returnsNormally);
        expect(() => OsSyncCheckpoint.fromJson(j), returnsNormally);
        expect(() => OsFilaSnapshot.fromJson(j), returnsNormally);
        expect(() => OrdemMovelItem.fromJson(j), returnsNormally);
        expect(() => LancamentoRdsOffline.fromJson(j), returnsNormally);
        expect(() => PreferenciasApp.fromJson(j), returnsNormally);
        expect(() => mesclarCofres(j, j), returnsNormally);

        if (i < 50) {
          final jobHostil = SyncJob(
            id: 'FUZZ_$i',
            idempotencyKey: 'KF_$i',
            tipo: SyncJobTipo.values[i % SyncJobTipo.values.length],
            chaveAlvo: 'WO_0',
            descricaoHumana: 'Fuzz $i',
            payload: j,
            criadoEmIso: '2026-12-02T10:00:00',
          );
          // Não pode lançar TypeError/CastError mesmo com payload hostil
          try {
            await runner.executar(jobHostil, engineVazia);
          } on TypeError catch (e) {
            fail('TypeError nao tratado no AppSyncRunner (iteracao $i): $e');
          } on Object catch (e) {
            // Exceções de domínio/regra/arquivo são esperadas no fuzz; apenas TypeError é proibido.
            expect(e, isNotNull);
          }
        }
      }

      // Um item corrompido gravado direto no cofre não pode derrubar OsOfflineRepository.listar()
      final cofre = CofreDispositivoService();
      await cofre.salvarOsOfflineBrutas([
        {'localId': 'OFF-CORROMPIDA', 'tarefas': 'nao_sou_lista', 'checkpoint': 123},
        const OsOfflineRegistro(
          localId: 'OFF-BOA',
          criadoEmIso: '2026-12-02T11:00:00',
          atualizadoEmIso: '2026-12-02T11:00:00',
          modoAbertura: ModoAberturaOs.chamado0800,
          diretriz: 'Valida',
          workTypeId: 'EMERG',
          orgCode: 'OCGR',
          site: 'CGR',
          tecnico: _kTecCampo,
        ).toJson(),
      ]);
      final lista = await OsOfflineRepository(cofre: cofre).listar();
      expect(lista.any((r) => r.localId == 'OFF-BOA'), isTrue);
    });
  });
}

extension on OsOfflineRegistro {
  OsOfflineRegistro letCopyWithLocalId(String novoId) => OsOfflineRegistro(
        localId: novoId,
        criadoEmIso: criadoEmIso,
        atualizadoEmIso: atualizadoEmIso,
        modoAbertura: modoAbertura,
        diretriz: diretriz,
        workTypeId: workTypeId,
        orgCode: orgCode,
        site: site,
        mchCode: mchCode,
        obsInicial: obsInicial,
        situacaoAcomp: situacaoAcomp,
        priorityId: priorityId,
        enviarParaMeuCelular: enviarParaMeuCelular,
        tecnico: tecnico,
        dados0800: dados0800,
        dadosAcomp: dadosAcomp,
        pontos: pontos,
        pontosNaoTem: pontosNaoTem,
        pontosBatidos: pontosBatidos,
        pontosEditadosManual: pontosEditadosManual,
        relatoCampo: relatoCampo,
        semRelato: semRelato,
        tarefas: tarefas,
        fotos: fotos,
        medidaVinculada: medidaVinculada,
        finalizadaOffline: finalizadaOffline,
        statusSync: statusSync,
        checkpoint: checkpoint,
      );
}
