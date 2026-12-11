import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_ifs_flutter/core/network/ifs_error.dart';
import 'package:app_ifs_flutter/core/storage/cofre_dispositivo_service.dart';
import 'package:app_ifs_flutter/core/storage/media_local_store.dart';
import 'package:app_ifs_flutter/features/medidas_rds/data/medidas_rds_service.dart';
import 'package:app_ifs_flutter/features/medidas_rds/domain/estacoes_primordiais.dart';
import 'package:app_ifs_flutter/features/medidas_rds/presentation/medidas_rds_screen.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_clock_repository.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_fault_media_repository.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_ifs_transport.dart';
import 'package:app_ifs_flutter/features/placas/data/placas_service.dart';

import 'helpers/fake_ifs_gateway.dart';

List<int> _montarJpegComExif({required int orientation, required bool littleEndian}) {
  final tiff = BytesBuilder();
  if (littleEndian) {
    tiff.add([0x49, 0x49, 0x2A, 0x00, 0x08, 0x00, 0x00, 0x00]); // II, 42, IFD0 offset=8
    tiff.add([0x01, 0x00]); // 1 entry
    tiff.add([0x12, 0x01]); // tag 0x0112 (Orientation)
    tiff.add([0x03, 0x00]); // SHORT
    tiff.add([0x01, 0x00, 0x00, 0x00]); // count 1
    tiff.add([orientation & 0xFF, (orientation >> 8) & 0xFF, 0x00, 0x00]); // value
    tiff.add([0x00, 0x00, 0x00, 0x00]); // next IFD = 0
  } else {
    tiff.add([0x4D, 0x4D, 0x00, 0x2A, 0x00, 0x00, 0x00, 0x08]); // MM, 42, IFD0 offset=8
    tiff.add([0x00, 0x01]); // 1 entry
    tiff.add([0x01, 0x12]); // tag 0x0112 (Orientation)
    tiff.add([0x00, 0x03]); // SHORT
    tiff.add([0x00, 0x00, 0x00, 0x01]); // count 1
    tiff.add([(orientation >> 8) & 0xFF, orientation & 0xFF, 0x00, 0x00]); // value
    tiff.add([0x00, 0x00, 0x00, 0x00]); // next IFD = 0
  }

  final tiffBytes = tiff.toBytes();
  final segLen = 2 + 6 + tiffBytes.length;
  final out = BytesBuilder()
    ..add([0xFF, 0xD8]) // SOI
    ..add([0xFF, 0xE1]) // APP1
    ..add([(segLen >> 8) & 0xFF, segLen & 0xFF])
    ..add([0x45, 0x78, 0x69, 0x66, 0x00, 0x00]) // Exif\0\0
    ..add(tiffBytes)
    ..add([0xFF, 0xD9]); // EOI
  return out.toBytes();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const chCofre = MethodChannel('br.com.msgas.placas/cofre_dispositivo');

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    CofreDispositivoService().resetarParaTestes();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      chCofre,
      (call) async => null,
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      chCofre,
      null,
    );
  });

  test('CA-52: abrirOsPlaca envia schema NewWorkVirtual sem Contract e fallback MaintEngApp completo', () async {
    final gwVirt = FakeIfsGateway(
      usuarioSessao: 'FERNANDO',
      onHttp: (metodo, ep, corpo) {
        if (metodo == 'GET' && ep.contains('NewWorkVirtual_Default')) {
          return {
            'ok': true,
            'status': 200,
            'json': {'Contract': 'CGR', 'OrganizationId': 'OCGR', 'Objkey': 'IGNORE'},
          };
        }
        if (metodo == 'POST' && ep == 'TechPortalTaskExecution.svc/NewWorkSet') {
          return {'ok': true, 'status': 201, 'json': {'Objkey': 'OBJ-52', '@odata.etag': 'W/"v52"'}};
        }
        if (metodo == 'POST' && ep.contains('NewWorkVirtual_CreateNewWork')) {
          return {'ok': true, 'status': 200, 'json': {'WoNo': 41001}};
        }
        if (metodo == 'GET' && ep == 'ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=41001)') {
          return {'ok': true, 'status': 200, 'json': {'WoNo': 41001, '@odata.etag': 'W/"w52"'}};
        }
        if (metodo == 'PATCH' && ep == 'ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=41001)') {
          return {'ok': true, 'status': 200, 'json': {'WoNo': 41001}};
        }
        return {'ok': false, 'status': 404, 'erro': 'Not found'};
      },
    );

    final resVirt = await PlacasService(ifs: gwVirt).abrirOsPlaca(
      tag: 'CGR-PRO-0481',
      site: 'CGR',
      servico: 'Outro problema',
      obs: 'Teste de placa',
    );
    expect(resVirt['ok'], isTrue);
    expect(resVirt['woNo'], 41001);

    final postVirt = gwVirt.chamadas.firstWhere(
      (c) => c.metodo == 'POST' && c.endpoint == 'TechPortalTaskExecution.svc/NewWorkSet',
    );
    final bodyVirt = postVirt.corpo as Map;
    expect(bodyVirt.containsKey('Contract'), isFalse);
    expect(bodyVirt.containsKey('OrganizationSite'), isFalse);
    expect(bodyVirt.containsKey('OrganizationId'), isFalse);
    expect(bodyVirt.containsKey('MchCode'), isFalse);
    expect(bodyVirt['Site'], 'CGR');
    expect(bodyVirt['MaintOrg'], 'NAV');
    expect(bodyVirt['ObjectId'], 'CGR-PRO-0481');
    expect(bodyVirt['ObjectSite'], 'CGR');
    expect(bodyVirt['Description'], 'Outro problema - CGR-PRO-0481');

    // Fallback MaintEngApp quando NewWorkSet falha
    final gwMaint = FakeIfsGateway(
      usuarioSessao: 'FERNANDO',
      onHttp: (metodo, ep, corpo) {
        if (ep.startsWith('TechPortalTaskExecution.svc/NewWorkSet')) {
          return {'ok': false, 'status': 500, 'erro': 'Indisponível'};
        }
        if (metodo == 'POST' && ep == 'MaintEngApp.svc/ActiveSeparateSet') {
          return {'ok': true, 'status': 201, 'json': {'WoNo': 41002}};
        }
        if (metodo == 'GET' && ep == 'ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=41002)') {
          return {'ok': true, 'status': 200, 'json': {'WoNo': 41002, '@odata.etag': 'W/"w52b"'}};
        }
        if (metodo == 'PATCH' && ep == 'ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=41002)') {
          return {'ok': true, 'status': 200, 'json': {'WoNo': 41002}};
        }
        return {'ok': false, 'status': 404, 'erro': 'Not found'};
      },
    );

    final resMaint = await PlacasService(ifs: gwMaint).abrirOsPlaca(
      tag: 'CGR-PRO-0481',
      site: 'CGR',
      servico: 'Outro problema',
      obs: 'Teste fallback',
    );
    expect(resMaint['ok'], isTrue);
    expect(resMaint['woNo'], 41002);
    final postMaint = gwMaint.chamadas.firstWhere(
      (c) => c.metodo == 'POST' && c.endpoint == 'MaintEngApp.svc/ActiveSeparateSet',
    );
    final bodyMaint = postMaint.corpo as Map;
    expect(bodyMaint['ReportedBy'], 'FERNANDO');
    expect(bodyMaint['AuthorizeCode'], 'ANDREL');
    expect(bodyMaint['OriginatingSystem'], 'MWO');
    expect(bodyMaint['OrgCode'], 'NAV');
    expect(bodyMaint.containsKey('Company'), isFalse);
    expect(bodyMaint.containsKey('ConnectionType'), isFalse);
  });

  test('CA-53: excluirPlacaCompletaIfs remove MediaLibraryItem, MediaItem e MediaLibrary do objeto antes de excluir placa', () async {
    final ordemChamadas = <String>[];
    final gw = FakeIfsGateway(
      usuarioSessao: 'FERNANDOA.ESTAGIO',
      onHttp: (metodo, ep, corpo) {
        ordemChamadas.add('$metodo $ep');
        if (metodo == 'GET' && ep.startsWith('WorkOrderHandling.svc/WorkOrderSet')) {
          return {'ok': true, 'status': 200, 'json': {'value': const []}};
        }
        if (metodo == 'GET' && ep.startsWith('MediaPanel.svc/MediaLibrarySet')) {
          return {
            'ok': true,
            'status': 200,
            'json': {
              'value': [
                {'LibraryId': '13998', '@odata.etag': 'W/"lib-13998"'},
              ],
            },
          };
        }
        if (metodo == 'GET' && ep.startsWith('MediaPanel.svc/MediaLibraryItemSet')) {
          return {
            'ok': true,
            'status': 200,
            'json': {
              'value': [
                {'LibraryId': '13998', 'LibraryItemId': 1, 'ItemId': 9001, '@odata.etag': 'W/"it-1"'},
              ],
            },
          };
        }
        if (metodo == 'DELETE' && ep.contains('MediaLibraryItemSet')) {
          return {'ok': true, 'status': 204, 'json': {}};
        }
        if (metodo == 'DELETE' && ep.contains('MediaItemSet(ItemId=9001)')) {
          return {'ok': true, 'status': 204, 'json': {}};
        }
        if (metodo == 'DELETE' && ep.contains("MediaLibrarySet(LibraryId='13998')")) {
          return {'ok': true, 'status': 204, 'json': {}};
        }
        if (metodo == 'GET' && ep.contains('MapPositionSet')) {
          return {
            'ok': true,
            'status': 200,
            'json': {'value': [{'PositionId': 49681}]},
          };
        }
        if (metodo == 'DELETE' && ep.contains('MapPositionSet(PositionId=49681)')) {
          return {'ok': true, 'status': 204, 'json': {}};
        }
        if (metodo == 'PATCH' && ep.contains('EquipmentFunctionalSet')) {
          return {'ok': true, 'status': 200, 'json': {}};
        }
        if (metodo == 'DELETE' && ep.contains('EquipmentFunctionalSet')) {
          return {'ok': true, 'status': 204, 'json': {}};
        }
        if (metodo == 'GET' && ep.contains('LocationPartyAddressSet')) {
          return {
            'ok': true,
            'status': 200,
            'json': {'value': [{'AddressInfoId': 6799}]},
          };
        }
        if (metodo == 'DELETE' && ep.contains('LocationPartyAddressSet')) {
          return {'ok': true, 'status': 204, 'json': {}};
        }
        if (metodo == 'DELETE' && ep.contains("LocationSet(LocationId='CGR-PRO-0481')")) {
          return {'ok': true, 'status': 204, 'json': {}};
        }
        return {'ok': false, 'status': 404, 'erro': 'Not found'};
      },
    );

    final res = await PlacasService(ifs: gw).excluirPlacaCompletaIfs('CGR-PRO-0481', 'CGR');
    expect(res['ok'], isTrue);

    final idxDelLibItem = ordemChamadas.indexWhere((s) => s.startsWith('DELETE MediaPanel.svc/MediaLibraryItemSet'));
    final idxDelMediaItem = ordemChamadas.indexWhere((s) => s.startsWith('DELETE MediaPanel.svc/MediaItemSet(ItemId=9001)'));
    final idxDelLib = ordemChamadas.indexWhere((s) => s.contains("MediaLibrarySet(LibraryId='13998')") && s.startsWith('DELETE'));
    final idxDelObj = ordemChamadas.indexWhere((s) => s.startsWith('DELETE FunctionalObjectHandling.svc/EquipmentFunctionalSet'));

    expect(idxDelLibItem, greaterThanOrEqualTo(0));
    expect(idxDelMediaItem, greaterThan(idxDelLibItem));
    expect(idxDelLib, greaterThan(idxDelMediaItem));
    expect(idxDelObj, greaterThan(idxDelLib));
  });

  test('CA-54: leitor EXIF JPEG + normalização automática antes de upload/salvamento e paridade MainActivity.kt', () async {
    expect(MediaLocalStore.lerOrientacaoExifJpeg(_montarJpegComExif(orientation: 1, littleEndian: true)), 1);
    expect(MediaLocalStore.lerOrientacaoExifJpeg(_montarJpegComExif(orientation: 6, littleEndian: true)), 6);
    expect(MediaLocalStore.lerOrientacaoExifJpeg(_montarJpegComExif(orientation: 8, littleEndian: false)), 8);
    expect(MediaLocalStore.lerOrientacaoExifJpeg(_montarJpegComExif(orientation: 3, littleEndian: false)), 3);
    expect(MediaLocalStore.lerOrientacaoExifJpeg(const [1, 2, 3, 4]), 1);

    final dir = await Directory.systemTemp.createTemp('exif_norm_test_');
    try {
      final arqRetrato = File('${dir.path}${Platform.pathSeparator}portrait_exif6.jpg');
      await arqRetrato.writeAsBytes(_montarJpegComExif(orientation: 6, littleEndian: true), flush: true);
      final arqNormal = File('${dir.path}${Platform.pathSeparator}upright_exif1.jpg');
      await arqNormal.writeAsBytes(_montarJpegComExif(orientation: 1, littleEndian: true), flush: true);
      final arqSaida = File('${dir.path}${Platform.pathSeparator}portrait_upright.jpg');
      await arqSaida.writeAsBytes(_montarJpegComExif(orientation: 1, littleEndian: true), flush: true);

      final invocacoes = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        chCofre,
        (call) async {
          invocacoes.add(call.method);
          if (call.method == 'normalizarFotoExifLocal') {
            return arqSaida.path;
          }
          if (call.method == 'salvarFotoLocalOs') {
            return arqSaida.path;
          }
          return null;
        },
      );

      final resNormal = await MediaLocalStore().normalizarOrientacaoSeNecessario(arqNormal);
      expect(resNormal.path, arqNormal.path);
      expect(invocacoes.contains('normalizarFotoExifLocal'), isFalse);

      Uint8List? bytesEnviados;
      final gw = FakeIfsGateway(
        onHttp: (metodo, ep, corpo) {
          if (metodo == 'POST' && ep.contains('CreateAndConnectMedia')) {
            return {'ok': true, 'status': 200, 'json': {'ItemId': 8801}};
          }
          if (metodo == 'GET' && ep.contains('MediaItemSet(ItemId=8801)?\$select=ItemId')) {
            return {'ok': true, 'status': 200, 'json': {'ItemId': 8801, '@odata.etag': 'W/"m"'}};
          }
          if (metodo == 'GET' && ep.contains('/MediaThumb')) {
            return {'ok': true, 'status': 200, 'json': {'value': 'AAAAAAAAAAAAAAAAAAAA'}};
          }
          return {'ok': true, 'status': 200, 'json': {}};
        },
        onBinario: (ep, bytes, metodo) {
          bytesEnviados = bytes;
          return {'ok': true, 'status': 200};
        },
      );
      final repo = OsFaultMediaRepository(OsIfsTransport(ifs: gw));
      final anex = await repo.enviarFotoParaTarefaRota(woNo: 38336, taskSeq: 214576, file: arqRetrato);
      expect(anex.itemId, 8801);
      expect(invocacoes.contains('normalizarFotoExifLocal'), isTrue);
      expect(bytesEnviados, await arqSaida.readAsBytes());

      final mainKt = File('android/app/src/main/kotlin/br/com/msgas/app_ifs_flutter/MainActivity.kt').readAsStringSync();
      expect(mainKt.contains('android.media.ExifInterface'), isTrue);
      expect(mainKt.contains('aplicarOrientacaoExif('), isTrue);
      expect(mainKt.contains('"normalizarFotoExifLocal" ->'), isTrue);
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('CA-55: concluirTarefaRotaNoIfs prioriza MaintEngApp para MWO baixada e classificarErroIfs evita falso offline', () async {
    final chamadas = <String>[];
    final gw = FakeIfsGateway(
      usuarioSessao: 'FERNANDO',
      onHttp: (metodo, ep, corpo) {
        chamadas.add('$metodo $ep');
        if (metodo == 'GET' && ep.startsWith('WorkTaskHandling.svc/JtExecutionInstanceSet')) {
          return {'ok': true, 'status': 200, 'json': {'Objstate': 'WORKSTARTED'}};
        }
        if (metodo == 'GET' && ep.startsWith('MaintEngApp.svc/JtExecutionInstanceSet')) {
          return {'ok': true, 'status': 200, 'json': {'TaskSeq': 214576, 'ExecutionInstanceSeq': 3, 'Objstate': 'WORKSTARTED', '@odata.etag': 'W/"ex-3"'}};
        }
        if (metodo == 'POST' && ep == 'MaintEngApp.svc/JtExecutionInstanceSet(TaskSeq=214576,ExecutionInstanceSeq=3)/IfsApp.MaintEngApp.JtExecutionInstance_Complete') {
          return {'ok': true, 'status': 204, 'json': {}};
        }
        if (metodo == 'GET' && ep.startsWith('WorkTaskHandling.svc/JtTaskSet(TaskSeq=214576)')) {
          return {'ok': true, 'status': 200, 'json': {'Objstate': 'WORKDONE'}};
        }
        if (metodo == 'POST' && ep.contains('TechPortalTaskExecution.svc')) {
          return {'ok': false, 'status': 404, 'erro': 'ODP_RESOURCE_NOTFOUND'};
        }
        if (metodo == 'POST' && ep.contains('WorkTaskHandling.svc')) {
          return {'ok': false, 'status': 500, 'erro': 'ORA-20110: JtExecutionInstance.NOSTATUSCHGALLOWSTATUSLOCKED'};
        }
        return {'ok': true, 'status': 200, 'json': {}};
      },
    );

    final clock = OsClockRepository(OsIfsTransport(ifs: gw));
    final concluiuPai = await clock.concluirTarefaRotaNoIfs(
      woNo: 38336,
      taskSeq: 214576,
      execSeq: 3,
      gravarNotaInspecaoFn: ({required int taskSeq, required String nota}) async => nota,
      listarTarefasFn: (woNo) async => const [],
      tentarConcluirOsSeTodasFinais: false,
    );
    expect(concluiuPai, isFalse);
    expect(
      // v3.8.2: ao vivo o _Complete comum também dá ORA-20110; só CustomCompleteWork passa (04/12/2026, tarefa 214914).
      chamadas.any((c) => c == 'POST MaintEngApp.svc/JtExecutionInstanceSet(TaskSeq=214576,ExecutionInstanceSeq=3)/IfsApp.MaintEngApp.JtExecutionInstance_CustomCompleteWork'),
      isTrue,
    );
    expect(chamadas.any((c) => c.contains('CompleteAssignmentWithoutSignOffReq')), isFalse);

    final errOra = classificarErroIfs(
      status: 0,
      erro: 'ORA-20110: JtExecutionInstance.NOSTATUSCHGALLOWSTATUSLOCKED: Not allowed to change the status',
    );
    expect(errOra.kind, IfsErrorKind.businessRule400);
    expect(erroRecuperavelOffline(errOra), isFalse);

    final err404 = classificarErroIfs(
      status: 0,
      erro: 'TechPortalTaskExecution.svc/OngoingAssignmentsSet: Resource not found.',
    );
    expect(err404.kind, IfsErrorKind.notFound404);
    expect(erroRecuperavelOffline(err404), isFalse);

    final err403 = classificarErroIfs(status: 0, erro: 'Insufficient privileges.');
    expect(err403.kind, IfsErrorKind.forbidden403);
    expect(erroRecuperavelOffline(err403), isFalse);

    final err500Ora = classificarErroIfs(
      status: 500,
      erro: 'ORA-20110: JtExecutionInstance.NOSTATUSCHGALLOWSTATUSLOCKED',
    );
    expect(err500Ora.kind, IfsErrorKind.server5xx);
    expect(err500Ora.abortaCascata, isFalse);
  });

  testWidgets('CA-56: rascunho RDS de dia anterior sem editandoId atualiza data/hora exibida para hoje', (tester) async {
    await tester.runAsync(() async {
      await CofreDispositivoService().inicializarERestaurar();
      await CofreDispositivoService().salvarRdsRascunhoColeta({
        'estacaoId': 'CGR2-ERS2',
        'estacaoNome': 'RITA VIEIRA (CGR2-ERS2)',
        'tagPadrao': 'CGR2-ERS2',
        'site': 'CGR',
        'categoria': 'rds',
        'dataHoraIso': '2026-12-02T07:43:00',
        'valores': <String, dynamic>{},
      });
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MedidasRdsScreen(
            subAba: 0,
            modoOffline: true,
            onTrocarSubAba: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final agora = DateTime.now();
    final hojeBr =
        '${agora.day.toString().padLeft(2, '0')}/${agora.month.toString().padLeft(2, '0')}/${agora.year}';
    expect(find.textContaining('02/12/2026'), findsNothing);
    expect(find.textContaining(hojeBr), findsWidgets);
  });

  group('CA-57 / CA-58 — BUG-027 RDS: recusa silenciosa do NewMeasurement e data futura', () {
    const param = ParametroRds(
      codigo: 'T_ENT',
      nome: 'Temperatura Entrada',
      unidade: 'C',
      testPointPadrao: 'RDS_PRES',
      testPntSeq: 4582,
    );
    LancamentoRdsOffline lanc() => LancamentoRdsOffline(
          id: 'RDS-027',
          estacaoId: 'CGR2-ERS2',
          estacaoNome: 'CGR2-ERS2',
          tagPadrao: 'CGR2-ERS2',
          site: 'CGR',
          dataHoraIso: '2026-12-04T08:00:00',
          criadoEmIso: '2026-12-04T08:00:00',
          valores: {param.chaveParametro: const ValorParametroRds(codigo: 'T_ENT', valor: '33,3')},
          parametrosSnapshot: const [param],
        );

    test('CA-57a: TechPortal NewMeasurement é o principal e a gravação é confirmada no EquipmentObjectMeasSet', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (m, ep, corpo) {
          if (m == 'POST' && ep == 'TechPortalMeasurementHandling.svc/NewMeasurement') {
            return {'ok': true, 'status': 204, 'json': <String, dynamic>{}};
          }
          if (m == 'GET') return {'ok': true, 'status': 200, 'json': {'value': []}};
          return {'ok': false, 'status': 404, 'erro': 'inesperado $ep'};
        },
      );
      final res = await MedidasRdsService(ifs: gw).enviarLancamentoParaIfs(lanc());
      expect(res.okCount, 1);
      expect(res.erroCount, 0);
      final posts = gw.chamadas.where((c) => c.metodo == 'POST').toList();
      expect(posts.map((c) => c.endpoint).toList(), ['TechPortalMeasurementHandling.svc/NewMeasurement']);
      expect(
        gw.chamadas.any((c) => c.metodo == 'GET' && c.endpoint.startsWith('MaintEngApp.svc/EquipmentObjectMeasSet')),
        isTrue,
        reason: 'read-after-write obrigatório após 2xx',
      );
    });

    test('CA-57b: HTTP 204 sem persistir (recusa silenciosa do MaintEngApp) NÃO conta como enviado', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (m, ep, corpo) {
          if (m == 'POST' && ep.endsWith('/NewMeasurement')) {
            return {'ok': true, 'status': 204, 'json': <String, dynamic>{}};
          }
          if (m == 'GET') return {'ok': true, 'status': 200, 'json': {'value': []}};
          return {'ok': false, 'status': 404, 'erro': 'inesperado $ep'};
        },
      )..simularPersistenciaMedicoes = false;
      final res = await MedidasRdsService(ifs: gw).enviarLancamentoParaIfs(lanc());
      expect(res.okCount, 0);
      expect(res.erroCount, 1);
      expect(res.erros.first, contains('não foi gravada'));
      expect(res.lancamentoAtualizado.status, isNot('enviado'));
      expect(gw.chamadas.where((c) => c.metodo == 'POST').length, 2, reason: 'TechPortal + fallback MaintEngApp');
    });

    test('CA-57c: catálogo de parâmetros não usa \$select com UnitCode (HTTP 500 no IFS10)', () {
      final src = [
        File('lib/features/medidas_rds/data/medidas_rds_service.dart').readAsStringSync(),
        File('lib/features/medidas_rds/data/medidas_rds_catalogo_part.dart').readAsStringSync(),
      ].join('\n');
      expect(src.contains('UnitCode&'), isFalse);
      expect(RegExp(r'\$select=[^&]*UnitCode').hasMatch(src), isFalse);
    });

    test('CA-58: NewReadDate nunca vai no futuro (ORA-20105 WRONGDATE) e datas passadas ficam intactas', () {
      final agora = DateTime(2026, 12, 4, 8, 42, 54);
      expect(ajustarDataMedicaoNaoFutura('2026-12-04T08:42:54Z', agora: agora), '2026-12-04T08:41:24Z');
      expect(ajustarDataMedicaoNaoFutura('2026-12-04T12:41:29Z', agora: agora), '2026-12-04T08:41:24Z');
      expect(ajustarDataMedicaoNaoFutura('2026-12-04T07:30:00Z', agora: agora), '2026-12-04T07:30:00Z');
      expect(ajustarDataMedicaoNaoFutura('2026-12-03T23:59:59', agora: agora), '2026-12-03T23:59:59Z');
    });
  });
}