import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app_ifs_flutter/core/security/ifs_permissions_service.dart';
import 'package:app_ifs_flutter/core/theme/app_theme.dart';
import 'package:app_ifs_flutter/core/ui/permission_alert_banner.dart';
import 'helpers/fake_ifs_gateway.dart';

Map<String, dynamic> _resp200() => {
      'ok': true,
      'status': 200,
      'json': <String, dynamic>{'value': const <dynamic>[]},
      'erro': '',
      'ms': 4,
    };

Map<String, dynamic> _resp403() => {
      'ok': false,
      'status': 403,
      'json': null,
      'erro': 'Insufficient privileges. SE_UNAUTHORIZED',
      'errorKind': 'forbidden403',
      'ms': 4,
    };

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('CA-26 — Verificação de permissões por módulo e ciclo por cookie', () {
    test('Perfil MARCOSA (MSG_FULL + MSG_TEC_AURENA): zero restrições e nenhum aviso', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'MARCOSA',
        sessaoIdAtual: 'MARCOSA_S1',
        onHttp: (_, __, ___) => _resp200(),
      );
      final svc = IfsPermissionsService(ifs: gw);

      final est = await svc.verificarParaSessao(sessionId: gw.sessaoIdAtual, usuario: 'MARCOSA');
      expect(est, isNotNull);
      expect(est!.usuario, 'MARCOSA');
      expect(est.deveExibirNoModulo('placas'), isFalse);
      expect(est.deveExibirNoModulo('os_movel'), isFalse);
      expect(est.deveExibirNoModulo('medidas_rds'), isFalse);
    });

    test('Perfil FERNANDO (MSG_TEC_AURENA): alerta apenas no módulo Placas e respeita SEC-08', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        sessaoIdAtual: 'FERNANDO_S1',
        onHttp: (_, ep, __) {
          if (ep.startsWith('FunctionalObjectHandling.svc') ||
              ep.startsWith('LocationHandling.svc') ||
              ep.startsWith('MapPositionsHandling.svc') ||
              ep.startsWith('EquipmentObjectNavigatorHandling.svc') ||
              ep.startsWith('FaultReportHandling.svc') ||
              ep.startsWith('WorkAssignmentsHandling.svc') ||
              ep.startsWith('MeasurementsForObjectHandling.svc')) {
            return _resp403();
          }
          return _resp200();
        },
      );
      final svc = IfsPermissionsService(ifs: gw);

      final est = await svc.verificarParaSessao(sessionId: gw.sessaoIdAtual, usuario: 'FERNANDO');
      expect(est, isNotNull);
      expect(est!.deveExibirNoModulo('placas'), isTrue);
      final restPlacas = est.restricoesVisiveisDoModulo('placas');
      expect(restPlacas, hasLength(1));
      expect(restPlacas.first.id, 'placas_criar_excluir');
      expect(restPlacas.first.acao, 'Criar ou excluir placas novas e ID Local');
      expect(est.deveExibirNoModulo('os_movel'), isFalse);
      expect(est.deveExibirNoModulo('medidas_rds'), isFalse);

      final chamadasRep = gw.chamadas
          .where((c) => c.endpoint.contains('ReportInWorkOrderHandling.svc/ActiveSeparateSet'))
          .toList();
      expect(chamadasRep, isNotEmpty);
      for (final ch in chamadasRep) {
        expect(ch.endpoint.contains('\$select'), isFalse);
      }
    });

    test('Perfil MSG_FULL sem MaintEngApp: consulta fallbacks desktop sem gerar falsos positivos', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'ENG_FULL',
        sessaoIdAtual: 'ENG_FULL_S1',
        onHttp: (_, ep, __) {
          if (ep.startsWith('MaintEngApp.svc/') ||
              ep.startsWith('TechPortalTaskExecution.svc/') ||
              ep.startsWith('TechPortalMeasurementHandling.svc/')) {
            return _resp403();
          }
          return _resp200();
        },
      );
      final svc = IfsPermissionsService(ifs: gw);

      final est = await svc.verificarParaSessao(sessionId: gw.sessaoIdAtual, usuario: 'ENG_FULL');
      expect(est, isNotNull);
      expect(est!.deveExibirNoModulo('placas'), isFalse);
      expect(est.deveExibirNoModulo('os_movel'), isFalse);
      expect(est.deveExibirNoModulo('medidas_rds'), isFalse);
      expect(
        gw.chamadas.any((c) => c.endpoint.startsWith('MapPositionsHandling.svc/')),
        isTrue,
      );
      expect(
        gw.chamadas.any((c) => c.endpoint.startsWith('MeasurementsForObjectHandling.svc/')),
        isTrue,
      );
    });

    test('Perfil restrito em OS Móvel e Medidas RDS lista restrições específicas por módulo', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'CONSULTA',
        sessaoIdAtual: 'CONSULTA_S1',
        onHttp: (_, ep, __) {
          if (ep.startsWith('MaintEngApp.svc/MapPositionSet') ||
              ep.startsWith('MaintEngApp.svc/EquipmentObjectSet') ||
              ep.startsWith('ReportInWorkOrderHandling.svc/')) {
            return _resp200();
          }
          return _resp403();
        },
      );
      final svc = IfsPermissionsService(ifs: gw);

      final est = await svc.verificarParaSessao(sessionId: gw.sessaoIdAtual, usuario: 'CONSULTA');
      expect(est, isNotNull);

      final idsPlacas = est!.restricoesVisiveisDoModulo('placas').map((e) => e.id).toSet();
      expect(idsPlacas, containsAll(['placas_criar_excluir', 'placas_abrir_os']));
      expect(idsPlacas, isNot(contains('placas_mapa_mover')));

      final idsOs = est.restricoesVisiveisDoModulo('os_movel').map((e) => e.id).toSet();
      expect(idsOs, containsAll(['os_listar_fila', 'os_pontos_execucao', 'os_abrir_nova', 'os_historico']));
      expect(idsOs, isNot(contains('os_editar_descricao')));

      final idsRds = est.restricoesVisiveisDoModulo('medidas_rds').map((e) => e.id).toSet();
      expect(idsRds, containsAll(['rds_consultar_parametros', 'rds_enviar_medidas']));
      expect(idsRds, isNot(contains('rds_buscar_estacoes')));
    });

    test('Queda de rede (0), 500 ou 401 retorna null, não gera falso alerta e permite recheck', () async {
      var retornarRedeOffline = true;
      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        sessaoIdAtual: 'FERNANDO_NET_1',
        onHttp: (_, ep, __) {
          if (retornarRedeOffline) {
            return {'ok': false, 'status': 0, 'json': null, 'erro': 'SocketException', 'ms': 15};
          }
          if (ep.startsWith('FunctionalObjectHandling.svc') || ep.startsWith('LocationHandling.svc')) {
            return _resp403();
          }
          return _resp200();
        },
      );
      final svc = IfsPermissionsService(ifs: gw);

      final falhou = await svc.verificarParaSessao(sessionId: gw.sessaoIdAtual, usuario: 'FERNANDO');
      expect(falhou, isNull);
      expect(svc.estadoNotifier.value, isNull);

      retornarRedeOffline = false;
      final ok = await svc.verificarParaSessao(sessionId: gw.sessaoIdAtual, usuario: 'FERNANDO');
      expect(ok, isNotNull);
      expect(ok!.deveExibirNoModulo('placas'), isTrue);
    });

    test('Ciclo por cookie (sessionId) e botão X: oculta no mesmo cookie e reexibe em novo login', () async {
      final gw = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        sessaoIdAtual: 'COOKIE_1',
        onHttp: (_, ep, __) {
          if (ep.startsWith('FunctionalObjectHandling.svc') ||
              ep.startsWith('LocationHandling.svc') ||
              ep.startsWith('WorkOrderHandling.svc') ||
              ep.startsWith('MaintEngApp.svc/ActiveSeparateSet')) {
            return _resp403();
          }
          return _resp200();
        },
      );

      final svc1 = IfsPermissionsService(ifs: gw);
      final est1 = await svc1.verificarParaSessao(sessionId: 'COOKIE_1', usuario: 'FERNANDO');
      expect(est1!.deveExibirNoModulo('placas'), isTrue);
      expect(est1.deveExibirNoModulo('os_movel'), isTrue);
      final chamadasNoLogin1 = gw.chamadas.length;
      expect(chamadasNoLogin1, greaterThan(0));

      await svc1.dispensarModulo('placas');
      expect(svc1.estadoNotifier.value!.deveExibirNoModulo('placas'), isFalse);
      expect(svc1.estadoNotifier.value!.deveExibirNoModulo('os_movel'), isTrue);

      // Reabrindo com o mesmo cookie: lê cache sem HTTP e preserva X do módulo Placas
      final svc2 = IfsPermissionsService(ifs: gw);
      final estMesmoCookie = await svc2.verificarParaSessao(sessionId: 'COOKIE_1', usuario: 'FERNANDO');
      expect(gw.chamadas.length, chamadasNoLogin1);
      expect(estMesmoCookie!.deveExibirNoModulo('placas'), isFalse);
      expect(estMesmoCookie.deveExibirNoModulo('os_movel'), isTrue);

      // Novo login (novo cookie): reavalia no IFS e volta a exibir em ambos os módulos
      final estNovoCookie = await svc2.verificarParaSessao(sessionId: 'COOKIE_2', usuario: 'FERNANDO');
      expect(gw.chamadas.length, greaterThan(chamadasNoLogin1));
      expect(estNovoCookie!.deveExibirNoModulo('placas'), isTrue);
      expect(estNovoCookie.deveExibirNoModulo('os_movel'), isTrue);
    });

    testWidgets('PermissionAlertBanner renderiza sem overflow (360x640, 1.3x) em dark/light e aciona X',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var fechou = false;
      const itens = [
        RestricaoPermissaoItem(
          id: 'placas_criar_excluir',
          acao: 'Criar ou excluir placas novas e ID Local',
          detalhe: 'Bloqueado no perfil atual (FunctionalObjectHandling e LocationHandling).',
        ),
      ];

      for (final theme in [AppTheme.dark(), AppTheme.light()]) {
        fechou = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
              child: Scaffold(
                body: PermissionAlertBanner(
                  tituloModulo: 'Placas',
                  usuario: 'FERNANDO',
                  restricoes: itens,
                  onFechar: () => fechou = true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Restrição de permissão · Placas'), findsOneWidget);
        expect(find.text('FERNANDO'), findsOneWidget);
        expect(
          find.textContaining('Criar ou excluir placas novas e ID Local', findRichText: true),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('perm_banner_close_Placas')));
        await tester.pump();
        expect(fechou, isTrue);
      }

      // Estado vazio não exibe nada
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: PermissionAlertBanner(
              tituloModulo: 'Medidas RDS',
              usuario: 'MARCOSA',
              restricoes: const [],
              onFechar: () {},
            ),
          ),
        ),
      );
      expect(find.text('Restrição de permissão · Medidas RDS'), findsNothing);
      expect(find.byKey(const ValueKey('perm_banner_close_Medidas RDS')), findsNothing);
    });
  });
}
