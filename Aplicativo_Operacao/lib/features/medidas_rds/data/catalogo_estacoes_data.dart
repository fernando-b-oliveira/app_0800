import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart' show rootBundle;
import '../../../core/logging/app_logger.dart';
import '../domain/estacoes_primordiais.dart';

/// Carrega e mantém em memória as estações complementares (`kOutrasEstacoesRds` e `kPontosSpcBase`)
/// a partir de `assets/data/estacoes_base.json`, com fallback síncrono em disco para testes headless.
class CatalogoEstacoesData {
  static bool _carregado = false;
  static List<EstacaoPrimordial> _outrasEstacoes = const [];
  static List<EstacaoPrimordial> _pontosSpc = const [];

  static const String assetPath = 'assets/data/estacoes_base.json';

  static void _aplicarJsonRaw(String raw) {
    final dec = jsonDecode(raw);
    if (dec is! Map) return;
    final outrasRaw = (dec['outras_estacoes_rds'] as List?) ?? const [];
    final spcRaw = (dec['pontos_spc_base'] as List?) ?? const [];
    _outrasEstacoes = outrasRaw
        .whereType<Map>()
        .map((e) => EstacaoPrimordial.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
    _pontosSpc = spcRaw
        .whereType<Map>()
        .map((e) => EstacaoPrimordial.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
    _carregado = true;
  }

  static Future<void> carregarDeAssets() async {
    if (_carregado && _outrasEstacoes.isNotEmpty) return;
    try {
      final raw = await rootBundle.loadString(assetPath);
      _aplicarJsonRaw(raw);
      return;
    } catch (e) {
      AppLogger.i.warn('CatalogoEstacoesData', 'Fallback para disco ao carregar $assetPath', erro: e);
    }
    _garantirCarregadoSync();
  }

  static void _garantirCarregadoSync() {
    if (_carregado) return;
    try {
      final f = File(assetPath);
      if (f.existsSync()) {
        _aplicarJsonRaw(f.readAsStringSync());
        return;
      }
    } catch (e) {
      AppLogger.i.warn('CatalogoEstacoesData', 'Falha ao ler $assetPath do disco', erro: e);
    }
    _carregado = true;
  }

  static List<EstacaoPrimordial> get outrasEstacoesRds {
    _garantirCarregadoSync();
    return _outrasEstacoes;
  }

  static List<EstacaoPrimordial> get pontosSpcBase {
    _garantirCarregadoSync();
    return _pontosSpc;
  }
}
