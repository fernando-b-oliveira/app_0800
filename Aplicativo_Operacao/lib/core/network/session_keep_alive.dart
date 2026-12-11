import 'dart:async';
import 'package:flutter/widgets.dart';
import '../logging/app_logger.dart';
import 'ifs_error.dart';

/// Mantém a sessão IFS10 ativa em segundo plano enquanto o app estiver aberto (`AUTH-04`/`AUTH-05`).
///
/// Regras:
/// - Dispara ping leve a cada [intervalo] (padrão 10 min) e ao retornar para `resumed`.
/// - Nunca limpa cookies nem expulsa o técnico em falha de rede/offline.
class SessionKeepAlive with WidgetsBindingObserver {
  final Duration intervalo;
  final Future<bool> Function() onPingSessao;
  final bool Function() deveExecutar;
  final bool Function()? temPendenciasEmSegundoPlano;

  Timer? _timer;
  bool _iniciado = false;
  bool _emExecucao = false;
  bool _emPrimeiroPlano = true;
  DateTime? _ultimoPing;

  @visibleForTesting
  bool get emPrimeiroPlano => _emPrimeiroPlano;

  SessionKeepAlive({
    this.intervalo = const Duration(minutes: 10),
    required this.onPingSessao,
    required this.deveExecutar,
    this.temPendenciasEmSegundoPlano,
  });

  bool deveExecutarTickPeriodico() =>
      _emPrimeiroPlano || (temPendenciasEmSegundoPlano?.call() == true);

  void iniciar() {
    if (_iniciado) return;
    _iniciado = true;
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(intervalo, (_) {
      if (deveExecutarTickPeriodico()) {
        unawaited(executarAgora());
      }
    });
  }

  void parar() {
    if (!_iniciado) return;
    _iniciado = false;
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _timer = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _emPrimeiroPlano = true;
      final ult = _ultimoPing;
      if (ult == null || DateTime.now().difference(ult) >= const Duration(minutes: 3)) {
        unawaited(executarAgora());
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _emPrimeiroPlano = false;
    }
  }

  Future<bool> executarAgora() async {
    if (_emExecucao || !deveExecutar()) return false;
    _emExecucao = true;
    try {
      final ok = await onPingSessao();
      _ultimoPing = DateTime.now();
      AppLogger.i.debug('SessionKeepAlive', 'Keep-alive concluído (sessaoAtiva=$ok)');
      return ok;
    } on IfsError catch (e) {
      if (e.kind == IfsErrorKind.offline) {
        AppLogger.i.debug('SessionKeepAlive', 'Sem rede durante keep-alive — sessão local preservada');
      } else {
        AppLogger.i.warn('SessionKeepAlive', 'Aviso no keep-alive (${e.kind.name})', erro: e);
      }
      return false;
    } on Object catch (e) {
      AppLogger.i.debug('SessionKeepAlive', 'Keep-alive ignorado por instabilidade de rede', erro: e);
      return false;
    } finally {
      _emExecucao = false;
    }
  }
}
