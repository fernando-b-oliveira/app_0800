import '../../../core/logging/app_logger.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/network/ifs_client.dart';
import '../../../core/theme/app_theme.dart';

/// Whitelist de domínios corporativos permitidos no WebView de autenticação IFS10 (`SEC-05`).
bool ehUrlCorporativaIfsPermitida(String url) {
  final raw = url.trim();
  if (raw.isEmpty || raw == 'about:blank') return true;
  final uri = Uri.tryParse(raw);
  if (uri == null) return false;
  if (uri.scheme != 'https') return false;
  final host = uri.host.toLowerCase();
  return host == 'erp.exemplo.com.br' ||
      host.endsWith('.exemplo.com.br') ||
      host == 'login.microsoftonline.com' ||
      host.endsWith('.microsoftonline.com');
}

class IfsLoginWebView extends StatefulWidget {
  final VoidCallback onLoginSucesso;
  final VoidCallback? onFechar;
  final VoidCallback? onEntrarOffline;

  const IfsLoginWebView({
    super.key,
    required this.onLoginSucesso,
    this.onFechar,
    this.onEntrarOffline,
  });

  @override
  State<IfsLoginWebView> createState() => _IfsLoginWebViewState();
}

class _IfsLoginWebViewState extends State<IfsLoginWebView> {
  final String urlInicio =
      'https://erp.exemplo.com.br:48080/main/ifsapplications/web/';
  bool carregando = true;
  int progresso = 0;
  String urlAtual = 'Conectando ao IFS (erp.exemplo.com.br:48080)...';
  String? erroMensagem;
  InAppWebViewController? webViewController;
  Timer? _timeoutTimer;
  bool _jaConcluiu = false;
  bool _verificandoCookies = false;

  // Login nativo (API pura) — padrão. WebView vira só alternativa.
  bool _modoWeb = false;
  bool _logando = false;
  bool _senhaVisivel = false;
  String? _erroNativo;
  bool _sugerirTelaOficial = false;
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final u = p.getString('ifs_ultimo_usuario');
      if (u != null && mounted) _userCtrl.text = u;
    });
  }

  Future<void> _entrarNativo() async {
    if (_logando) return;
    setState(() {
      _logando = true;
      _erroNativo = null;
      _sugerirTelaOficial = false;
    });
    final r = await IfsClient().loginDireto(_userCtrl.text, _passCtrl.text);
    if (!mounted) return;
    if (r['ok'] == true) {
      try {
        final p = await SharedPreferences.getInstance();
        await p.setString('ifs_ultimo_usuario', _userCtrl.text.trim());
      } on Object catch (e) { AppLogger.i.debug('IfsLoginWebView', 'Fallback em operação opcional', erro: e); }
      _jaConcluiu = true;
      widget.onLoginSucesso();
      return;
    }
    setState(() {
      _logando = false;
      _erroNativo = r['erro']?.toString() ?? 'Falha no login.';
      _sugerirTelaOficial = r['precisaTelaOficial'] == true;
    });
  }

  void _abrirTelaOficial() {
    setState(() {
      _modoWeb = true;
      carregando = true;
      erroMensagem = null;
    });
    _iniciarTimeout();
  }

  Widget _buildNativo(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final azul = c.accent;
    InputDecoration deco(String label, IconData ic) => InputDecoration(
          labelText: label,
          prefixIcon: Icon(ic, color: c.textMuted),
          labelStyle: TextStyle(color: c.textMuted),
          filled: true,
          fillColor: c.surface,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: c.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: c.accent, width: 1.5),
          ),
        );
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.heroGradStart,
        leading: widget.onFechar != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: widget.onFechar,
              )
            : null,
        title: const Text('Entrar no IFS · MSGÁS',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 12),
            const Text('🔐', textAlign: TextAlign.center, style: TextStyle(fontSize: 46)),
            const SizedBox(height: 8),
            Text(
              'Login direto no IFS',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: c.textPrimary),
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _userCtrl,
              enabled: !_logando,
              style: TextStyle(color: c.textPrimary),
              autocorrect: false,
              textInputAction: TextInputAction.next,
              decoration: deco('Usuário IFS', Icons.person_outline),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _passCtrl,
              enabled: !_logando,
              obscureText: !_senhaVisivel,
              style: TextStyle(color: c.textPrimary),
              onSubmitted: (_) => _entrarNativo(),
              decoration: deco('Senha', Icons.lock_outline).copyWith(
                suffixIcon: IconButton(
                  icon: Icon(_senhaVisivel ? Icons.visibility_off : Icons.visibility,
                      color: c.textMuted),
                  onPressed: () => setState(() => _senhaVisivel = !_senhaVisivel),
                ),
              ),
            ),
            if (_erroNativo != null) ...[
              const SizedBox(height: 14),
              Text(_erroNativo!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.danger, fontSize: 13.5, fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 20),
            SizedBox(
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: azul,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _logando ? null : _entrarNativo,
                child: _logando
                    ? const SizedBox(
                        width: 22, height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                    : const Text('Entrar', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: _logando ? null : _abrirTelaOficial,
              child: Text(
                _sugerirTelaOficial ? 'Abrir tela oficial do IFS (recomendado)' : 'Abrir tela oficial do IFS',
                style: TextStyle(color: c.accent, fontWeight: FontWeight.w700),
              ),
            ),
            if (widget.onEntrarOffline != null) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.warning,
                  side: BorderSide(color: c.warning.withOpacity(0.75)),
                  padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _logando ? null : widget.onEntrarOffline,
                icon: const Icon(Icons.cloud_off_rounded, size: 18),
                label: const Text(
                  'Entrar em Modo Offline (Últimas OS / Abrir OS Offline)',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _iniciarTimeout() {
    _timeoutTimer?.cancel();
    _timeoutTimer = Timer(const Duration(seconds: 12), () {
      if (mounted && carregando && progresso < 20 && erroMensagem == null) {
        setState(() {
          carregando = false;
          erroMensagem =
              'O servidor erp.exemplo.com.br:48080 não respondeu em 12 segundos.\n\n'
              'Se você estiver no 5G/4G fora do Wi-Fi ou VPN da MSGÁS, conecte-se ao Wi-Fi corporativo/VPN e tente novamente.';
        });
      }
    });
  }

  @override
  void dispose() {
    _timeoutTimer?.cancel();
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _capturarCookiesEConcluir({bool manual = false}) async {
    if (_jaConcluiu || _verificandoCookies) return;
    _verificandoCookies = true;
    try {
      final cookieManager = CookieManager.instance();
      final urls = [
        'https://erp.exemplo.com.br:48080',
        'https://erp.exemplo.com.br:48080/main/',
        'https://erp.exemplo.com.br:48080/main/ifsapplications/',
        'https://erp.exemplo.com.br:48080/main/ifsapplications/web/',
        'https://erp.exemplo.com.br:48080/main/ifsapplications/web/start',
        'https://erp.exemplo.com.br:48080/main/ifsapplications/projection/v1/',
      ];

      final todos = <String, String>{};
      for (final u in urls) {
        try {
          final lista = await cookieManager.getCookies(url: WebUri(u));
          for (final c in lista) {
            todos[c.name] = c.value.toString();
          }
        } on Object catch (e) { AppLogger.i.debug('IfsLoginWebView', 'Fallback em operação opcional', erro: e); }
      }

      // Também lê document.cookie no contexto da página (ex.: XSRF-TOKEN / CSRF-TOKEN)
      if (webViewController != null) {
        try {
          final rawDoc = await webViewController!.evaluateJavascript(
            source: 'document.cookie || ""',
          );
          if (rawDoc is String && rawDoc.isNotEmpty) {
            for (final part in rawDoc.split(';')) {
              final idx = part.indexOf('=');
              if (idx > 0) {
                final k = part.substring(0, idx).trim();
                final v = part.substring(idx + 1).trim();
                if (k.isNotEmpty) todos[k] = v;
              }
            }
          }
        } on Object catch (e) { AppLogger.i.debug('IfsLoginWebView', 'Fallback em operação opcional', erro: e); }
      }

      final listaCookies = todos.entries
          .map((e) => {'name': e.key, 'value': e.value})
          .toList();

      await IfsClient().sincronizarCookies(listaCookies);
      final check = await IfsClient().verificarSessaoDetalhada();
      if (check['estado'] == 'ok') {
        if (IfsClient().usuarioSessao.trim().isEmpty && _userCtrl.text.trim().isNotEmpty) {
          IfsClient().usuarioSessao = _userCtrl.text.trim().toUpperCase();
        }
        _jaConcluiu = true;
        if (mounted) {
          widget.onLoginSucesso();
        }
      } else if (manual && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ainda não autenticado no IFS. Faça login na página abaixo primeiro.'),
          ),
        );
      }
    } finally {
      if (!_jaConcluiu) {
        _verificandoCookies = false;
      }
    }
  }

  Future<void> _verificarSessao(
    InAppWebViewController controller,
    WebUri? url,
  ) async {
    if (url == null || _jaConcluiu || carregando) return;
    final urlStr = url.toString();
    final lower = urlStr.toLowerCase();

    if (lower.contains('/main/ifsapplications/') &&
        !lower.contains('openid-connect-provider') &&
        !lower.contains('/login') &&
        !lower.contains('/auth/') &&
        !lower.contains('/logout')) {
      await _capturarCookiesEConcluir(manual: false);
      // Fallback: mesmo que o Aurena Web mostre "No access" (técnico sem FND_WEBRUNTIME),
      // os cookies OIDC podem demorar alguns ms para sincronizar no Android CookieManager.
      if (!_jaConcluiu && mounted) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        if (!_jaConcluiu && mounted) {
          await _capturarCookiesEConcluir(manual: false);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_modoWeb) return _buildNativo(context);
    return Scaffold(
      backgroundColor: const Color(0xFF0B1622),
      appBar: AppBar(
        backgroundColor: const Color(0xFF004B87),
        leading: widget.onFechar != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                tooltip: 'Voltar ao App',
                onPressed: widget.onFechar,
              )
            : null,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Entrar no IFS · MSGÁS',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
            ),
            Text(
              urlAtual,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () => _capturarCookiesEConcluir(manual: true),
            icon: const Icon(Icons.check_circle_outline, color: Colors.white, size: 18),
            label: const Text(
              'Usar Sessão',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            tooltip: 'Recarregar',
            onPressed: () {
              setState(() {
                erroMensagem = null;
                carregando = true;
              });
              _iniciarTimeout();
              webViewController?.loadUrl(
                urlRequest: URLRequest(url: WebUri(urlInicio)),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          if (carregando)
            LinearProgressIndicator(
              value: progresso > 0 ? progresso / 100.0 : null,
              backgroundColor: const Color(0xFF12212F),
              color: const Color(0xFF35B3FF),
              minHeight: 3,
            ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: InAppWebView(
                    initialUrlRequest: URLRequest(url: WebUri(urlInicio)),
                    initialSettings: InAppWebViewSettings(
                      useShouldOverrideUrlLoading: true,
                      javaScriptEnabled: true,
                      domStorageEnabled: true,
                      databaseEnabled: true,
                      thirdPartyCookiesEnabled: true,
                      sharedCookiesEnabled: true,
                      allowFileAccess: false,
                      allowUniversalAccessFromFileURLs: false,
                      mixedContentMode: MixedContentMode.MIXED_CONTENT_NEVER_ALLOW,
                      cacheEnabled: true,
                      supportZoom: true,
                      userAgent:
                          'Mozilla/5.0 (Linux; Android 13; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
                    ),
                    shouldOverrideUrlLoading: (controller, navAction) async {
                      final dest = navAction.request.url?.toString() ?? '';
                      if (!ehUrlCorporativaIfsPermitida(dest)) {
                        AppLogger.i.warn('IfsLoginWebView', 'Navegação externa bloqueada pela diretriz SEC-05', detalhes: {'url': dest});
                        return NavigationActionPolicy.CANCEL;
                      }
                      return NavigationActionPolicy.ALLOW;
                    },
                    onWebViewCreated: (controller) {
                      webViewController = controller;
                    },
                    onReceivedServerTrustAuthRequest: (controller, challenge) async {
                      return ServerTrustAuthResponse(
                        action: ServerTrustAuthResponseAction.PROCEED,
                      );
                    },
                    onLoadStart: (controller, url) {
                      if (!mounted) return;
                      setState(() {
                        carregando = true;
                        erroMensagem = null;
                        if (url != null) urlAtual = url.toString();
                      });
                    },
                    onProgressChanged: (controller, p) {
                      if (!mounted) return;
                      setState(() {
                        progresso = p;
                        if (p >= 90) carregando = false;
                      });
                    },
                    onUpdateVisitedHistory: (controller, url, isReload) {
                      if (!mounted) return;
                      if (url != null) {
                        setState(() => urlAtual = url.toString());
                      }
                      _verificarSessao(controller, url);
                    },
                    onLoadStop: (controller, url) async {
                      _timeoutTimer?.cancel();
                      if (!mounted) return;
                      setState(() {
                        carregando = false;
                        if (url != null) urlAtual = url.toString();
                      });
                      await _verificarSessao(controller, url);
                    },
                    onReceivedError: (controller, request, error) {
                      final desc = error.description.toUpperCase();
                      if (desc.contains('ERR_ABORTED') ||
                          desc.contains('ERR_CACHE_MISS') ||
                          error.type == WebResourceErrorType.CANCELLED) {
                        return;
                      }
                      if (request.isForMainFrame == true) {
                        _timeoutTimer?.cancel();
                        if (!mounted) return;
                        setState(() {
                          carregando = false;
                          erroMensagem =
                              'Não foi possível abrir o servidor do IFS (${error.description}).\n\n'
                              'Verifique se o celular está conectado ao Wi-Fi da MSGÁS ou VPN.';
                        });
                      }
                    },
                  ),
                ),
                if (erroMensagem != null)
                  Container(
                    color: const Color(0xFF0B1622),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.all(24),
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: const Color(0xFF12212F),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFF24394D)),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('📡', style: TextStyle(fontSize: 46)),
                          const SizedBox(height: 12),
                          const Text(
                            'Sem conexão com o servidor IFS',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                              color: Color(0xFFE6EEF6),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            erroMensagem!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: Color(0xFF9FB2C4),
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 18),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF0A6BB5),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: () {
                                setState(() {
                                  erroMensagem = null;
                                  carregando = true;
                                });
                                _iniciarTimeout();
                                webViewController?.loadUrl(
                                  urlRequest: URLRequest(url: WebUri(urlInicio)),
                                );
                              },
                              child: const Text(
                                'Tentar de novo',
                                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                              ),
                            ),
                          ),
                          if (widget.onFechar != null) ...[
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFFE6EEF6),
                                  side: const BorderSide(color: Color(0xFF24394D)),
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                onPressed: widget.onFechar,
                                child: const Text(
                                  'Voltar para a tela do App Placas',
                                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
