import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logging/app_logger.dart';
import 'modo_foco_bridge.dart';

class TarefaFocoAtiva {
  final int woNo;
  final int taskSeq;
  final int execSeq;
  final String titulo;
  final String subtitulo;
  final bool ehRota;
  final DateTime iniciadaEm;

  const TarefaFocoAtiva({
    required this.woNo,
    required this.taskSeq,
    required this.execSeq,
    required this.titulo,
    required this.subtitulo,
    required this.ehRota,
    required this.iniciadaEm,
  });

  bool mesmaTarefa(int otherWoNo, int otherTaskSeq) =>
      woNo == otherWoNo && taskSeq == otherTaskSeq;
}

/// Controlador central do Modo Foco / Prioridade em Tarefa Iniciada (`WORKSTARTED`).
class ModoFocoController extends ChangeNotifier {
  static const String _prefModoFocoAtivo = 'modo_foco_tarefa_ativo_v1';
  static const String _prefPipAtivo = 'modo_foco_pip_auto_v1';

  static ModoFocoController instance = ModoFocoController._();

  ModoFocoNativeBridge _bridge;

  ModoFocoController._({ModoFocoNativeBridge? bridge})
      : _bridge = bridge ?? MethodChannelModoFocoBridge();

  @visibleForTesting
  factory ModoFocoController.teste({ModoFocoNativeBridge? bridge}) =>
      ModoFocoController._(bridge: bridge ?? NoopModoFocoBridge());

  bool _inicializado = false;
  bool _modoFocoAtivo = true;
  bool _pipAutomatico = true;
  bool _emPip = false;
  bool _telaCheiaAberta = false;
  bool _popUpOculto = false;
  TarefaFocoAtiva? _tarefaAtiva;
  VoidCallback? _onReabrirTelaCheia;
  Future<void> Function()? _onSalvarSegundoPlano;

  bool get inicializado => _inicializado;
  bool get modoFocoAtivo => _modoFocoAtivo;
  bool get pipAutomatico => _pipAutomatico;
  bool get emPip => _emPip;
  bool get telaCheiaAberta => _telaCheiaAberta;
  bool get popUpOculto => _popUpOculto;
  TarefaFocoAtiva? get tarefaAtiva => _tarefaAtiva;

  bool get focoEmExecucao => _modoFocoAtivo && _tarefaAtiva != null;
  bool get exibirPopUpInterno =>
      focoEmExecucao && !_emPip && !_telaCheiaAberta && !_popUpOculto;

  Future<void> inicializar() async {
    final prefs = await SharedPreferences.getInstance();
    _modoFocoAtivo = prefs.getBool(_prefModoFocoAtivo) ?? true;
    _pipAutomatico = prefs.getBool(_prefPipAtivo) ?? true;
    _bridge.registrarListenerPip(_aoMudarPip);
    _inicializado = true;
    await _sincronizarNativo();
    notifyListeners();
  }

  @visibleForTesting
  void configurarBridgeParaTeste(ModoFocoNativeBridge bridge) {
    _bridge = bridge;
    _bridge.registrarListenerPip(_aoMudarPip);
  }

  void _aoMudarPip(bool emPip) {
    if (_emPip == emPip) return;
    _emPip = emPip;
    notifyListeners();
  }

  Future<void> definirModoFocoAtivo(bool ativo) async {
    _modoFocoAtivo = ativo;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefModoFocoAtivo, ativo);
    if (!ativo) {
      _tarefaAtiva = null;
      _telaCheiaAberta = false;
      _popUpOculto = false;
      _onReabrirTelaCheia = null;
      _onSalvarSegundoPlano = null;
    }
    await _sincronizarNativo();
    notifyListeners();
  }

  Future<void> definirPipAutomatico(bool ativo) async {
    _pipAutomatico = ativo;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefPipAtivo, ativo);
    await _sincronizarNativo();
    notifyListeners();
  }

  Future<void> ativarFoco({
    required TarefaFocoAtiva tarefa,
    required VoidCallback onReabrirTelaCheia,
    Future<void> Function()? onSalvarSegundoPlano,
    bool telaCheiaInicialmenteAberta = true,
  }) async {
    if (!_modoFocoAtivo) return;
    _tarefaAtiva = tarefa;
    _onReabrirTelaCheia = onReabrirTelaCheia;
    _onSalvarSegundoPlano = onSalvarSegundoPlano;
    _telaCheiaAberta = telaCheiaInicialmenteAberta;
    _popUpOculto = false;
    await _sincronizarNativo();
    notifyListeners();
  }

  void marcarTelaCheiaAberta(bool aberta, {int? woNo, int? taskSeq}) {
    if (woNo != null && taskSeq != null && _tarefaAtiva != null) {
      if (!_tarefaAtiva!.mesmaTarefa(woNo, taskSeq)) return;
    }
    if (_telaCheiaAberta == aberta) return;
    _telaCheiaAberta = aberta;
    if (aberta) {
      _popUpOculto = false;
    }
    notifyListeners();
  }

  void atualizarHandlerReabertura({
    required int woNo,
    required int taskSeq,
    VoidCallback? onReabrirTelaCheia,
    Future<void> Function()? onSalvarSegundoPlano,
  }) {
    if (_tarefaAtiva == null || !_tarefaAtiva!.mesmaTarefa(woNo, taskSeq)) return;
    if (onReabrirTelaCheia != null) _onReabrirTelaCheia = onReabrirTelaCheia;
    if (onSalvarSegundoPlano != null) _onSalvarSegundoPlano = onSalvarSegundoPlano;
  }

  /// Oculta apenas o pop-up interno visual ("X"), mantendo o foco e a proteção em 2º plano ativos.
  void ocultarPopUpVisual() {
    if (!_popUpOculto) {
      _popUpOculto = true;
      notifyListeners();
    }
  }

  void reabrirTelaCheia() {
    if (!focoEmExecucao) return;
    _popUpOculto = false;
    _onReabrirTelaCheia?.call();
    notifyListeners();
  }

  Future<void> suprimirProximoPip() => _bridge.suprimirProximoPip();

  Future<void> encerrarFoco({int? woNo, int? taskSeq}) async {
    if (woNo != null && taskSeq != null && _tarefaAtiva != null) {
      if (!_tarefaAtiva!.mesmaTarefa(woNo, taskSeq)) return;
    }
    if (_tarefaAtiva == null && !_telaCheiaAberta) return;
    _tarefaAtiva = null;
    _telaCheiaAberta = false;
    _popUpOculto = false;
    _onReabrirTelaCheia = null;
    _onSalvarSegundoPlano = null;
    await _sincronizarNativo();
    notifyListeners();
  }

  Future<void> salvarMaximoSegundoPlano() async {
    if (!focoEmExecucao) return;
    try {
      await _onSalvarSegundoPlano?.call();
    } on Object catch (e) {
      AppLogger.i.debug('ModoFoco', 'Falha no auto-save de 2º plano', erro: e);
    }
  }

  Future<void> _sincronizarNativo() async {
    final t = _tarefaAtiva;
    await _bridge.configurarModoFoco(
      ativo: focoEmExecucao,
      pipAtivo: focoEmExecucao && _pipAutomatico,
      titulo: t != null ? 'OS #${t.woNo} · ${t.titulo}' : '',
      subtitulo: t != null ? t.subtitulo : '',
    );
  }
}
