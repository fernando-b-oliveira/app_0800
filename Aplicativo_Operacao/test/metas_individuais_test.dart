import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app_ifs_flutter/core/theme/app_theme.dart';
import 'package:app_ifs_flutter/features/metas/data/metas_service.dart';
import 'package:app_ifs_flutter/features/metas/domain/metas_regras.dart';
import 'package:app_ifs_flutter/features/metas/presentation/metas_screen.dart';
import 'package:app_ifs_flutter/features/metas/presentation/widgets/metas_data_input.dart';

import 'helpers/fake_ifs_gateway.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Módulo Minhas Metas (CA-M01..CA-M05)', () {
    test('CA-M02: paridade de regras (viagem OK, sem viagem, > 8h, in loco, exceção)', () {
      final registros = <Map<String, dynamic>>[
        // Tarefa 100: Travel OK (0.5h) + Work OK (1.2h)
        {
          'ClockingSeq': 1,
          'TaskSeq': 100,
          'ClockingCategory': 'Travel',
          'EmployeeId': 'FERNANDO',
          'StartTime': '2026-05-07T08:00:00Z',
          'StopTime': '2026-05-07T08:30:00Z',
          'WorkHours': 0.5,
          'Site': 'CGR',
          'TaskDescription': 'Inspeção EMRP',
          'OrganizationId': 'OCGR',
          'TaskSeqRef': {'WorkTypeId': 'INSP'},
        },
        {
          'ClockingSeq': 2,
          'TaskSeq': 100,
          'ClockingCategory': 'Work',
          'EmployeeId': 'FERNANDO',
          'StartTime': '2026-05-07T08:30:00Z',
          'StopTime': '2026-05-07T09:42:00Z',
          'WorkHours': 1.2,
          'Site': 'CGR',
          'TaskDescription': 'Inspeção EMRP',
          'OrganizationId': 'OCGR',
        },
        // Tarefa 101: Work sem Travel => Serviço sem viagem
        {
          'ClockingSeq': 3,
          'TaskSeq': 101,
          'ClockingCategory': 'Work',
          'EmployeeId': 'FERNANDO',
          'StartTime': '2026-05-08T10:00:00Z',
          'StopTime': '2026-05-08T11:00:00Z',
          'WorkHours': 1.0,
          'Site': 'CGR',
          'TaskDescription': 'Manutenção válvula',
          'OrganizationId': 'OCGR',
        },
        // Tarefa 102: In loco (Sobreaviso) sem Travel e 4h Work => inLoco não exige viagem
        {
          'ClockingSeq': 4,
          'TaskSeq': 102,
          'ClockingCategory': 'Work',
          'EmployeeId': 'FERNANDO',
          'StartTime': '2026-05-09T08:00:00Z',
          'StopTime': '2026-05-09T12:00:00Z',
          'WorkHours': 4.0,
          'Site': 'CGR',
          'TaskDescription': 'Sobreaviso fim de semana',
          'OrganizationId': 'OCGR',
        },
        // Tarefa 202189 (exceção) com 10h => válida
        {
          'ClockingSeq': 5,
          'TaskSeq': 202189,
          'ClockingCategory': 'Travel',
          'EmployeeId': 'FERNANDO',
          'StartTime': '2026-05-10T08:00:00Z',
          'StopTime': '2026-05-10T18:00:00Z',
          'WorkHours': 10.0,
          'Site': 'CGR',
          'TaskDescription': 'Bug antigo',
          'OrganizationId': 'OCGR',
        },
        // Registro de outro técnico deve ser descartado
        {
          'ClockingSeq': 6,
          'TaskSeq': 999,
          'ClockingCategory': 'Travel',
          'EmployeeId': 'OUTRO',
          'StartTime': '2026-05-10T08:00:00Z',
          'StopTime': '2026-05-10T09:00:00Z',
          'WorkHours': 1.0,
          'Site': 'CGR',
          'TaskDescription': 'Outro técnico',
          'OrganizationId': 'OCGR',
        },
      ];

      final analisados = analisarApontamentosMeta(registros, filtroEmployeeId: 'FERNANDO');
      expect(analisados, hasLength(5));
      expect(analisados.every((a) => a.tom == 'FERNANDO'), isTrue);

      final ind = calcularIndicadoresMeta(analisados);
      expect(ind.viagensOk, 2); // 100 + 202189
      expect(ind.viagensErro, 0);
      expect(ind.servicosOk, 2); // 100 + 102 (sobreaviso)
      expect(ind.servicosErro, 1); // 101 (sem viagem)
      expect(ind.servicosSemViagem, 1);
      // Alcance = 2 / (2 + 0 + 1) = 66.666...%
      expect(ind.pctMeta, closeTo(66.67, 0.05));
      expect(nivelMeta(ind.pctMeta).chave, 'abaixo');
      expect(nivelMeta(80.0).chave, 'acima');
      expect(nivelMeta(75.0).chave, 'alcancada');
      expect(nivelMeta(70.0).chave, 'minima');
    });

    test('CA-M01 & CA-M04: consulta filtrada por EmployeeId e cache isolado por usuário', () async {
      final urls = <String>[];
      final fake = FakeIfsGateway(
        onHttp: (metodo, ep, _) {
          urls.add(ep);
          return {
            'ok': true,
            'status': 200,
            'json': {
              'value': [
                {
                  'ClockingSeq': 11,
                  'TaskSeq': 300,
                  'ClockingCategory': 'Travel',
                  'EmployeeId': 'FERNANDO',
                  'StartTime': '2026-06-01T08:00:00Z',
                  'StopTime': '2026-06-01T08:30:00Z',
                  'WorkHours': 0.5,
                  'Site': 'CGR',
                  'TaskDescription': 'Rota CGR',
                  'OrganizationId': 'OCGR',
                },
                {
                  'ClockingSeq': 12,
                  'TaskSeq': 301,
                  'ClockingCategory': 'Travel',
                  'EmployeeId': 'MARCOSA',
                  'StartTime': '2026-06-01T08:00:00Z',
                  'StopTime': '2026-06-01T08:30:00Z',
                  'WorkHours': 0.5,
                  'Site': 'CGR',
                  'TaskDescription': 'Outro',
                  'OrganizationId': 'OCGR',
                },
              ],
            },
          };
        },
      );

      final svc = MetasService(ifs: fake);
      final res = await svc.carregarMetas(employeeId: 'fernando', ano: 2026, forcarRede: true);

      expect(urls.single, contains('WorkTaskClockingsHandling.svc/JtTaskClockingSet'));
      expect(urls.single, isNot(contains('\$top=500')));
      expect(Uri.decodeFull(urls.single), contains("EmployeeId eq 'FERNANDO'"));
      expect(res.apontamentos, hasLength(1));
      expect(res.apontamentos.first.tom, 'FERNANDO');

      // Cache existe para FERNANDO mas não vaza para MARCOSA
      final cacheFernando = await svc.lerCache(employeeId: 'FERNANDO', ano: 2026);
      final cacheMarcos = await svc.lerCache(employeeId: 'MARCOSA', ano: 2026);
      expect(cacheFernando, isNotNull);
      expect(cacheMarcos, isNull);
    });

    testWidgets('CA-M03 & CA-M05: MetasScreen renderiza em 360x640 a 1.3x sem overflow e sem filtros de técnico/site', (tester) async {
      final fake = FakeIfsGateway(
        onHttp: (_, __, ___) => {
          'ok': true,
          'status': 200,
          'json': {
            'value': [
              {
                'ClockingSeq': 21,
                'TaskSeq': 400,
                'ClockingCategory': 'Travel',
                'EmployeeId': 'FERNANDO',
                'StartTime': '2026-05-10T09:00:00Z',
                'StopTime': '2026-05-10T09:30:00Z',
                'WorkHours': 0.5,
                'Site': 'CGR',
                'TaskDescription': 'Inspeção CGR',
                'OrganizationId': 'OCGR',
              },
              {
                'ClockingSeq': 22,
                'TaskSeq': 401,
                'ClockingCategory': 'Work',
                'EmployeeId': 'FERNANDO',
                'StartTime': '2026-05-11T09:00:00Z',
                'StopTime': '2026-05-11T10:00:00Z',
                'WorkHours': 1.0,
                'Site': 'CGR',
                'TaskDescription': 'Reparo sem viagem',
                'OrganizationId': 'OCGR',
              },
            ],
          },
        },
      );
      final svc = MetasService(ifs: fake);

      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          builder: (ctx, child) => MediaQuery(
            data: MediaQuery.of(ctx).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: Scaffold(
            body: MetasScreen(
              employeeId: 'FERNANDO',
              modoOffline: false,
              service: svc,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Minhas Metas · FERNANDO'), findsOneWidget);
      expect(find.text('ALCANCE DA META · FERNANDO'), findsOneWidget);
      expect(find.text('TÉCNICO (TOM)'), findsNothing);
      expect(find.text('SETOR'), findsNothing);
      expect(find.text('Desde 01/04'), findsOneWidget);
      expect(find.text('DE '), findsOneWidget);
      expect(find.text('ATÉ '), findsOneWidget);

      await tester.tap(find.text('Desde 01/04'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final listScrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(find.text('Viagens OK'), 150, scrollable: listScrollable);
      expect(find.text('Viagens OK'), findsOneWidget);
      expect(find.text('Serviços OK'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('Serviço sem viagem'), 200, scrollable: listScrollable);
      expect(find.text('Serviço sem viagem'), findsOneWidget);
    });

    test('CA-M01b: paginação @odata.nextLink e fallback 400 sem OrganizationId / \$expand', () async {
      final chamadas = <String>[];
      var n = 0;
      final fake = FakeIfsGateway(
        onHttp: (metodo, ep, _) {
          chamadas.add(ep);
          n++;
          if (n == 1) {
            return {'ok': false, 'status': 400, 'erro': 'OrganizationId not supported'};
          }
          if (n == 2) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'ClockingSeq': 101,
                    'TaskSeq': 501,
                    'ClockingCategory': 'Travel',
                    'EmployeeId': 'FERNANDO',
                    'StartTime': '2026-03-01T08:00:00Z',
                    'StopTime': '2026-03-01T08:30:00Z',
                    'WorkHours': 0.5,
                    'OrganizationId': 'OCGR',
                  },
                ],
                '@odata.nextLink':
                    'https://erp.exemplo.com.br:48080/main/ifsapplications/projection/v1/WorkTaskClockingsHandling.svc/JtTaskClockingSet?\$skiptoken=500',
              },
            };
          }
          return {
            'ok': true,
            'status': 200,
            'json': {
              'value': [
                {
                  'ClockingSeq': 102,
                  'TaskSeq': 501,
                  'ClockingCategory': 'Work',
                  'EmployeeId': 'FERNANDO',
                  'StartTime': '2026-03-01T08:30:00Z',
                  'StopTime': '2026-03-01T09:30:00Z',
                  'WorkHours': 1.0,
                  'OrganizationId': 'OCGR',
                },
              ],
            },
          };
        },
      );

      final svc = MetasService(ifs: fake);
      final res = await svc.carregarMetas(employeeId: 'FERNANDO', ano: 2026, forcarRede: true);

      expect(chamadas, hasLength(3));
      expect(chamadas.last, startsWith('WorkTaskClockingsHandling.svc/JtTaskClockingSet?\$skiptoken=500'));
      expect(res.apontamentos, hasLength(2));
      expect(calcularIndicadoresMeta(res.apontamentos).pctMeta, 100.0);
    });

    test('CA-M06: máscara automática DD/MM/AAAA e validação de data real', () {
      final fmt = MascaraDataPtBrFormatter();
      final res = fmt.formatEditUpdate(
        TextEditingValue.empty,
        const TextEditingValue(text: '01042026'),
      );
      expect(res.text, '01/04/2026');
      expect(parseDataPtBrEstrita('01/04/2026'), DateTime(2026, 4, 1));
      expect(parseDataPtBrEstrita('55/55/5555'), isNull);
      expect(parseDataPtBrEstrita('31/02/2026'), isNull);
    });

    testWidgets('CA-M07: filtro salvo com Até Hoje atualiza automaticamente para o dia atual ao reabrir', (tester) async {
      final hoje = DateTime.now();
      SharedPreferences.setMockInitialValues({
        'metas_filtro_periodo_v1_FERNANDO': jsonEncode({
          'ano': hoje.year,
          'periodo': 'PERS',
          'deIso': DateTime(hoje.year, 4, 1).toIso8601String(),
          'ateIso': DateTime(hoje.year, 4, 2).toIso8601String(), // data antiga simulando "ontem"
          'ateHoje': true,
        }),
      });
      final fake = FakeIfsGateway(
        onHttp: (_, __, ___) => {'ok': true, 'status': 200, 'json': {'value': []}},
      );
      final svc = MetasService(ifs: fake);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: MetasScreen(employeeId: 'FERNANDO', modoOffline: false, service: svc),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('01/04/${hoje.year}'), findsOneWidget);
      expect(find.text(formatarDataPtBr(hoje)), findsOneWidget);
    });
  });
}
