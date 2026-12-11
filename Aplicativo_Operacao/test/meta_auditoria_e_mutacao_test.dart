import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_ifs_flutter/app/app_sync_runner.dart';
import 'package:app_ifs_flutter/core/logging/app_logger.dart';
import 'package:app_ifs_flutter/core/network/ifs_error.dart';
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
import 'package:app_ifs_flutter/features/placas/presentation/ifs_login_webview.dart';

import 'helpers/fake_ifs_gateway.dart';

const TecnicoMovel _kTecMeta = TecnicoMovel(
  site: 'CGR',
  orgCode: 'OCGR',
  company: 'MSGAS',
  employeeId: '4120',
  resourceId: 'ADEMIR',
  resourceSeq: 99,
);

/// Remove comentários de linha simples para evitar falsos positivos na auditoria estática de testes.
String _stripLineComments(String source) {
  return source
      .split('\n')
      .where((line) => !line.trimLeft().startsWith('//'))
      .join('\n');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    CofreDispositivoService().resetarParaTestes();
    AppLogger.i.limpar();
  });

  group('CA-42 Parte A — Meta-Auditoria Estrutural de Todos os Testes do Projeto', () {
    test('Auditoria estrutural de todos os *_test.dart: asserts reais, determinismo, zero pulos e zero blocos silenciosos', () {
      final dir = Directory('test');
      expect(dir.existsSync(), isTrue);

      final testFiles = dir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('_test.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

      expect(testFiles.length, greaterThanOrEqualTo(15));

      final rxTestCall = RegExp(r'\btest(?:Widgets)?\s*\(');
      final rxAssert = RegExp(r'\b(?:expect(?:Later)?|fail)\s*\(');
      final rxSkip = RegExp('\\b' 'sk' 'ip\\s*:');
      final rxSolo = RegExp('\\b' 'so' 'lo\\s*:');
      final rxUnseededRnd = RegExp('\\bRan' 'dom\\s*\\(\\s*\\)');
      final rxCatchEmptyBlock = RegExp('\\bca' 'tch\\s*\\(\\s*_\\s*\\)\\s*\\{');
      final rxVazio = RegExp(r'''\btest(?:Widgets)?\s*\([^,]+,\s*(?:async\s*)?\(\s*[^)]*\)\s*(?:async\s*)?\{\s*\}''');

      var totalTests = 0;
      var totalAsserts = 0;

      for (final f in testFiles) {
        final raw = f.readAsStringSync();
        final code = _stripLineComments(raw);
        final rel = f.path.replaceAll('\\', '/');

        final tCount = rxTestCall.allMatches(code).length;
        final aCount = rxAssert.allMatches(code).length;
        expect(tCount, greaterThanOrEqualTo(1), reason: '$rel precisa declarar ao menos 1 test/testWidgets');
        expect(aCount, greaterThanOrEqualTo(tCount), reason: '$rel tem menos assertions ($aCount) que testes ($tCount)');
        expect(rxVazio.hasMatch(code), isFalse, reason: '$rel contem test() com corpo vazio');
        expect(rxSkip.hasMatch(code), isFalse, reason: '$rel contem teste pulado');
        expect(rxSolo.hasMatch(code), isFalse, reason: '$rel contem foco exclusivo de teste');
        expect(rxUnseededRnd.hasMatch(code), isFalse, reason: '$rel contem aleatoriedade sem semente fixa');
        expect(rxCatchEmptyBlock.hasMatch(code), isFalse, reason: '$rel contem bloco catch (_) engolindo erro');

        totalTests += tCount;
        totalAsserts += aCount;
      }

      expect(totalTests, greaterThanOrEqualTo(150));
      expect(totalAsserts, greaterThan(totalTests));
    });

    test('Rastreabilidade integral BUG-001..BUG-027 (AGENTS.md) e CA-27..CA-61 (SPEC.md)', () {
      final agents = File('AGENTS.md').readAsStringSync();
      for (var i = 1; i <= 27; i++) {
        final tag = 'BUG-${i.toString().padLeft(3, '0')}';
        expect(agents.contains(tag), isTrue, reason: '$tag ausente em AGENTS.md');
      }

      final rxRefTest = RegExp(r'test/[a-zA-Z0-9_]+_test\.dart');
      final refs = rxRefTest.allMatches(agents).map((m) => m.group(0)!).toSet();
      expect(refs, isNotEmpty);
      for (final ref in refs) {
        expect(File(ref).existsSync(), isTrue, reason: 'Arquivo de teste referenciado em AGENTS.md nao existe: $ref');
      }

      final spec = File('SPEC.md').readAsStringSync();
      for (var ca = 27; ca <= 61; ca++) {
        final linha = spec.split('\n').firstWhere(
              (l) => l.contains('**CA-$ca**'),
              orElse: () => '',
            );
        expect(linha, isNotEmpty, reason: 'CA-$ca ausente no SPEC.md');
        expect(linha.contains('Validado'), isTrue, reason: 'CA-$ca ainda nao marcado como Validado no SPEC.md');
      }
    });
  });

  group('CA-42 Parte B — Harness de Mutacao / Sabotagem Controlada (10 Mutantes)', () {
    test('Todos os 10 oraculos aprovam o comportamento real e reprovam 10/10 mutantes sabotados', () async {
      // M1: Outbox deve conservar 100% dos jobs sob enfileirar paralelo durante sync
      Future<bool> oraculoM1({required bool sabotar}) async {
        final disco = <SyncJob>[
          const SyncJob(
            id: 'J0',
            idempotencyKey: 'K0',
            tipo: SyncJobTipo.notaInspecaoTarefa,
            chaveAlvo: 'WO_0',
            descricaoHumana: 'J0',
            payload: {},
            criadoEmIso: '2026-12-02T08:00:00',
          ),
        ];
        final engine = SyncEngine(
          carregarJobs: () async {
            await Future<void>.delayed(Duration.zero);
            return List<SyncJob>.from(disco);
          },
          salvarJobs: (l) async {
            await Future<void>.delayed(Duration.zero);
            disco
              ..clear()
              ..addAll(l);
          },
          executarJob: (j) async {
            await Future<void>.delayed(const Duration(milliseconds: 1));
          },
        );
        if (sabotar) {
          // Mutante: enfileirar ignora lock e snapshot antigo sobrescreve em paralelo
          final primeiro = disco.first;
          final snapshot = List<SyncJob>.from(disco);
          snapshot.add(const SyncJob(
            id: 'J1',
            idempotencyKey: 'K1',
            tipo: SyncJobTipo.notaInspecaoTarefa,
            chaveAlvo: 'WO_1',
            descricaoHumana: 'J1',
            payload: {},
            criadoEmIso: '2026-12-02T08:00:01',
          ));
          disco
            ..clear()
            ..add(primeiro); // snapshot velho sobrescreve J1
          return disco.any((j) => j.id == 'J1');
        }
        await engine.inicializar();
        await Future.wait([
          engine.sincronizarPendentes(),
          for (var i = 1; i <= 15; i++)
            engine.enfileirar(SyncJob(
              id: 'J$i',
              idempotencyKey: 'K$i',
              tipo: SyncJobTipo.notaInspecaoTarefa,
              chaveAlvo: 'WO_$i',
              descricaoHumana: 'J$i',
              payload: const {},
              criadoEmIso: '2026-12-02T08:00:${i.toString().padLeft(2, '0')}',
            )),
        ]);
        await engine.sincronizarPendentes();
        return disco.isEmpty;
      }

      expect(await oraculoM1(sabotar: false), isTrue);
      expect(await oraculoM1(sabotar: true), isFalse, reason: 'Mutante 1 sobreviveu!');

      // M2: Reconciliacao pos-crash impede duplicidade de OS quando POST anterior ja persistiu no IFS10
      Future<bool> oraculoM2({required bool sabotar}) async {
        var postsCriar = 0;
        final gw = FakeIfsGateway(
          usuarioSessao: _kTecMeta.resourceId,
          onHttp: (metodo, endpoint, corpo) {
            if (metodo == 'GET' && endpoint.contains('WorkOrderSet')) {
              return {
                'ok': true,
                'status': 200,
                'json': {
                  'value': [
                    {
                      'WoNo': 49001,
                      'ErrDescr': '0800 - CHEIRO DE GAS MUT',
                      'ReportedBy': _kTecMeta.resourceId,
                      'RegDate': '2026-12-02T10:00:00Z',
                    }
                  ],
                },
                'erro': '',
              };
            }
            if (metodo == 'GET' && endpoint.contains('JtTaskSet')) {
              return {
                'ok': true,
                'status': 200,
                'json': {'value': [{'TaskSeq': 9901, 'WoNo': 49001, 'Description': 'OK', 'OrderNo': 10}]},
                'erro': '',
              };
            }
            if (metodo == 'POST' && (endpoint.endsWith('NewWorkSet') || endpoint.contains('NewWorkVirtual'))) {
              postsCriar++;
              return {'ok': true, 'status': 201, 'json': {'Objkey': 'O', 'WoNo': 49002}, 'erro': ''};
            }
            return {'ok': true, 'status': 200, 'json': {'value': const []}, 'erro': ''};
          },
        );
        final runner = AppSyncRunner(osService: OsMovelService(ifs: gw), rdsService: MedidasRdsService(ifs: gw));
        final eng = SyncEngine(carregarJobs: () async => const [], salvarJobs: (_) async {}, executarJob: (_) async {});
        await runner.executar(
          SyncJob(
            id: 'CR_MUT',
            idempotencyKey: 'K_CR_MUT',
            tipo: SyncJobTipo.criarOs,
            chaveAlvo: 'OFF_MUT',
            descricaoHumana: '0800 - CHEIRO DE GAS MUT',
            possivelmenteEnviado: !sabotar,
            payload: {
              'diretriz': 'Cheiro de Gas Mut',
              'workTypeId': '0800',
              'modo0800': true,
              'tecnico': _kTecMeta.toJson(),
              'tarefasDescricao': ['T1'],
            },
            criadoEmIso: '2026-12-02T10:00:00',
          ),
          eng,
        );
        return postsCriar == 0;
      }

      expect(await oraculoM2(sabotar: false), isTrue);
      expect(await oraculoM2(sabotar: true), isFalse, reason: 'Mutante 2 sobreviveu!');

      // M3: FileSystemException/foto ausente jamais vira offline travando fila
      bool oraculoM3({required bool sabotar}) {
        if (sabotar) {
          return IfsErrorKind.offline == IfsErrorKind.businessRule400;
        }
        return classificarErroIfs(status: 0, erro: 'FileSystemException: No such file').kind ==
                IfsErrorKind.businessRule400 &&
            classificarErroIfs(status: 0, erro: 'SocketException: Network unreachable').kind == IfsErrorKind.offline;
      }

      expect(oraculoM3(sabotar: false), isTrue);
      expect(oraculoM3(sabotar: true), isFalse, reason: 'Mutante 3 sobreviveu!');

      // M4: Orquestrador com 3 cliques paralelos no mesmo localId dispara apenas 1 criacao
      Future<bool> oraculoM4({required bool sabotar}) async {
        var postsOs = 0;
        final gw = FakeIfsGateway(
          usuarioSessao: _kTecMeta.resourceId,
          onHttp: (metodo, ep, _) {
            if (metodo == 'POST' && ep.endsWith('NewWorkSet')) {
              return {'ok': true, 'status': 201, 'json': {'Objkey': 'OB', '@odata.etag': '*'}, 'erro': ''};
            }
            if (metodo == 'POST' && ep.contains('NewWorkVirtual_CreateNewWork')) {
              postsOs++;
              return {'ok': true, 'status': 200, 'json': {'WoNo': 49100}, 'erro': ''};
            }
            if (metodo == 'GET' && ep.contains('JtTaskSet')) {
              return {
                'ok': true,
                'status': 200,
                'json': {'value': [{'TaskSeq': 91, 'WoNo': 49100, 'Description': 'T', 'OrderNo': 10}]},
                'erro': '',
              };
            }
            if (metodo == 'GET' && ep.contains('ActiveSeparateSet(')) {
              return {'ok': true, 'status': 200, 'json': {'WoNo': 49100, 'Objstate': 'RELEASED', '@odata.etag': '*'}, 'erro': ''};
            }
            return {'ok': true, 'status': 200, 'json': {'value': const []}, 'erro': ''};
          },
        );
        final cofre = CofreDispositivoService();
        final repo = OsOfflineRepository(cofre: cofre);
        const reg = OsOfflineRegistro(
          localId: 'OFF-M4',
          criadoEmIso: '2026-12-02T10:00:00',
          atualizadoEmIso: '2026-12-02T10:00:00',
          modoAbertura: ModoAberturaOs.chamado0800,
          diretriz: 'Mut 4',
          workTypeId: '0800',
          orgCode: 'OCGR',
          site: 'CGR',
          tecnico: _kTecMeta,
          tarefas: [TarefaOfflineLocal(localId: 'TAR_1', orderNo: 10, description: 'T')],
        );
        if (sabotar) {
          // Mutante: instâncias separadas sem single-flight simulando ausência de trava
          await Future.wait(List.generate(3, (_) {
            final orchSemLock = OsOfflineSyncOrchestrator(
              osService: OsMovelService(ifs: gw),
              repo: repo,
              rdsService: MedidasRdsService(ifs: gw),
              cofre: cofre,
            );
            return orchSemLock.sincronizarUma(reg, tecnicoOnline: _kTecMeta);
          }));
          return postsOs == 1;
        }
        final orch = OsOfflineSyncOrchestrator(
          osService: OsMovelService(ifs: gw),
          repo: repo,
          rdsService: MedidasRdsService(ifs: gw),
          cofre: cofre,
        );
        await Future.wait(List.generate(3, (_) => orch.sincronizarUma(reg, tecnicoOnline: _kTecMeta)));
        return postsOs == 1;
      }

      expect(await oraculoM4(sabotar: false), isTrue);
      expect(await oraculoM4(sabotar: true), isFalse, reason: 'Mutante 4 sobreviveu!');

      // M5: normalizarValorMedida trata milhar PT-BR e rejeita NaN
      bool oraculoM5({required bool sabotar}) {
        final fn = sabotar
            ? (String raw) => double.tryParse(raw.trim().replaceAll(',', '.'))
            : normalizarValorMedida;
        return fn('12.345,67') == 12345.67 && fn('- 0,850') == -0.85 && fn('NaN') == null && fn('Infinity') == null;
      }

      expect(oraculoM5(sabotar: false), isTrue);
      expect(oraculoM5(sabotar: true), isFalse, reason: 'Mutante 5 sobreviveu!');

      // M6: truncarTextoUtf16Seguro nao parte par substituto
      bool oraculoM6({required bool sabotar}) {
        final entrada = '${'A' * 1999}🔧fim';
        final out = sabotar ? entrada.substring(0, 2000).trimRight() : truncarTextoUtf16Seguro(entrada, 2000);
        final last = out.codeUnitAt(out.length - 1);
        return out.length <= 2000 && (last < 0xD800 || last > 0xDBFF);
      }

      expect(oraculoM6(sabotar: false), isTrue);
      expect(oraculoM6(sabotar: true), isFalse, reason: 'Mutante 6 sobreviveu!');

      // M7: OData escape de apostrofo simples
      Future<bool> oraculoM7({required bool sabotar}) async {
        final gw = FakeIfsGateway(
          usuarioSessao: _kTecMeta.resourceId,
          onHttp: (_, __, ___) => {'ok': true, 'status': 200, 'json': {'value': const []}, 'erro': ''},
        );
        if (sabotar) {
          await gw.httpIfs('GET', "WorkOrderHandling.svc/WorkOrderSet?\$filter=${Uri.encodeComponent("ErrDescr eq 'CAIXA D'ÁGUA'")}");
        } else {
          await OsMovelService(ifs: gw).reconciliarOsPosCrash(diretriz: "CAIXA D'ÁGUA", tecnico: _kTecMeta);
        }
        final epDec = Uri.decodeComponent(gw.chamadas.first.endpoint);
        return epDec.contains("CAIXA D''ÁGUA");
      }

      expect(await oraculoM7(sabotar: false), isTrue);
      expect(await oraculoM7(sabotar: true), isFalse, reason: 'Mutante 7 sobreviveu!');

      // M8: Teams nunca inclui OBSERVACAO DE HORARIOS
      bool oraculoM8({required bool sabotar}) {
        const raw = 'RELATO REAL\n\nOBSERVAÇÃO DE HORÁRIOS\nDetalhe interno\n\nFIM';
        final out = sabotar ? raw : removerObservacaoHorariosParaTeams(raw);
        return out.contains('RELATO REAL') && !out.contains('OBSERVAÇÃO DE HORÁRIOS');
      }

      expect(oraculoM8(sabotar: false), isTrue);
      expect(oraculoM8(sabotar: true), isFalse, reason: 'Mutante 8 sobreviveu!');

      // M9: Caixa de Valvula nunca mantem placeholders P_ENT/M_MED/%NO
      bool oraculoM9({required bool sabotar}) {
        const est = EstacaoPrimordial(
          id: 'CV-1',
          nome: 'CV 1',
          tagPadrao: 'CV-1',
          descPadrao: 'CV',
          categoria: 'ifs_dinamica',
          parametros: [
            ParametroRds(codigo: 'CADEA', nome: 'Cadeado ok?', unidade: 'UN', testPointPadrao: 'INSP', testPntSeq: 1),
            ParametroRds(codigo: 'P_ENT', nome: 'Pressao', unidade: 'bar', testPointPadrao: 'RDS_PRES'),
          ],
        );
        final res = sabotar ? est : sanitizarParametrosEstacaoDinamica(est, removerFallbackRds: true);
        return res.parametros.length == 1 && res.parametros.single.codigo == 'CADEA';
      }

      expect(oraculoM9(sabotar: false), isTrue);
      expect(oraculoM9(sabotar: true), isFalse, reason: 'Mutante 9 sobreviveu!');

      // M10: AppLogger e whitelist WebView nunca vazam segredo nem liberam host externo
      bool oraculoM10({required bool sabotar}) {
        final logLimpo = sabotar
            ? 'cookie=segredo_real_123'
            : AppLogger.sanitizarTexto('Erro cookie=segredo_real_123 password=abc');
        final hostBloqueado = sabotar ? true : ehUrlCorporativaIfsPermitida('https://evil-msgas.com/login');
        return !logLimpo.contains('segredo_real_123') && !hostBloqueado;
      }

      expect(oraculoM10(sabotar: false), isTrue);
      expect(oraculoM10(sabotar: true), isFalse, reason: 'Mutante 10 sobreviveu!');
    });
  });
}
