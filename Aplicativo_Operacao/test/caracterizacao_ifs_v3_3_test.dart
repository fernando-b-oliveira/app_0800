import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app_ifs_flutter/core/geo/geo_utils.dart';
import 'package:app_ifs_flutter/core/logging/app_logger.dart';
import 'package:app_ifs_flutter/core/storage/cofre_dispositivo_service.dart';
import 'package:app_ifs_flutter/features/medidas_rds/data/medidas_rds_service.dart';
import 'package:app_ifs_flutter/features/medidas_rds/domain/estacoes_primordiais.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_movel_service.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/formatar_falha_campo.dart';
import 'package:app_ifs_flutter/features/placas/data/placas_service.dart';
import 'helpers/fake_ifs_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    CofreDispositivoService().resetarParaTestes();
    AppLogger.i.limpar();
  });

  group('Onda 0.5 — Caracterização dos contratos IFS10 v3.3.1 (MSG_TEC_AURENA)', () {
    test('Caracterização 1: criarNovaOsComTarefas usa NewWorkSet, ReportInWorkOrderHandling sem \$select e TransferToMobile', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          if (metodo == 'GET' && ep.contains('NewWorkVirtual_Default')) {
            return {'ok': true, 'status': 200, 'json': <String, dynamic>{}};
          }
          if (metodo == 'POST' && ep == 'TechPortalTaskExecution.svc/NewWorkSet') {
            return {
              'ok': true,
              'status': 201,
              'json': {'Objkey': 'OBJ-1', '@odata.etag': 'W/"v1"'},
            };
          }
          if (metodo == 'POST' && ep.contains('NewWorkVirtual_CreateNewWork')) {
            return {
              'ok': true,
              'status': 200,
              'json': {'WoNo': 39001, 'TaskSeq': 220001, 'ExecutionInstanceSeq': 1},
            };
          }
          if (metodo == 'GET' && ep == 'ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=39001)') {
            return {
              'ok': true,
              'status': 200,
              'json': {'WoNo': 39001, '@odata.etag': 'W/"os1"'},
            };
          }
          if (metodo == 'PATCH' && ep == 'ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=39001)') {
            return {'ok': true, 'status': 200, 'json': {'WoNo': 39001}};
          }
          if (metodo == 'GET' && ep.contains('JtTaskSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {'TaskSeq': 220001, 'OrderNo': 10, 'Description': '0800 - Cheiro de gás', 'Objstate': 'RELEASED'},
                ],
              },
            };
          }
          if (metodo == 'POST' && ep.contains('TransferToMobile')) {
            return {'ok': true, 'status': 204, 'json': <String, dynamic>{}};
          }
          return {'ok': true, 'status': 200, 'json': <String, dynamic>{}};
        },
      );

      final svc = OsMovelService(ifs: gw);
      const tec = TecnicoMovel(
        employeeId: 'FERNANDO',
        resourceId: 'FERNANDO',
        resourceSeq: 300,
        company: 'MSGAS',
        site: 'CGR',
        orgCode: 'OCGR',
      );
      final res = await svc.criarNovaOsComTarefas(
        tecnico: tec,
        diretriz: '0800 - Cheiro de gás',
        workTypeId: '0800',
        errDescrLo: 'Relato em campo',
        tarefasDescricao: const ['0800 - Cheiro de gás'],
        enviarParaMeuCelular: true,
        modo0800: true,
      );

      expect(res['woNo'], 39001);
      expect(res['taskSeqs'], [220001]);
      expect(res['atribuidaCelular'], isTrue);
      expect(
        gw.chamadas.any((c) => c.endpoint.contains('ReportInWorkOrderHandling.svc/ActiveSeparateSet') && c.endpoint.contains(r'$select')),
        isFalse,
      );
      expect(
        gw.chamadas.any((c) => c.metodo == 'POST' && c.endpoint.contains('TransferToMobile')),
        isTrue,
      );
    });

    test('Caracterização 2: enviarFotoParaOsETarefa anexa em WorkOrder com CreateAndConnectMedia + PATCH binário', () async {
      final tmp = await Directory.systemTemp.createTemp('carac_foto_');
      try {
        final arquivo = File('${tmp.path}/teste.jpg');
        await arquivo.writeAsBytes(const [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);

        final gw = FakeIfsGateway(
          usuarioSessao: 'FERNANDO',
          onHttp: (metodo, ep, corpo) {
            if (metodo == 'POST' && ep == 'TechPortalTaskExecution.svc/CreateAndConnectMedia') {
              return {'ok': true, 'status': 201, 'json': {'ItemId': 777}};
            }
            if (metodo == 'GET' && ep.contains('MediaItemSet(ItemId=777)')) {
              return {'ok': true, 'status': 200, 'json': {'ItemId': 777, '@odata.etag': 'W/"m1"'}};
            }
            return {'ok': false, 'status': 404, 'erro': 'nao esperado'};
          },
          onBinario: (ep, bytes, metodo) => {'ok': true, 'status': 204, 'erro': ''},
        );

        final svc = OsMovelService(ifs: gw);
        final anexada = await svc.enviarFotoParaOsETarefa(woNo: 39001, file: arquivo);
        expect(anexada.itemId, 777);

        final postMedia = gw.chamadas.firstWhere(
          (c) => c.metodo == 'POST' && c.endpoint == 'TechPortalTaskExecution.svc/CreateAndConnectMedia',
        );
        expect((postMedia.corpo as Map)['LogicalUnitName'], 'WorkOrder');
        expect((postMedia.corpo as Map)['KeyRef'], 'WO_NO=39001^');
        expect(gw.chamadasBinarias.single.metodo, 'PATCH');
        expect(gw.chamadasBinarias.single.endpoint, 'TechPortalTaskExecution.svc/MediaItemSet(ItemId=777)/MediaObject');
      } finally {
        await tmp.delete(recursive: true);
      }
    });

    test('Caracterização 3: MedidasRdsService preserva contrato NewMeasurement com MeterId e MeasurementNote null', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          if (metodo == 'GET' && ep.contains('EquipmentObjectParamSet')) {
            return {'ok': true, 'status': 200, 'json': {'value': []}};
          }
          // BUG-027: contrato validado ao vivo (04/12/2026) — TechPortal é o endpoint principal.
          if (metodo == 'POST' && ep == 'TechPortalMeasurementHandling.svc/NewMeasurement') {
            return {'ok': true, 'status': 204, 'json': <String, dynamic>{}};
          }
          return {'ok': false, 'status': 404, 'erro': 'not found'};
        },
      );

      final svc = MedidasRdsService(ifs: gw);
      const param = ParametroRds(
        codigo: 'P_ENT',
        nome: 'Pressão Entrada',
        unidade: 'Kgf/cm²',
        testPointPadrao: 'RDS_PRES',
        testPntSeq: 12,
        meterId: 'MED-1',
        meterIdRequired: true,
      );
      final lanc = LancamentoRdsOffline(
        id: 'RDS-C1',
        estacaoId: 'CENTRAL',
        estacaoNome: 'CENTRAL',
        tagPadrao: 'CENTRAL',
        site: 'CGR',
        dataHoraIso: '2026-12-02T08:00:00',
        criadoEmIso: '2026-12-02T08:00:00',
        valores: {
          param.chaveParametro: const ValorParametroRds(codigo: 'P_ENT', valor: '15,5'),
        },
        parametrosSnapshot: const [param],
      );

      final res = await svc.enviarLancamentoParaIfs(lanc);
      expect(res.okCount, 1);
      final post = gw.chamadas.singleWhere((c) => c.metodo == 'POST');
      final body = post.corpo as Map;
      expect(post.endpoint, 'TechPortalMeasurementHandling.svc/NewMeasurement');
      expect(body['TestPointSeq'], 12);
      expect(body['TestSeqId'], '*');
      expect(body['NewReadValue'], 15.5);
      expect(body['NewReadDate'], '2026-12-02T08:00:00Z');
      expect(body['MeasurementNote'], isNull);
      expect(body['Remark'], 'Criado por FERNANDO');
      expect(body['MeterId'], 'MED-1');
    });

    test('Caracterização 4: PlacasService usa MapPositionSet sem DefaultPosition/Notes e envia If-Match ETag', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          if (metodo == 'GET' && ep.startsWith('MaintEngApp.svc/MapPositionSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    '@odata.etag': 'W/"etag-pl-9"',
                    'PositionId': 99,
                    'KeyRef': 'CONTRACT=CGR^MCH_CODE=CGR-PRO-0001^',
                    'Latitude': -20.46,
                    'Longitude': -54.56,
                  },
                ],
              },
            };
          }
          if (metodo == 'PATCH' && ep == 'MaintEngApp.svc/MapPositionSet(PositionId=99)') {
            return {'ok': true, 'status': 200, 'json': {'PositionId': 99}};
          }
          return {'ok': false, 'status': 403, 'erro': 'Forbidden'};
        },
      );

      final ok = await PlacasService(ifs: gw).renovarLocalizacaoIfs(
        tag: 'CGR-PRO-0001',
        site: 'CGR',
        novaCoord: const CoordenadaLida(lat: -20.47, lon: -54.57, formato: 'gps', casas: 6),
      );
      expect(ok, isTrue);
      final patch = gw.chamadas.singleWhere((c) => c.metodo == 'PATCH');
      expect(patch.extraHeaders?['If-Match'], 'W/"etag-pl-9"');
      expect((patch.corpo as Map).containsKey('DefaultPosition'), isFalse);
      expect((patch.corpo as Map).containsKey('Notes'), isFalse);
    });
  });
}
