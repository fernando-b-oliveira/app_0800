import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_ifs_flutter/core/storage/cofre_dispositivo_service.dart';
import 'package:app_ifs_flutter/core/theme/app_theme.dart';
import 'package:app_ifs_flutter/features/medidas_rds/data/medidas_rds_service.dart';
import 'package:app_ifs_flutter/features/medidas_rds/domain/estacoes_primordiais.dart';
import 'package:app_ifs_flutter/features/medidas_rds/presentation/widgets/rds_lancamentos_list.dart';

import 'helpers/fake_ifs_gateway.dart';

/// v3.6.0 — Lançamentos RDS: Pendentes × Enviados e cancelamento no IFS10 (CA-59, CA-60, CA-61).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const chCofre = MethodChannel('br.com.msgas.placas/cofre_dispositivo');

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    CofreDispositivoService().resetarParaTestes();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(chCofre, (c) async => null);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(chCofre, null);
  });

  const pEnt = ParametroRds(codigo: 'P_ENT', nome: 'Pressão Entrada', unidade: 'bar', testPointPadrao: 'RDS_PRES', testPntSeq: 3714);
  const tEnt = ParametroRds(codigo: 'T_ENT', nome: 'Temperatura Entrada', unidade: 'C', testPointPadrao: 'RDS_PRES', testPntSeq: 3715);
  LancamentoRdsOffline lanc({String id = 'RDS-36', String status = 'pendente'}) => LancamentoRdsOffline(
        id: id,
        estacaoId: 'CGR3-PS',
        estacaoNome: 'POSTO SÃO CRISTÓVÃO',
        tagPadrao: 'CGR3-PS',
        site: 'CGR',
        status: status,
        dataHoraIso: '2026-12-04T08:00:00',
        criadoEmIso: '2026-12-04T08:00:00',
        valores: {
          pEnt.chaveParametro: const ValorParametroRds(codigo: 'P_ENT', valor: '1,23'),
          tEnt.chaveParametro: const ValorParametroRds(codigo: 'T_ENT', valor: '30'),
        },
        parametrosSnapshot: const [pEnt, tEnt],
      );

  FakeIfsGateway gateway() => FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (m, ep, corpo) {
          if (m == 'POST') return {'ok': true, 'status': 204, 'json': <String, dynamic>{}};
          if (m == 'GET') return {'ok': true, 'status': 200, 'json': {'value': []}};
          return {'ok': false, 'status': 404, 'erro': 'inesperado $ep'};
        },
      );

  test('CA-60a: envio guarda o ValuesSeq confirmado de cada parâmetro (retrocompatível no JSON)', () async {
    final gw = gateway();
    final res = await MedidasRdsService(ifs: gw).enviarLancamentoParaIfs(lanc());
    expect(res.lancamentoAtualizado.status, 'enviado');
    expect(res.lancamentoAtualizado.valuesSeqPorChave.length, 2);
    final ida = LancamentoRdsOffline.fromJson(res.lancamentoAtualizado.toJson());
    expect(ida.valuesSeqPorChave, res.lancamentoAtualizado.valuesSeqPorChave);
    final legado = LancamentoRdsOffline.fromJson({'id': 'x', 'status': 'enviado', 'enviadosCodigos': ['P_ENT']});
    expect(legado.valuesSeqPorChave, isEmpty);
    expect(legado.canceladosCodigos, isEmpty);
    expect(legado.chavesCancelaveis, ['P_ENT']);
  });

  test('CA-60b: cancelar UMA medida marca IncorrectReading via TechPortal e confirma por releitura', () async {
    final gw = gateway();
    final svc = MedidasRdsService(ifs: gw);
    final enviado = (await svc.enviarLancamentoParaIfs(lanc())).lancamentoAtualizado;
    final res = await svc.cancelarMedicoesNoIfs(enviado, chaves: [pEnt.chaveParametro]);
    expect(res.okCount, 1);
    expect(res.erroCount, 0);
    final posts = gw.chamadas.where((c) => c.metodo == 'POST' && c.endpoint.endsWith('MarkAsIncorrect')).toList();
    expect(posts.single.endpoint, 'TechPortalMeasurementHandling.svc/MarkAsIncorrect');
    expect((posts.single.corpo as Map)['MeasurementType'], 'IncorrectReading');
    expect(gw.chamadas.any((c) => c.metodo == 'DELETE'), isFalse, reason: 'nunca apagar do IFS10');
    final linhaP = gw.medicoesGravadas.firstWhere((l) => l['ParameterCode'] == 'P_ENT');
    final linhaT = gw.medicoesGravadas.firstWhere((l) => l['ParameterCode'] == 'T_ENT');
    expect(linhaP['MeasurementType'], 'IncorrectReading');
    expect(linhaT['MeasurementType'], 'RecordedReading');
    expect(res.lancamentoAtualizado.status, 'enviado', reason: 'ainda resta 1 medida válida');
    expect(res.lancamentoAtualizado.chavesCancelaveis, [tEnt.chaveParametro]);
  });

  test('CA-60c: cancelar TUDO vira status cancelado e sai de Pendentes', () async {
    final gw = gateway();
    final svc = MedidasRdsService(ifs: gw);
    final enviado = (await svc.enviarLancamentoParaIfs(lanc())).lancamentoAtualizado;
    final res = await svc.cancelarMedicoesNoIfs(enviado);
    expect(res.okCount, 2);
    expect(res.lancamentoAtualizado.status, 'cancelado');
    expect(res.lancamentoAtualizado.pendenteEnvio, isFalse);
    expect(gw.medicoesGravadas.every((l) => l['MeasurementType'] == 'IncorrectReading'), isTrue);
  });

  test('CA-61a: IFS aceita (204) mas a medição continua válida → erro, não marca cancelada', () async {
    final gw = gateway();
    final svc = MedidasRdsService(ifs: gw);
    final enviado = (await svc.enviarLancamentoParaIfs(lanc())).lancamentoAtualizado;
    gw.simularPersistenciaMedicoes = false; // MarkAsIncorrect "falso" (como o do MaintEngApp)
    final res = await svc.cancelarMedicoesNoIfs(enviado, chaves: [pEnt.chaveParametro]);
    expect(res.okCount, 0);
    expect(res.erroCount, 1);
    expect(res.lancamentoAtualizado.canceladosCodigos, isEmpty);
  });

  test('CA-61b: sem rede interrompe e mantém o lançamento cancelável', () async {
    final gw = gateway();
    final svc = MedidasRdsService(ifs: gw);
    final enviado = (await svc.enviarLancamentoParaIfs(lanc())).lancamentoAtualizado;
    final offline = FakeIfsGateway(onHttp: (m, ep, c) => {'ok': false, 'status': 0, 'erro': 'SocketException: Failed host lookup'});
    final res = await MedidasRdsService(ifs: offline).cancelarMedicoesNoIfs(enviado);
    expect(res.okCount, 0);
    expect(res.erroInterrupcao, isNotNull);
    expect(res.lancamentoAtualizado.chavesCancelaveis.length, 2);
  });

  test('CA-61c: lançamento legado sem ValuesSeq é localizado por estação/parâmetro/valor/horário', () async {
    final gw = gateway();
    final svc = MedidasRdsService(ifs: gw);
    final enviado = (await svc.enviarLancamentoParaIfs(lanc())).lancamentoAtualizado;
    final legado = LancamentoRdsOffline.fromJson(Map<String, dynamic>.from(enviado.toJson())..remove('valuesSeqPorChave'));
    final res = await svc.cancelarMedicoesNoIfs(legado, chaves: [pEnt.chaveParametro]);
    expect(res.okCount, 1);
    expect(gw.medicoesGravadas.firstWhere((l) => l['ParameterCode'] == 'P_ENT')['MeasurementType'], 'IncorrectReading');
  });

  testWidgets('CA-59: aba Lançamentos separa Pendentes × Enviados; Enviados só tem Cancelar', (tester) async {
    final itens = [
      lanc(id: 'A'),
      lanc(id: 'B', status: 'enviado').copyWith(enviadosCodigos: [pEnt.chaveParametro, tEnt.chaveParametro]),
    ];
    final cancelados = <String>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: RdsLancamentosList(
          carregandoLista: false,
          enviandoTodos: false,
          enviandoId: null,
          lancamentos: itens,
          catalogoCompleto: const [],
          onRefresh: () async {},
          onEnviarTodos: () {},
          onEnviarUm: (_) {},
          onEditar: (_) {},
          onExcluir: (_) {},
          onCancelar: (i) => cancelados.add(i.id),
          onIrParaColetar: () {},
        ),
      ),
    ));
    expect(find.text('Pendentes (1)'), findsOneWidget);
    expect(find.text('Enviados (1)'), findsOneWidget);
    expect(find.text('Lançar no IFS'), findsOneWidget);
    expect(find.text('Cancelar no IFS'), findsNothing);

    await tester.tap(find.text('Enviados (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Lançar no IFS'), findsNothing);
    expect(find.text('Editar'), findsNothing);
    expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);
    await tester.tap(find.text('Cancelar no IFS'));
    expect(cancelados, ['B']);
  });

  test('CA-59b: contadores de pendência ignoram cancelados (badge do app)', () {
    final src = File('lib/app/app_shell.dart').readAsStringSync();
    expect(src.contains("status != 'enviado'"), isFalse);
    expect(lanc(status: 'cancelado').pendenteEnvio, isFalse);
  });
}
