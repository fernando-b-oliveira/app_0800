import '../../../core/logging/app_logger.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import '../../../core/geo/geo_utils.dart';
import '../../../core/geo/regioes.dart';
import '../../../core/network/ifs_client.dart';
import '../../../core/storage/cofre_dispositivo_service.dart';
import '../../../core/storage/media_local_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/historico_dispositivo_view.dart';
import '../../configuracoes/presentation/configuracoes_screen.dart';
import '../data/placas_service.dart';
import 'mapa_camera_widgets.dart';
import 'radar_placas_widget.dart';

part 'widgets/placas_acoes_tabs.dart';
part 'widgets/placas_modais_part.dart';
part 'widgets/placas_conferir_tab.dart';
const List<String> kServicosOs = [
  'Reforma de placa',
  'Placa torta',
  'Reinstalação de placa',
  'Troca de adesivo',
  'Troca de placa',
  'Instalação de placa',
  'Outro problema',
];

const List<String> kStatusOsFechados = ['FINISHED', 'CANCELED'];

class _PassoExecucao {
  final String id;
  String texto;
  String estado = 'pendente'; // 'pendente', 'rodando', 'ok', 'aviso', 'erro', 'revertido'

  _PassoExecucao({
    required this.id,
    required this.texto,
  });
}

class PlacasScreen extends StatefulWidget {
  final int abaAtual;
  final bool modoOffline;
  final String statusSessao;
  final int latenciaMs;
  final ValueChanged<int> onTrocarAba;
  final ValueChanged<bool> onModoOfflineChanged;
  final ValueChanged<String> onStatusSessaoChanged;
  final VoidCallback onSolicitarLoginWeb;
  final VoidCallback onAbrirPortaoInicial;

  const PlacasScreen({
    super.key,
    required this.abaAtual,
    required this.modoOffline,
    required this.statusSessao,
    required this.latenciaMs,
    required this.onTrocarAba,
    required this.onModoOfflineChanged,
    required this.onStatusSessaoChanged,
    required this.onSolicitarLoginWeb,
    required this.onAbrirPortaoInicial,
  });

  @override
  State<PlacasScreen> createState() => _PlacasScreenState();
}

class _PlacasScreenState extends State<PlacasScreen> {
  final CofreDispositivoService _cofre = CofreDispositivoService();
  final PlacasService _placasService = PlacasService();

  // Conferir / Criar
  String regiaoId = 'AUTO';
  double raioMesmaM = kRaioMesmaPlacaM;
  final TextEditingController textoController = TextEditingController();
  final TextEditingController ruaOfflineController = TextEditingController();
  final TextEditingController ruaNovaPlacaController = TextEditingController();
  bool buscandoGps = false;
  double? precisaoGps;
  String? erroGps;
  bool verRadarEmVezDeMapa = false;

  String? estadoResultado; // 'conferindo','erro','existe','vizinha','nao_existe','ignorada','criada'
  String? erroResultado;
  CoordenadaLida? coordAtual;
  String origemCoord = 'colado';
  List<PlacaExistente> placasProximas = [];
  PlacaExistente? maisProxima;
  PlacaExistente? placaSelecionada;
  RegiaoPlaca? regiaoDetectada;
  DeteccaoRegiao? deteccao;
  int? numeroPrevisto;
  String? tagPrevista;
  String? fotoNovaPlacaB64;
  String? fotoOfflineB64;
  String? fotoExistenteB64;

  // Aba Reposicionar
  final TextEditingController tagReposController = TextEditingController();
  String? tagReposAlvo;
  String siteReposAlvo = 'CGR';
  CoordenadaLida? coordReposAntiga;
  CoordenadaLida? coordReposNova;
  List<PlacaExistente> placasReposAoRedor = [];
  bool carregandoRepos = false;

  // Aba Problema (OS)
  final TextEditingController tagProblemaController = TextEditingController();
  PlacaExistente? placaProblemaAlvo;
  List<PlacaExistente> placasProblemaAoRedor = [];
  bool confirmandoPlacaProblema = false;
  bool buscandoPlacaProblema = false;
  List<Map<String, dynamic>> osAnterioresPlaca = [];
  bool carregandoOsPlaca = false;
  String servicoProblema = kServicosOs.first;
  final TextEditingController obsProblemaController = TextEditingController();
  String? fotoProblemaB64;
  bool enviandoOs = false;

  // Aba Histórico / Fila Offline / Lixeira
  bool vendoLixeira = false;
  String retencaoLixeira = '30'; // 'nunca', '7', '30', '90'
  List<Map<String, dynamic>> filaOffline = [];
  List<Map<String, dynamic>> lixeiraLocal = [];
  bool sincronizandoFila = false;

  @override
  void initState() {
    super.initState();
    _cofre.versaoDadosNotifier.addListener(_sincronizarEstadoDoCofre);
    _carregarDadosLocais();
  }

  @override
  void didUpdateWidget(covariant PlacasScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.abaAtual != widget.abaAtual &&
        widget.abaAtual == 2 &&
        placaProblemaAlvo == null) {
      final pl = placaSelecionada ?? maisProxima;
      if (pl != null) {
        placaProblemaAlvo = pl;
        tagProblemaController.text = pl.tag;
        placasProblemaAoRedor = placasProximas;
        confirmandoPlacaProblema = true;
        _carregarOsAnterioresDaPlaca(pl.tag);
      }
    }
  }

  void _sincronizarEstadoDoCofre() {
    if (!mounted) return;
    final p = _cofre.preferencias;
    setState(() {
      regiaoId = p.placasRegiao;
      raioMesmaM = p.placasRaio;
      retencaoLixeira = p.placasRetencaoLixeira;
      filaOffline = _cofre.placasFilaOffline;
      lixeiraLocal = _cofre.placasLixeira;
    });
  }

  Future<void> _carregarDadosLocais() async {
    await _cofre.inicializarERestaurar();
    final p = _cofre.preferencias;
    if (mounted) {
      setState(() {
        regiaoId = p.placasRegiao;
        raioMesmaM = p.placasRaio;
        retencaoLixeira = p.placasRetencaoLixeira;
        filaOffline = _cofre.placasFilaOffline;
        lixeiraLocal = _cofre.placasLixeira;
      });
    }
    await _limparLixeiraExpirada();
  }

  @override
  void dispose() {
    _cofre.versaoDadosNotifier.removeListener(_sincronizarEstadoDoCofre);
    textoController.dispose();
    ruaOfflineController.dispose();
    ruaNovaPlacaController.dispose();
    tagReposController.dispose();
    tagProblemaController.dispose();
    obsProblemaController.dispose();
    super.dispose();
  }

  Future<void> _persistirListas() async {
    await _cofre.salvarPlacasEstado(
      filaOffline: filaOffline,
      lixeira: lixeiraLocal,
    );
  }

  @override
  Widget build(BuildContext context) => _buildCorpoAbaAtual();
  Future<void> _adicionarHistorico(Map<String, dynamic> item) async {
    final tag = (item['tag'] ?? '').toString();
    final woNo = item['woNo'] as int?;
    final acao = (item['acao'] ?? 'Operação em Placa').toString();
    final site = (item['site'] ?? 'CGR').toString();
    final tipo = (item['tipo'] ??
            (woNo != null
                ? 'PLACA_OS_PROBLEMA'
                : (acao.contains('Reposicionada')
                    ? 'PLACA_REPOSICIONADA'
                    : (acao.contains('Restaurada')
                        ? 'PLACA_RESTAURADA'
                        : (acao.contains('Sincronizada')
                            ? 'PLACA_SINCRONIZADA'
                            : 'PLACA_CRIADA')))))
        .toString();

    await _cofre.registrarEvento(
      modulo: 'placas',
      tipo: tipo,
      titulo: tag.isNotEmpty ? '$tag — $acao' : acao,
      subtitulo: (item['subtitulo'] ??
              (item['coord'] != null ? 'Coord: ${item['coord']}' : ''))
          .toString(),
      status: (item['status'] ?? 'ok').toString(),
      referencia: woNo != null ? 'OS #$woNo${tag.isNotEmpty ? ' · $tag' : ''}' : tag,
      detalhes: {
        ...item,
        'site': site,
      },
    );
    if (mounted) setState(() {});
  }

  Future<void> _adicionarFilaOffline(String tipo, Map<String, dynamic> payload) async {
    final tag = (payload['tag'] ?? '').toString();
    final payloadLimpo = Map<String, dynamic>.from(payload);
    final b64Raw = (payloadLimpo['fotoBase64'] ?? '').toString().trim();
    if (b64Raw.isNotEmpty) {
      try {
        final parteB64 = b64Raw.contains(',') ? b64Raw.split(',').last : b64Raw;
        final bytes = base64Decode(parteB64);
        if (bytes.isNotEmpty) {
          final salva = await MediaLocalStore().preservarBytesFotoOffline(
            bytes: bytes,
            chaveReferencia: tag.isNotEmpty ? tag : tipo,
          );
          payloadLimpo['fotoLocalPath'] = salva.caminhoPermanente;
          payloadLimpo['fotoHash'] = salva.hashDeterministico;
          payloadLimpo.remove('fotoBase64');
        }
      } on Object catch (e) {
        AppLogger.i.warn('PlacasScreen', 'Falha ao mover foto offline para arquivo; mantendo fallback Base64', erro: e);
      }
    }
    filaOffline.insert(0, {
      'id': 'OFF_${DateTime.now().millisecondsSinceEpoch}',
      'tipo': tipo,
      'payload': payloadLimpo,
      'em': DateTime.now().toIso8601String(),
    });
    await _persistirListas();
    final coordTxt = payloadLimpo['lat'] != null && payloadLimpo['lon'] != null
        ? '${(payloadLimpo['lat'] as num).toStringAsFixed(6)}, ${(payloadLimpo['lon'] as num).toStringAsFixed(6)}'
        : '';
    await _cofre.registrarEvento(
      modulo: 'placas',
      tipo: tipo == 'PROBLEMA_OS' ? 'PLACA_OS_OFFLINE' : 'PLACA_OFFLINE_SALVA',
      titulo: tipo == 'PROBLEMA_OS'
          ? '${tag.isNotEmpty ? tag : 'Placa'} — OS salva na Fila Offline'
          : 'Coordenada capturada na Fila Offline',
      subtitulo: tipo == 'PROBLEMA_OS'
          ? (payloadLimpo['servico'] ?? '').toString()
          : (coordTxt.isNotEmpty ? 'Coord: $coordTxt' : ''),
      status: 'pendente',
      referencia: tag,
      detalhes: {
        if (tag.isNotEmpty) 'tag': tag,
        if (coordTxt.isNotEmpty) 'coord': coordTxt,
        if (payloadLimpo['servico'] != null) 'servico': payloadLimpo['servico'],
        if (payloadLimpo['obs'] != null) 'obs': payloadLimpo['obs'],
        'temFoto': (payloadLimpo['fotoLocalPath'] ?? payloadLimpo['fotoBase64'] ?? '').toString().isNotEmpty,
      },
    );
    if (mounted) setState(() {});
  }

  Future<void> _moverParaLixeira(Map<String, dynamic> snap) async {
    final limpo = sanitizarDetalhesCompactos(snap);
    lixeiraLocal.insert(0, {
      'id': 'LIX_${DateTime.now().millisecondsSinceEpoch}',
      'excluidoEm': DateTime.now().toIso8601String(),
      ...limpo,
    });
    await _persistirListas();
    if (mounted) setState(() {});
  }

  Future<void> _limparLixeiraExpirada() async {
    if (retencaoLixeira == 'nunca') return;
    final dias = int.tryParse(retencaoLixeira);
    if (dias == null || dias <= 0) return;
    final limite = DateTime.now().subtract(Duration(days: dias));
    lixeiraLocal.removeWhere((x) {
      final dt = DateTime.tryParse(x['excluidoEm']?.toString() ?? '');
      return dt != null && dt.isBefore(limite);
    });
    await _persistirListas();
  }

  RegiaoPlaca? _regiaoEfetiva() {
    if (regiaoId != 'AUTO') return regiaoPorId(regiaoId);
    return regiaoDetectada ?? kRegioes[4];
  }

  Future<CoordenadaLida?> _obterPosicaoGps() async {
    bool servicoAtivo = await Geolocator.isLocationServiceEnabled();
    if (!servicoAtivo) {
      setState(() => erroGps = 'O GPS do celular está desligado. Ative a Localização.');
      return null;
    }
    LocationPermission perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      setState(() => erroGps = 'Localização bloqueada nas permissões do Android.');
      return null;
    }
    final pos = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.best,
      timeLimit: const Duration(seconds: 14),
    );
    precisaoGps = pos.accuracy;
    return CoordenadaLida(lat: pos.latitude, lon: pos.longitude, formato: 'gps', casas: 6);
  }

  // ================= MODAIS VISUAIS: DUPLICIDADE E EXECUÇÃO COM ROLLBACK =================
  Future<void> _usarGpsConferir() async {
    if (buscandoGps) return;
    setState(() {
      buscandoGps = true;
      erroGps = null;
      estadoResultado = null;
    });
    try {
      final c = await _obterPosicaoGps();
      setState(() => buscandoGps = false);
      if (c == null) return;
      textoController.text = c.formatar();
      await _conferirCoordenada(c, origem: 'gps');
    } on Object catch (e) {
      AppLogger.i.debug('PlacasScreen', 'Fallback acionado', erro: e);
      setState(() {
        buscandoGps = false;
        erroGps = 'Não consegui pegar o satélite. Vá para um local aberto.';
      });
    }
  }

  Future<void> _buscarTextoConferir() async {
    final t = textoController.text.trim();
    if (t.isEmpty) return;
    final c = GeoUtils.lerCoordenada(t);
    if (c != null) {
      await _conferirCoordenada(c, origem: c.formato);
      return;
    }
    if (RegExp(r'^[A-Za-z]{2,5}-[A-Za-z0-9-]+$').hasMatch(t)) {
      await _buscarPorTagConferir(t.toUpperCase());
      return;
    }
    setState(() {
      estadoResultado = 'erro';
      erroResultado = 'Digite uma coordenada (-20.55, -54.66), link do Maps ou TAG (ex: CGR-PRO-0009).';
    });
  }

  Future<void> _buscarPorTagConferir(String tag) async {
    if (widget.modoOffline) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No Modo Offline não é possível buscar TAG no IFS.')),
      );
      return;
    }
    setState(() {
      estadoResultado = 'conferindo';
      erroResultado = null;
    });
    final res = await _placasService.consultarPlacaPorTag(tag);
    if (res['ok'] != true) {
      setState(() {
        estadoResultado = 'erro';
        erroResultado = 'Placa $tag não encontrada: ${res['erro']}';
      });
      return;
    }
    final pos = res['pos'] as Map?;
    if (pos != null && pos['Latitude'] != null && pos['Longitude'] != null) {
      final c = CoordenadaLida(
        lat: (pos['Latitude'] as num).toDouble(),
        lon: (pos['Longitude'] as num).toDouble(),
        formato: 'tag',
        casas: 6,
      );
      textoController.text = c.formatar();
      await _conferirCoordenada(c, origem: 'tag', tagFoco: tag);
    } else {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Placa $tag encontrada sem posição no mapa. Redirecionando para Reposicionar.')),
      );
      final cGps = coordAtual ?? await _obterPosicaoGps() ?? const CoordenadaLida(lat: -20.467679, lon: -54.635034, formato: 'padrao', casas: 6);
      setState(() {
        widget.onTrocarAba(1);
        tagReposAlvo = tag;
        siteReposAlvo = res['site']?.toString() ?? 'CGR';
        tagReposController.text = tag;
        coordReposAntiga = null;
        coordReposNova = cGps;
      });
    }
  }

  Future<void> _conferirCoordenada(
    CoordenadaLida c, {
    required String origem,
    String? tagFoco,
  }) async {
    setState(() {
      coordAtual = c;
      origemCoord = origem;
      if (widget.modoOffline) {
        estadoResultado = null;
        return;
      }
      estadoResultado = 'conferindo';
      erroResultado = null;
    });
    if (widget.modoOffline) return;

    final v = await _placasService.buscarPlacasProximas(c, 200.0);
    if (v['ok'] != true) {
      final permNegada = v['permissaoNegada'] == true;
      setState(() {
        estadoResultado = 'erro';
        erroResultado = permNegada
            ? 'Sem permissão no IFS para consultar placas (${v['erro']}). Use o Modo Offline ou solicite revisão de perfil à TI.'
            : 'Falha ao consultar IFS (${v['erro']}). Autentique no IFS ou use o Modo Offline.';
      });
      return;
    }

    widget.onStatusSessaoChanged('ok');
    final viz = v['placas'] as List<PlacaExistente>;
    RegiaoPlaca? regDet = regiaoPorCaixa(c.lat, c.lon);
    DeteccaoRegiao? det;
    if (regDet == null) {
      det = PlacasService.regiaoPelasVizinhas(viz);
      if (det != null) regDet = det.regiao;
    }
    final reg = regiaoId != 'AUTO' ? regiaoPorId(regiaoId) : (regDet ?? kRegioes[4]);
    final p = viz.isNotEmpty ? viz.first : null;

    String est = p == null
        ? 'nao_existe'
        : (p.distancia <= raioMesmaM
            ? 'existe'
            : (p.distancia <= kRaioVizinhaM ? 'vizinha' : 'nao_existe'));

    PlacaExistente? sel;
    if (tagFoco != null) {
      final achada = viz.where((x) => x.tag == tagFoco).toList();
      sel = achada.isNotEmpty ? achada.first : p;
      if (sel != null) est = 'existe';
    } else if (est == 'existe' || est == 'vizinha') {
      sel = p;
    }

    int? numPrev;
    String? tagPrev;
    if (est == 'nao_existe' && reg != null) {
      final tags = await _placasService.listarTagsDaRegiao(reg);
      numPrev = PlacasService.proximoNumero(tags, reg);
      tagPrev = PlacasService.tagDaPlaca(reg, numPrev);
    }

    setState(() {
      placasProximas = viz;
      maisProxima = p;
      placaSelecionada = sel;
      regiaoDetectada = regDet;
      deteccao = det;
      estadoResultado = est;
      numeroPrevisto = numPrev;
      tagPrevista = tagPrev;
    });
  }

  // ================= CRIAÇÃO PASSO A PASSO COM ROLLBACK E DUPLICIDADE =================
  Future<void> _iniciarFluxoCriarPlacaOnline(RegiaoPlaca reg) async {
    if (coordAtual == null || tagPrevista == null) return;
    final tag = tagPrevista!;
    final nomePlaca = 'Placa ${reg.nomePlaca} ${numeroPrevisto ?? 1}';

    // Checa duplicidade no histórico permanente ou placa próxima
    final jaCriadaHoje = _cofre.listarHistorico(modulo: 'placas').where((ev) {
      return ev.detalhes['woNo'] == null &&
          (ev.detalhes['tag'] == tag || ev.detalhes['coord'] == coordAtual!.formatar());
    }).toList();

    if (jaCriadaHoje.isNotEmpty) {
      final ant = jaCriadaHoje.first;
      _abrirModalConfirmacaoDuplicidade(
        titulo: 'Placa Já Cadastrada Aqui!',
        subtitulo: 'Detectamos que você já cadastrou uma placa neste ponto ou com esta TAG.',
        detalhes: [
          Text('• Registro anterior: ${ant.titulo}', style: const TextStyle(fontWeight: FontWeight.bold)),
          Text('• Coordenada: ${ant.detalhes['coord'] ?? coordAtual!.formatar()}'),
        ],
        textoConfirmar: '⚡ Sim, cadastrar novamente mesmo assim',
        onConfirmar: () => _executarCriacaoPlacaComRollback(reg, tag, nomePlaca),
      );
      return;
    }

    await _executarCriacaoPlacaComRollback(reg, tag, nomePlaca);
  }

  Future<void> _executarCriacaoPlacaComRollback(
    RegiaoPlaca reg,
    String tag,
    String nomePlaca,
  ) async {
    final c = coordAtual!;
    final site = reg.site;
    final coordStr = '${c.lat.toStringAsFixed(6)}, ${c.lon.toStringAsFixed(6)}';
    final ruaTxt = ruaNovaPlacaController.text.trim();

    bool objetoCriado = false;
    bool locationCriada = false;
    bool locationVinculada = false;
    bool mapPositionCriada = false;

    await _abrirModalExecucaoComRollback(
      tituloInicial: 'Criando Placa $tag no IFS...',
      passos: [
        _PassoExecucao(id: 'st1', texto: 'Criar Objeto Funcional ($tag)'),
        _PassoExecucao(id: 'st2', texto: 'Criar ID Local (Location $tag)'),
        _PassoExecucao(id: 'st3', texto: 'Gravar Endereço 3 ($coordStr)'),
        _PassoExecucao(id: 'st4', texto: 'Vincular ID Local $tag no Objeto'),
        _PassoExecucao(id: 'st5', texto: 'Cadastrar Mapear Posições'),
        _PassoExecucao(
          id: 'st6',
          texto: (fotoNovaPlacaB64 != null && fotoNovaPlacaB64!.isNotEmpty)
              ? 'Anexar Foto no Objeto $tag'
              : 'Foto (não selecionada)',
        ),
      ],
      executarFn: (isCancelado, atualizarPasso) async {
        final res = await _placasService.criarPlacaCompleta(
          regiao: reg,
          coord: c,
          raioMesmaM: raioMesmaM,
          nota: ruaTxt.isNotEmpty ? ruaTxt : 'App Placas',
          ruaOuReferencia: ruaTxt,
          fotoBase64: fotoNovaPlacaB64,
          forcarCriar: true,
          tagPredefinida: tag,
          nomePredefinido: nomePlaca,
          numeroPredefinido: numeroPrevisto,
          aoPasso: (_) {},
          isCancelado: isCancelado,
          aoEtapa: (id, estado, texto) {
            if (id == 'st1' && estado == 'ok') objetoCriado = true;
            if (id == 'st2' && estado == 'ok') locationCriada = true;
            if (id == 'st4' && estado == 'ok') locationVinculada = true;
            if (id == 'st5' && estado == 'ok') mapPositionCriada = true;
            atualizarPasso(id, estado, texto);
          },
        );
        if (res['ok'] != true) {
          throw Exception(res['erro'] ?? 'Falha ao criar placa $tag');
        }
        if (!isCancelado()) {
          await _adicionarHistorico({
            'tag': tag,
            'site': site,
            'acao': 'Criada no IFS',
            'em': DateTime.now().toIso8601String(),
            'coord': c.formatar(),
            if (ruaTxt.isNotEmpty) 'obs': ruaTxt,
            if (fotoNovaPlacaB64 != null && fotoNovaPlacaB64!.isNotEmpty) 'temFoto': true,
          });
        }
      },
      rollbackFn: (atualizarPasso) async {
        if (objetoCriado || locationCriada) {
          await _placasService.excluirPlacaCompletaIfs(tag, site);
          if (mapPositionCriada) atualizarPasso('st5', 'revertido', 'Mapear Posições de $tag apagado');
          if (locationVinculada) atualizarPasso('st4', 'revertido', 'Vínculo de ID Local desfeito');
          if (locationCriada) {
            atualizarPasso('st3', 'revertido', 'Endereço 3 apagado');
            atualizarPasso('st2', 'revertido', 'Location $tag excluída do IFS');
          }
          if (objetoCriado) atualizarPasso('st1', 'revertido', 'Objeto Funcional $tag excluído do IFS');
        }
      },
      onConcluir: () {
        if (objetoCriado) {
          _conferirCoordenada(c, origem: 'tag', tagFoco: tag);
        }
      },
    );
  }

  // ================= MODAIS: CLIQUE EM PLACA & CONFIRMAÇÃO TRIPLA =================
  Future<void> _processarFilaOfflineNoIfs() async {
    if (filaOffline.isEmpty || sincronizandoFila) return;
    if (widget.modoOffline) {
      final st = await IfsClient().verificarSessao();
      if (st != 'ok') {
        widget.onSolicitarLoginWeb();
        return;
      }
      widget.onModoOfflineChanged(false);
    }

    setState(() => sincronizandoFila = true);
    final restantes = <Map<String, dynamic>>[];
    int enviados = 0;

    for (final item in filaOffline) {
      final tipo = item['tipo']?.toString();
      final payload = (item['payload'] as Map?)?.cast<String, dynamic>() ?? {};
      if (tipo == 'PONTO_PLACA') {
        final lat = (payload['lat'] as num?)?.toDouble();
        final lon = (payload['lon'] as num?)?.toDouble();
        if (lat == null || lon == null) continue;
        final c = CoordenadaLida(lat: lat, lon: lon, formato: 'offline', casas: 6);
        final regId = payload['regiaoId']?.toString() ?? 'AUTO';
        RegiaoPlaca? reg = regId != 'AUTO' ? regiaoPorId(regId) : regiaoPorCaixa(lat, lon);
        if (reg == null) {
          final v = await _placasService.buscarPlacasProximas(c, 300.0);
          if (v['ok'] == true) {
            final det = PlacasService.regiaoPelasVizinhas(v['placas'] as List<PlacaExistente>);
            reg = det?.regiao;
          }
        }
        reg ??= kRegioes[4];
        final res = await _placasService.criarPlacaCompleta(
          regiao: reg,
          coord: c,
          raioMesmaM: raioMesmaM,
          nota: 'App Placas · Sincronizado da Fila Offline',
          ruaOuReferencia: payload['obs']?.toString(),
          fotoBase64: payload['fotoBase64']?.toString(),
          fotoLocalPath: payload['fotoLocalPath']?.toString(),
          aoPasso: (_) {},
        );
        if (res['ok'] == true) {
          enviados++;
          await _adicionarHistorico({
            'tag': res['tag'],
            'site': reg.site,
            'acao': 'Sincronizada no IFS',
            'em': DateTime.now().toIso8601String(),
            'coord': c.formatar(),
          });
        } else {
          restantes.add(item);
        }
      } else if (tipo == 'PROBLEMA_OS') {
        final res = await _placasService.abrirOsPlaca(
          tag: payload['tag']?.toString() ?? '',
          servico: payload['servico']?.toString() ?? kServicosOs.first,
          obs: payload['obs']?.toString() ?? '',
          fotoBase64: payload['fotoBase64']?.toString(),
          fotoLocalPath: payload['fotoLocalPath']?.toString(),
        );
        if (res['ok'] == true) {
          enviados++;
          await _adicionarHistorico({
            'tag': payload['tag'],
            'woNo': res['woNo'],
            'acao': 'OS #${res['woNo']} (Sincronizada)',
            'em': DateTime.now().toIso8601String(),
          });
        } else {
          restantes.add(item);
        }
      }
    }

    setState(() {
      filaOffline = restantes;
      sincronizandoFila = false;
    });
    await _persistirListas();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Sincronização concluída: $enviados enviado(s), ${restantes.length} pendente(s).'),
        ),
      );
    }
  }

  Widget _buildCorpoAbaAtual() {
    switch (widget.abaAtual) {
      case 0:
        return _buildAbaConferir();
      case 1:
        return _buildAbaReposicionar();
      case 2:
        return _buildAbaProblema();
      case 3:
        return _buildAbaRegistradas();
      case 4:
        return _buildAbaAjustes();
      default:
        return _buildAbaConferir();
    }
  }

  // ================= ABA 1: CONFERIR & CRIAR (ONLINE + OFFLINE PRÉ-PROCESSAMENTO) =================
  InputDecoration _inputDecoPlacas({String? hint, String? label}) {
    final c = FieldOpsColors.of(context);
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: TextStyle(color: c.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w600),
      hintStyle: TextStyle(color: c.textMuted, fontSize: 12.5),
      filled: true,
      fillColor: c.inputBg,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.borderSubtle),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.accent, width: 1.5),
      ),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );
  }

  Widget _secaoTituloPlacas(IconData icone, Color cor, String titulo) {
    final c = FieldOpsColors.of(context);
    return Row(
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: cor.withOpacity(0.16),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: cor.withOpacity(0.5)),
          ),
          alignment: Alignment.center,
          child: Icon(icone, size: 14.5, color: cor),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            titulo,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: c.isDark ? cor : c.textPrimary, letterSpacing: 0.4),
          ),
        ),
      ],
    );
  }

  // ================= ABA 4: HISTÓRICO / FILA OFFLINE / LIXEIRA =================
  void _atualizarUi(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  Widget _buildAbaRegistradas() {
    final c = FieldOpsColors.of(context);
    final cabecalho = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: c.border),
          ),
          child: Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: !vendoLixeira ? c.accent : Colors.transparent,
                    foregroundColor: !vendoLixeira ? Colors.white : c.textSecondary,
                    elevation: !vendoLixeira ? 2 : 0,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                  ),
                  onPressed: () => setState(() => vendoLixeira = false),
                  icon: const Icon(Icons.history_rounded, size: 17),
                  label: const Text('Histórico', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: vendoLixeira ? c.danger : Colors.transparent,
                    foregroundColor: vendoLixeira ? Colors.white : c.textSecondary,
                    elevation: vendoLixeira ? 2 : 0,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                  ),
                  onPressed: () async {
                    await _limparLixeiraExpirada();
                    setState(() => vendoLixeira = true);
                  },
                  icon: const Icon(Icons.delete_outline_rounded, size: 17),
                  label: Text('Lixeira (${lixeiraLocal.length})', style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
        if (!vendoLixeira && filaOffline.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: c.warning),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _secaoTituloPlacas(Icons.sync_rounded, c.warning, 'FILA OFFLINE (${filaOffline.length} PENDENTES)'),
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.success,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: sincronizandoFila ? null : _processarFilaOfflineNoIfs,
                  icon: const Icon(Icons.cloud_upload_outlined),
                  label: Text(
                    sincronizandoFila
                        ? 'Processando no IFS...'
                        : 'Pré-processar e Vincular Tudo no IFS',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (vendoLixeira) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: c.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _secaoTituloPlacas(Icons.delete_sweep_rounded, c.danger, 'LIXEIRA (EXCLUSÕES RECENTES)'),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: retencaoLixeira,
                  dropdownColor: c.surface,
                  style: TextStyle(color: c.textPrimary, fontSize: 13),
                  items: const [
                    DropdownMenuItem(value: 'nunca', child: Text('Sem prazo (Nunca sair da lixeira)')),
                    DropdownMenuItem(value: '7', child: Text('Apagar após 7 dias')),
                    DropdownMenuItem(value: '30', child: Text('Apagar após 30 dias')),
                    DropdownMenuItem(value: '90', child: Text('Apagar após 90 dias')),
                  ],
                  onChanged: (v) async {
                    if (v == null) return;
                    setState(() => retencaoLixeira = v);
                    await _cofre.atualizarPreferencias((p) => p.copyWith(placasRetencaoLixeira: v));
                    await _limparLixeiraExpirada();
                  },
                  decoration: _inputDecoPlacas(label: 'Prazo de exclusão automática'),
                ),
                const SizedBox(height: 12),
                if (lixeiraLocal.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(18),
                    child: Text('A lixeira está vazia.', style: TextStyle(color: c.textMuted)),
                  )
                else
                  ...lixeiraLocal.map((item) {
                    final ehOs = item['tipo'] == 'OS';
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        ehOs ? 'OS #${item['woNo']} (${item['tag']})' : 'Placa ${item['tag']}',
                        style: TextStyle(fontWeight: FontWeight.bold, color: c.textPrimary),
                      ),
                      subtitle: Text('Excluída em ${item['excluidoEm'] ?? ''}', style: TextStyle(color: c.textMuted)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(backgroundColor: c.success, foregroundColor: Colors.white),
                            onPressed: () async {
                              final ok = await _placasService.restaurarItemLixeiraIfs(item);
                              if (ok) {
                                await _adicionarHistorico({
                                  'tag': item['tag'],
                                  'site': item['site'] ?? 'CGR',
                                  'acao': 'Restaurada no IFS',
                                  'em': DateTime.now().toIso8601String(),
                                });
                                setState(() => lixeiraLocal.remove(item));
                                await _persistirListas();
                              }
                            },
                            child: const Text('♻️ Restaurar'),
                          ),
                          IconButton(
                            icon: Icon(Icons.close, color: c.textMuted),
                            onPressed: () async {
                              setState(() => lixeiraLocal.remove(item));
                              await _persistirListas();
                            },
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
        ],
      ],
    );

    return HistoricoDispositivoView(
      modulo: 'placas',
      headerExtra: cabecalho,
      mostrarLista: !vendoLixeira,
      onExcluirEvento: (ev) async {
        final d = ev.detalhes;
        final woNo = int.tryParse('${d['woNo'] ?? ''}');
        final tag = (d['tag'] ?? ev.referencia).toString();
        final site = (d['site'] ?? 'CGR').toString();
        if (woNo != null) {
          final snap = await _placasService.obterSnapshotOsIfs(woNo);
          final ok = await _placasService.excluirOsIfs(woNo);
          if (ok) {
            await _moverParaLixeira(snap);
            await _cofre.marcarEventoExcluidoNoIfs(ev.id);
          }
        } else if (tag.isNotEmpty) {
          final snap = await _placasService.obterSnapshotPlacaIfs(tag, site);
          final res = await _placasService.excluirPlacaCompletaIfs(tag, site);
          if (res['ok'] == true) {
            await _moverParaLixeira(snap);
            await _cofre.marcarEventoExcluidoNoIfs(ev.id);
          } else if (res['permissaoNegada'] == true && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Sem permissão no perfil técnico para excluir Objeto Funcional definitivo no IFS (requer perfil supervisor).',
                ),
              ),
            );
          }
        }
      },
    );
  }

  // ================= ABA 5: AJUSTES =================
  Widget _buildAbaAjustes() {
    return ConfiguracoesContent(
      modoOffline: widget.modoOffline,
      statusSessao: widget.statusSessao,
      latenciaMs: widget.latenciaMs,
      onAlternarOffline: () => widget.onModoOfflineChanged(!widget.modoOffline),
      onAbrirPortaoOuTrocarConta: widget.onAbrirPortaoInicial,
    );
  }

  Widget _linhaKv(String k, String v) {
    final c = FieldOpsColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: TextStyle(color: c.textMuted, fontSize: 13)),
          Flexible(
            child: Text(
              v,
              textAlign: TextAlign.right,
              style: TextStyle(fontWeight: FontWeight.w700, fontFamily: 'monospace', fontSize: 12.5, color: c.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
