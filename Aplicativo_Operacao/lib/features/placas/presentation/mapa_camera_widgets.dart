import '../../../core/logging/app_logger.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import '../../../core/geo/geo_utils.dart';
import '../../../core/theme/app_theme.dart';
import '../data/placas_service.dart';

const MethodChannel _kCameraChannel = MethodChannel('br.com.msgas.placas/camera');

class MapaPlacasInterativoWidget extends StatefulWidget {
  final CoordenadaLida centro;
  final List<PlacaExistente> placas;
  final double raioMesmaM;
  final String? tagSelecionada;
  final CoordenadaLida? pontoNovo;
  final void Function(PlacaExistente placa)? onPlacaTap;
  final void Function(CoordenadaLida ponto)? onMapTap;

  const MapaPlacasInterativoWidget({
    super.key,
    required this.centro,
    required this.placas,
    this.raioMesmaM = 10.0,
    this.tagSelecionada,
    this.pontoNovo,
    this.onPlacaTap,
    this.onMapTap,
  });

  @override
  State<MapaPlacasInterativoWidget> createState() =>
      _MapaPlacasInterativoWidgetState();
}

class _MapaPlacasInterativoWidgetState
    extends State<MapaPlacasInterativoWidget> {
  InAppWebViewController? _ctrl;

  String _gerarHtmlMapa() {
    final placasJson = jsonEncode(widget.placas
        .map((p) => {
              'tag': p.tag,
              'lat': p.lat,
              'lon': p.lon,
              'dist': p.distancia,
              'sel': widget.tagSelecionada == p.tag,
            })
        .toList());

    final novoJson = widget.pontoNovo != null
        ? jsonEncode({'lat': widget.pontoNovo!.lat, 'lon': widget.pontoNovo!.lon})
        : 'null';

    return '''
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
<link rel="stylesheet" href="https://unpkg.com/leaflet@1.9.4/dist/leaflet.css" />
<style>
  html, body, #map { margin: 0; padding: 0; width: 100%; height: 100%; background: #0a1929; font-family: sans-serif; }
  .tag-lbl {
    background: rgba(7,17,28,0.92); color: #f8fafc; border: 1px solid #38bdf8;
    border-radius: 6px; padding: 2px 5px; font-family: monospace; font-size: 10px; font-weight: bold;
  }
  .tag-lbl.sel { background: #0284c7; border-color: #fff; color: #fff; }
</style>
</head>
<body>
<div id="map"></div>
<script src="https://unpkg.com/leaflet@1.9.4/dist/leaflet.js"></script>
<script>
  const centro = [${widget.centro.lat}, ${widget.centro.lon}];
  const placas = $placasJson;
  const novo = $novoJson;
  const map = L.map('map', { center: centro, zoom: 17, attributionControl: false });
  L.tileLayer('https://mt1.google.com/vt/lyrs=m&x={x}&y={y}&z={z}', { maxZoom: 20, subdomains: ['mt0','mt1','mt2','mt3'] }).addTo(map);
  L.circle(centro, { radius: 200, color: '#38bdf8', weight: 1.5, dashArray: '6 5', fillColor: '#0ea5e9', fillOpacity: 0.06 }).addTo(map);
  L.circle(centro, { radius: 30, color: '#f59e0b', weight: 1.2, dashArray: '4 4', fillOpacity: 0.05 }).addTo(map);
  L.circle(centro, { radius: ${widget.raioMesmaM}, color: '#22c55e', weight: 1.5, fillOpacity: 0.12 }).addTo(map);
  L.circleMarker(centro, { radius: 8, color: '#fff', weight: 3, fillColor: '#0ea5e9', fillOpacity: 1 }).addTo(map);

  if (novo) {
    L.circleMarker([novo.lat, novo.lon], { radius: 9, color: '#fff', weight: 3, fillColor: '#8b5cf6', fillOpacity: 1 })
      .addTo(map).bindTooltip('📍 Novo ponto', { permanent: true, direction: 'bottom', className: 'tag-lbl sel' });
  }

  placas.forEach(p => {
    const mk = L.circleMarker([p.lat, p.lon], {
      radius: p.sel ? 10 : 7, color: '#fff', weight: p.sel ? 3 : 2,
      fillColor: p.sel ? '#0284c7' : '#f97316', fillOpacity: 1
    }).addTo(map);
    mk.bindTooltip(p.tag + ' (' + Math.round(p.dist) + 'm)', { permanent: true, direction: 'top', offset: [0,-6], className: p.sel ? 'tag-lbl sel' : 'tag-lbl' });
    mk.on('click', (e) => {
      L.DomEvent.stopPropagation(e);
      if (window.flutter_inappwebview) window.flutter_inappwebview.callHandler('onPlacaTap', p.tag);
    });
  });

  map.on('click', (e) => {
    if (window.flutter_inappwebview) window.flutter_inappwebview.callHandler('onMapTap', e.latlng.lat, e.latlng.lng);
  });
</script>
</body>
</html>
''';
  }

  @override
  void didUpdateWidget(covariant MapaPlacasInterativoWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.centro.lat != widget.centro.lat ||
        oldWidget.centro.lon != widget.centro.lon ||
        oldWidget.tagSelecionada != widget.tagSelecionada ||
        oldWidget.pontoNovo?.lat != widget.pontoNovo?.lat ||
        oldWidget.placas.length != widget.placas.length) {
      _ctrl?.loadData(data: _gerarHtmlMapa());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 250,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF38BDF8).withOpacity(0.35)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InAppWebView(
        initialData: InAppWebViewInitialData(data: _gerarHtmlMapa()),
        gestureRecognizers: {
          Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
        },
        onWebViewCreated: (c) {
          _ctrl = c;
          c.addJavaScriptHandler(
            handlerName: 'onPlacaTap',
            callback: (args) {
              if (args.isNotEmpty && widget.onPlacaTap != null) {
                final tag = args.first.toString();
                final achada = widget.placas.where((x) => x.tag == tag).toList();
                if (achada.isNotEmpty) widget.onPlacaTap!(achada.first);
              }
            },
          );
          c.addJavaScriptHandler(
            handlerName: 'onMapTap',
            callback: (args) {
              if (args.length >= 2 && widget.onMapTap != null) {
                final lat = (args[0] as num).toDouble();
                final lon = (args[1] as num).toDouble();
                widget.onMapTap!(CoordenadaLida(
                  lat: lat,
                  lon: lon,
                  formato: 'mapa',
                  casas: 6,
                ));
              }
            },
          );
        },
      ),
    );
  }
}

/// Widget 100% Nativo em Flutter para Tirar Foto (abrindo a Câmera Direto no App) ou Escolher da Galeria.
class CaixaFotoPlacaWidget extends StatefulWidget {
  final String titulo;
  final String? fotoBase64Inicial;
  final void Function(String base64DataUrl) onFotoCapturada;

  const CaixaFotoPlacaWidget({
    super.key,
    required this.titulo,
    this.fotoBase64Inicial,
    required this.onFotoCapturada,
  });

  @override
  State<CaixaFotoPlacaWidget> createState() => _CaixaFotoPlacaWidgetState();
}

class _CaixaFotoPlacaWidgetState extends State<CaixaFotoPlacaWidget> {
  String? _fotoB64;
  bool _processando = false;

  @override
  void initState() {
    super.initState();
    _fotoB64 = widget.fotoBase64Inicial;
  }

  Future<void> _abrirCameraDiretoNoApp() async {
    if (_processando) return;
    setState(() => _processando = true);
    try {
      final permOk = await _kCameraChannel.invokeMethod<bool>('solicitarPermissaoCamera') ?? false;
      if (!mounted) return;
      if (!permOk) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('⚠️ Permissão de câmera negada. Libere a câmera nas configurações.')),
        );
        setState(() => _processando = false);
        return;
      }

      // Abre a tela de Câmera Ao Vivo Direto no Aplicativo
      final resultadoB64 = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => const _CameraAoVivoInAppScreen(),
        ),
      );

      if (resultadoB64 != null && resultadoB64.isNotEmpty && mounted) {
        setState(() => _fotoB64 = resultadoB64);
        widget.onFotoCapturada(resultadoB64);
      }
    } on Object catch (e) {
      AppLogger.i.debug('MapaCameraWidgets', 'Fallback acionado', erro: e);
      // Fallback para câmera nativa do Android caso ocorra erro inesperado
      try {
        final nativoB64 = await _kCameraChannel.invokeMethod<String>('tirarFotoCameraNativa');
        if (nativoB64 != null && nativoB64.isNotEmpty && mounted) {
          setState(() => _fotoB64 = nativoB64);
          widget.onFotoCapturada(nativoB64);
        }
      } on Object catch (e) { AppLogger.i.debug('MapaCameraWidgets', 'Fallback em operação opcional', erro: e); }
    } finally {
      if (mounted) setState(() => _processando = false);
    }
  }

  Future<void> _abrirGaleriaNativa() async {
    if (_processando) return;
    setState(() => _processando = true);
    try {
      final galB64 = await _kCameraChannel.invokeMethod<String>('escolherFotoGaleriaNativa');
      if (galB64 != null && galB64.isNotEmpty && mounted) {
        setState(() => _fotoB64 = galB64);
        widget.onFotoCapturada(galB64);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao abrir galeria: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _processando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Uint8List? bytesPreview;
    if (_fotoB64 != null && _fotoB64!.isNotEmpty) {
      try {
        final raw = _fotoB64!.contains(',') ? _fotoB64!.split(',').last : _fotoB64!;
        bytesPreview = base64Decode(raw);
      } on Object catch (e) { AppLogger.i.debug('MapaCameraWidgets', 'Fallback em operação opcional', erro: e); }
    }

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFF0EA5E9).withOpacity(0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF38BDF8).withOpacity(0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.titulo,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF38BDF8),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0284C7),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _processando ? null : _abrirCameraDiretoNoApp,
                  icon: const Icon(Icons.camera_alt_rounded, size: 19),
                  label: const Text(
                    'Tirar Foto',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: FieldOpsColors.of(context).textPrimary,
                    side: BorderSide(color: FieldOpsColors.of(context).border),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _processando ? null : _abrirGaleriaNativa,
                  icon: const Icon(Icons.photo_library_outlined, size: 19),
                  label: const Text(
                    'Galeria',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                ),
              ),
            ],
          ),
          if (bytesPreview != null) ...[
            const SizedBox(height: 10),
            Stack(
              alignment: Alignment.topRight,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(
                    bytesPreview,
                    height: 165,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: CircleAvatar(
                    radius: 15,
                    backgroundColor: Colors.black87,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.close, size: 16, color: Colors.white),
                      onPressed: () {
                        setState(() => _fotoB64 = null);
                        widget.onFotoCapturada('');
                      },
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Tela de Câmera Ao Vivo Direto no Aplicativo (com visor em tempo real, inversão de lente e confirmação).
class _CameraAoVivoInAppScreen extends StatefulWidget {
  const _CameraAoVivoInAppScreen();

  @override
  State<_CameraAoVivoInAppScreen> createState() => _CameraAoVivoInAppScreenState();
}

class _CameraAoVivoInAppScreenState extends State<_CameraAoVivoInAppScreen> {
  static const String _htmlVisorCamera = '''
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
<style>
  * { box-sizing: border-box; margin: 0; padding: 0; }
  html, body { width: 100%; height: 100%; background: #000; color: #fff; font-family: sans-serif; overflow: hidden; display: flex; flex-direction: column; }
  .stage { position: relative; flex: 1; display: flex; align-items: center; justify-content: center; overflow: hidden; background: #000; }
  video { width: 100%; height: 100%; object-fit: cover; }
  img { display: none; width: 100%; height: 100%; object-fit: contain; background: #000; }
  .bar { padding: 18px 20px 28px; background: rgba(7,17,28,0.95); border-top: 1px solid rgba(56,189,248,0.25); display: flex; justify-content: space-around; align-items: center; gap: 12px; }
  .shutter {
    width: 76px; height: 76px; border-radius: 999px; border: 4px solid #38bdf8;
    background: radial-gradient(circle, #ffffff 0%, #e0f2fe 70%, #38bdf8 100%);
    box-shadow: 0 0 24px rgba(56,189,248,0.6); font-size: 26px; cursor: pointer;
  }
  .btn {
    padding: 12px 16px; border-radius: 14px; border: 1px solid rgba(148,163,184,0.3);
    background: #162b40; color: #fff; font-weight: 800; font-size: 13.5px; cursor: pointer; flex: 1;
  }
  .btn.ok { background: #10b981; border-color: #10b981; }
  #msgErro { display: none; position: absolute; margin: 20px; padding: 16px; background: rgba(15,23,42,0.92); border: 1px solid #f59e0b; border-radius: 14px; text-align: center; font-size: 13px; }
</style>
</head>
<body>
  <div class="stage">
    <video id="v" autoplay playsinline muted></video>
    <img id="p" alt="Prévia">
    <div id="msgErro"></div>
  </div>
  <div class="bar" id="barCap">
    <button class="btn" style="flex:0.6" onclick="virar()">🔄 Virar</button>
    <button class="shutter" onclick="capturar()">📸</button>
    <button class="btn" style="flex:0.6" onclick="usarCameraSistema()">📱 Sistema</button>
  </div>
  <div class="bar" id="barConf" style="display:none">
    <button class="btn" onclick="repetir()">🔄 Tirar Outra</button>
    <button class="btn ok" onclick="confirmar()">✅ Usar Foto</button>
  </div>
<script>
  let stream = null;
  let traseira = true;
  let b64Atual = null;

  async function iniciar() {
    if (stream) { stream.getTracks().forEach(t => t.stop()); stream = null; }
    try {
      stream = await navigator.mediaDevices.getUserMedia({
        video: { facingMode: traseira ? { ideal: 'environment' } : 'user', width: { ideal: 1920 }, height: { ideal: 1080 } },
        audio: false
      });
      const v = document.getElementById('v');
      v.srcObject = stream;
      await v.play();
      document.getElementById('msgErro').style.display = 'none';
    } catch (e) {
      if (window.flutter_inappwebview) window.flutter_inappwebview.callHandler('onFallbackNativo');
    }
  }

  function virar() { traseira = !traseira; iniciar(); }

  function usarCameraSistema() {
    if (stream) { stream.getTracks().forEach(t => t.stop()); stream = null; }
    if (window.flutter_inappwebview) window.flutter_inappwebview.callHandler('onFallbackNativo');
  }

  function capturar() {
    const v = document.getElementById('v');
    if (!v.videoWidth) return;
    const k = Math.min(1, 1600 / Math.max(v.videoWidth, v.videoHeight));
    const c = document.createElement('canvas');
    c.width = Math.round(v.videoWidth * k);
    c.height = Math.round(v.videoHeight * k);
    c.getContext('2d').drawImage(v, 0, 0, c.width, c.height);
    b64Atual = c.toDataURL('image/jpeg', 0.84);
    if (stream) { stream.getTracks().forEach(t => t.stop()); stream = null; }
    v.style.display = 'none';
    const p = document.getElementById('p');
    p.src = b64Atual;
    p.style.display = 'block';
    document.getElementById('barCap').style.display = 'none';
    document.getElementById('barConf').style.display = 'flex';
  }

  function repetir() {
    b64Atual = null;
    document.getElementById('p').style.display = 'none';
    document.getElementById('v').style.display = 'block';
    document.getElementById('barConf').style.display = 'none';
    document.getElementById('barCap').style.display = 'flex';
    iniciar();
  }

  function confirmar() {
    if (b64Atual && window.flutter_inappwebview) {
      window.flutter_inappwebview.callHandler('onFotoConfirmada', b64Atual);
    }
  }

  iniciar();
</script>
</body>
</html>
''';

  Future<void> _acionarCameraNativaFallback() async {
    try {
      final b64 = await _kCameraChannel.invokeMethod<String>('tirarFotoCameraNativa');
      if (mounted) Navigator.of(context).pop(b64);
    } on Object catch (e) {
      AppLogger.i.debug('MapaCameraWidgets', 'Fallback acionado', erro: e);
      if (mounted) Navigator.of(context).pop(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: const Color(0xFF07111C),
        title: const Text(
          '📸 Câmera do Aplicativo',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(null),
        ),
      ),
      body: InAppWebView(
        initialData: InAppWebViewInitialData(
          data: _htmlVisorCamera,
          baseUrl: WebUri('https://localhost/'),
        ),
        initialSettings: InAppWebViewSettings(
          mediaPlaybackRequiresUserGesture: false,
          allowsInlineMediaPlayback: true,
          javaScriptEnabled: true,
        ),
        onPermissionRequest: (controller, request) async {
          return PermissionResponse(
            resources: request.resources,
            action: PermissionResponseAction.GRANT,
          );
        },
        onWebViewCreated: (ctrl) {
          ctrl.addJavaScriptHandler(
            handlerName: 'onFotoConfirmada',
            callback: (args) {
              if (args.isNotEmpty && mounted) {
                Navigator.of(context).pop(args.first.toString());
              }
            },
          );
          ctrl.addJavaScriptHandler(
            handlerName: 'onFallbackNativo',
            callback: (_) => _acionarCameraNativaFallback(),
          );
        },
      ),
    );
  }
}
