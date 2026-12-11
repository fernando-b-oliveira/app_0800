import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../logging/app_logger.dart';
import '../network/ifs_client.dart';

import 'cofre_merge.dart';
import 'cofre_models.dart';
export 'cofre_merge.dart';
export 'cofre_models.dart';

class CofreDispositivoService {
  static final CofreDispositivoService _instance = CofreDispositivoService._internal();
  factory CofreDispositivoService() => _instance;
  CofreDispositivoService._internal();

  static const MethodChannel _channel = MethodChannel('br.com.msgas.placas/cofre_dispositivo');
  static const String _prefFallbackKey = 'cofre_dispositivo_fallback_v2';

  final ValueNotifier<PreferenciasApp> preferenciasNotifier =
      ValueNotifier<PreferenciasApp>(const PreferenciasApp());
  final ValueNotifier<int> versaoDadosNotifier = ValueNotifier<int>(0);

  bool _inicializado = false;
  Future<void>? _inicializacaoEmCurso;
  Future<void> _filaIo = Future.value();
  Timer? _debounceGravar;

  Future<T> _enfileirarIo<T>(Future<T> Function() op) {
    final prox = _filaIo.then((_) => op());
    _filaIo = prox.then((_) {}, onError: (_, __) {});
    return prox;
  }

  String _modeloDispositivo = 'Android';
  int _sdkInt = 0;
  bool _temPermissaoArmazenamento = false;
  String _caminhoCofreExterno = '';
  int _tamanhoBytesInterno = 0;
  int _tamanhoBytesExterno = 0;
  String _iconeAtivo = 'msgas_chama';
  String _ultimoUsuarioPrefs = '';

  List<EventoHistoricoDispositivo> _historico = [];
  Map<String, Map<String, dynamic>> _osRascunhos = {};
  Set<int> _osCriadasApp = {};
  List<String> _osOrdem = [];
  Map<String, List<String>> _ordemTarefasRota = {};
  List<Map<String, dynamic>> _rdsLancamentosRaw = [];
  Map<String, dynamic>? _rdsRascunhoColeta;
  List<Map<String, dynamic>> _rdsCatalogoIfsRaw = [];
  Map<String, Map<String, dynamic>> _rdsConfigEstacoesRaw = {};
  List<Map<String, dynamic>> _placasFilaOffline = [];
  List<Map<String, dynamic>> _placasLixeira = [];

  bool get estaInicializado => _inicializado;
  String get modeloDispositivo => _modeloDispositivo;

  PreferenciasApp get preferencias => preferenciasNotifier.value;

  InfoCofreDispositivo get info => InfoCofreDispositivo(
        modelo: _modeloDispositivo,
        sdkInt: _sdkInt,
        temPermissaoArmazenamento: _temPermissaoArmazenamento,
        caminhoCofre: _caminhoCofreExterno,
        tamanhoBytesInterno: _tamanhoBytesInterno,
        tamanhoBytesExterno: _tamanhoBytesExterno,
        iconeAtivo: _iconeAtivo,
        totalEventos: _historico.length,
        totalOsMovel: _historico.where((e) => e.modulo == 'os_movel').length,
        totalMedidasRds: _historico.where((e) => e.modulo == 'medidas_rds').length,
        totalPlacas: _historico.where((e) => e.modulo == 'placas').length,
      );

  Map<String, Map<String, dynamic>> get osRascunhos =>
      _osRascunhos.map((k, v) => MapEntry(k, Map<String, dynamic>.from(v)));
  Set<int> get osCriadasApp => Set<int>.from(_osCriadasApp);
  List<String> get osOrdem => List<String>.from(_osOrdem);
  Map<String, List<String>> get ordemTarefasRota =>
      _ordemTarefasRota.map((k, v) => MapEntry(k, List<String>.from(v)));
  List<String> obterOrdemTarefasRota(int woNo) =>
      List<String>.from(_ordemTarefasRota['$woNo'] ?? const []);
  List<Map<String, dynamic>> get rdsLancamentosRaw =>
      _rdsLancamentosRaw.map((e) => Map<String, dynamic>.from(e)).toList();
  Map<String, dynamic>? get rdsRascunhoColeta =>
      _rdsRascunhoColeta == null ? null : Map<String, dynamic>.from(_rdsRascunhoColeta!);
  List<Map<String, dynamic>> get rdsCatalogoIfsRaw =>
      _rdsCatalogoIfsRaw.map((e) => Map<String, dynamic>.from(e)).toList();
  Map<String, dynamic>? obterRdsConfigEstacaoRaw(String chaveUnica) {
    final m = _rdsConfigEstacoesRaw[chaveUnica];
    return m == null ? null : Map<String, dynamic>.from(m);
  }
  List<Map<String, dynamic>> get placasFilaOffline =>
      _placasFilaOffline.map((e) => Map<String, dynamic>.from(e)).toList();
  List<Map<String, dynamic>> get placasLixeira =>
      _placasLixeira.map((e) => Map<String, dynamic>.from(e)).toList();

  List<EventoHistoricoDispositivo> listarHistorico({String? modulo}) {
    if (modulo == null || modulo.isEmpty) {
      return List<EventoHistoricoDispositivo>.from(_historico);
    }
    return _historico.where((e) => e.modulo == modulo).toList();
  }

  String obterUsuarioSessaoAtual() {
    final sessao = IfsClient().usuarioSessao.trim();
    if (sessao.isNotEmpty) return sessao.toUpperCase();
    if (_ultimoUsuarioPrefs.trim().isNotEmpty) return _ultimoUsuarioPrefs.trim().toUpperCase();
    return 'Dispositivo Local';
  }

  Future<void> inicializarERestaurar({bool forcarReleituraExterna = false}) async {
    if (_inicializado && !forcarReleituraExterna) return;
    if (_inicializacaoEmCurso != null) {
      await _inicializacaoEmCurso;
      if (!forcarReleituraExterna) return;
    }
    _inicializacaoEmCurso = _executarInicializacao(forcarReleituraExterna: forcarReleituraExterna);
    try {
      await _inicializacaoEmCurso;
    } finally {
      _inicializacaoEmCurso = null;
    }
  }

  Future<void> _executarInicializacao({bool forcarReleituraExterna = false}) async {
    await _atualizarInfoNativa();

    try {
      final prefs = await SharedPreferences.getInstance();
      _ultimoUsuarioPrefs = (prefs.getString('ifs_ultimo_usuario') ?? '').trim();
    } catch (e) {
      AppLogger.i.warn('CofreDispositivo', 'Falha ao ler ifs_ultimo_usuario', erro: e);
    }

    final memoriaAtual = _inicializado ? _exportarEstadoAtualMap() : <String, dynamic>{};
    final internoMap = await _lerJsonInternoOuShared();
    final legadoMap = await _migrarSharedPreferencesLegado();
    final externoMap = (_temPermissaoArmazenamento || forcarReleituraExterna)
        ? await _lerJsonExterno()
        : <String, dynamic>{};

    final fontes = <Map<String, dynamic>>[
      if (memoriaAtual.isNotEmpty) memoriaAtual,
      if (internoMap.isNotEmpty) internoMap,
      if (legadoMap.isNotEmpty) legadoMap,
      if (externoMap.isNotEmpty) externoMap,
    ];
    var consolidado = <String, dynamic>{};
    for (final src in fontes) {
      consolidado = consolidado.isEmpty ? mesclarCofres(src, const {}) : mesclarCofres(consolidado, src);
    }
    if (consolidado.isEmpty) {
      consolidado = mesclarCofres(const {}, const {});
    }
    _aplicarSnapshotEmMemoria(consolidado);

    // Sincronizar ícone ativo informado pelo PackageManager se ainda estiver padrão
    if (_iconeAtivo.isNotEmpty &&
        kIconesAppDisponiveis.any((i) => i.id == _iconeAtivo) &&
        preferencias.iconeApp != _iconeAtivo) {
      preferenciasNotifier.value = preferencias.copyWith(iconeApp: _iconeAtivo);
    }

    _inicializado = true;
    await _persistirTudoAgora();
    versaoDadosNotifier.value++;
  }

  Future<void> _atualizarInfoNativa() async {
    try {
      final raw = await _channel.invokeMethod('obterInfoDispositivo');
      if (raw is Map) {
        _modeloDispositivo = (raw['modelo'] ?? 'Android').toString();
        _sdkInt = int.tryParse('${raw['sdkInt'] ?? 0}') ?? 0;
        _temPermissaoArmazenamento = raw['temPermissaoArmazenamento'] == true;
        _caminhoCofreExterno = (raw['caminhoCofre'] ?? '').toString();
        _tamanhoBytesInterno = int.tryParse('${raw['tamanhoBytesInterno'] ?? 0}') ?? 0;
        _tamanhoBytesExterno = int.tryParse('${raw['tamanhoBytesExterno'] ?? 0}') ?? 0;
        _iconeAtivo = (raw['iconeAtivo'] ?? 'msgas_chama').toString();
      }
    } on MissingPluginException {
      // Ambiente de testes unitários sem plataforma Android
    } catch (e) {
      AppLogger.i.warn('CofreDispositivo', 'Falha em obterInfoDispositivo', erro: e);
    }
  }

  Map<String, dynamic> _decodificarMapaSeguro(String? raw) {
    if (raw == null || raw.trim().isEmpty) return {};
    try {
      final dec = jsonDecode(raw);
      if (dec is Map) return Map<String, dynamic>.from(dec);
    } catch (e) {
      AppLogger.i.warn('CofreDispositivo', 'JSON inválido no cofre ignorado', erro: e);
    }
    return {};
  }

  Future<Map<String, dynamic>> _lerJsonInternoOuShared() async {
    try {
      final rawNat = await _channel.invokeMethod<String>('lerCofreInterno');
      final m = _decodificarMapaSeguro(rawNat);
      if (m.isNotEmpty) return m;
    } on MissingPluginException {
      // Fallback via SharedPreferences fora do Android
    } catch (e) {
      AppLogger.i.warn('CofreDispositivo', 'Falha ao ler cofre interno nativo', erro: e);
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      return _decodificarMapaSeguro(prefs.getString(_prefFallbackKey));
    } catch (e) {
      AppLogger.i.warn('CofreDispositivo', 'Falha ao ler fallback SharedPreferences', erro: e);
      return {};
    }
  }

  Future<Map<String, dynamic>> _lerJsonExterno() async {
    try {
      final raw = await _channel.invokeMethod<String>('lerCofreExterno');
      return _decodificarMapaSeguro(raw);
    } on MissingPluginException {
      return {};
    } catch (e) {
      AppLogger.i.warn('CofreDispositivo', 'Falha ao ler cofre externo nativo', erro: e);
      return {};
    }
  }

  Future<Map<String, dynamic>> _migrarSharedPreferencesLegado() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hist = <Map<String, dynamic>>[];
      final osRasc = <String, dynamic>{};
      final criadas = <int>{};
      var osOrd = <String>[];
      final rdsList = <Map<String, dynamic>>[];
      final fila = <Map<String, dynamic>>[];
      final lix = <Map<String, dynamic>>[];

      // Placas legado
      for (final raw in prefs.getStringList('placas_historico') ?? const <String>[]) {
        final m = _decodificarMapaSeguro(raw);
        if (m.isEmpty) continue;
        final woNo = int.tryParse('${m['woNo'] ?? ''}');
        final tag = (m['tag'] ?? '').toString();
        final acao = (m['acao'] ?? 'Operação em Placa').toString();
        hist.add(EventoHistoricoDispositivo(
          id: (m['id'] ?? 'LEG_PL_${tag}_${m['em'] ?? ''}').toString(),
          modulo: 'placas',
          tipo: woNo != null ? 'PLACA_OS_PROBLEMA' : 'PLACA_OPERACAO',
          titulo: tag.isNotEmpty ? '$tag — $acao' : acao,
          subtitulo: m['coord'] != null ? 'Coord: ${m['coord']}' : '',
          status: 'ok',
          em: (m['em'] ?? DateTime.now().toIso8601String()).toString(),
          usuario: _ultimoUsuarioPrefs.isNotEmpty ? _ultimoUsuarioPrefs.toUpperCase() : 'Histórico Anterior',
          dispositivo: _modeloDispositivo,
          referencia: woNo != null ? 'OS #$woNo · $tag' : tag,
          detalhes: sanitizarDetalhesCompactos({
            'tag': tag,
            'site': (m['site'] ?? 'CGR').toString(),
            if (woNo != null) 'woNo': woNo,
            'acao': acao,
            if (m['coord'] != null) 'coord': m['coord'].toString(),
          }),
        ).toJson());
      }
      for (final raw in prefs.getStringList('placas_fila_offline') ?? const <String>[]) {
        final m = _decodificarMapaSeguro(raw);
        if (m.isNotEmpty) fila.add(m);
      }
      for (final raw in prefs.getStringList('placas_lixeira') ?? const <String>[]) {
        final m = _decodificarMapaSeguro(raw);
        if (m.isNotEmpty) lix.add(sanitizarDetalhesCompactos(m));
      }

      // Medidas RDS legado
      for (final raw in prefs.getStringList('medidas_rds_pre_salvos') ?? const <String>[]) {
        final m = _decodificarMapaSeguro(raw);
        if (m.isNotEmpty) rdsList.add(m);
      }

      // OS Móvel legado por qualquer resourceId
      for (final key in prefs.getKeys()) {
        if (key.startsWith('os_movel_rascunhos_')) {
          final m = _decodificarMapaSeguro(prefs.getString(key));
          m.forEach((rk, rv) {
            if (rv is Map) osRasc[rk] = Map<String, dynamic>.from(rv);
          });
        } else if (key.startsWith('os_movel_criadas_app_')) {
          for (final item in prefs.getStringList(key) ?? const <String>[]) {
            final n = int.tryParse(item);
            if (n != null && n > 0) criadas.add(n);
          }
        } else if (key.startsWith('os_movel_ordem_') && osOrd.isEmpty) {
          osOrd = prefs.getStringList(key) ?? <String>[];
        }
      }

      final prefsLegado = <String, dynamic>{
        if (prefs.containsKey('ultimo_modulo_ativo'))
          'ultimoModulo': prefs.getString('ultimo_modulo_ativo') ?? 'placas',
        if (prefs.containsKey('placas_regiao'))
          'placasRegiao': prefs.getString('placas_regiao') ?? 'AUTO',
        if (prefs.containsKey('placas_raio'))
          'placasRaio': prefs.getDouble('placas_raio') ?? 12.0,
        if (prefs.containsKey('placas_retencao_lixeira'))
          'placasRetencaoLixeira': prefs.getString('placas_retencao_lixeira') ?? '30',
      };
      if (prefsLegado.isNotEmpty) {
        prefsLegado['atualizadoEmIso'] = '2000-01-01T00:00:00.000Z';
      }

      if (hist.isEmpty &&
          osRasc.isEmpty &&
          criadas.isEmpty &&
          osOrd.isEmpty &&
          rdsList.isEmpty &&
          fila.isEmpty &&
          lix.isEmpty &&
          prefsLegado.isEmpty) {
        return {};
      }

      return {
        if (prefsLegado.isNotEmpty) 'preferencias': prefsLegado,
        'historico': hist,
        'osRascunhos': osRasc,
        'osCriadasApp': criadas.toList(),
        'osOrdem': osOrd,
        'rdsLancamentos': rdsList,
        'placasFilaOffline': fila,
        'placasLixeira': lix,
      };
    } on Object catch (e) {
      AppLogger.i.debug('CofreDispositivo', 'Fallback acionado', erro: e);
      return {};
    }
  }

  void _aplicarSnapshotEmMemoria(Map<String, dynamic> snap) {
    if (snap['preferencias'] is Map) {
      preferenciasNotifier.value =
          PreferenciasApp.fromJson(Map<String, dynamic>.from(snap['preferencias'] as Map));
    }

    _historico = ((snap['historico'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => EventoHistoricoDispositivo.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final rascOut = <String, Map<String, dynamic>>{};
    if (snap['osRascunhos'] is Map) {
      (snap['osRascunhos'] as Map).forEach((k, v) {
        if (v is Map) rascOut[k.toString()] = Map<String, dynamic>.from(v);
      });
    }
    _osRascunhos = rascOut;

    _osCriadasApp = ((snap['osCriadasApp'] as List?) ?? const [])
        .map((e) => int.tryParse('$e'))
        .whereType<int>()
        .where((e) => e > 0)
        .toSet();

    _osOrdem = ((snap['osOrdem'] as List?) ?? const []).map((e) => '$e').toList();

    final rotaOut = <String, List<String>>{};
    if (snap['ordemTarefasRota'] is Map) {
      (snap['ordemTarefasRota'] as Map).forEach((k, v) {
        if (v is List) {
          final lista = v.map((e) => '$e'.trim()).where((s) => s.isNotEmpty).toList();
          if (lista.isNotEmpty) rotaOut[k.toString()] = lista;
        }
      });
    }
    _ordemTarefasRota = rotaOut;

    _rdsLancamentosRaw = ((snap['rdsLancamentos'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    _rdsRascunhoColeta = snap['rdsRascunhoColeta'] is Map
        ? Map<String, dynamic>.from(snap['rdsRascunhoColeta'] as Map)
        : null;

    _rdsCatalogoIfsRaw = ((snap['rdsCatalogoIfs'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where((e) => (e['tagPadrao'] ?? e['id'] ?? '').toString().trim().isNotEmpty)
        .toList();

    _rdsConfigEstacoesRaw = <String, Map<String, dynamic>>{};
    if (snap['rdsConfigEstacoes'] is Map) {
      (snap['rdsConfigEstacoes'] as Map).forEach((k, v) {
        if (v is Map) {
          _rdsConfigEstacoesRaw[k.toString()] = Map<String, dynamic>.from(v);
        }
      });
    }

    _placasFilaOffline = ((snap['placasFilaOffline'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    _placasLixeira = ((snap['placasLixeira'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => sanitizarDetalhesCompactos(Map<String, dynamic>.from(e)))
        .toList();
  }

  Map<String, dynamic> _exportarEstadoAtualMap() {
    return {
      'versaoSchema': 2,
      'atualizadoEmIso': DateTime.now().toIso8601String(),
      'preferencias': preferencias.toJson(),
      'historico': _historico.map((e) => e.toJson()).toList(),
      'osRascunhos': _osRascunhos,
      'osCriadasApp': _osCriadasApp.toList()..sort(),
      'osOrdem': _osOrdem,
      if (_ordemTarefasRota.isNotEmpty) 'ordemTarefasRota': _ordemTarefasRota,
      'rdsLancamentos': _rdsLancamentosRaw,
      if (_rdsRascunhoColeta != null) 'rdsRascunhoColeta': _rdsRascunhoColeta,
      if (_rdsCatalogoIfsRaw.isNotEmpty)
        'rdsCatalogoIfs': _rdsCatalogoIfsRaw,
      if (_rdsConfigEstacoesRaw.isNotEmpty)
        'rdsConfigEstacoes': _rdsConfigEstacoesRaw,
      'placasFilaOffline': _placasFilaOffline,
      'placasLixeira': _placasLixeira,
    };
  }

  void _agendarPersistir({bool imediato = false}) {
    versaoDadosNotifier.value++;
    _debounceGravar?.cancel();
    if (!imediato) {
      _debounceGravar = Timer(const Duration(milliseconds: 220), () {
        unawaited(_persistirTudoAgora());
      });
    }
  }

  Future<void> _persistirTudoAgora() => _enfileirarIo(() async {
        final snap = _exportarEstadoAtualMap();
        final jsonStr = jsonEncode(snap);

        try {
          final resInt = await _channel.invokeMethod('gravarCofreInterno', {'json': jsonStr});
          if (resInt is Map && resInt['tamanhoBytes'] != null) {
            _tamanhoBytesInterno = int.tryParse('${resInt['tamanhoBytes']}') ?? _tamanhoBytesInterno;
          }
        } on MissingPluginException {
          try {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_prefFallbackKey, jsonStr);
          } catch (e) {
            AppLogger.i.warn('CofreDispositivo', 'Falha ao gravar cofre em SharedPreferences', erro: e);
          }
        } catch (e) {
          AppLogger.i.warn('CofreDispositivo', 'Falha ao gravar cofre interno nativo', erro: e);
        }

        if (_temPermissaoArmazenamento) {
          try {
            final resExt = await _channel.invokeMethod('gravarCofreExterno', {'json': jsonStr});
            if (resExt is Map) {
              _tamanhoBytesExterno = int.tryParse('${resExt['tamanhoBytes'] ?? 0}') ?? _tamanhoBytesExterno;
              if ((resExt['caminho'] ?? '').toString().isNotEmpty) {
                _caminhoCofreExterno = resExt['caminho'].toString();
              }
            }
          } on MissingPluginException {
            // Ambiente de teste fora do Android
          } catch (e) {
            AppLogger.i.warn('CofreDispositivo', 'Falha ao espelhar cofre externo', erro: e);
          }
        }

        // Espelhar apenas preferências leves essenciais para arranque rápido
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('ultimo_modulo_ativo', preferencias.ultimoModulo);
          await prefs.setString('placas_regiao', preferencias.placasRegiao);
          await prefs.setDouble('placas_raio', preferencias.placasRaio);
          await prefs.setString('placas_retencao_lixeira', preferencias.placasRetencaoLixeira);
        } catch (e) {
          AppLogger.i.warn('CofreDispositivo', 'Falha ao espelhar preferências leves', erro: e);
        }
      });

  // ==================== ARMAZENAMENTO FATIADO ATÔMICO (OFFLINE QUEUE / CACHE) ====================

  Future<String?> lerArquivoFatiadoRaw(String nomeArquivo) => _enfileirarIo(() async {
        try {
          final raw = await _channel.invokeMethod<String>('lerArquivoLocal', {'nome': nomeArquivo});
          if (raw != null && raw.trim().isNotEmpty) return raw;
        } on MissingPluginException {
          // Fallback em testes desktop
        } catch (e) {
          AppLogger.i.warn('CofreDispositivo', 'Falha ao ler fatia $nomeArquivo', erro: e);
        }
        try {
          final prefs = await SharedPreferences.getInstance();
          return prefs.getString('slice_$nomeArquivo');
        } catch (e) {
          AppLogger.i.warn('CofreDispositivo', 'Falha ao ler fallback slice_$nomeArquivo', erro: e);
          return null;
        }
      });

  Future<void> gravarArquivoFatiadoRaw(String nomeArquivo, String conteudo) => _enfileirarIo(() async {
        try {
          await _channel.invokeMethod('gravarArquivoLocalAtomico', {
            'nome': nomeArquivo,
            'conteudo': conteudo,
          });
          return;
        } on MissingPluginException {
          // Fallback em testes desktop
        } catch (e) {
          AppLogger.i.warn('CofreDispositivo', 'Falha ao gravar fatia $nomeArquivo nativamente', erro: e);
        }
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('slice_$nomeArquivo', conteudo);
        } catch (e) {
          AppLogger.i.warn('CofreDispositivo', 'Falha ao gravar fallback slice_$nomeArquivo', erro: e);
        }
      });

  Future<Map<String, dynamic>?> lerCacheFilaOs() async {
    final raw = await lerArquivoFatiadoRaw('os_queue_cache.json');
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final dec = jsonDecode(raw);
      if (dec is Map) return Map<String, dynamic>.from(dec);
    } catch (e) {
      AppLogger.i.warn('CofreDispositivo', 'Cache de fila OS inválido', erro: e);
    }
    return null;
  }

  Future<void> salvarCacheFilaOs(Map<String, dynamic> snapshot) async {
    await gravarArquivoFatiadoRaw('os_queue_cache.json', jsonEncode(snapshot));
  }

  Future<List<Map<String, dynamic>>> lerOsOfflineBrutas() async {
    final raw = await lerArquivoFatiadoRaw('os_offline_queue.json');
    if (raw == null || raw.trim().isEmpty) return [];
    try {
      final dec = jsonDecode(raw);
      if (dec is List) {
        return dec.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      }
    } catch (e) {
      AppLogger.i.warn('CofreDispositivo', 'Lista de OS Offline corrompida', erro: e);
    }
    return [];
  }

  Future<void> salvarOsOfflineBrutas(List<Map<String, dynamic>> lista) async {
    await gravarArquivoFatiadoRaw('os_offline_queue.json', jsonEncode(lista));
    versaoDadosNotifier.value++;
  }

  Future<List<Map<String, dynamic>>> lerSyncJobsBrutos() async {
    final raw = await lerArquivoFatiadoRaw('sync_outbox.json');
    if (raw == null || raw.trim().isEmpty) return [];
    try {
      final dec = jsonDecode(raw);
      if (dec is List) {
        return dec.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      }
    } catch (e) {
      AppLogger.i.warn('CofreDispositivo', 'Fila SyncOutbox corrompida', erro: e);
    }
    return [];
  }

  Future<void> salvarSyncJobsBrutos(List<Map<String, dynamic>> lista) async {
    await gravarArquivoFatiadoRaw('sync_outbox.json', jsonEncode(lista));
    versaoDadosNotifier.value++;
  }

  Future<void> registrarEvento({
    required String modulo,
    required String tipo,
    required String titulo,
    String subtitulo = '',
    String status = 'ok',
    String referencia = '',
    String? usuarioOverride,
    Map<String, dynamic> detalhes = const {},
    bool persistirImediato = true,
  }) async {
    await inicializarERestaurar();
    final agora = DateTime.now();
    final ev = EventoHistoricoDispositivo(
      id: 'EV_${agora.microsecondsSinceEpoch}_${_historico.length}',
      modulo: modulo,
      tipo: tipo,
      titulo: titulo,
      subtitulo: subtitulo,
      status: status,
      em: agora.toIso8601String(),
      usuario: (usuarioOverride ?? '').trim().isNotEmpty
          ? usuarioOverride!.trim().toUpperCase()
          : obterUsuarioSessaoAtual(),
      dispositivo: _modeloDispositivo,
      referencia: referencia,
      detalhes: sanitizarDetalhesCompactos(detalhes),
    );
    _historico.insert(0, ev);
    if (_historico.length > kMaxEventosHistorico) {
      _historico = _historico.sublist(0, kMaxEventosHistorico);
    }
    _agendarPersistir(imediato: persistirImediato);
    if (persistirImediato) {
      await _persistirTudoAgora();
    }
  }

  Future<void> marcarEventoExcluidoNoIfs(String id) async {
    final idx = _historico.indexWhere((e) => e.id == id);
    if (idx < 0) return;
    final ev = _historico[idx];
    final novDet = Map<String, dynamic>.from(ev.detalhes)..['excluidoNoIfs'] = true;
    _historico[idx] = EventoHistoricoDispositivo(
      id: ev.id,
      modulo: ev.modulo,
      tipo: ev.tipo,
      titulo: ev.titulo,
      subtitulo: ev.subtitulo,
      status: 'cancelado',
      em: ev.em,
      usuario: ev.usuario,
      dispositivo: ev.dispositivo,
      referencia: ev.referencia,
      detalhes: novDet,
    );
    _agendarPersistir(imediato: true);
    await _persistirTudoAgora();
  }

  // ==================== API DE ESTADO POR MÓDULO (VINCULADA AO DISPOSITIVO) ====================

  static const String _prefPrimeiroPontoAutoKey = 'pref_os_primeiro_ponto_auto_v1';

  Future<bool> lerPrimeiroPontoAutomatico({bool padrao = true}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!prefs.containsKey(_prefPrimeiroPontoAutoKey)) return padrao;
      return prefs.getBool(_prefPrimeiroPontoAutoKey) ?? padrao;
    } on Object catch (e) {
      AppLogger.i.debug('CofreDispositivo', 'Falha ao ler pref 1º ponto auto', erro: e);
      return padrao;
    }
  }

  Future<void> salvarPrimeiroPontoAutomatico(bool ativo) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefPrimeiroPontoAutoKey, ativo);
    } on Object catch (e) {
      AppLogger.i.warn('CofreDispositivo', 'Falha ao salvar pref 1º ponto auto', erro: e);
    }
  }

  Future<int> mesclarEventosHistoricoExternos(List<EventoHistoricoDispositivo> eventos) async {
    if (eventos.isEmpty) return 0;
    await inicializarERestaurar();
    final idsExistentes = _historico.map((e) => e.id).toSet();
    var inseridos = 0;
    for (final ev in eventos) {
      if (ev.id.trim().isEmpty || idsExistentes.contains(ev.id)) continue;
      idsExistentes.add(ev.id);
      _historico.add(
        EventoHistoricoDispositivo(
          id: ev.id,
          modulo: ev.modulo,
          tipo: ev.tipo,
          titulo: ev.titulo,
          subtitulo: ev.subtitulo,
          status: ev.status,
          em: ev.em,
          usuario: ev.usuario,
          dispositivo: ev.dispositivo,
          referencia: ev.referencia,
          detalhes: sanitizarDetalhesCompactos(ev.detalhes),
        ),
      );
      inseridos++;
    }
    if (inseridos > 0) {
      _historico.sort((a, b) => b.em.compareTo(a.em));
      if (_historico.length > kMaxEventosHistorico) {
        _historico = _historico.sublist(0, kMaxEventosHistorico);
      }
      _agendarPersistir(imediato: true);
      await _persistirTudoAgora();
      versaoDadosNotifier.value++;
    }
    return inseridos;
  }

  Future<void> semearOuMigrarRascunhoOs({
    required int woNoDestino,
    required Map<String, dynamic> campos,
  }) async {
    if (woNoDestino <= 0) return;
    await inicializarERestaurar();
    final chave = '$woNoDestino';
    final mapa = Map<String, Map<String, dynamic>>.from(_osRascunhos);
    final atual = mapa[chave] != null ? Map<String, dynamic>.from(mapa[chave]!) : <String, dynamic>{};

    void mesclarMapaInterno(String k) {
      final novo = campos[k];
      if (novo is Map) {
        final base = atual[k] is Map ? Map<String, dynamic>.from(atual[k] as Map) : <String, dynamic>{};
        novo.forEach((nk, nv) {
          final ks = nk.toString();
          if (!base.containsKey(ks) || '${base[ks] ?? ''}'.trim().isEmpty) {
            base[ks] = nv;
          }
        });
        atual[k] = base;
      }
    }

    for (final mk in const ['pontos', 'pontosBatidos', 'pontosNaoTem', 'pontosEditadosManual', 'dados0800', 'dadosAcomp']) {
      mesclarMapaInterno(mk);
    }
    campos.forEach((k, v) {
      if (const {'pontos', 'pontosBatidos', 'pontosNaoTem', 'pontosEditadosManual', 'dados0800', 'dadosAcomp'}.contains(k)) {
        return;
      }
      if (!atual.containsKey(k) || atual[k] == null || '${atual[k]}'.trim().isEmpty) {
        atual[k] = v;
      }
    });
    atual['atualizadoEmIso'] = DateTime.now().toIso8601String();
    mapa[chave] = atual;
    await salvarOsRascunhos(mapa, imediato: true);
    versaoDadosNotifier.value++;
  }

  Future<void> salvarOsRascunhos(Map<String, Map<String, dynamic>> mapa, {bool imediato = false}) async {
    final limpo = <String, Map<String, dynamic>>{};
    mapa.forEach((k, v) {
      final copy = Map<String, dynamic>.from(v);
      copy['atualizadoEmIso'] ??= DateTime.now().toIso8601String();
      limpo[k] = copy;
    });
    _osRascunhos = limpo;
    _agendarPersistir(imediato: imediato);
    if (imediato) await _persistirTudoAgora();
  }

  Future<void> registrarOsCriadaNoApp(int woNo) async {
    if (woNo <= 0) return;
    _osCriadasApp.add(woNo);
    _agendarPersistir(imediato: true);
    await _persistirTudoAgora();
  }

  Future<void> salvarOsOrdem(List<String> ordem) async {
    _osOrdem = List<String>.from(ordem);
    _agendarPersistir(imediato: true);
    await _persistirTudoAgora();
  }

  Future<void> salvarOrdemTarefasRota(int woNo, List<String> ordemTaskSeqs) async {
    if (woNo <= 0) return;
    _ordemTarefasRota['$woNo'] = List<String>.from(ordemTaskSeqs);
    _agendarPersistir(imediato: true);
    await _persistirTudoAgora();
  }

  Future<void> salvarRdsLancamentosRaw(List<Map<String, dynamic>> lista) async {
    _rdsLancamentosRaw = lista.map((e) => Map<String, dynamic>.from(e)).toList();
    _agendarPersistir(imediato: true);
    await _persistirTudoAgora();
  }

  Future<void> salvarRdsRascunhoColeta(Map<String, dynamic>? rascunho) async {
    if (rascunho == null) {
      _rdsRascunhoColeta = null;
    } else {
      _rdsRascunhoColeta = {
        ...rascunho,
        'atualizadoEmIso': DateTime.now().toIso8601String(),
      };
    }
    _agendarPersistir(imediato: false);
  }

  Future<void> salvarRdsCatalogoIfsRaw(List<Map<String, dynamic>> lista) async {
    _rdsCatalogoIfsRaw = lista.map((e) => Map<String, dynamic>.from(e)).toList();
    _agendarPersistir(imediato: true);
    await _persistirTudoAgora();
  }

  Future<void> salvarRdsConfigEstacaoRaw(
    String chaveUnica,
    Map<String, dynamic>? config,
  ) async {
    if (config == null) {
      _rdsConfigEstacoesRaw.remove(chaveUnica);
    } else {
      _rdsConfigEstacoesRaw[chaveUnica] = Map<String, dynamic>.from(config);
    }
    _agendarPersistir(imediato: true);
    await _persistirTudoAgora();
  }

  Future<void> salvarPlacasEstado({
    List<Map<String, dynamic>>? filaOffline,
    List<Map<String, dynamic>>? lixeira,
  }) async {
    if (filaOffline != null) {
      _placasFilaOffline = filaOffline.map((e) => Map<String, dynamic>.from(e)).toList();
    }
    if (lixeira != null) {
      _placasLixeira = lixeira.map((e) => sanitizarDetalhesCompactos(Map<String, dynamic>.from(e))).toList();
    }
    _agendarPersistir(imediato: true);
    await _persistirTudoAgora();
  }

  Future<void> atualizarPreferencias(PreferenciasApp Function(PreferenciasApp atual) update) async {
    final nova = update(preferencias).copyWith(atualizadoEmIso: DateTime.now().toIso8601String());
    preferenciasNotifier.value = nova;
    _agendarPersistir(imediato: true);
    await _persistirTudoAgora();
  }

  // ==================== PROTEÇÃO, ÍCONE, BACKUP E EXCEL ====================

  Future<bool> solicitarPermissaoProtecao() async {
    try {
      final ok = await _channel.invokeMethod<bool>('solicitarPermissaoArmazenamento') ?? false;
      await _atualizarInfoNativa();
      if (ok) {
        await inicializarERestaurar(forcarReleituraExterna: true);
      } else {
        versaoDadosNotifier.value++;
      }
      return ok;
    } on MissingPluginException {
      return false;
    } on Object catch (e) {
      AppLogger.i.debug('CofreDispositivo', 'Fallback acionado', erro: e);
      return false;
    }
  }

  Future<bool> trocarIconeApp(String iconeId) async {
    if (!kIconesAppDisponiveis.any((i) => i.id == iconeId)) return false;
    try {
      final ok = await _channel.invokeMethod<bool>('trocarIconeApp', {'iconeId': iconeId}) ?? false;
      if (ok) {
        _iconeAtivo = iconeId;
        await atualizarPreferencias((p) => p.copyWith(iconeApp: iconeId));
      }
      return ok;
    } on MissingPluginException {
      _iconeAtivo = iconeId;
      await atualizarPreferencias((p) => p.copyWith(iconeApp: iconeId));
      return true;
    } on Object catch (e) {
      AppLogger.i.debug('CofreDispositivo', 'Fallback acionado', erro: e);
      return false;
    }
  }

  Future<bool> exportarBackupManual() async {
    try {
      final snap = _exportarEstadoAtualMap();
      final jsonStr = const JsonEncoder.withIndent('  ').convert(snap);
      final agora = DateTime.now();
      final stamp =
          '${agora.year}-${agora.month.toString().padLeft(2, '0')}-${agora.day.toString().padLeft(2, '0')}';
      return await _channel.invokeMethod<bool>('exportarBackupManualJson', {
            'json': jsonStr,
            'nomeSugerido': 'MSGAS_Historico_Dispositivo_$stamp.json',
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on Object catch (e) {
      AppLogger.i.debug('CofreDispositivo', 'Fallback acionado', erro: e);
      return false;
    }
  }

  Future<int?> importarBackupManual() async {
    try {
      final raw = await _channel.invokeMethod<String>('importarBackupManualJson');
      if (raw == null || raw.trim().isEmpty) return null;
      final ext = _decodificarMapaSeguro(raw);
      if (ext.isEmpty) return null;
      final antes = _historico.length;
      final merged = mesclarCofres(_exportarEstadoAtualMap(), ext);
      _aplicarSnapshotEmMemoria(merged);
      await _persistirTudoAgora();
      versaoDadosNotifier.value++;
      return (_historico.length - antes).clamp(0, _historico.length);
    } on MissingPluginException {
      return null;
    } on Object catch (e) {
      AppLogger.i.debug('CofreDispositivo', 'Fallback acionado', erro: e);
      return null;
    }
  }

  static String _fmtDataHoraBr(String iso) {
    final dt = DateTime.tryParse(iso);
    if (dt == null) return iso;
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mi = dt.minute.toString().padLeft(2, '0');
    return '$dd/$mm/${dt.year} $hh:$mi';
  }

  Map<String, dynamic> construirPayloadExcel() {
    final agoraStr = _fmtDataHoraBr(DateTime.now().toIso8601String());
    final osEvs = _historico.where((e) => e.modulo == 'os_movel').toList();
    final rdsEvs = _historico.where((e) => e.modulo == 'medidas_rds').toList();
    final placasEvs = _historico.where((e) => e.modulo == 'placas').toList();

    final usuariosMap = <String, int>{};
    for (final e in _historico) {
      usuariosMap[e.usuario] = (usuariosMap[e.usuario] ?? 0) + 1;
    }

    final resumoRows = <List<String>>[
      ['Campo / Seção', 'Informação / Valor'],
      ['Aplicativo', 'MSGÁS SERVIÇO DE CAMPO v2.9.0+11'],
      ['Dispositivo', _modeloDispositivo],
      ['Usuário da Sessão Atual', obterUsuarioSessaoAtual()],
      ['Data/Hora da Exportação', agoraStr],
      ['Cofre Permanente', _caminhoCofreExterno.isEmpty ? 'Armazenamento interno' : _caminhoCofreExterno],
      ['Total de Registros no Dispositivo', '${_historico.length}'],
      ['Registros — OS Dispositivo Móvel', '${osEvs.length}'],
      ['Registros — Medidas RDS', '${rdsEvs.length}'],
      ['Registros — Placas', '${placasEvs.length}'],
      ['', ''],
      ['AUTORIA NO DISPOSITIVO', 'QUANTIDADE DE EVENTOS'],
      for (final u in usuariosMap.entries) [u.key, '${u.value}'],
      ['', ''],
      ['Data/Hora', 'Módulo | Ação | Referência | Título | Status | Usuário'],
      for (final e in _historico.take(300))
        [
          _fmtDataHoraBr(e.em),
          '${e.modulo.toUpperCase()} | ${e.tipo} | ${e.referencia} | ${e.titulo} | ${e.status.toUpperCase()} | ${e.usuario}',
        ],
    ];

    final osRows = <List<String>>[
      [
        'Data/Hora',
        'Tipo de Ação',
        'Nº OS / Ref',
        'Título / Diretriz',
        'Status',
        'Técnico / Usuário',
        'Dispositivo',
        'Saída MSGÁS',
        'Chegada no Local',
        'Início Diagnóstico',
        'Finalização',
        'Ajuste Manual Horário',
        'Cliente / Ocorrência / Local',
        'Relato / Descrição Enviada',
      ],
      for (final e in osEvs)
        () {
          final d = e.detalhes;
          final pts = (d['pontos'] is Map) ? Map<String, dynamic>.from(d['pontos'] as Map) : const <String, dynamic>{};
          final dados0800 = (d['dados0800'] is Map) ? Map<String, dynamic>.from(d['dados0800'] as Map) : const <String, dynamic>{};
          final clienteInfo = [
            if ((dados0800['cliente'] ?? '').toString().isNotEmpty) 'Cliente: ${dados0800['cliente']}',
            if ((dados0800['ocorrencia'] ?? '').toString().isNotEmpty) 'Ocorrência: ${dados0800['ocorrencia']}',
            if ((dados0800['local'] ?? '').toString().isNotEmpty) 'Local: ${dados0800['local']}',
          ].join(' · ');
          final relato = (d['descricaoEnviada'] ?? d['relato'] ?? e.subtitulo).toString();
          final editados = (d['pontosEditados'] is List)
              ? (d['pontosEditados'] as List).join(', ')
              : (d['ajusteManual'] == true ? 'Sim' : '');
          return [
            _fmtDataHoraBr(e.em),
            e.tipo,
            e.referencia,
            e.titulo,
            e.status,
            e.usuario,
            e.dispositivo,
            (pts['saida'] ?? d['saida'] ?? '').toString(),
            (pts['chegada'] ?? d['chegada'] ?? '').toString(),
            (pts['inicio'] ?? d['inicio'] ?? '').toString(),
            (pts['fim'] ?? d['fim'] ?? '').toString(),
            editados,
            clienteInfo,
            relato,
          ];
        }(),
    ];

    final rdsRows = <List<String>>[
      [
        'Data/Hora Evento',
        'Data/Hora Coleta',
        'Tipo de Ação',
        'Estação',
        'TAG',
        'Status',
        'Usuário (Sessão)',
        'Dispositivo',
        'Qtd Preenchidas',
        'Qtd Enviadas IFS',
        'Avisos / Erros',
        'Medições Coletadas',
      ],
      for (final e in rdsEvs)
        () {
          final d = e.detalhes;
          final meds = (d['medicoesResumo'] ?? '').toString();
          return [
            _fmtDataHoraBr(e.em),
            _fmtDataHoraBr((d['dataHoraColetaIso'] ?? e.em).toString()),
            e.tipo,
            (d['estacaoNome'] ?? e.titulo).toString(),
            (d['tagPadrao'] ?? e.referencia).toString(),
            e.status,
            e.usuario,
            e.dispositivo,
            '${d['qtdPreenchidas'] ?? ''}',
            '${d['qtdEnviadas'] ?? ''}',
            (d['erros'] ?? d['aviso'] ?? '').toString(),
            meds.isNotEmpty ? meds : e.subtitulo,
          ];
        }(),
    ];

    final placasRows = <List<String>>[
      [
        'Data/Hora',
        'Tipo de Ação',
        'TAG Placa',
        'Site',
        'Nº OS',
        'Serviço / Motivo',
        'Coordenada',
        'Coord. Anterior',
        'Deslocamento (m)',
        'Status',
        'Usuário (Sessão)',
        'Dispositivo',
        'Observações',
      ],
      for (final e in placasEvs)
        () {
          final d = e.detalhes;
          return [
            _fmtDataHoraBr(e.em),
            e.tipo,
            (d['tag'] ?? e.referencia).toString(),
            (d['site'] ?? 'CGR').toString(),
            '${d['woNo'] ?? ''}',
            (d['servico'] ?? d['acao'] ?? e.titulo).toString(),
            (d['coord'] ?? '').toString(),
            (d['coordAntiga'] ?? '').toString(),
            '${d['deslocamentoM'] ?? ''}',
            e.status,
            e.usuario,
            e.dispositivo,
            (d['obs'] ?? e.subtitulo).toString(),
          ];
        }(),
    ];

    return {
      'resumoRows': resumoRows,
      'resumoWidths': [36, 68],
      'osRows': osRows,
      'osWidths': [18, 20, 14, 34, 12, 20, 20, 12, 14, 14, 12, 22, 34, 54],
      'rdsRows': rdsRows,
      'rdsWidths': [18, 18, 18, 28, 16, 12, 20, 20, 14, 14, 32, 56],
      'placasRows': placasRows,
      'placasWidths': [18, 20, 18, 10, 12, 26, 24, 24, 16, 12, 20, 20, 38],
    };
  }

  Future<Map<String, dynamic>> exportarExcel() async {
    await inicializarERestaurar();
    final payload = construirPayloadExcel();
    try {
      final raw = await _channel.invokeMethod('exportarExcelDispositivo', {
        'payloadJson': jsonEncode(payload),
      });
      if (raw is Map) return Map<String, dynamic>.from(raw);
      return {'ok': false, 'erro': 'Resposta inválida ao exportar Excel'};
    } on MissingPluginException {
      return {'ok': false, 'erro': 'Exportação Excel disponível apenas no dispositivo Android'};
    } catch (e) {
      return {'ok': false, 'erro': e.toString()};
    }
  }

  Future<bool> compartilharArquivo(
    String caminho, {
    String mimeType = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    String titulo = 'Compartilhar Histórico MSGÁS (Excel)',
  }) async {
    try {
      return await _channel.invokeMethod<bool>('compartilharArquivo', {
            'caminho': caminho,
            'mimeType': mimeType,
            'titulo': titulo,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on Object catch (e) {
      AppLogger.i.debug('CofreDispositivo', 'Fallback acionado', erro: e);
      return false;
    }
  }

  /// Copia a foto capturada para área permanente interna (`filesDir/fotos_os`)
  /// evitando perda no cache temporário ao compartilhar posteriormente com o Teams.
  Future<String> salvarFotoLocalOs({
    required String caminhoOrigem,
    required int woNo,
    required int itemId,
  }) async {
    try {
      final res = await _channel.invokeMethod<String>('salvarFotoLocalOs', {
        'caminhoOrigem': caminhoOrigem,
        'woNo': woNo,
        'itemId': itemId,
      });
      if (res != null && res.trim().isNotEmpty) return res;
    } on MissingPluginException {
      // Testes fora do Android retornam caminho original
    } catch (e) {
      AppLogger.i.warn('CofreDispositivo', 'Falha ao salvar foto local $woNo/$itemId', erro: e);
    }
    return caminhoOrigem;
  }

  /// Copia a descrição oficial da OS para a área de transferência e abre o
  /// Microsoft Teams com texto e fotos locais anexadas via `FileProvider`.
  Future<Map<String, dynamic>> compartilharParaTeams({
    required String texto,
    List<String> caminhosFotos = const [],
    String titulo = 'Relatório OS MSGÁS',
  }) async {
    try {
      final raw = await _channel.invokeMethod('compartilharParaTeams', {
        'texto': texto,
        'caminhosFotos': caminhosFotos,
        'titulo': titulo,
      });
      if (raw is Map) return Map<String, dynamic>.from(raw);
      return {'ok': false, 'erro': 'Resposta inválida ao abrir Teams'};
    } on MissingPluginException {
      return {'ok': false, 'erro': 'Compartilhamento disponível apenas no dispositivo Android'};
    } catch (e) {
      return {'ok': false, 'erro': e.toString()};
    }
  }

  /// Usado apenas em testes unitários para resetar o estado em memória.
  @visibleForTesting
  void resetarParaTestes() {
    _debounceGravar?.cancel();
    _inicializado = false;
    _inicializacaoEmCurso = null;
    _filaIo = Future.value();
    _historico = [];
    _osRascunhos = {};
    _osCriadasApp = {};
    _osOrdem = [];
    _ordemTarefasRota = {};
    _rdsLancamentosRaw = [];
    _rdsRascunhoColeta = null;
    _rdsCatalogoIfsRaw = [];
    _rdsConfigEstacoesRaw = {};
    _placasFilaOffline = [];
    _placasLixeira = [];
    preferenciasNotifier.value = const PreferenciasApp();
  }
}
