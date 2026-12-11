import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_ifs_flutter/core/focus/modo_foco_bridge.dart';
import 'package:app_ifs_flutter/core/focus/modo_foco_controller.dart';
import 'package:app_ifs_flutter/core/focus/modo_foco_overlay.dart';

TarefaFocoAtiva _tarefaExemplo({int woNo = 38187, int taskSeq = 214174}) => TarefaFocoAtiva(
      woNo: woNo,
      taskSeq: taskSeq,
      execSeq: 1,
      titulo: 'CGR1-ERP',
      subtitulo: 'Rota · Tar. $taskSeq',
      ehRota: true,
      iniciadaEm: DateTime.now(),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('CA-81 / CA-82 — Preferências nas Configurações (padrão ativo)', () {
    test('CA-81: padrão inicial de Modo Foco e PiP automático é true', () async {
      SharedPreferences.setMockInitialValues({});
      final bridge = NoopModoFocoBridge();
      final ctrl = ModoFocoController.teste(bridge: bridge);
      await ctrl.inicializar();

      expect(ctrl.modoFocoAtivo, isTrue);
      expect(ctrl.pipAutomatico, isTrue);
      expect(ctrl.focoEmExecucao, isFalse);
    });

    test('CA-82: desativar Modo Foco impede disparo e limpa tarefa ativa', () async {
      SharedPreferences.setMockInitialValues({});
      final bridge = NoopModoFocoBridge();
      final ctrl = ModoFocoController.teste(bridge: bridge);
      await ctrl.inicializar();

      await ctrl.ativarFoco(
        tarefa: _tarefaExemplo(),
        onReabrirTelaCheia: () {},
      );
      expect(ctrl.focoEmExecucao, isTrue);

      await ctrl.definirModoFocoAtivo(false);
      expect(ctrl.modoFocoAtivo, isFalse);
      expect(ctrl.focoEmExecucao, isFalse);
      expect(bridge.chamadas.last['ativo'], isFalse);

      await ctrl.ativarFoco(
        tarefa: _tarefaExemplo(),
        onReabrirTelaCheia: () {},
      );
      expect(ctrl.focoEmExecucao, isFalse);
    });

    testWidgets('CA-81b: switches aparecem dentro da seção SEGUNDO PLANO, BATERIA & NOTIFICAÇÕES', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final ctrl = ModoFocoController.teste(bridge: NoopModoFocoBridge());
      await ctrl.inicializar();

      final cfgSrc = File('lib/features/configuracoes/presentation/configuracoes_screen.dart').readAsStringSync();
      expect(cfgSrc, contains('SEGUNDO PLANO, BATERIA & NOTIFICAÇÕES'));
      expect(cfgSrc, contains('ModoFocoConfigSwitches()'));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ModoFocoConfigSwitches(controller: ctrl),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Modo Foco em Tarefa Iniciada'), findsOneWidget);
      expect(find.text('Picture-in-Picture automático'), findsOneWidget);

      await tester.tap(find.text('Modo Foco em Tarefa Iniciada'));
      await tester.pump();
      expect(ctrl.modoFocoAtivo, isFalse);
    });
  });

  group('CA-83..CA-87 — Tela cheia, Pop-it (duplo clique / X), PiP e encerramento', () {
    testWidgets('CA-84 / CA-85: minimizar exibe pop-it; duplo clique reabre; X oculta só o pop-up', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final bridge = NoopModoFocoBridge();
      final ctrl = ModoFocoController.teste(bridge: bridge);
      await ctrl.inicializar();

      var reabriu = 0;
      await ctrl.ativarFoco(
        tarefa: _tarefaExemplo(),
        onReabrirTelaCheia: () => reabriu++,
        telaCheiaInicialmenteAberta: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ModoFocoOverlay(
              controller: ctrl,
              child: const Center(child: Text('Lista principal')),
            ),
          ),
        ),
      );
      await tester.pump();

      final popIt = find.byKey(const ValueKey('modo_foco_pop_it'));
      expect(popIt, findsOneWidget);
      expect(find.text('Duplo clique para ampliar'), findsOneWidget);

      // Duplo clique no pop-it reabre tela cheia
      final center = tester.getCenter(popIt);
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 250));
      expect(reabriu, 1);

      // Clicar no X oculta apenas o pop-up visual, mantendo foco e proteção em 2º plano ativos
      await tester.tap(find.byKey(const ValueKey('modo_foco_pop_it_fechar')));
      await tester.pump();
      expect(find.byKey(const ValueKey('modo_foco_pop_it')), findsNothing);
      expect(ctrl.focoEmExecucao, isTrue);
      expect(ctrl.popUpOculto, isTrue);
    });

    testWidgets('CA-86: entrada e saída do PiP (fechar no X) mantém Modo Foco ativo', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final bridge = NoopModoFocoBridge();
      final ctrl = ModoFocoController.teste(bridge: bridge);
      await ctrl.inicializar();

      await ctrl.ativarFoco(
        tarefa: _tarefaExemplo(),
        onReabrirTelaCheia: () {},
        telaCheiaInicialmenteAberta: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ModoFocoOverlay(
              controller: ctrl,
              child: const Center(child: Text('Conteúdo normal')),
            ),
          ),
        ),
      );
      await tester.pump();

      // Entra em PiP
      bridge.listener?.call(true);
      await tester.pump();
      expect(find.text('EM FOCO'), findsOneWidget);
      expect(find.text('Serviço Iniciado · Protegido em 2º plano'), findsOneWidget);

      // Sai do PiP (ex.: usuário fechou no X do PiP): foco continua salvo e ativo
      bridge.listener?.call(false);
      await tester.pump();
      expect(ctrl.focoEmExecucao, isTrue);
      expect(find.byKey(const ValueKey('modo_foco_pop_it')), findsOneWidget);
    });

    test('CA-87: encerrarFoco desarma nativo e salva em segundo plano quando ativo', () async {
      SharedPreferences.setMockInitialValues({});
      final bridge = NoopModoFocoBridge();
      final ctrl = ModoFocoController.teste(bridge: bridge);
      await ctrl.inicializar();

      var salvou = 0;
      await ctrl.ativarFoco(
        tarefa: _tarefaExemplo(woNo: 38187, taskSeq: 214174),
        onReabrirTelaCheia: () {},
        onSalvarSegundoPlano: () async => salvou++,
      );
      await ctrl.salvarMaximoSegundoPlano();
      expect(salvou, 1);
      expect(bridge.chamadas.last['ativo'], isTrue);
      expect(bridge.chamadas.last['pipAtivo'], isTrue);

      await ctrl.encerrarFoco(woNo: 38187, taskSeq: 214174);
      expect(ctrl.focoEmExecucao, isFalse);
      expect(bridge.chamadas.last['ativo'], isFalse);
      expect(bridge.chamadas.last['pipAtivo'], isFalse);
    });

    test('CA-86b: Contrato Android/Kotlin para PiP e SyncForegroundService em Modo Foco', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      final mainActivity = File('android/app/src/main/kotlin/br/com/msgas/app_ifs_flutter/MainActivity.kt').readAsStringSync();
      final fgService = File('android/app/src/main/kotlin/br/com/msgas/app_ifs_flutter/SyncForegroundService.kt').readAsStringSync();

      expect(manifest, contains('android:supportsPictureInPicture="true"'));
      expect(mainActivity, contains('br.com.msgas.placas/modo_foco'));
      expect(mainActivity, contains('onUserLeaveHint'));
      expect(mainActivity, contains('enterPictureInPictureMode'));
      expect(mainActivity, contains('onPictureInPictureModeChanged'));
      expect(mainActivity, contains('suprimirPipPorIntentExterno'));
      expect(fgService, contains('iniciarFoco'));
    });

    testWidgets('CA-73: PiP global cobre rotas empilhadas e ModoFocoPipView não dá overflow em janela 16:9 pequena', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final bridge = NoopModoFocoBridge();
      final ctrl = ModoFocoController.teste(bridge: bridge);
      await ctrl.inicializar();
      await ctrl.ativarFoco(
        tarefa: TarefaFocoAtiva(
          woNo: 38547,
          taskSeq: 215077,
          execSeq: 1,
          titulo: 'Inspeção de Estação com Título Bem Longo para Testar Quebra e Escala no PiP',
          subtitulo: 'Rota · CGR-PTF-001 · Tar. 215077',
          ehRota: true,
          iniciadaEm: DateTime.now().subtract(const Duration(minutes: 4, seconds: 12)),
        ),
        onReabrirTelaCheia: () {},
      );

      await tester.binding.setSurfaceSize(const Size(200, 112));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2.0)),
            child: ModoFocoOverlay(
              controller: ctrl,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
          home: const Scaffold(body: Text('Tela Cheia Empilhada')),
        ),
      );
      await tester.pump();
      expect(find.text('Tela Cheia Empilhada'), findsOneWidget);

      bridge.listener?.call(true);
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('EM FOCO'), findsOneWidget);
      expect(find.text('ROTA · OS #38547'), findsOneWidget);
      expect(find.text('Tela Cheia Empilhada'), findsNothing);

      final mainSrc = File('lib/main.dart').readAsStringSync();
      expect(mainSrc, contains('ModoFocoOverlay('));
    });
  });
}
