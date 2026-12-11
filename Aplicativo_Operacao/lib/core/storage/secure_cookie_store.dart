import 'dart:convert';
import 'package:flutter/services.dart';
import '../logging/app_logger.dart';

class SessaoCookiesPersistida {
  final String usuario;
  final List<Map<String, String>> cookies;
  final String salvoEmIso;
  final String sessionId;

  const SessaoCookiesPersistida({
    required this.usuario,
    required this.cookies,
    required this.salvoEmIso,
    this.sessionId = '',
  });

  Map<String, dynamic> toJson() => {
        'usuario': usuario,
        'cookies': cookies,
        'salvoEmIso': salvoEmIso,
        'sessionId': sessionId,
      };

  factory SessaoCookiesPersistida.fromJson(Map<String, dynamic> j) {
    final rawCookies = (j['cookies'] as List?) ?? const [];
    final cookies = <Map<String, String>>[];
    for (final c in rawCookies) {
      if (c is Map) {
        final name = (c['name'] ?? '').toString();
        final value = (c['value'] ?? '').toString();
        if (name.isNotEmpty) {
          cookies.add({'name': name, 'value': value});
        }
      }
    }
    return SessaoCookiesPersistida(
      usuario: (j['usuario'] ?? '').toString().trim().toUpperCase(),
      cookies: cookies,
      salvoEmIso: (j['salvoEmIso'] ?? '').toString(),
      sessionId: (j['sessionId'] ?? '').toString().trim(),
    );
  }
}

/// Persiste cookies da sessão IFS10 cifrados em AndroidKeyStore (AES-256-GCM).
class SecureCookieStore {
  static const MethodChannel _channel = MethodChannel('br.com.msgas.placas/cofre_dispositivo');
  static const String _chaveSegredo = 'ifs_session_cookies_v1';

  Future<void> salvar(SessaoCookiesPersistida sessao) async {
    if (sessao.cookies.isEmpty) return;
    try {
      await _channel.invokeMethod('salvarSegredoCifrado', {
        'chave': _chaveSegredo,
        'valor': jsonEncode(sessao.toJson()),
      });
    } on MissingPluginException {
      // Testes unitários fora do Android
    } catch (e, st) {
      AppLogger.i.warn('SecureCookieStore', 'Falha ao salvar cookies cifrados', erro: e, detalhes: {'stack': st.toString().split('\n').first});
    }
  }

  Future<SessaoCookiesPersistida?> ler() async {
    try {
      final raw = await _channel.invokeMethod<String>('lerSegredoCifrado', {
        'chave': _chaveSegredo,
      });
      if (raw == null || raw.trim().isEmpty) return null;
      final dec = jsonDecode(raw);
      if (dec is! Map) return null;
      final parsed = SessaoCookiesPersistida.fromJson(Map<String, dynamic>.from(dec));
      return parsed.cookies.isEmpty ? null : parsed;
    } on MissingPluginException {
      return null;
    } catch (e) {
      AppLogger.i.warn('SecureCookieStore', 'Falha ao ler cookies cifrados', erro: e);
      return null;
    }
  }

  Future<void> limpar() async {
    try {
      await _channel.invokeMethod('removerSegredoCifrado', {
        'chave': _chaveSegredo,
      });
    } on MissingPluginException {
      // Testes unitários fora do Android
    } catch (e) {
      AppLogger.i.warn('SecureCookieStore', 'Falha ao remover cookies cifrados', erro: e);
    }
  }
}
