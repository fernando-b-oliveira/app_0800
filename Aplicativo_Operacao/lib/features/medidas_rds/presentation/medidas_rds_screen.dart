import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/network/ifs_client.dart';
import '../../../core/network/ifs_error.dart';
import '../../../core/storage/cofre_dispositivo_service.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/sync/sync_job.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/field_components.dart';
import '../../../core/ui/sync_status_bar.dart';
import '../../../core/widgets/historico_dispositivo_view.dart';
import '../data/medidas_rds_service.dart';
import '../domain/estacoes_primordiais.dart';
import '../domain/validacao_rds.dart';
import 'widgets/rds_cancelar_sheet.dart';
import 'widgets/rds_dialogs.dart';
import 'widgets/rds_lancamentos_list.dart';
import 'widgets/rds_param_config_sheet.dart';
import 'widgets/rds_station_selector.dart';
import 'widgets/station_measurement_form.dart';

part 'widgets/medidas_rds_envio_part.dart';
part 'widgets/medidas_rds_coletar_part.dart';

class MedidasRdsScreen extends StatefulWidget {
  final int subAba; // 0: Coletar, 1: Lançamentos, 2: Histórico
  final bool modoOffline;
  final SyncEngine? syncEngine;
  final VoidCallback? onSolicitarLogin;
  final ValueChanged<int> onTrocarSubAba;
  final ValueChanged<int>? onAtualizarBadgePendentes;

  const MedidasRdsScreen({
    super.key,
    required this.subAba,
    this.modoOffline = false,
    this.syncEngine,
    this.onSolicitarLogin,
    required this.onTrocarSubAba,
    this.onAtualizarBadgePendentes,
  });

  @override
  State<MedidasRdsScreen> createState() => _MedidasRdsScreenState();
}

class _MedidasRdsScreenState extends State<MedidasRdsScreen> {
  final MedidasRdsService _service = MedidasRdsService();
  final CofreDispositivoService _cofre = CofreDispositivoService();

  bool _carregandoLista = true;
  bool _enviandoTodos = false;
  bool _enviandoDireto = false;
  String? _enviandoId;

  // Catálogo e busca
  final TextEditingController _buscaEstacaoCtrl = TextEditingController();
  String _termoBusca = '';
  String _filtroCategoria = 'todas';
  bool _seletorExpandido = true;
  bool _sincronizandoCatalogo = false;
  bool _buscandoNoIfs = false;
  bool _carregandoParamsEstacao = false;
  bool _tentouAutoSyncIfs = false;
  List<EstacaoPrimordial> _resultadosBuscaIfs = [];

  // Formulário (Aba 0: Coletar)
  EstacaoPrimordial? _estacaoSelecionada;
  DateTime _dataHora = DateTime.now();
  String? _editandoId;
  LancamentoRdsOffline? _lancamentoEditando;
  String _filtroTestPoint = 'Todos';
  bool _corretorVazaoAberto = false;
  final TextEditingController _obsCtrl = TextEditingController();
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, ValorParametroRds> _valores = {};

  List<LancamentoRdsOffline> _lancamentos = [];

  List<EstacaoPrimordial> get _catalogoCompleto =>
      mesclarCatalogoEstacoes(kTodasEstacoesRdsBase, _cofre.rdsCatalogoIfs);

  @override
  void initState() {
    super.initState();
    _cofre.versaoDadosNotifier.addListener(_onCofreAtualizado);
    unawaited(_carregarLista(restaurarRascunho: true));
  }

  @override
  void dispose() {
    _cofre.versaoDadosNotifier.removeListener(_onCofreAtualizado);
    _buscaEstacaoCtrl.dispose();
    _obsCtrl.dispose();
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _onCofreAtualizado() {
    if (!mounted) return;
    final novaLista = _cofre.rdsLancamentos;
    if (novaLista.length != _lancamentos.length) {
      setState(() => _lancamentos = novaLista);
      _notificarBadge(novaLista);
    }
    if (_estacaoSelecionada == null && _editandoId == null) {
      _tentarRestaurarRascunhoColeta();
    }
  }

  Future<void> _carregarLista({bool restaurarRascunho = false}) async {
    setState(() => _carregandoLista = true);
    final lista = await _service.carregarPreSalvos();
    if (!mounted) return;
    setState(() {
      _lancamentos = lista;
      _carregandoLista = false;
    });
    _notificarBadge(lista);
    if (restaurarRascunho && _estacaoSelecionada == null && _editandoId == null) {
      _tentarRestaurarRascunhoColeta();
    }
    if (!widget.modoOffline &&
        IfsClient().temCookies &&
        _cofre.rdsCatalogoIfs.isEmpty &&
        !_tentouAutoSyncIfs) {
      _tentouAutoSyncIfs = true;
      unawaited(_sincronizarCatalogoIfs(silencioso: true));
    }
  }

  void _tentarRestaurarRascunhoColeta() {
    final r = _cofre.rdsRascunhoColeta;
    if (r == null) return;
    final estId = (r['estacaoId'] ?? '').toString();
    if (estId.isEmpty) return;

    final rawSnap = (r['parametrosSnapshot'] as List?) ?? const [];
    final snap = rawSnap
        .whereType<Map>()
        .map((e) => ParametroRds.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final est = resolverEstacaoRds(
      estId,
      catalogoExtras: _catalogoCompleto,
      site: r['site']?.toString(),
      nomeFallback: r['estacaoNome']?.toString(),
      tagFallback: r['tagPadrao']?.toString(),
      parametrosSnapshot: snap,
    );

    final mapVals = <String, ValorParametroRds>{};
    if (r['valores'] is Map) {
      (r['valores'] as Map).forEach((k, v) {
        if (v is Map) {
          mapVals[k.toString()] = ValorParametroRds.fromJson(Map<String, dynamic>.from(v));
        }
      });
    }
    final edId = (r['editandoId'] ?? '').toString().trim();
    LancamentoRdsOffline? anterior;
    if (edId.isNotEmpty) {
      for (final item in _lancamentos) {
        if (item.id == edId) {
          anterior = item;
          break;
        }
      }
    }
    setState(() {
      _estacaoSelecionada = est;
      _seletorExpandido = false;
      _filtroTestPoint = 'Todos';
      _editandoId = edId.isEmpty ? null : edId;
      _lancamentoEditando = anterior;
      _obsCtrl.text = (r['observacao'] ?? anterior?.observacao ?? '').toString();
      final agora = DateTime.now();
      final dtRasc = DateTime.tryParse((r['dataHoraIso'] ?? '').toString());
      final mesmoDia = dtRasc != null &&
          dtRasc.year == agora.year &&
          dtRasc.month == agora.month &&
          dtRasc.day == agora.day;
      _dataHora = (edId.isNotEmpty && dtRasc != null) || mesmoDia ? dtRasc : agora;
      _inicializarControllersParaEstacao(est, iniciais: mapVals);
    });
  }

  void _salvarRascunhoColeta() {
    final est = _estacaoSelecionada;
    if (est == null) {
      unawaited(_cofre.salvarRdsRascunhoColeta(null));
      return;
    }
    final vals = _capturarValoresAtuais();
    unawaited(_cofre.salvarRdsRascunhoColeta({
      'estacaoId': est.id,
      'estacaoNome': est.nome,
      'tagPadrao': est.tagPadrao,
      'site': est.site,
      'categoria': est.categoria,
      'parametrosSnapshot': est.parametros.map((p) => p.toJson()).toList(),
      if (_editandoId != null) 'editandoId': _editandoId,
      if (_obsCtrl.text.trim().isNotEmpty) 'observacao': _obsCtrl.text.trim(),
      'dataHoraIso': _dataHora.toIso8601String(),
      'valores': {for (final e in vals.entries) e.key: e.value.toJson()},
    }));
  }

  void _notificarBadge(List<LancamentoRdsOffline> lista) {
    final pendentes = lista.where((e) => e.pendenteEnvio).length;
    widget.onAtualizarBadgePendentes?.call(pendentes);
  }

  void _msg(String s) {
    if (!mounted) return;
    final c = FieldOpsColors.of(context);
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.isDark ? const Color(0xFF0F2540) : c.heroGradStart,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: c.accent, width: 1),
        ),
        content: Text(s, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12.5)),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  void _inicializarControllersParaEstacao(EstacaoPrimordial est, {Map<String, ValorParametroRds>? iniciais}) {
    for (final c in _controllers.values) {
      c.dispose();
    }
    _controllers.clear();
    _valores.clear();

    for (final p in est.parametros) {
      final chave = p.chaveParametro;
      final temDuplicata = est.parametros.where((x) => x.codigo.toUpperCase() == p.codigo.toUpperCase()).length > 1;
      final init = iniciais?[chave] ??
          iniciais?[chave.toUpperCase()] ??
          (!temDuplicata ? (iniciais?[p.codigo] ?? iniciais?[p.codigo.toUpperCase()]) : null) ??
          ValorParametroRds(codigo: p.codigo);
      final corrigido = ValorParametroRds(
        codigo: p.codigo,
        valor: init.valor,
        naoTem: init.naoTem,
        meterIdOverride: init.meterIdOverride,
      );
      _valores[chave] = corrigido;
      _controllers[chave] = TextEditingController(text: corrigido.valor);
    }
  }

  Map<String, ValorParametroRds> _capturarValoresAtuais() {
    final out = <String, ValorParametroRds>{};
    _valores.forEach((k, v) {
      final txt = _controllers[k]?.text ?? v.valor;
      out[k] = ValorParametroRds(
        codigo: v.codigo.isNotEmpty ? v.codigo : k,
        valor: v.naoTem ? '' : txt,
        naoTem: v.naoTem,
        meterIdOverride: v.meterIdOverride,
      );
    });
    return out;
  }

  void _selecionarEstacaoObj(EstacaoPrimordial estOriginal) {
    unawaited(HapticFeedback.selectionClick());
    final estavaVazia = estOriginal.parametros.isEmpty;
    final estExibicao = estavaVazia
        ? estOriginal.copyWith(parametros: kParamsClienteRdsPadrao)
        : estOriginal;

    setState(() {
      _estacaoSelecionada = estExibicao;
      _seletorExpandido = false;
      _filtroTestPoint = 'Todos';
      _corretorVazaoAberto = false;
      _editandoId = null;
      _lancamentoEditando = null;
      _obsCtrl.clear();
      _dataHora = DateTime.now();
      _inicializarControllersParaEstacao(estExibicao);
    });
    _salvarRascunhoColeta();

    if ((!widget.modoOffline && IfsClient().temCookies) || estavaVazia) {
      unawaited(_carregarParametrosVivos(estOriginal));
    }
  }

  Future<void> _carregarParametrosVivos(EstacaoPrimordial estAlvo) async {
    if (!IfsClient().temCookies) return;
    setState(() => _carregandoParamsEstacao = true);
    try {
      final atualizada = await _service.carregarEstacaoComParametrosVivos(estAlvo);
      if (!mounted) return;
      if (_estacaoSelecionada?.chaveUnica != atualizada.chaveUnica) return;
      if (atualizada.parametros.isEmpty) return;

      final valoresDigitados = _capturarValoresAtuais();
      setState(() {
        _estacaoSelecionada = atualizada;
        _inicializarControllersParaEstacao(atualizada, iniciais: valoresDigitados);
      });
      _salvarRascunhoColeta();
    } on Object catch (e) {
      AppLogger.i.debug('MedidasRdsScreen', 'Parâmetros vivos indisponíveis', erro: e);
    } finally {
      if (mounted) {
        setState(() => _carregandoParamsEstacao = false);
      }
    }
  }

  Future<void> _sincronizarCatalogoIfs({bool silencioso = false}) async {
    if (_sincronizandoCatalogo) return;
    if (!IfsClient().temCookies) {
      if (!silencioso) _msg('Conecte-se ao IFS10 primeiro');
      return;
    }
    setState(() => _sincronizandoCatalogo = true);
    try {
      final res = await _service.sincronizarTodasEstacoesIfs();
      if (!mounted) return;
      if (res.erro != null && res.estacoes.isEmpty) {
        AppLogger.i.warn('MedidasRdsScreen', 'Falha sync catálogo', erro: res.erro);
        if (!silencioso) _msg('Erro ao sincronizar · ver terminal');
      } else {
        AppLogger.i.info('MedidasRdsScreen', 'Catálogo sincronizado: ${res.estacoes.length} estações');
        if (!silencioso) _msg('Catálogo atualizado (${res.estacoes.length})');
        setState(() {});
      }
    } catch (e) {
      AppLogger.i.warn('MedidasRdsScreen', 'Erro ao sincronizar catálogo', erro: e);
      if (!silencioso && mounted) _msg('Erro ao sincronizar · ver terminal');
    } finally {
      if (mounted) setState(() => _sincronizandoCatalogo = false);
    }
  }

  Future<void> _buscarNoIfsAoVivo() async {
    final termo = _buscaEstacaoCtrl.text.trim();
    if (termo.length < 2) {
      _msg('Digite ao menos 2 caracteres');
      return;
    }
    if (!IfsClient().temCookies) {
      _msg('Modo offline · use catálogo local');
      return;
    }
    setState(() => _buscandoNoIfs = true);
    try {
      final res = await _service.buscarEstacoesNoIfs(termo);
      if (!mounted) return;
      setState(() => _resultadosBuscaIfs = res);
      _msg(res.isEmpty ? 'Nenhuma estação no IFS' : '${res.length} estação(ões) encontrada(s)');
    } catch (e) {
      AppLogger.i.warn('MedidasRdsScreen', 'Erro busca IFS', erro: e);
      if (mounted) _msg('Erro na busca · ver terminal');
    } finally {
      if (mounted) setState(() => _buscandoNoIfs = false);
    }
  }

  Future<void> _abrirDialogTagManual([String tagInicial = '']) async {
    final estManual = await RdsDialogs.abrirTagManual(context, tagInicial: tagInicial);
    if (estManual == null || !mounted) return;
    _selecionarEstacaoObj(estManual);
  }

  Future<void> _abrirConfiguracaoParametros() async {
    final est = _estacaoSelecionada;
    if (est == null) return;
    final atual = _cofre.obterRdsConfigEstacao(est.chaveUnica);
    final nova = await RdsParamConfigSheet.abrir(
      context,
      estacao: est,
      configAtual: atual,
    );
    if (nova == null || !mounted) return;
    await _cofre.salvarRdsConfigEstacao(est.chaveUnica, nova.vazia ? null : nova);
    final pers = aplicarPersonalizacaoParametrosRds(est.parametros, nova.vazia ? null : nova);
    final valsAtuais = _capturarValoresAtuais();
    setState(() {
      _inicializarControllersParaEstacao(
        est.copyWith(parametros: [...pers.ativos, ...pers.silenciados]),
        iniciais: valsAtuais,
      );
    });
    _msg(nova.vazia ? 'Ordem oficial restaurada' : 'Configuração salva');
  }

  void _limparFormulario() {
    unawaited(HapticFeedback.lightImpact());
    setState(() {
      _editandoId = null;
      _lancamentoEditando = null;
      _obsCtrl.clear();
      _dataHora = DateTime.now();
      final est = _estacaoSelecionada;
      if (est != null) {
        _inicializarControllersParaEstacao(est);
      } else {
        for (final c in _controllers.values) {
          c.dispose();
        }
        _controllers.clear();
        _valores.clear();
      }
    });
    unawaited(_cofre.salvarRdsRascunhoColeta(null));
  }

  Future<void> _escolherData() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dataHora,
      firstDate: DateTime(2024),
      lastDate: DateTime(2032),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _dataHora = DateTime(picked.year, picked.month, picked.day, _dataHora.hour, _dataHora.minute);
    });
    _salvarRascunhoColeta();
  }

  Future<void> _escolherHora() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_dataHora),
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _dataHora = DateTime(_dataHora.year, _dataHora.month, _dataHora.day, picked.hour, picked.minute);
    });
    _salvarRascunhoColeta();
  }

  String _fmtData(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';

  String _fmtHora(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  ({LancamentoRdsOffline? registro, List<String> alertasSanidade}) _prepararRegistroParaSalvar() {
    final est = _estacaoSelecionada;
    if (est == null) {
      _msg('Selecione uma estação primeiro');
      return (registro: null, alertasSanidade: const []);
    }

    int preenchidosOuMarcados = 0;
    final invalidos = <String>[];
    final alertas = <String>[];
    final mapaValores = <String, ValorParametroRds>{};

    for (final p in est.parametros) {
      final chave = p.chaveParametro;
      final atual = _valores[chave] ?? ValorParametroRds(codigo: p.codigo);
      final txt = (_controllers[chave]?.text ?? atual.valor).trim();
      final item = ValorParametroRds(
        codigo: p.codigo,
        valor: atual.naoTem ? '' : txt,
        naoTem: atual.naoTem,
        meterIdOverride: atual.meterIdOverride,
      );
      mapaValores[chave] = item;
      if (item.naoTem) {
        preenchidosOuMarcados++;
      } else if (item.valor.isNotEmpty) {
        if (normalizarValorMedida(item.valor) == null) {
          invalidos.add(p.nome);
        } else {
          preenchidosOuMarcados++;
          final aviso = avaliarSanidadeMedidaRds(p, item.valor);
          if (aviso != null) {
            alertas.add('${p.codigo}: ${aviso.mensagem}');
          }
        }
      }
    }

    if (invalidos.isNotEmpty) {
      _msg('Valor inválido em ${invalidos.first}');
      return (registro: null, alertasSanidade: const []);
    }
    if (preenchidosOuMarcados == 0) {
      _msg('Preencha ao menos 1 medida');
      return (registro: null, alertasSanidade: const []);
    }

    final registro = mesclarEdicaoLancamentoRds(
      anterior: _lancamentoEditando,
      id: _editandoId ?? 'RDS_${DateTime.now().millisecondsSinceEpoch}',
      estacao: est,
      dataHoraIso: _dataHora.toIso8601String(),
      novosValores: mapaValores,
      observacao: _obsCtrl.text.trim(),
    );

    return (registro: registro, alertasSanidade: alertas);
  }

  Future<bool> _confirmarAlertasSanidade(List<String> alertas) async {
    if (alertas.isEmpty) return true;
    final c = FieldOpsColors.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: c.warning),
        ),
        title: Text('Confirmar leituras?', style: TextStyle(fontWeight: FontWeight.w800, color: c.textPrimary)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final a in alertas.take(4))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('• $a', style: TextStyle(fontSize: 12.5, color: c.warning, fontWeight: FontWeight.w600)),
              ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Revisar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: c.warning, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  void _atualizarUi(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.subAba == 2) {
      return const HistoricoDispositivoView(modulo: 'medidas_rds');
    }
    if (widget.subAba == 1) {
      return RdsLancamentosList(
        carregandoLista: _carregandoLista,
        enviandoTodos: _enviandoTodos,
        enviandoId: _enviandoId,
        lancamentos: _lancamentos,
        catalogoCompleto: _catalogoCompleto,
        onRefresh: () => _carregarLista(),
        onEnviarTodos: _enviarTodos,
        onEnviarUm: _enviarUm,
        onEditar: _editarLancamento,
        onExcluir: _excluirLancamento,
        onCancelar: _cancelarNoIfs,
        onIrParaColetar: () => widget.onTrocarSubAba(0),
      );
    }
    return _buildColetar();
  }

}
