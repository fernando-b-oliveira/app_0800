import 'package:flutter/services.dart';

import '../logging/app_logger.dart';

abstract class ModoFocoNativeBridge {
  Future<void> configurarModoFoco({
    required bool ativo,
    required bool pipAtivo,
    required String titulo,
    required String subtitulo,
  });

  Future<bool> estaEmPip();

  Future<void> suprimirProximoPip();

  void registrarListenerPip(void Function(bool emPip) onPipChanged);
}

class MethodChannelModoFocoBridge implements ModoFocoNativeBridge {
  static const MethodChannel _channel = MethodChannel('br.com.msgas.placas/modo_foco');
  bool _registrado = false;
  void Function(bool emPip)? _listener;

  @override
  Future<void> configurarModoFoco({
    required bool ativo,
    required bool pipAtivo,
    required String titulo,
    required String subtitulo,
  }) async {
    try {
      await _channel.invokeMethod<void>('configurarModoFoco', {
        'ativo': ativo,
        'pipAtivo': pipAtivo,
        'titulo': titulo,
        'subtitulo': subtitulo,
      });
    } on MissingPluginException catch (e) {
      AppLogger.i.debug('ModoFoco', 'Canal nativo indisponível (configurar)', erro: e);
    } on Object catch (e) {
      AppLogger.i.warn('ModoFoco', 'Falha ao configurar Modo Foco nativo', erro: e);
    }
  }

  @override
  Future<bool> estaEmPip() async {
    try {
      return (await _channel.invokeMethod<bool>('estaEmPip')) == true;
    } on MissingPluginException {
      return false;
    } on Object catch (e) {
      AppLogger.i.debug('ModoFoco', 'Falha ao consultar estado PiP', erro: e);
      return false;
    }
  }

  @override
  Future<void> suprimirProximoPip() async {
    try {
      await _channel.invokeMethod<void>('suprimirProximoPip');
    } on MissingPluginException catch (e) {
      AppLogger.i.debug('ModoFoco', 'Canal nativo indisponível (suprimirProximoPip)', erro: e);
    } on Object catch (e) {
      AppLogger.i.debug('ModoFoco', 'Falha ao suprimir próximo PiP', erro: e);
    }
  }

  @override
  void registrarListenerPip(void Function(bool emPip) onPipChanged) {
    _listener = onPipChanged;
    if (_registrado) return;
    _registrado = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'pipMudou') {
        final args = call.arguments;
        final emPip = args is Map ? args['emPip'] == true : args == true;
        _listener?.call(emPip);
      }
    });
  }
}

class NoopModoFocoBridge implements ModoFocoNativeBridge {
  final List<Map<String, dynamic>> chamadas = [];
  void Function(bool emPip)? listener;

  @override
  Future<void> configurarModoFoco({
    required bool ativo,
    required bool pipAtivo,
    required String titulo,
    required String subtitulo,
  }) async {
    chamadas.add({
      'ativo': ativo,
      'pipAtivo': pipAtivo,
      'titulo': titulo,
      'subtitulo': subtitulo,
    });
  }

  @override
  Future<bool> estaEmPip() async => false;

  @override
  Future<void> suprimirProximoPip() async {
    chamadas.add({'suprimirProximoPip': true});
  }

  @override
  void registrarListenerPip(void Function(bool emPip) onPipChanged) {
    listener = onPipChanged;
  }
}
