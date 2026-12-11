import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_ifs_flutter/core/geo/geo_utils.dart';
import 'package:app_ifs_flutter/core/geo/regioes.dart';
import 'package:app_ifs_flutter/features/medidas_rds/data/medidas_rds_service.dart';
import 'package:app_ifs_flutter/features/placas/data/placas_service.dart';
import 'helpers/fake_ifs_gateway.dart';

const List<String> _kProjecoesBloqueadasTecnico = [
  'MapPositionsHandling.svc/',
  'FunctionalObjectHandling.svc/',
  'EquipmentObjectNavigatorHandling.svc/',
  'LocationHandling.svc/',
  'FaultReportHandling.svc/',
  'PrepareWorkOrderHandling.svc/',
  'MediaPanel.svc/',
  'MediaItemHandling.svc/',
];

Map<String, dynamic>? _simularBloqueio403Tecnico(String endpoint) {
  for (final pref in _kProjecoesBloqueadasTecnico) {
    if (endpoint.startsWith(pref)) {
      return {
        'ok': false,
        'status': 403,
        'erro': 'Insufficient privileges.',
        'json': <String, dynamic>{},
      };
    }
  }
  return null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final fotoMinimaB64 = base64Encode(const [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);

  group('Regressão Acumulativa Placas & RDS (Perfil Técnico MSG_TEC_AURENA)', () {
    test('BUG-002 & BUG-003: buscarPlacasProximas usa MaintEngApp.svc/MapPositionSet sem DefaultPosition/Notes', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          final bloqueado = _simularBloqueio403Tecnico(ep);
          if (bloqueado != null) return bloqueado;

          if (metodo == 'GET' && ep.startsWith('MaintEngApp.svc/MapPositionSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'PositionId': 11226,
                    'KeyRef': 'CONTRACT=CGR^MCH_CODE=CGR-PRO-0080^',
                    'Latitude': -20.464900,
                    'Longitude': -54.564700,
                  },
                  {
                    'PositionId': 11225,
                    'KeyRef': 'CONTRACT=CGR^MCH_CODE=CGR-PRO-0007^',
                    'Latitude': -20.464835,
                    'Longitude': -54.564680,
                  },
                  {
                    'PositionId': 11227,
                    'KeyRef': 'CONTRACT=CGR^MCH_CODE=TNT-001^',
                    'Latitude': -20.464834,
                    'Longitude': -54.564679,
                  },
                  {
                    'PositionId': 11228,
                    'KeyRef': 'CONTRACT=CGR^MCH_CODE=CGR2-ADM^',
                    'Latitude': -20.464836,
                    'Longitude': -54.564681,
                  },
                ],
              },
            };
          }
          return {'ok': false, 'status': 404, 'erro': 'Not found'};
        },
      );

      final svc = PlacasService(ifs: gw);
      final res = await svc.buscarPlacasProximas(
        const CoordenadaLida(lat: -20.464834, lon: -54.564679, formato: 'gps', casas: 6),
        200.0,
      );

      expect(res['ok'], isTrue);
      final placas = res['placas'] as List<PlacaExistente>;
      expect(placas.map((e) => e.tag).toList(), ['CGR-PRO-0007', 'CGR-PRO-0080']);

      final chamadasMaint = gw.chamadas
          .where((c) => c.endpoint.startsWith('MaintEngApp.svc/MapPositionSet'))
          .toList();
      expect(chamadasMaint, isNotEmpty);
      for (final c in chamadasMaint) {
        expect(c.endpoint.contains('DefaultPosition'), isFalse);
        expect(c.endpoint.contains('Notes'), isFalse);
      }
    });

    test('BUG-002 & BUG-003: consultarPlacaPorTag funciona via MaintEngApp e fallback TechPortal sem DefaultPosition', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          final bloqueado = _simularBloqueio403Tecnico(ep);
          if (bloqueado != null) return bloqueado;

          if (metodo == 'GET' && ep.startsWith('MaintEngApp.svc/EquipmentObjectSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'Contract': 'CGR',
                'MchCode': 'CGR-PRO-0007',
                'MchName': 'Placa Prosa 7',
              },
            };
          }
          if (metodo == 'GET' && ep.startsWith('MaintEngApp.svc/MapPositionSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {'PositionId': 11225, 'Latitude': -20.464835, 'Longitude': -54.564680},
                ],
              },
            };
          }
          return {'ok': false, 'status': 404, 'erro': 'Not found'};
        },
      );

      final svc = PlacasService(ifs: gw);
      final res = await svc.consultarPlacaPorTag('cgr-pro-0007');
      expect(res['ok'], isTrue);
      expect(res['tag'], 'CGR-PRO-0007');
      expect(res['pos']?['PositionId'], 11225);
      expect(
        gw.chamadas.any((c) => c.endpoint.startsWith('MaintEngApp.svc/MapPositionSet') && c.endpoint.contains('DefaultPosition')),
        isFalse,
      );

      // Agora testa fallback para TechPortalTaskExecution.svc/MaintenanceObjectSet
      final gwTp = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          final bloqueado = _simularBloqueio403Tecnico(ep);
          if (bloqueado != null) return bloqueado;
          if (ep.startsWith('MaintEngApp.svc/EquipmentObjectSet')) {
            return {'ok': false, 'status': 403, 'erro': 'Insufficient privileges.'};
          }
          if (ep.startsWith('TechPortalTaskExecution.svc/MaintenanceObjectSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {'Contract': 'CGR', 'MchCode': 'CGR-PRO-0007', 'MchName': 'Placa Prosa 7'},
                ],
              },
            };
          }
          if (ep.startsWith('MaintEngApp.svc/MapPositionSet')) {
            return {'ok': true, 'status': 200, 'json': {'value': []}};
          }
          return {'ok': false, 'status': 404, 'erro': 'Not found'};
        },
      );
      final resTp = await PlacasService(ifs: gwTp).consultarPlacaPorTag('CGR-PRO-0007');
      expect(resTp['ok'], isTrue);
      expect(resTp['objeto']?['MchCode'], 'CGR-PRO-0007');
    });

    test('BUG-002: listarTagsDaRegiao pagina via MaintEngApp.svc/EquipmentObjectSet com desktop em 403', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          final bloqueado = _simularBloqueio403Tecnico(ep);
          if (bloqueado != null) return bloqueado;

          if (metodo == 'GET' && ep.startsWith('MaintEngApp.svc/EquipmentObjectSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {'MchCode': 'CGR-PRO-0007'},
                  {'MchCode': 'CGR-PRO-0080'},
                ],
              },
            };
          }
          return {'ok': false, 'status': 404, 'erro': 'Not found'};
        },
      );

      final svc = PlacasService(ifs: gw);
      final tags = await svc.listarTagsDaRegiao(kRegioes.first);
      expect(tags, ['CGR-PRO-0007', 'CGR-PRO-0080']);
    });

    test('BUG-003: renovarLocalizacaoIfs move com PATCH + ETag e reverte mesmo com LocationHandling 403; cria sem DefaultPosition/Notes', () async {
      double latAtual = -20.464835;
      double lonAtual = -54.564680;
      String? ultimoIfMatchPatch;

      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          final bloqueado = _simularBloqueio403Tecnico(ep);
          if (bloqueado != null) return bloqueado;

          if (metodo == 'GET' && ep.startsWith('MaintEngApp.svc/MapPositionSet?')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    '@odata.etag': 'W/"pos-11226-v1"',
                    'PositionId': 11226,
                    'Latitude': latAtual,
                    'Longitude': lonAtual,
                  },
                ],
              },
            };
          }
          if (metodo == 'PATCH' && ep == 'MaintEngApp.svc/MapPositionSet(PositionId=11226)') {
            latAtual = (corpo['Latitude'] as num).toDouble();
            lonAtual = (corpo['Longitude'] as num).toDouble();
            return {'ok': true, 'status': 200, 'json': {'PositionId': 11226}};
          }
          return {'ok': false, 'status': 404, 'erro': 'Not found'};
        },
      );

      final svc = PlacasService(ifs: gw);
      final okMove = await svc.renovarLocalizacaoIfs(
        tag: 'CGR-PRO-0080',
        site: 'CGR',
        novaCoord: const CoordenadaLida(lat: -20.465000, lon: -54.565000, formato: 'gps', casas: 6),
      );
      expect(okMove, isTrue);
      expect(latAtual, -20.465000);
      expect(lonAtual, -54.565000);
      final chamadaPatch = gw.chamadas.firstWhere(
        (c) => c.metodo == 'PATCH' && c.endpoint == 'MaintEngApp.svc/MapPositionSet(PositionId=11226)',
      );
      ultimoIfMatchPatch = chamadaPatch.extraHeaders?['If-Match'];
      expect(ultimoIfMatchPatch, 'W/"pos-11226-v1"');

      // Reverter para a coordenada original
      final okRevert = await svc.renovarLocalizacaoIfs(
        tag: 'CGR-PRO-0080',
        site: 'CGR',
        novaCoord: const CoordenadaLida(lat: -20.464835, lon: -54.564680, formato: 'gps', casas: 6),
      );
      expect(okRevert, isTrue);
      expect(latAtual, -20.464835);

      // Caso sem posição prévia -> POST MaintEngApp.svc/MapPositionSet sem DefaultPosition nem Notes
      final gwNovo = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          final bloqueado = _simularBloqueio403Tecnico(ep);
          if (bloqueado != null) return bloqueado;

          if (metodo == 'GET' && ep.startsWith('MaintEngApp.svc/MapPositionSet?')) {
            return {'ok': true, 'status': 200, 'json': {'value': []}};
          }
          if (metodo == 'POST' && ep == 'MaintEngApp.svc/MapPositionSet') {
            return {'ok': true, 'status': 201, 'json': {'PositionId': 99001}};
          }
          return {'ok': false, 'status': 404, 'erro': 'Not found'};
        },
      );
      final okNovo = await PlacasService(ifs: gwNovo).renovarLocalizacaoIfs(
        tag: 'CGR-PRO-0099',
        site: 'CGR',
        novaCoord: const CoordenadaLida(lat: -20.466000, lon: -54.566000, formato: 'gps', casas: 6),
      );
      expect(okNovo, isTrue);
      final postMaint = gwNovo.chamadas.firstWhere(
        (c) => c.metodo == 'POST' && c.endpoint == 'MaintEngApp.svc/MapPositionSet',
      );
      final corpoPost = postMaint.corpo as Map;
      expect(corpoPost.containsKey('DefaultPosition'), isFalse);
      expect(corpoPost.containsKey('Notes'), isFalse);
    });

    test('BUG-004: abrirOsPlaca cria via TechPortal NewWorkSet, grava ErrDescrLo sem \$select no GET e anexa foto com LuName WorkOrder', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          final bloqueado = _simularBloqueio403Tecnico(ep);
          if (bloqueado != null) return bloqueado;

          if (metodo == 'GET' && ep.contains('NewWorkVirtual_Default')) {
            return {'ok': true, 'status': 200, 'json': {'Contract': 'CGR', 'Objkey': 'IGNORE'}};
          }
          if (metodo == 'POST' && ep == 'TechPortalTaskExecution.svc/NewWorkSet') {
            return {
              'ok': true,
              'status': 201,
              'json': {'Objkey': 'OBJ-PLACA-1', '@odata.etag': 'W/"virt-1"'},
            };
          }
          if (metodo == 'POST' && ep.contains('NewWorkVirtual_CreateNewWork')) {
            return {'ok': true, 'status': 200, 'json': {'WoNo': 39501}};
          }
          if (metodo == 'GET' && ep == 'ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=39501)') {
            return {'ok': true, 'status': 200, 'json': {'WoNo': 39501, '@odata.etag': 'W/"wo-39501"'}};
          }
          if (metodo == 'PATCH' && ep == 'ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=39501)') {
            return {'ok': true, 'status': 200, 'json': {'WoNo': 39501}};
          }
          if (metodo == 'POST' && ep == 'TechPortalTaskExecution.svc/CreateAndConnectMedia') {
            return {'ok': true, 'status': 200, 'json': {'ItemId': 77112}};
          }
          if (metodo == 'GET' && ep == 'TechPortalTaskExecution.svc/MediaItemSet(ItemId=77112)?\$select=ItemId') {
            return {'ok': true, 'status': 200, 'json': {'ItemId': 77112, '@odata.etag': 'W/"media-1"'}};
          }
          return {'ok': false, 'status': 404, 'erro': 'Not found'};
        },
      );

      final res = await PlacasService(ifs: gw).abrirOsPlaca(
        tag: 'CGR-PRO-0007',
        site: 'CGR',
        servico: 'Placa torta',
        obs: 'Inclinada',
        coord: const CoordenadaLida(lat: -20.464835, lon: -54.564680, formato: 'gps', casas: 6),
        fotoBase64: fotoMinimaB64,
      );

      expect(res['ok'], isTrue);
      expect(res['woNo'], 39501);
      expect(res['obsGravada'], isTrue);
      expect(res['fotoAnexada'], isTrue);

      // SEC-08: nunca mandar $select em ReportInWorkOrderHandling
      expect(
        gw.chamadas.any(
          (c) => c.endpoint.contains('ReportInWorkOrderHandling.svc/ActiveSeparateSet') && c.endpoint.contains(r'$select'),
        ),
        isFalse,
      );

      // Foto vinculada em WorkOrder (não ActiveSeparate) + binário enviado
      final chamadaMedia = gw.chamadas.firstWhere(
        (c) => c.endpoint == 'TechPortalTaskExecution.svc/CreateAndConnectMedia',
      );
      final bodyMedia = chamadaMedia.corpo as Map;
      expect(bodyMedia['LogicalUnitName'], 'WorkOrder');
      expect(bodyMedia['KeyRef'], 'WO_NO=39501^');
      expect(gw.chamadasBinarias.length, 1);
      expect(gw.chamadasBinarias.first.endpoint, 'TechPortalTaskExecution.svc/MediaItemSet(ItemId=77112)/MediaObject');
    });

    test('BUG-004 (fallback): abrirOsPlaca cai para MaintEngApp.svc/ActiveSeparateSet sem Company/ConnectionType', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          final bloqueado = _simularBloqueio403Tecnico(ep);
          if (bloqueado != null) return bloqueado;

          if (ep.startsWith('TechPortalTaskExecution.svc/NewWorkSet')) {
            return {'ok': false, 'status': 500, 'erro': 'Erro temporário'};
          }
          if (metodo == 'POST' && ep == 'MaintEngApp.svc/ActiveSeparateSet') {
            return {'ok': true, 'status': 201, 'json': {'WoNo': 39502}};
          }
          if (metodo == 'GET' && ep == 'ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=39502)') {
            return {'ok': true, 'status': 200, 'json': {'WoNo': 39502, '@odata.etag': 'W/"wo-2"'}};
          }
          if (metodo == 'PATCH' && ep == 'ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=39502)') {
            return {'ok': true, 'status': 200, 'json': {'WoNo': 39502}};
          }
          return {'ok': false, 'status': 404, 'erro': 'Not found'};
        },
      );

      final res = await PlacasService(ifs: gw).abrirOsPlaca(
        tag: 'CGR-PRO-0007',
        servico: 'Troca de placa',
        obs: 'Teste fallback',
      );
      expect(res['ok'], isTrue);
      expect(res['woNo'], 39502);

      final postMaint = gw.chamadas.firstWhere(
        (c) => c.metodo == 'POST' && c.endpoint == 'MaintEngApp.svc/ActiveSeparateSet',
      );
      final corpoMaint = postMaint.corpo as Map;
      expect(corpoMaint.containsKey('Company'), isFalse);
      expect(corpoMaint.containsKey('ConnectionType'), isFalse);
    });

    test('BUG-004 (cancelamento): excluirOsIfs exclui por ReportInWorkOrderHandling ou cancela por MaintEngApp', () async {
      final gwDelete = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          final bloqueado = _simularBloqueio403Tecnico(ep);
          if (bloqueado != null) return bloqueado;

          if (metodo == 'GET' && ep == 'ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=39501)') {
            return {'ok': true, 'status': 200, 'json': {'@odata.etag': 'W/"del-1"'}};
          }
          if (metodo == 'DELETE' && ep == 'ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=39501)') {
            return {'ok': true, 'status': 204, 'json': {}};
          }
          return {'ok': false, 'status': 404, 'erro': 'Not found'};
        },
      );
      expect(await PlacasService(ifs: gwDelete).excluirOsIfs(39501), isTrue);
      expect(
        gwDelete.chamadas.any(
          (c) => c.endpoint.contains('ReportInWorkOrderHandling.svc/ActiveSeparateSet') && c.endpoint.contains(r'$select'),
        ),
        isFalse,
      );

      // Fallback para MaintEngApp ActiveSeparate_Cancel
      final gwCancel = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          final bloqueado = _simularBloqueio403Tecnico(ep);
          if (bloqueado != null) return bloqueado;

          if (ep.startsWith('ReportInWorkOrderHandling.svc/ActiveSeparateSet')) {
            return {'ok': false, 'status': 403, 'erro': 'Denied delete'};
          }
          if (metodo == 'GET' && ep == 'MaintEngApp.svc/ActiveSeparateSet(WoNo=39502)?\$select=WoNo') {
            return {'ok': true, 'status': 200, 'json': {'WoNo': 39502, '@odata.etag': 'W/"can-2"'}};
          }
          if (metodo == 'POST' && ep == 'MaintEngApp.svc/ActiveSeparateSet(WoNo=39502)/IfsApp.MaintEngApp.ActiveSeparate_Cancel') {
            return {'ok': true, 'status': 200, 'json': {}};
          }
          return {'ok': false, 'status': 404, 'erro': 'Not found'};
        },
      );
      expect(await PlacasService(ifs: gwCancel).excluirOsIfs(39502), isTrue);
    });

    test('BUG-002 (criação placa): retorna permissaoNegada claro no perfil técnico e cria completo quando MSG_FULL', () async {
      final gwTec = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          final bloqueado = _simularBloqueio403Tecnico(ep);
          if (bloqueado != null) return bloqueado;
          if (metodo == 'GET' && ep.startsWith('MaintEngApp.svc/MapPositionSet')) {
            return {'ok': true, 'status': 200, 'json': {'value': []}};
          }
          if (metodo == 'GET' && ep.startsWith('MaintEngApp.svc/EquipmentObjectSet')) {
            return {'ok': true, 'status': 200, 'json': {'value': [{'MchCode': 'CGR-PRO-0080'}]}};
          }
          return {'ok': false, 'status': 404, 'erro': 'Not found'};
        },
      );

      final resTec = await PlacasService(ifs: gwTec).criarPlacaCompleta(
        regiao: kRegioes.first,
        coord: const CoordenadaLida(lat: -20.464000, lon: -54.564000, formato: 'gps', casas: 6),
        raioMesmaM: 25.0,
        nota: 'Nova',
        aoPasso: (_) {},
      );
      expect(resTec['ok'], isFalse);
      expect(resTec['permissaoNegada'], isTrue);
      expect(resTec['erro'].toString(), contains('MSG_TEC_AURENA'));

      // Agora perfil supervisor (MSG_FULL) cria placa inteira + foto
      final gwFull = FakeIfsGateway(
        usuarioSessao: 'SUPERVISOR',
        onHttp: (metodo, ep, corpo) {
          if (metodo == 'GET' && ep.startsWith('MaintEngApp.svc/MapPositionSet')) {
            return {'ok': true, 'status': 200, 'json': {'value': []}};
          }
          if (metodo == 'GET' && ep.startsWith('MaintEngApp.svc/EquipmentObjectSet')) {
            return {'ok': true, 'status': 200, 'json': {'value': [{'MchCode': 'CGR-PRO-0080'}]}};
          }
          if (metodo == 'POST' && ep == 'FunctionalObjectHandling.svc/EquipmentFunctionalSet') {
            return {'ok': true, 'status': 201, 'json': {'MchCode': 'CGR-PRO-0081'}};
          }
          if (metodo == 'POST' && ep == 'LocationHandling.svc/LocationSet') {
            return {'ok': true, 'status': 201, 'json': {'LocationId': 'CGR-PRO-0081'}};
          }
          if (metodo == 'POST' && ep.contains('LocationAddressArray')) {
            return {'ok': true, 'status': 201, 'json': {}};
          }
          if (metodo == 'PATCH' && ep.startsWith('FunctionalObjectHandling.svc/EquipmentFunctionalSet')) {
            return {'ok': true, 'status': 200, 'json': {}};
          }
          if (metodo == 'POST' && ep == 'MapPositionsHandling.svc/MapPositionSet') {
            return {'ok': true, 'status': 201, 'json': {'PositionId': 55001}};
          }
          if (metodo == 'POST' && ep == 'TechPortalTaskExecution.svc/CreateAndConnectMedia') {
            return {'ok': true, 'status': 200, 'json': {'ItemId': 88001}};
          }
          if (metodo == 'GET' && ep.contains('MediaItemSet(ItemId=88001)')) {
            return {'ok': true, 'status': 200, 'json': {'ItemId': 88001, '@odata.etag': 'W/"m-88"'}};
          }
          return {'ok': true, 'status': 200, 'json': {}};
        },
      );

      final resFull = await PlacasService(ifs: gwFull).criarPlacaCompleta(
        regiao: kRegioes.first,
        coord: const CoordenadaLida(lat: -20.464000, lon: -54.564000, formato: 'gps', casas: 6),
        raioMesmaM: 25.0,
        nota: 'Nova completa',
        fotoBase64: fotoMinimaB64,
        aoPasso: (_) {},
      );
      expect(resFull['ok'], isTrue);
      expect(resFull['tag'], 'CGR-PRO-0081');
      expect(resFull['fotoAnexada'], isTrue);
    });

    test('BUG-005: MedidasRdsService.buscarEstacoesNoIfs consulta MaintEngApp.svc/EquipmentObjectSet primeiro quando desktop dá 403', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, ep, corpo) {
          final bloqueado = _simularBloqueio403Tecnico(ep);
          if (bloqueado != null) return bloqueado;

          if (metodo == 'GET' && ep.startsWith('MaintEngApp.svc/EquipmentObjectSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'Contract': 'CGR',
                    'MchCode': 'CGR2-ERS-99',
                    'MchName': 'Estação Teste 99',
                    'SupMchCode': 'CGR-REDE',
                  },
                ],
              },
            };
          }
          return {'ok': false, 'status': 404, 'erro': 'Not found'};
        },
      );

      final rds = MedidasRdsService(ifs: gw);
      final lista = await rds.buscarEstacoesNoIfs('CGR2-ERS-99');
      expect(lista.length, 1);
      expect(lista.first.tagPadrao, 'CGR2-ERS-99');
      expect(gw.chamadas.first.endpoint.startsWith('MaintEngApp.svc/EquipmentObjectSet'), isTrue);
    });
  });
}
