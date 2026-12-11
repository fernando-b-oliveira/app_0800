import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../logging/app_logger.dart';

class StatusEnergiaNotificacao {
  final bool bateriaSemRestricao;
  final bool notificacoesPermitidas;
  final int sdkInt;

  const StatusEnergiaNotificacao({
    required this.bateriaSemRestricao,
    required this.notificacoesPermitidas,
    required this.sdkInt,
  });
}

class AvisoTopoCampo {
  final String id;
  final String titulo;
  final String subtitulo;
  final int? woNo;
  final bool erro;
  final DateTime em;

  const AvisoTopoCampo({
    required this.id,
    required this.titulo,
    required this.subtitulo,
    this.woNo,
    this.erro = false,
    required this.em,
  });
}

abstract class EnergiaNotificacaoBridge {
  Future<Map<String, dynamic>> obterStatus();
  Future<bool> solicitarBateriaSemRestricao();
  Future<bool> solicitarPermissaoNotificacoes({required bool abrirConfigSeNegado});
  Future<bool> abrirConfigNotificacoes();
  Future<bool> mostrarNotificacaoLocal({
    required int id,
    required String titulo,
    required String corpo,
    String? subTexto,
    required bool prioridadeAlta,
  });
  void registrarListenerRede(VoidCallback onRedeDisponivel);
}

class _MethodChannelEnergiaBridge implements EnergiaNotificacaoBridge {
  static const MethodChannel _channel = MethodChannel('br.com.msgas.placas/cofre_dispositivo');
  VoidCallback? _onRedeCallback;
  bool _handlerRegistrado = false;

  @override
  void registrarListenerRede(VoidCallback onRedeDisponivel) {
    _onRedeCallback = onRedeDisponivel;
    if (_handlerRegistrado) return;
    _handlerRegistrado = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'redeDisponivel') {
        _onRedeCallback?.call();
      }
    });
  }

  @override
  Future<Map<String, dynamic>> obterStatus() async {
    try {
      final raw = await _channel.invokeMethod<dynamic>('obterStatusEnergiaENotificacoes');
      if (raw is Map) {
        return Map<String, dynamic>.from(raw);
      }
    } on MissingPluginException catch (e) {
      AppLogger.i.debug('EnergiaNotif', 'Canal nativo indisponível (obterStatus)', erro: e);
    } on Object catch (e) {
      AppLogger.i.warn('EnergiaNotif', 'Falha ao obter status de energia/notificações', erro: e);
    }
    return const {};
  }

  @override
  Future<bool> solicitarBateriaSemRestricao() async {
    try {
      return (await _channel.invokeMethod<bool>('solicitarBateriaSemRestricao')) == true;
    } on MissingPluginException catch (e) {
      AppLogger.i.debug('EnergiaNotif', 'Canal nativo indisponível (bateria)', erro: e);
    } on Object catch (e) {
      AppLogger.i.warn('EnergiaNotif', 'Falha ao abrir permissão de bateria', erro: e);
    }
    return false;
  }

  @override
  Future<bool> solicitarPermissaoNotificacoes({required bool abrirConfigSeNegado}) async {
    try {
      return (await _channel.invokeMethod<bool>(
            'solicitarPermissaoNotificacoes',
            {'abrirConfigSeNegado': abrirConfigSeNegado},
          )) ==
          true;
    } on MissingPluginException catch (e) {
      AppLogger.i.debug('EnergiaNotif', 'Canal nativo indisponível (permissão notif)', erro: e);
    } on Object catch (e) {
      AppLogger.i.warn('EnergiaNotif', 'Falha ao solicitar permissão de notificações', erro: e);
    }
    return false;
  }

  @override
  Future<bool> abrirConfigNotificacoes() async {
    try {
      return (await _channel.invokeMethod<bool>('abrirConfigNotificacoes')) == true;
    } on MissingPluginException catch (e) {
      AppLogger.i.debug('EnergiaNotif', 'Canal nativo indisponível (config notif)', erro: e);
    } on Object catch (e) {
      AppLogger.i.warn('EnergiaNotif', 'Falha ao abrir configurações de notificações', erro: e);
    }
    return false;
  }

  @override
  Future<bool> mostrarNotificacaoLocal({
    required int id,
    required String titulo,
    required String corpo,
    String? subTexto,
    required bool prioridadeAlta,
  }) async {
    try {
      return (await _channel.invokeMethod<bool>(
            'mostrarNotificacaoLocal',
            {
              'id': id,
              'titulo': titulo,
              'corpo': corpo,
              'subTexto': subTexto,
              'prioridadeAlta': prioridadeAlta,
            },
          )) ==
          true;
    } on MissingPluginException catch (e) {
      AppLogger.i.debug('EnergiaNotif', 'Canal nativo indisponível (mostrarNotificacao)', erro: e);
    } on Object catch (e) {
      AppLogger.i.warn('EnergiaNotif', 'Falha ao exibir notificação local', erro: e);
    }
    return false;
  }
}

class EnergiaNotificacaoService {
  static final EnergiaNotificacaoService _instancia =
      EnergiaNotificacaoService.comBridge(_MethodChannelEnergiaBridge());

  factory EnergiaNotificacaoService() => _instancia;

  EnergiaNotificacaoService.comBridge(this._bridge);

  final EnergiaNotificacaoBridge _bridge;

  final ValueNotifier<AvisoTopoCampo?> avisoTopoNotifier = ValueNotifier(null);
  final ValueNotifier<int> osConfirmadaNoIfsTick = ValueNotifier(0);

  int? ultimoWoConfirmado;
  VoidCallback? onRedeDisponivel;
  Timer? _timerBanner;

  void inicializarCanalEventos() {
    _bridge.registrarListenerRede(() {
      onRedeDisponivel?.call();
    });
  }

  Future<StatusEnergiaNotificacao> consultarStatus() async {
    final raw = await _bridge.obterStatus();
    if (raw.isEmpty) {
      return const StatusEnergiaNotificacao(
        bateriaSemRestricao: false,
        notificacoesPermitidas: false,
        sdkInt: 0,
      );
    }
    return StatusEnergiaNotificacao(
      bateriaSemRestricao: raw['bateriaSemRestricao'] == true,
      notificacoesPermitidas: raw['notificacoesPermitidas'] == true,
      sdkInt: int.tryParse('${raw['sdkInt'] ?? 0}') ?? 0,
    );
  }

  Future<bool> solicitarBateriaSemRestricao() {
    return _bridge.solicitarBateriaSemRestricao();
  }

  Future<bool> solicitarPermissaoNotificacoes({bool abrirConfigSeNegado = false}) {
    return _bridge.solicitarPermissaoNotificacoes(
      abrirConfigSeNegado: abrirConfigSeNegado,
    );
  }

  Future<bool> abrirConfigNotificacoes() {
    return _bridge.abrirConfigNotificacoes();
  }

  void _publicarBanner(AvisoTopoCampo aviso, Duration duracao) {
    _timerBanner?.cancel();
    avisoTopoNotifier.value = aviso;
    _timerBanner = Timer(duracao, () {
      if (avisoTopoNotifier.value?.id == aviso.id) {
        avisoTopoNotifier.value = null;
      }
    });
  }

  Future<void> notificarOsAbertaNoIfs({
    required int woNo,
    required String diretriz,
    bool veioDoSegundoPlano = true,
  }) async {
    final dirLimpa = diretriz.trim();
    final titulo = 'OS #$woNo aberta no IFS10';
    final corpo = '${dirLimpa.isNotEmpty ? dirLimpa : 'Nova Ordem de Serviço'} · Já disponível em Minhas OS';
    final agora = DateTime.now();

    _publicarBanner(
      AvisoTopoCampo(
        id: 'OS_${woNo}_${agora.millisecondsSinceEpoch}',
        titulo: titulo,
        subtitulo: corpo,
        woNo: woNo,
        erro: false,
        em: agora,
      ),
      const Duration(seconds: 7),
    );

    ultimoWoConfirmado = woNo;
    osConfirmadaNoIfsTick.value = osConfirmadaNoIfsTick.value + 1;

    await _bridge.mostrarNotificacaoLocal(
      id: 30000 + (woNo % 10000),
      titulo: '✅ $titulo',
      corpo: corpo,
      subTexto: veioDoSegundoPlano ? 'Segundo plano · IFS10' : 'IFS10',
      prioridadeAlta: true,
    );
  }

  Future<void> notificarFalhaAberturaOs({
    required String diretriz,
    required String motivo,
    bool aguardandoSinal = false,
  }) async {
    final dirLimpa = diretriz.trim().isNotEmpty ? diretriz.trim() : 'Nova OS';
    final motLimpo = motivo.trim().isNotEmpty ? motivo.trim() : 'Erro ao enviar ao IFS10';
    final agora = DateTime.now();

    _publicarBanner(
      AvisoTopoCampo(
        id: 'ERR_${agora.millisecondsSinceEpoch}',
        titulo: aguardandoSinal ? 'OS salva aguardando sinal' : 'Falha ao abrir OS no IFS10',
        subtitulo: '$dirLimpa · $motLimpo',
        erro: !aguardandoSinal,
        em: agora,
      ),
      const Duration(seconds: 8),
    );

    if (!aguardandoSinal) {
      await _bridge.mostrarNotificacaoLocal(
        id: 39001,
        titulo: '⚠️ Falha ao abrir OS no IFS10',
        corpo: '$dirLimpa · $motLimpo',
        subTexto: 'Ação necessária',
        prioridadeAlta: true,
      );
    }
  }

  Future<bool> mostrarNotificacaoTeste() async {
    const titulo = 'Notificações MSGÁS ativas';
    const corpo = 'Avisos de OS aberta no IFS10 aparecerão aqui no topo.';
    final agora = DateTime.now();
    _publicarBanner(
      AvisoTopoCampo(
        id: 'TESTE_${agora.millisecondsSinceEpoch}',
        titulo: titulo,
        subtitulo: corpo,
        erro: false,
        em: agora,
      ),
      const Duration(seconds: 7),
    );
    return _bridge.mostrarNotificacaoLocal(
      id: 39999,
      titulo: '✅ $titulo',
      corpo: corpo,
      subTexto: 'Teste de alerta',
      prioridadeAlta: true,
    );
  }

  void dispensarAvisoTopo() {
    _timerBanner?.cancel();
    _timerBanner = null;
    avisoTopoNotifier.value = null;
  }
}
