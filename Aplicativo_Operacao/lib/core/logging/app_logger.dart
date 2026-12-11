import 'dart:collection';

enum LogNivel { info, warn, error }

class RegistroLogApp {
  final String timestampIso;
  final LogNivel nivel;
  final String modulo;
  final String mensagem;
  final String? erro;
  final Map<String, dynamic> detalhes;

  const RegistroLogApp({
    required this.timestampIso,
    required this.nivel,
    required this.modulo,
    required this.mensagem,
    this.erro,
    this.detalhes = const {},
  });

  String formatarLinha() {
    final dtCurta = timestampIso.length >= 19 ? timestampIso.substring(0, 19).replaceFirst('T', ' ') : timestampIso;
    final tag = nivel.name.toUpperCase().padRight(5);
    final det = detalhes.isEmpty ? '' : ' | $detalhes';
    final err = (erro != null && erro!.trim().isNotEmpty) ? ' | ERR: $erro' : '';
    return '[$dtCurta] [$tag] [$modulo] $mensagem$err$det';
  }
}

/// Logger estruturado em ring-buffer (máx. 500 eventos em memória, 100% sanitizado).
class AppLogger {
  static final AppLogger i = AppLogger._internal();
  factory AppLogger() => i;
  AppLogger._internal();

  static const int _capacidade = 500;
  final ListQueue<RegistroLogApp> _entradas = ListQueue<RegistroLogApp>(_capacidade);

  List<RegistroLogApp> get entradas => List.unmodifiable(_entradas);

  static final List<RegExp> _padroesSensiveis = [
    RegExp(r'password\s*[=:]\s*[^&\s,;]+', caseSensitive: false),
    RegExp(r'senha\s*[=:]\s*[^&\s,;]+', caseSensitive: false),
    RegExp(r'(cookie|xsrf-token|csrf-token|authorization)\s*[=:]\s*[^\s,;]+', caseSensitive: false),
    RegExp(r'data:image/[^;]+;base64,[A-Za-z0-9+/=]{32,}', caseSensitive: false),
  ];

  static String sanitizarTexto(String raw) {
    var out = raw.trim();
    for (final rx in _padroesSensiveis) {
      out = out.replaceAll(rx, '[REDIGIDO]');
    }
    if (out.length > 800) {
      out = '${out.substring(0, 800)}...(truncado)';
    }
    return out;
  }

  static Map<String, dynamic> _sanitizarDetalhes(Map<String, dynamic> raw) {
    if (raw.isEmpty) return const {};
    final out = <String, dynamic>{};
    raw.forEach((k, v) {
      final kl = k.toLowerCase();
      if (kl.contains('senha') ||
          kl.contains('password') ||
          kl.contains('cookie') ||
          kl.contains('token') ||
          kl.contains('base64') ||
          kl.contains('dataurl')) {
        out[k] = '[REDIGIDO]';
      } else if (v is String) {
        out[k] = sanitizarTexto(v);
      } else {
        out[k] = v;
      }
    });
    return out;
  }

  void registrar(
    LogNivel nivel,
    String modulo,
    String mensagem, {
    Object? erro,
    StackTrace? stack,
    Map<String, dynamic> detalhes = const {},
  }) {
    final erroTexto = erro == null ? null : sanitizarTexto(erro.toString());
    final detSanit = <String, dynamic>{
      ..._sanitizarDetalhes(detalhes),
      if (stack != null)
        'stack': sanitizarTexto(
          stack.toString().split('\n').take(4).join(' | '),
        ),
    };
    if (_entradas.length >= _capacidade) {
      _entradas.removeFirst();
    }
    _entradas.addLast(
      RegistroLogApp(
        timestampIso: DateTime.now().toIso8601String(),
        nivel: nivel,
        modulo: modulo,
        mensagem: sanitizarTexto(mensagem),
        erro: erroTexto,
        detalhes: detSanit,
      ),
    );
  }

  void info(String modulo, String mensagem, {Map<String, dynamic> detalhes = const {}}) =>
      registrar(LogNivel.info, modulo, mensagem, detalhes: detalhes);

  void debug(
    String modulo,
    String mensagem, {
    Object? erro,
    Map<String, dynamic> detalhes = const {},
  }) =>
      registrar(LogNivel.info, modulo, mensagem, erro: erro, detalhes: detalhes);

  void warn(
    String modulo,
    String mensagem, {
    Object? erro,
    Map<String, dynamic> detalhes = const {},
  }) =>
      registrar(LogNivel.warn, modulo, mensagem, erro: erro, detalhes: detalhes);

  void error(
    String modulo,
    String mensagem, {
    Object? erro,
    StackTrace? stack,
    Map<String, dynamic> detalhes = const {},
  }) =>
      registrar(LogNivel.error, modulo, mensagem, erro: erro, stack: stack, detalhes: detalhes);

  void limpar() => _entradas.clear();

  String exportarDiagnosticoTexto({Map<String, dynamic> cabecalho = const {}}) {
    final sb = StringBuffer()
      ..writeln('=== DIAGNÓSTICO TÉCNICO — MSGÁS SERVIÇO DE CAMPO ===')
      ..writeln('Gerado em: ${DateTime.now().toIso8601String()}')
      ..writeln('Total de registros em memória: ${_entradas.length}');
    if (cabecalho.isNotEmpty) {
      sb.writeln('Resumo: ${_sanitizarDetalhes(cabecalho)}');
    }
    sb.writeln('--- Últimos eventos ---');
    for (final e in _entradas) {
      sb.writeln(e.formatarLinha());
    }
    return sb.toString();
  }
}
