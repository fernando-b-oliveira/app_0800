import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_ifs_flutter/core/logging/app_logger.dart';
import 'package:app_ifs_flutter/core/platform/energia_notificacao_service.dart';
import 'package:app_ifs_flutter/core/ui/sync_status_bar.dart';
import 'package:app_ifs_flutter/core/ui/terminal_diagnostico_sheet.dart';
import 'package:app_ifs_flutter/core/ui/top_notification_banner.dart';
import 'package:app_ifs_flutter/features/medidas_rds/domain/estacoes_primordiais.dart';
import 'package:app_ifs_flutter/features/medidas_rds/presentation/widgets/station_measurement_form.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/formatar_falha_campo.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/os_offline_models.dart';
import 'package:app_ifs_flutter/features/os_movel/presentation/os_offline_card.dart';
import 'package:app_ifs_flutter/main.dart';

Widget _envelopeCompacto(Widget child) {
  return MaterialApp(
    theme: ThemeData.dark(useMaterial3: true),
    home: MediaQuery(
      data: const MediaQueryData(
        size: Size(360, 640),
        textScaler: TextScaler.linear(1.3),
      ),
      child: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(8),
          child: child,
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('PlacasApp smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const PlacasApp());
    expect(find.text('MSGÁS SERVIÇO DE CAMPO'), findsOneWidget);
  });

  testWidgets('SyncStatusBar renderiza sem overflow em 360x640 com fonte 1.3x', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var clicouSync = false;
    await tester.pumpWidget(
      _envelopeCompacto(
        SyncStatusBar(
          offlineOuCache: true,
          osOfflineCount: 2,
          outboxCount: 3,
          cacheAtualizadoEmIso: '2026-11-30T10:30:00',
          onSincronizar: () => clicouSync = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('Sincronizar OS'), findsOneWidget);
    await tester.tap(find.textContaining('Sincronizar OS'));
    expect(clicouSync, isTrue);
  });

  testWidgets('OsOfflineCard renderiza expandido sem overflow em 360x640 com fonte 1.3x', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const reg = OsOfflineRegistro(
      localId: 'OFF-TESTE-01',
      criadoEmIso: '2026-11-30T09:00:00',
      atualizadoEmIso: '2026-11-30T09:10:00',
      modoAbertura: ModoAberturaOs.chamado0800,
      diretriz: '0800 - Cheiro de gás na Av. Afonso Pena',
      site: 'CGR',
      orgCode: 'OCGR',
      workTypeId: '0800',
      tecnico: TecnicoMovel(
        site: 'CGR',
        orgCode: 'OCGR',
        company: 'MSGAS',
        employeeId: 'FERNANDO',
        resourceId: 'FERNANDO',
        resourceSeq: 300,
      ),
      relatoCampo: 'Relato inicial registrado sem sinal',
      finalizadaOffline: false,
      tarefas: [
        TarefaOfflineLocal(
          localId: 'TAR_1',
          orderNo: 10,
          description: 'Inspecionar ramal',
          falhasPainel: ['Vazamento na união'],
        ),
      ],
    );

    await tester.pumpWidget(
      _envelopeCompacto(
        OsOfflineCard(
          registro: reg,
          aberta: true,
          onToggle: () {},
          onAtualizar: (_) {},
          onSincronizarAgora: () {},
          onExcluir: () {},
          onMsg: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('OS OFFLINE'), findsWidgets);
    expect(find.textContaining('Detalhes técnicos da OS Offline'), findsOneWidget);
  });

  testWidgets('StationMeasurementForm mantém SIOP fora do CV e 5 campos CV na ordem 1..5 sem overflow', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const params = [
      ParametroRds(codigo: 'P_ENT', nome: 'Pressão de Entrada', unidade: 'bar', testPointPadrao: '1', testPntSeq: 1),
      ParametroRds(codigo: 'S_A', nome: 'Leitura SIOP', unidade: 'm3', testPointPadrao: '1', testPntSeq: 2),
      ParametroRds(codigo: 'TB', nome: 'Bateria CV', unidade: '%', testPointPadrao: '1', testPntSeq: 7),
      ParametroRds(codigo: 'V_COR', nome: 'Volume Corrigido', unidade: 'm3', testPointPadrao: '1', testPntSeq: 3),
      ParametroRds(codigo: 'T_MED', nome: 'Temperatura CV', unidade: 'C', testPointPadrao: '1', testPntSeq: 6),
      ParametroRds(codigo: 'PMED', nome: 'Pressão CV', unidade: 'bar', testPointPadrao: '1', testPntSeq: 5),
      ParametroRds(codigo: 'V_NCO', nome: 'Volume Não Corrigido', unidade: 'm3', testPointPadrao: '1', testPntSeq: 4),
    ];

    final ctrls = <String, TextEditingController>{};
    addTearDown(() {
      for (final c in ctrls.values) {
        c.dispose();
      }
    });

    await tester.pumpWidget(
      _envelopeCompacto(
        StationMeasurementForm(
          parametros: params,
          valores: const {},
          cvAbertoInicial: false,
          controllerBuilder: (p, v) => ctrls.putIfAbsent(p.chaveParametro, () => TextEditingController(text: v)),
          onAlterarValor: (_, __, ___) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    // SIOP deve estar visível fora da sanfona fechada do Corretor de Vazão
    expect(find.textContaining('SIOP'), findsWidgets);
    expect(find.textContaining('Corretor de Vazão (CV)'), findsOneWidget);
    expect(find.text('Volume Corrigido'), findsNothing);

    // Ao abrir a sanfona CV, os 5 campos aparecem na ordem exata 1..5
    await tester.tap(find.textContaining('Corretor de Vazão (CV)'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final yVolCor = tester.getTopLeft(find.text('Volume Corrigido')).dy;
    final yVolNCor = tester.getTopLeft(find.text('Volume Não Corrigido')).dy;
    final yPressCv = tester.getTopLeft(find.text('Pressão CV')).dy;
    final yTempCv = tester.getTopLeft(find.text('Temperatura CV')).dy;
    final yBatCv = tester.getTopLeft(find.text('Bateria CV')).dy;

    expect(yVolCor, lessThan(yVolNCor));
    expect(yVolNCor, lessThan(yPressCv));
    expect(yPressCv, lessThan(yTempCv));
    expect(yTempCv, lessThan(yBatCv));
  });

  testWidgets('StationMeasurementForm com SPC negativo, alerta de sanidade, MeterId e Terminal em 360x640 a 1.3x', (tester) async {
    const pSpc = ParametroRds(codigo: 'PTMAX', nome: 'Potencial Máximo', unidade: 'mV', testPointPadrao: 'PONTO DE TESTE');
    const pVol = ParametroRds(codigo: 'V_COR', nome: 'Volume Corrigido', unidade: 'm3', ultimaLeitura: '1250', meterIdRequired: true);
    final ctrls = <String, TextEditingController>{};

    await tester.pumpWidget(
      _envelopeCompacto(
        StationMeasurementForm(
          parametros: const [pSpc, pVol],
          valores: const {
            'PTMAX': ValorParametroRds(codigo: 'PTMAX', valor: '-1250'),
            'V_COR': ValorParametroRds(codigo: 'V_COR', valor: '900'),
          },
          chavesJaEnviadas: const {'PTMAX'},
          cvAbertoInicial: true,
          controllerBuilder: (p, v) => ctrls.putIfAbsent(p.chaveParametro, () => TextEditingController(text: v)),
          onAlterarValor: (_, __, ___) {},
          onAlterarMeterId: (_, __) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Já enviado'), findsOneWidget);
    expect(find.textContaining('Menor que a última'), findsOneWidget);
    expect(find.textContaining('ID do Medidor'), findsOneWidget);

    AppLogger.i.info('Teste', 'Envio OK');
    AppLogger.i.error('Teste', 'Falha simulada', erro: 'HTTP 400');
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: const MediaQuery(
          data: MediaQueryData(size: Size(360, 640), textScaler: TextScaler.linear(1.3)),
          child: Scaffold(
            body: SizedBox(
              width: 360,
              height: 600,
              child: TerminalDiagnosticoSheet(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Terminal de Execução'), findsOneWidget);
  });

  testWidgets('TopNotificationBanner renderiza confirmação de OS aberta sem overflow em 360x640 a 1.3x', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var tocou = false;
    var fechou = false;
    final aviso = AvisoTopoCampo(
      id: 'OS_38375_1',
      titulo: 'OS #38375 aberta no IFS10',
      subtitulo: '0800 - Cheiro de Gás · Já disponível em Minhas OS',
      woNo: 38375,
      em: DateTime(2026, 12, 1, 10, 30),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: MediaQuery(
          data: const MediaQueryData(size: Size(360, 640), textScaler: TextScaler.linear(1.3)),
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(8),
              child: TopNotificationBanner(
                aviso: aviso,
                onTap: () => tocou = true,
                onFechar: () => fechou = true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('OS #38375 aberta no IFS10'), findsOneWidget);
    await tester.tap(find.text('OS #38375 aberta no IFS10'));
    expect(tocou, isTrue);
    await tester.tap(find.byIcon(Icons.close_rounded));
    expect(fechou, isTrue);
  });
}
