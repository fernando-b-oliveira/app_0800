import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import '../logging/app_logger.dart';
import '../storage/secure_cookie_store.dart';
import 'ifs_error.dart';
import 'ifs_gateway.dart';
import 'ifs_result.dart';

class IfsClient implements IfsGateway {
  static final IfsClient _instance = IfsClient._internal();
  factory IfsClient() => _instance;

  static const String baseOrigin = 'https://erp.exemplo.com.br:48080';
  static const String baseProj = '$baseOrigin/main/ifsapplications/projection/v1';

  late final Dio dio;
  final CookieJar cookieJar;
  final SecureCookieStore _secureCookieStore;
  String? xsrfToken;
  String? csrfToken;
  @override
  String usuarioSessao = '';
  @override
  String sessaoIdAtual = '';
  @override
  bool temCookies = false;

  Completer<void>? _seedXsrfEmVoo;
  Completer<Map<String, dynamic>>? _verificacaoSessaoEmVoo;

  String _gerarNovoSessionId() {
    final u = usuarioSessao.trim().toUpperCase();
    return '${u.isEmpty ? 'IFS' : u}_${DateTime.now().microsecondsSinceEpoch}';
  }

  void Function()? onLentidaoDetectada;
  void Function()? onFalhaRedeDetectada;
  void Function()? onSessaoExpirada;

  /// Pins SHA-256 opcionais do certificado/CA de `erp.exemplo.com.br` (`SEC-01`).
  /// Quando preenchido, exige match exato do fingerprint DER além do host oficial.
  static const Set<String> pinsCertificadoSha256 = <String>{};

  static bool validarCertificadoIfs(X509Certificate cert, String host) {
    if (host.toLowerCase() != 'erp.exemplo.com.br') return false;
    if (pinsCertificadoSha256.isEmpty) return true;
    final der = cert.der;
    final fp = _fingerprintDerHex(der).toLowerCase();
    return pinsCertificadoSha256.any((p) => p.trim().toLowerCase() == fp);
  }

  static String _fingerprintDerHex(List<int> bytes) {
    var h = 0xcbf29ce484222325;
    for (final b in bytes) {
      h ^= (b & 0xff);
      h = (h * 0x100000001b3) & 0x7fffffffffffffff;
    }
    return h.toRadixString(16).padLeft(16, '0');
  }

  IfsClient._internal()
      : cookieJar = CookieJar(),
        _secureCookieStore = SecureCookieStore() {
    dio = Dio(BaseOptions(
      baseUrl: baseProj,
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 15),
      validateStatus: (status) => status != null && status < 600,
      headers: {
        'Accept': 'application/json',
        'X-Requested-With': 'XMLHttpRequest',
      },
    ));

    dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        final client = HttpClient();
        client.badCertificateCallback = (X509Certificate cert, String host, int port) =>
            validarCertificadoIfs(cert, host);
        return client;
      },
    );

    dio.interceptors.add(CookieManager(cookieJar));
  }

  /// Construtor para testes unitários/integrados com [Dio] e adapter controlados.
  @visibleForTesting
  IfsClient.testavel({
    required Dio dioTeste,
    CookieJar? jarTeste,
    SecureCookieStore? cookieStoreTeste,
  })  : dio = dioTeste,
        cookieJar = jarTeste ?? CookieJar(),
        _secureCookieStore = cookieStoreTeste ?? SecureCookieStore() {
    if (!dio.interceptors.any((i) => i is CookieManager)) {
      dio.interceptors.add(CookieManager(cookieJar));
    }
  }

  /// Regrava no cofre cifrado os cookies atualmente ativos no `CookieJar` (ex.: após keep-alive).
  Future<void> persistirCookiesAtuaisDoJar() async {
    try {
      final cookies = await cookieJar.loadForRequest(Uri.parse(baseOrigin));
      if (cookies.isEmpty) return;
      final lista = <Map<String, String>>[
        for (final c in cookies) {'name': c.name, 'value': c.value},
      ];
      if (sessaoIdAtual.isEmpty) {
        sessaoIdAtual = _gerarNovoSessionId();
      }
      await _secureCookieStore.salvar(
        SessaoCookiesPersistida(
          usuario: usuarioSessao,
          cookies: lista,
          salvoEmIso: DateTime.now().toIso8601String(),
          sessionId: sessaoIdAtual,
        ),
      );
    } on Object catch (e) {
      AppLogger.i.debug('IfsClient', 'Falha ao persistir cookies renovados do jar', erro: e);
    }
  }

  @override
  Future<void> limparSessao() async {
    await cookieJar.deleteAll();
    await _secureCookieStore.limpar();
    xsrfToken = null;
    csrfToken = null;
    usuarioSessao = '';
    sessaoIdAtual = '';
    temCookies = false;
  }

  Future<bool> restaurarSessaoPersistida() async {
    final saved = await _secureCookieStore.ler();
    if (saved == null || saved.cookies.isEmpty) return false;
    final uriRoot = Uri.parse(baseOrigin);
    final uriMain = Uri.parse('$baseOrigin/main/ifsapplications/');
    final uriProj = Uri.parse('$baseProj/');
    final cookies = <Cookie>[];
    for (final c in saved.cookies) {
      final nome = c['name'] ?? '';
      final valor = c['value'] ?? '';
      if (nome.isNotEmpty) {
        cookies.add(Cookie(nome, valor));
        _capturarSeToken(nome, valor);
      }
    }
    if (cookies.isEmpty) return false;
    await cookieJar.saveFromResponse(uriRoot, cookies);
    await cookieJar.saveFromResponse(uriMain, cookies);
    await cookieJar.saveFromResponse(uriProj, cookies);
    temCookies = true;
    if (saved.usuario.isNotEmpty && usuarioSessao.trim().isEmpty) {
      usuarioSessao = saved.usuario;
    }
    sessaoIdAtual = saved.sessionId.trim().isNotEmpty
        ? saved.sessionId.trim()
        : 'legacy_${saved.usuario}_${saved.salvoEmIso}';
    AppLogger.i.info('IfsClient', 'Sessão restaurada do armazenamento cifrado (${cookies.length} cookie(s)).');
    return true;
  }

  Future<void> _persistirCookiesNoCofreSeguro() async {
    final mapa = <String, String>{};
    for (final u in [
      Uri.parse(baseOrigin),
      Uri.parse('$baseOrigin/main/ifsapplications/'),
      Uri.parse('$baseProj/'),
    ]) {
      try {
        final lista = await cookieJar.loadForRequest(u);
        for (final c in lista) {
          if (c.name.isNotEmpty) mapa[c.name] = c.value;
        }
      } catch (e) {
        AppLogger.i.warn('IfsClient', 'Falha ao ler cookies para persistência', erro: e);
      }
    }
    if (mapa.isEmpty) return;
    if (sessaoIdAtual.isEmpty) {
      sessaoIdAtual = _gerarNovoSessionId();
    }
    await _secureCookieStore.salvar(
      SessaoCookiesPersistida(
        usuario: usuarioSessao.trim().toUpperCase(),
        cookies: mapa.entries.map((e) => {'name': e.key, 'value': e.value}).toList(),
        salvoEmIso: DateTime.now().toIso8601String(),
        sessionId: sessaoIdAtual,
      ),
    );
  }

  @override
  Future<void> sincronizarCookies(List<Map<String, String>> cookiesWeb) async {
    final uriRoot = Uri.parse(baseOrigin);
    final uriMain = Uri.parse('$baseOrigin/main/ifsapplications/');
    final uriProj = Uri.parse('$baseProj/');
    final List<Cookie> cookies = [];

    for (final c in cookiesWeb) {
      final nome = c['name'];
      final valor = c['value'];
      if (nome != null && valor != null) {
        cookies.add(Cookie(nome, valor));
        _capturarSeToken(nome, valor);
      }
    }

    if (cookies.isNotEmpty) {
      temCookies = true;
      await cookieJar.saveFromResponse(uriRoot, cookies);
      await cookieJar.saveFromResponse(uriMain, cookies);
      await cookieJar.saveFromResponse(uriProj, cookies);
      sessaoIdAtual = _gerarNovoSessionId();
      await _persistirCookiesNoCofreSeguro();
    }
  }

  void _capturarSeToken(String nome, String valor) {
    final upper = nome.toUpperCase();
    final limpo = valor.replaceAll('"', '').trim();
    String decodificado = limpo;
    try {
      decodificado = Uri.decodeComponent(limpo);
    } catch (e) {
      AppLogger.i.warn('IfsClient', 'Token XSRF/CSRF com encoding inesperado', erro: e);
    }
    if (upper == 'XSRF-TOKEN' || upper.endsWith('XSRF-TOKEN') || upper.contains('XSRF')) {
      if (decodificado.isNotEmpty) xsrfToken = decodificado;
    }
    if (upper == 'CSRF-TOKEN' || upper.endsWith('CSRF-TOKEN') || upper.contains('CSRF')) {
      if (decodificado.isNotEmpty) csrfToken = decodificado;
    }
  }

  Future<void> _atualizarTokensDoJar() async {
    for (final u in [
      Uri.parse(baseOrigin),
      Uri.parse('$baseOrigin/main/ifsapplications/'),
      Uri.parse('$baseProj/'),
    ]) {
      try {
        final lista = await cookieJar.loadForRequest(u);
        for (final c in lista) {
          _capturarSeToken(c.name, c.value);
        }
      } catch (e) {
        AppLogger.i.warn('IfsClient', 'Falha ao carregar tokens do CookieJar', erro: e);
      }
    }
  }

  Map<String, String> _cabecalhos({bool escrita = false, Map<String, String>? extra}) {
    final h = <String, String>{
      'Accept': 'application/json',
      'X-Requested-With': 'XMLHttpRequest',
      'Origin': baseOrigin,
      'Referer': '$baseOrigin/main/ifsapplications/web/start',
    };
    if (escrita) h['Content-Type'] = 'application/json';
    if (xsrfToken != null && xsrfToken!.isNotEmpty) {
      h['X-XSRF-TOKEN'] = xsrfToken!;
      h['X-CSRF-TOKEN'] = (csrfToken != null && csrfToken!.isNotEmpty) ? csrfToken! : xsrfToken!;
    } else if (csrfToken != null && csrfToken!.isNotEmpty) {
      h['X-XSRF-TOKEN'] = csrfToken!;
      h['X-CSRF-TOKEN'] = csrfToken!;
    }
    if (extra != null) h.addAll(extra);
    return h;
  }

  static bool _ehErroTls(Object e) {
    if (e is HandshakeException || e is TlsException || e is CertificateException) {
      return true;
    }
    if (e is DioException) {
      if (e.type == DioExceptionType.badCertificate) return true;
      final inner = e.error;
      if (inner != null && _ehErroTls(inner)) return true;
    }
    final low = e.toString().toLowerCase();
    return low.contains('handshakeexception') ||
        low.contains('tlsexception') ||
        low.contains('certificateexception') ||
        low.contains('certificate_verify_failed') ||
        low.contains('badcertificate') ||
        low.contains('bad certificate');
  }

  static Map<String, dynamic>? _extrairMapaJson(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String && raw.trim().startsWith('{')) {
      try {
        final dec = jsonDecode(raw);
        if (dec is Map) return Map<String, dynamic>.from(dec);
      } catch (e) {
        AppLogger.i.debug('IfsClient', 'Corpo texto não decodificado como JSON', erro: e);
      }
    }
    return null;
  }

  Future<void> _garantirSeedXsrfSingleFlight() async {
    await _atualizarTokensDoJar();
    if ((xsrfToken != null && xsrfToken!.isNotEmpty) || (csrfToken != null && csrfToken!.isNotEmpty)) {
      return;
    }
    final emVoo = _seedXsrfEmVoo;
    if (emVoo != null) {
      return emVoo.future;
    }
    final comp = Completer<void>();
    _seedXsrfEmVoo = comp;
    try {
      for (final seedEp in [
        '$baseProj/MaintEngApp.svc/GetUserDefaults()',
        '$baseProj/TechPortalTaskExecution.svc/GetUserDefaults()',
        '$baseProj/FunctionalObjectHandling.svc/EquipmentFunctionalSet?\$top=1',
      ]) {
        try {
          await dio.get(seedEp);
          await _atualizarTokensDoJar();
          if ((xsrfToken != null && xsrfToken!.isNotEmpty) || (csrfToken != null && csrfToken!.isNotEmpty)) {
            break;
          }
        } catch (e) {
          AppLogger.i.warn('IfsClient', 'Falha ao semear XSRF token em $seedEp', erro: e);
        }
      }
      if (!comp.isCompleted) comp.complete();
    } catch (e, st) {
      if (!comp.isCompleted) comp.completeError(e, st);
      rethrow;
    } finally {
      if (identical(_seedXsrfEmVoo, comp)) {
        _seedXsrfEmVoo = null;
      }
    }
  }

  @override
  Future<Result<IfsResponse<Map<String, dynamic>>>> requestTipado(
    String metodo,
    String endpoint, {
    dynamic corpo,
    Map<String, String>? extraHeaders,
  }) async {
    final sw = Stopwatch()..start();
    try {
      await _atualizarTokensDoJar();
      final mUpper = metodo.toUpperCase();
      final ehEscrita = mUpper == 'POST' || mUpper == 'PATCH' || mUpper == 'PUT' || mUpper == 'DELETE';
      if (ehEscrita && (xsrfToken == null || xsrfToken!.isEmpty) && (csrfToken == null || csrfToken!.isEmpty)) {
        await _garantirSeedXsrfSingleFlight();
      }

      final url = endpoint.startsWith('http') ? endpoint : '$baseProj/$endpoint';
      final response = await dio.request(
        url,
        data: corpo,
        options: Options(
          method: metodo,
          responseType: ResponseType.plain,
          headers: _cabecalhos(escrita: corpo is Map, extra: extraHeaders),
        ),
      );
      sw.stop();
      if (sw.elapsedMilliseconds > 5000 && onLentidaoDetectada != null) {
        onLentidaoDetectada!();
      }
      await _atualizarTokensDoJar();

      final status = response.statusCode ?? 0;
      final ctype = response.headers.value('content-type') ?? '';
      final rawBody = response.data is String ? response.data as String : '';
      final trimmedBody = rawBody.trim();
      final ehErroStream = trimmedBody.contains('<ERROR>') && trimmedBody.contains('</ERROR>');
      var erroStreamPayload = '';
      if (ehErroStream) {
        final ini = trimmedBody.indexOf('<ERROR>') + '<ERROR>'.length;
        final fim = trimmedBody.lastIndexOf('</ERROR>');
        erroStreamPayload = fim > ini ? trimmedBody.substring(ini, fim).trim() : trimmedBody;
      }
      final data = ehErroStream ? _extrairMapaJson(erroStreamPayload) : _extrairMapaJson(response.data);
      final ehJson = !ehErroStream && (ctype.toLowerCase().contains('application/json') || data != null);
      final ok = status >= 200 && status < 300 && (status == 204 || ehJson);

      if (ok) {
        return Ok(
          IfsResponse<Map<String, dynamic>>(
            statusCode: status,
            data: data ?? const <String, dynamic>{},
            json: data,
            rawText: rawBody,
            elapsedMs: sw.elapsedMilliseconds,
            endpoint: endpoint,
          ),
        );
      }

      var erro = '';
      final errObj = data?['error'];
      if (errObj is Map) {
        final details = errObj['details'];
        if (details is List && details.isNotEmpty && details[0] is Map) {
          erro = details[0]['message']?.toString() ?? '';
        }
        if (erro.isEmpty) {
          final code = errObj['code']?.toString() ?? '';
          final msg = errObj['message']?.toString() ?? '';
          erro = code.isNotEmpty && msg.isNotEmpty ? '$code: $msg' : (msg.isNotEmpty ? msg : code);
        }
      }
      if (erro.isEmpty && ehErroStream && erroStreamPayload.isNotEmpty) {
        erro = erroStreamPayload;
      }
      if (erro.isEmpty) {
        erro = !ehJson && status == 200
            ? 'Sessão expirada (redirecionado para login)'
            : 'HTTP $status';
      }
      final statusEfetivo = ehErroStream && status >= 200 && status < 300 ? 500 : status;
      final classificado = classificarErroIfs(
        status: statusEfetivo,
        erro: erro,
        contentType: ctype,
        endpoint: endpoint,
      );
      if (classificado.kind == IfsErrorKind.sessionExpired) {
        AppLogger.i.warn('IfsClient', 'Sessão expirada detectada em $endpoint', detalhes: {'status': status});
        onSessaoExpirada?.call();
      } else if (classificado.kind == IfsErrorKind.server5xx || classificado.kind == IfsErrorKind.offline) {
        AppLogger.i.warn('IfsClient', '$mUpper $endpoint retornou $statusEfetivo', erro: erro);
      }
      return Err(classificado);
    } catch (e) {
      sw.stop();
      if (_ehErroTls(e)) {
        AppLogger.i.warn('IfsClient', 'Falha TLS em ${metodo.toUpperCase()} $endpoint', erro: e);
        return Err(
          IfsError(
            kind: IfsErrorKind.tls,
            status: 0,
            message: e.toString(),
            endpoint: endpoint,
          ),
        );
      }
      AppLogger.i.warn('IfsClient', 'Falha de rede em ${metodo.toUpperCase()} $endpoint', erro: e);
      if (onFalhaRedeDetectada != null) onFalhaRedeDetectada!();
      return Err(
        IfsError(
          kind: IfsErrorKind.offline,
          status: 0,
          message: e.toString(),
          endpoint: endpoint,
        ),
      );
    }
  }

  @override
  Future<Map<String, dynamic>> httpIfs(
    String metodo,
    String endpoint, {
    dynamic corpo,
    Map<String, String>? extraHeaders,
  }) async {
    final sw = Stopwatch()..start();
    final res = await requestTipado(
      metodo,
      endpoint,
      corpo: corpo,
      extraHeaders: extraHeaders,
    );
    sw.stop();
    return switch (res) {
      Ok<IfsResponse<Map<String, dynamic>>>(value: final r) => {
          'ok': r.statusCode >= 200 && r.statusCode < 300,
          'status': r.statusCode,
          'json': r.json,
          'erro': '',
          'ms': r.elapsedMs,
        },
      Err<IfsResponse<Map<String, dynamic>>>(error: final e) => {
          'ok': false,
          'status': e.status,
          'json': null,
          'erro': e.message,
          'errorKind': e.kind.name,
          'ms': sw.elapsedMilliseconds,
        },
    };
  }

  /// Calcula timeout de upload binário proporcional ao tamanho do arquivo (30s até 2 MB; até 120s para PDFs maiores no 4G).
  static int calcularTimeoutBinarioSegundos(int bytesLength) {
    if (bytesLength <= 2 * 1024 * 1024) return 30;
    final mb = (bytesLength / (1024 * 1024)).ceil();
    return (mb * 8).clamp(45, 120);
  }

  /// Envia bytes binários crus (`Uint8List`) via `PATCH` ou `PUT` para endpoints OData de stream
  /// (ex.: `/MediaItemSet(ItemId=...)/MediaObject`) com `Content-Length`, tokens XSRF e `X-IFS-Content-Disposition`.
  @override
  Future<Map<String, dynamic>> patchBinarioIfs(
    String endpoint,
    Uint8List bytes, {
    String metodo = 'PATCH',
    Map<String, String>? extraHeaders,
  }) async {
    try {
      await _atualizarTokensDoJar();
      if ((xsrfToken == null || xsrfToken!.isEmpty) && (csrfToken == null || csrfToken!.isEmpty)) {
        await _garantirSeedXsrfSingleFlight();
      }

      final url = endpoint.startsWith('http') ? endpoint : '$baseProj/$endpoint';
      final headers = _cabecalhos(
        escrita: false,
        extra: {
          Headers.contentLengthHeader: bytes.length.toString(),
          if (extraHeaders != null) ...extraHeaders,
        },
      );
      final timeoutSeg = calcularTimeoutBinarioSegundos(bytes.length);
      final response = await dio.request(
        url,
        data: bytes,
        options: Options(
          method: metodo,
          contentType: 'application/octet-stream',
          sendTimeout: Duration(seconds: timeoutSeg),
          receiveTimeout: Duration(seconds: timeoutSeg),
          headers: headers,
        ),
      );
      await _atualizarTokensDoJar();

      final status = response.statusCode ?? 0;
      final ctype = (response.headers.value('content-type') ?? '').toLowerCase();
      final ok = status >= 200 && status < 300 && !ctype.contains('text/html');

      String erro = '';
      String? errorKind;
      if (!ok) {
        final errMap = _extrairMapaJson(response.data);
        final errObj = errMap?['error'];
        if (errObj is Map) {
          final details = errObj['details'];
          if (details is List && details.isNotEmpty && details[0] is Map) {
            erro = details[0]['message']?.toString() ?? '';
          }
          if (erro.isEmpty) erro = errObj['message']?.toString() ?? '';
        }
        if (erro.isEmpty) {
          erro = ctype.contains('text/html') && status == 200
              ? 'Sessão expirada (redirecionado para login)'
              : 'HTTP $status';
        }
        final classificado = classificarErroIfs(
          status: status,
          erro: erro,
          contentType: ctype,
          endpoint: endpoint,
        );
        errorKind = classificado.kind.name;
        if (classificado.kind == IfsErrorKind.sessionExpired) {
          onSessaoExpirada?.call();
        }
      }
      return {
        'ok': ok,
        'status': status,
        'erro': erro,
        if (errorKind != null) 'errorKind': errorKind,
      };
    } catch (e) {
      if (_ehErroTls(e)) {
        AppLogger.i.warn('IfsClient', 'Falha TLS binária em $endpoint', erro: e);
        return {
          'ok': false,
          'status': 0,
          'erro': e.toString(),
          'errorKind': IfsErrorKind.tls.name,
        };
      }
      AppLogger.i.warn('IfsClient', 'Falha binária em $endpoint', erro: e);
      if (onFalhaRedeDetectada != null) onFalhaRedeDetectada!();
      return {
        'ok': false,
        'status': 0,
        'erro': e.toString(),
        'errorKind': IfsErrorKind.offline.name,
      };
    }
  }

  /// Verifica se um recurso binário no IFS10 (`MediaObject/$value`) está realmente preenchido (> 16 bytes).
  @override
  Future<Map<String, dynamic>> verificarBinarioIfs(String endpoint) async {
    try {
      await _atualizarTokensDoJar();
      final url = endpoint.startsWith('http') ? endpoint : '$baseProj/$endpoint';
      final response = await dio.get<List<int>>(
        url,
        options: Options(
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(seconds: 20),
          headers: _cabecalhos(escrita: false, extra: const {'Accept': '*/*'}),
        ),
      );
      final status = response.statusCode ?? 0;
      final ctype = (response.headers.value('content-type') ?? '').toLowerCase();
      final tamanho = response.data?.length ?? 0;
      final ok = status == 200 && !ctype.contains('text/html') && tamanho > 16;
      return {'ok': ok, 'status': status, 'tamanho': tamanho};
    } catch (e) {
      return {'ok': false, 'status': 0, 'tamanho': 0, 'erro': e.toString()};
    }
  }

  // ================= LOGIN DIRETO (API pura, sem WebView) =================
  // Porta do IfsAuthPlugin.loginDirectOidc (app Java que funcionava):
  // GET web/ -> form OIDC -> POST usuario/senha -> segue redirects/form_post -> sessão.

  Dio _dioHtml() {
    final d = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 30),
      followRedirects: false,
      validateStatus: (s) => s != null && s < 600,
      responseType: ResponseType.plain,
      headers: {
        'User-Agent': _browserUa,
        'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
      },
    ));
    d.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        final c = HttpClient();
        c.badCertificateCallback = (X509Certificate cert, String host, int port) =>
            host.toLowerCase() == 'erp.exemplo.com.br';
        return c;
      },
    );
    d.interceptors.add(CookieManager(cookieJar));
    return d;
  }

  static const String _browserUa =
      'Mozilla/5.0 (Linux; Android 13; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36';

  Future<({int status, Uri url, String body})> _reqSeguindo(
    Dio d,
    String metodo,
    String url, {
    String? corpoForm,
  }) async {
    var atual = Uri.parse(url);
    var m = metodo;
    String? corpo = corpoForm;
    for (int i = 0; i < 12; i++) {
      final r = await d.requestUri(
        atual,
        data: corpo,
        options: Options(
          method: m,
          contentType: corpo != null ? 'application/x-www-form-urlencoded' : null,
        ),
      );
      final st = r.statusCode ?? 0;
      final loc = r.headers.value('location');
      if ([301, 302, 303, 307, 308].contains(st) && loc != null) {
        atual = atual.resolve(loc);
        if (st != 307 && st != 308) {
          m = 'GET';
          corpo = null;
        }
        continue;
      }
      return (status: st, url: atual, body: r.data?.toString() ?? '');
    }
    throw Exception('Muitos redirecionamentos no fluxo OIDC.');
  }

  static String _unescape(String s) => s
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'),
          (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)))
      .replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m.group(1)!)));

  static String _attr(String attrs, String nome) {
    final m = RegExp('(?:^|\\s)$nome\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\'|([^\\s"\'=<>`]+))',
            caseSensitive: false)
        .firstMatch(attrs);
    if (m == null) return '';
    return m.group(1) ?? m.group(2) ?? m.group(3) ?? '';
  }

  static ({String action, String method, Map<String, String> inputs})? _parseForm(String html) {
    final fm = RegExp(r'<form\b([^>]*)>(.*?)</form>', caseSensitive: false, dotAll: true)
        .firstMatch(html);
    if (fm == null) return null;
    final inputs = <String, String>{};
    for (final im in RegExp(r'<input\b([^>]*)/?>', caseSensitive: false, dotAll: true)
        .allMatches(fm.group(2)!)) {
      final a = im.group(1)!;
      final tipo = _attr(a, 'type').toLowerCase();
      if (['submit', 'button', 'reset', 'image'].contains(tipo)) continue;
      final nome = _unescape(_attr(a, 'name'));
      if (nome.isEmpty) continue;
      inputs[nome] = _unescape(_attr(a, 'value'));
    }
    return (
      action: _unescape(_attr(fm.group(1)!, 'action')),
      method: _attr(fm.group(1)!, 'method'),
      inputs: inputs,
    );
  }

  static String? _erroLabel(String html) {
    final m = RegExp(r'''<label[^>]*id\s*=\s*["']error-label["'][^>]*>(.*?)</label>''',
            caseSensitive: false, dotAll: true)
        .firstMatch(html);
    if (m == null) return null;
    final t = _unescape(m.group(1)!.replaceAll(RegExp(r'<[^>]+>'), ' '))
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return t.isEmpty ? null : t;
  }

  static bool _ehLandingAutenticada(Uri u, String body) {
    final s = u.toString().toLowerCase();
    return (s.contains('/main/ifsapplications/web') || s.contains('/main/ifsapplications/projection')) &&
        !s.contains('/openid-connect-provider/') &&
        !body.contains('name="password"');
  }

  static String _encodeForm(Map<String, String> m) => m.entries
      .map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
      .join('&');

  /// Login 100% via HTTP. Retorna {ok, erro?, precisaTelaOficial?}.
  @override
  Future<Map<String, dynamic>> loginDireto(String usuario, String senha) async {
    final u = usuario.trim();
    if (u.isEmpty || senha.isEmpty) {
      return {'ok': false, 'erro': 'Informe usuário e senha.'};
    }
    try {
      await limparSessao();
      final d = _dioHtml();
      const inicio = '$baseOrigin/main/ifsapplications/web/';
      var pag = await _reqSeguindo(d, 'GET', inicio);

      if (pag.status == 200 && _ehLandingAutenticada(pag.url, pag.body)) {
        return _finalizarLogin(d);
      }

      final form = _parseForm(pag.body);
      if (form == null ||
          (!form.inputs.containsKey('username') && !pag.body.contains('name="username"'))) {
        return {
          'ok': false,
          'precisaTelaOficial': true,
          'erro': 'Tela de login OIDC não reconhecida (HTTP ${pag.status}).',
        };
      }

      final dados = Map<String, String>.from(form.inputs)
        ..['username'] = u
        ..['password'] = senha;
      var atual = await _reqSeguindo(
        d,
        'POST',
        pag.url.resolve(form.action).toString(),
        corpoForm: _encodeForm(dados),
      );

      for (int hop = 0; hop < 6; hop++) {
        final err = _erroLabel(atual.body);
        if (err != null) return {'ok': false, 'erro': err};
        if (_ehLandingAutenticada(atual.url, atual.body)) break;
        final prox = _parseForm(atual.body);
        if (prox == null ||
            prox.action.isEmpty ||
            prox.inputs.containsKey('username') ||
            prox.inputs.containsKey('password')) {
          break;
        }
        final alvo = atual.url.resolve(prox.action);
        final metodo = prox.method.isEmpty ? 'POST' : prox.method.toUpperCase();
        if (metodo == 'GET') {
          final qs = _encodeForm(prox.inputs);
          final full = '$alvo${alvo.toString().contains('?') ? '&' : '?'}$qs';
          atual = await _reqSeguindo(d, 'GET', full);
        } else {
          atual = await _reqSeguindo(d, 'POST', alvo.toString(),
              corpoForm: _encodeForm(prox.inputs));
        }
      }

      final err = _erroLabel(atual.body);
      if (err != null) return {'ok': false, 'erro': err};

      final fim = await _finalizarLogin(d);
      if (fim['ok'] == true && usuarioSessao.trim().isEmpty) {
        usuarioSessao = u.toUpperCase();
      }
      if (fim['ok'] != true &&
          (atual.url.toString().contains('/openid-connect-provider/') ||
              atual.body.toLowerCase().contains('<form'))) {
        fim['precisaTelaOficial'] = true;
        fim['erro'] = 'O IFS pediu verificação adicional ou a senha está inválida.';
      }
      return fim;
    } on DioException catch (e) {
      return {'ok': false, 'semRede': true, 'erro': 'Sem conexão com o IFS: ${e.message ?? e.type.name}'};
    } catch (e) {
      return {'ok': false, 'erro': 'Erro de conexão com o IFS: $e'};
    }
  }

  Future<Map<String, dynamic>> _finalizarLogin(Dio d) async {
    // Semeia XSRF-TOKEN batendo em endpoint leve acessível tanto a técnico quanto admin
    for (final ep in [
      '$baseProj/MaintEngApp.svc/GetUserDefaults()',
      '$baseProj/TechPortalTaskExecution.svc/GetUserDefaults()',
      '$baseOrigin/main/ifsapplications/web/',
    ]) {
      try {
        await _reqSeguindo(d, 'GET', ep);
        await _atualizarTokensDoJar();
        if (xsrfToken != null && xsrfToken!.isNotEmpty) break;
      } catch (e) {
        AppLogger.i.warn('IfsClient', 'Seed OIDC falhou em $ep', erro: e);
      }
    }
    temCookies = true;
    await _atualizarTokensDoJar();
    final chk = await verificarSessaoDetalhada();
    if (chk['estado'] == 'ok') {
      sessaoIdAtual = _gerarNovoSessionId();
      await _persistirCookiesNoCofreSeguro();
      return {'ok': true};
    }
    return {'ok': false, 'erro': 'Não foi possível validar a sessão no IFS (${chk['estado']}).'};
  }

  /// Verifica sessão em cascata para suportar técnicos (MSG_TEC_AURENA, que recebem
  /// HTTP 403 em ClientContext.svc) e supervisores/admins (FND_ADMIN).
  /// Protegida por single-flight para evitar rajada de sondas simultâneas.
  @override
  Future<Map<String, dynamic>> verificarSessaoDetalhada() {
    final emVoo = _verificacaoSessaoEmVoo;
    if (emVoo != null) return emVoo.future;
    final comp = Completer<Map<String, dynamic>>();
    _verificacaoSessaoEmVoo = comp;
    () async {
      try {
        final res = await _executarVerificarSessaoDetalhada();
        if (!comp.isCompleted) comp.complete(res);
      } catch (e, st) {
        if (!comp.isCompleted) comp.completeError(e, st);
      } finally {
        if (identical(_verificacaoSessaoEmVoo, comp)) {
          _verificacaoSessaoEmVoo = null;
        }
      }
    }();
    return comp.future;
  }

  Future<Map<String, dynamic>> _executarVerificarSessaoDetalhada() async {
    const sondas = [
      'MaintEngApp.svc/GetUserDefaults()',
      'TechPortalTaskExecution.svc/GetUserDefaults()',
      'ClientContext.svc/CompanyContexts?\$top=1',
    ];
    bool algumaRespostaHttp = false;
    bool erroTlsDetectado = false;
    int ultimoMs = 0;

    for (final ep in sondas) {
      final r = await httpIfs('GET', ep);
      final st = r['status'] as int? ?? 0;
      ultimoMs = r['ms'] as int? ?? ultimoMs;
      final json = r['json'];
      if (r['ok'] == true && json is Map && !json.containsKey('error')) {
        if (ep.startsWith('ClientContext.svc') && !json.containsKey('value')) {
          continue;
        }
        final usr = (json['ResourceId'] ??
                json['UserId'] ??
                json['FndUser'] ??
                json['Identity'] ??
                json['EmployeeId'] ??
                '')
            .toString()
            .trim()
            .toUpperCase();
        if (usr.isNotEmpty) {
          usuarioSessao = usr;
        }
        return {'estado': 'ok', 'ms': ultimoMs, 'endpoint': ep, 'usuario': usuarioSessao};
      }
      if (r['errorKind'] == IfsErrorKind.tls.name) {
        erroTlsDetectado = true;
        break;
      }
      if (st != 0) {
        algumaRespostaHttp = true;
      }
    }

    if (algumaRespostaHttp) {
      return {'estado': 'expirada', 'ms': ultimoMs};
    }
    return {
      'estado': 'sem_rede',
      'ms': ultimoMs,
      if (erroTlsDetectado) 'errorKind': IfsErrorKind.tls.name,
    };
  }

  Future<String> verificarSessao() async {
    final d = await verificarSessaoDetalhada();
    return d['estado'] as String;
  }

}
