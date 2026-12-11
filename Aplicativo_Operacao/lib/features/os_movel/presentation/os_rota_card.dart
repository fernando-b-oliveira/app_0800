import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/focus/modo_foco_controller.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/network/ifs_error.dart';
import '../../../core/storage/cofre_dispositivo_service.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/sync/sync_job.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/field_components.dart';
import '../../lacres/data/trocas_lacre_store.dart';
import '../../lacres/domain/lacre_regras.dart';
import '../../lacres/presentation/lacre_gate.dart';
import '../../lacres/presentation/troca_lacre_sheet.dart';
import '../../medidas_rds/data/medidas_rds_service.dart';
import '../../medidas_rds/domain/estacoes_primordiais.dart';
import '../../medidas_rds/presentation/widgets/station_measurement_form.dart';
import '../data/os_movel_service.dart';
import '../domain/classificar_servico_os.dart';
import '../domain/formatar_falha_campo.dart';
import 'bloco_falha_tarefa_painel.dart';
import 'os_rota_estacao_screen.dart';
import 'widgets/os_movel_dialogs.dart';
import 'widgets/os_pdf_anexo_dialog.dart';
import 'widgets/rota_servico_controles.dart';
part 'widgets/os_rota_card_cancel_part.dart';
part 'widgets/os_rota_card_operacoes_part.dart';
part 'widgets/os_rota_card_estacoes_part.dart';


/// Card completo para OS de Rota (`RounddefId != null` ou 2+ tarefas com `ActualObjectId`).
/// Permite ordem livre das estações, ponto em tempo real por tarefa (`WorkflowConfigId = 2`),
/// trava até `WORKSTARTED`, medidas RDS na ordem física real com `SIOP` acima e
/// `Corretor de Vazão (CV)` em aba separada, além de falha p/ painel + foto em `JtTask`.
class OsRotaCard extends StatefulWidget {
  final OrdemMovelItem item;
  final int index;
  final int total;
  final bool aberta;
  final Map<String, dynamic> rascunho;
  final TecnicoMovel tecnico;
  final OsMovelService service;
  final SyncEngine? syncEngine;
  final VoidCallback onToggle;
  final ValueChanged<bool> onMover;
  final VoidCallback onChanged;
  final ValueChanged<String> onMsg;
  final Future<void> Function() onRecarregarLista;
  final Future<void> Function()? onCancelada;
  final Future<void> Function()? onSalvarAgora;

  const OsRotaCard({
    super.key,
    required this.item,
    required this.index,
    required this.total,
    required this.aberta,
    required this.rascunho,
    required this.tecnico,
    required this.service,
    this.syncEngine,
    required this.onToggle,
    required this.onMover,
    required this.onChanged,
    required this.onMsg,
    required this.onRecarregarLista,
    this.onCancelada,
    this.onSalvarAgora,
  });

  @override
  State<OsRotaCard> createState() => _OsRotaCardState();
}

class _OsRotaCardState extends State<OsRotaCard> {
  final MedidasRdsService _rdsService = MedidasRdsService();
  final CofreDispositivoService _cofre = CofreDispositivoService();

  String _filtroLista = 'todas'; // 'todas' | 'pendentes' | 'em_andamento'
  int _tarefaExpandida = 0;
  int? _ocupadoTaskSeq;
  bool _carregandoEstacao = false;
  bool _concluindoOs = false;
  bool _ocupadoRetorno = false;

  final Map<String, EstacaoPrimordial> _cacheEstacoes = {};
  final Map<int, String> _filtroTpPorTask = {};
  final Map<int, bool> _cvAbertoPorTask = {};
  final Map<int, bool> _iniciarRetornoPorTask = {};
  final Map<int, List<EtapaTarefaMovel>> _etapasPorTask = {};
  final Map<int, Map<String, TextEditingController>> _controllersPorTask = {};

  void _atualizarUi(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  @override
  void initState() {
    super.initState();
    _inicializarMapsRascunho();
  }

  @override
  void didUpdateWidget(covariant OsRotaCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _inicializarMapsRascunho();
  }

  @override
  void dispose() {
    for (final mapa in _controllersPorTask.values) {
      for (final ctrl in mapa.values) {
        ctrl.dispose();
      }
    }
    _controllersPorTask.clear();
    super.dispose();
  }

  void _inicializarMapsRascunho() {
    widget.rascunho.putIfAbsent('rotaEstados', () => <String, String>{});
    widget.rascunho.putIfAbsent('rotaEstadosAntesPausa', () => <String, String>{});
    widget.rascunho.putIfAbsent('rdsValoresPorTask', () => <String, Map<String, dynamic>>{});
    widget.rascunho.putIfAbsent('falhasTarefas', () => <String, List<String>>{});
    widget.rascunho.putIfAbsent('fotosTarefas', () => <String, List<FotoMovelAnexada>>{});
    widget.rascunho.putIfAbsent('tipoServicoOverride', () => '');
    widget.rascunho.putIfAbsent('retornoBase', () => <String, dynamic>{});
  }

  Map<String, String> get _estadosLocais =>
      (widget.rascunho['rotaEstados'] as Map<String, String>);

  Map<String, String> get _estadosAntesPausa =>
      (widget.rascunho['rotaEstadosAntesPausa'] as Map<String, String>);

  Map<String, Map<String, dynamic>> get _valoresPorTask =>
      (widget.rascunho['rdsValoresPorTask'] as Map<String, Map<String, dynamic>>);

  Map<String, List<String>> get _falhasPorTask =>
      (widget.rascunho['falhasTarefas'] as Map<String, List<String>>);

  Map<String, List<FotoMovelAnexada>> get _fotosPorTask =>
      (widget.rascunho['fotosTarefas'] as Map<String, List<FotoMovelAnexada>>);

  String get _tipoOverrideId => (widget.rascunho['tipoServicoOverride'] ?? '').toString().trim();

  Map<String, dynamic> get _retornoBase {
    final raw = widget.rascunho['retornoBase'];
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      final m = Map<String, dynamic>.from(raw);
      widget.rascunho['retornoBase'] = m;
      return m;
    }
    final novo = <String, dynamic>{};
    widget.rascunho['retornoBase'] = novo;
    return novo;
  }

  TipoServicoOs _tipoAutomaticoDaOs({ExecucaoTarefaMovel? exec, EstacaoPrimordial? est}) {
    final execRef = exec ?? (widget.item.atribuicoes.isNotEmpty ? widget.item.atribuicoes.first : null);
    final wt = (execRef?.workTypeId ?? '').trim().isNotEmpty ? execRef!.workTypeId : widget.item.workTypeId;
    final obj = (execRef?.actualObjectId ?? '').trim().isNotEmpty ? execRef!.actualObjectId : widget.item.mchCode;
    return classificarServicoOs(
      rounddefId: widget.item.rounddefId,
      titulo: widget.item.titulo,
      workTypeId: wt,
      mchCode: obj,
      taskDescription: execRef?.description ?? '',
      parametrosReais: est?.parametros ?? const [],
    );
  }

  ({TipoServicoOs efetivo, TipoServicoOs automatico, bool manual}) _resolverTipoServico({
    ExecucaoTarefaMovel? exec,
    EstacaoPrimordial? est,
  }) {
    final auto = _tipoAutomaticoDaOs(exec: exec, est: est);
    final ov = tipoServicoOsPorId(_tipoOverrideId);
    if (ov != null) {
      return (efetivo: ov, automatico: auto, manual: true);
    }
    return (efetivo: auto, automatico: auto, manual: false);
  }

  void _alterarTipoServicoOverride(String novoId) {
    setState(() {
      widget.rascunho['tipoServicoOverride'] = novoId.trim();
      _filtroTpPorTask.clear();
    });
    widget.onChanged();
  }

  String _estadoAtualExec(ExecucaoTarefaMovel exec) {
    final local = (_estadosLocais['${exec.taskSeq}'] ?? '').trim().toUpperCase();
    return local.isNotEmpty ? local : exec.objstate.trim().toUpperCase();
  }

  void _marcarOsPaiConcluidaSeTodasFinais() {
    if (widget.item.atribuicoes.isNotEmpty &&
        widget.item.atribuicoes.every(
          (a) => kEstadosFinaisExec.contains(_estadoAtualExec(a)),
        )) {
      widget.item.woObjstate = 'WORKDONE';
      widget.item.objstate = 'COMPLETED';
    }
  }

  List<String> _falhasDaTarefa(ExecucaoTarefaMovel exec) {
    final saved = _falhasPorTask['${exec.taskSeq}'];
    if (saved != null) return saved;
    return extrairLinhasFalhaNotaInspecao(exec.inspectionNote);
  }

  List<FotoMovelAnexada> _fotosDaTarefa(int taskSeq) =>
      _fotosPorTask['$taskSeq'] ?? const <FotoMovelAnexada>[];

  Map<String, ValorParametroRds> _lerValoresTask(int taskSeq, EstacaoPrimordial est) {
    final raw = _valoresPorTask['$taskSeq'] ?? const <String, dynamic>{};
    final out = <String, ValorParametroRds>{};
    for (final p in est.parametros) {
      final chave = p.chaveParametro;
      final temDup = est.parametros.where((x) => x.codigo.toUpperCase() == p.codigo.toUpperCase()).length > 1;
      final j = raw[chave] ?? raw[chave.toUpperCase()] ?? (!temDup ? (raw[p.codigo] ?? raw[p.codigo.toUpperCase()]) : null);
      if (j is Map) {
        final v = ValorParametroRds.fromJson(Map<String, dynamic>.from(j));
        out[chave] = ValorParametroRds(codigo: p.codigo, valor: v.valor, naoTem: v.naoTem);
      } else {
        out[chave] = ValorParametroRds(codigo: p.codigo);
      }
    }
    return out;
  }

  void _salvarValorParam(int taskSeq, ParametroRds p, String valor, bool naoTem) {
    final k = '$taskSeq';
    final mapa = _valoresPorTask.putIfAbsent(k, () => <String, dynamic>{});
    mapa[p.chaveParametro] = ValorParametroRds(
      codigo: p.codigo,
      valor: naoTem ? '' : valor,
      naoTem: naoTem,
    ).toJson();
    widget.onChanged();
  }

  TextEditingController _controllerPara(int taskSeq, ParametroRds p, String valorInicial) {
    final mapa = _controllersPorTask.putIfAbsent(taskSeq, () => <String, TextEditingController>{});
    final ctrl = mapa.putIfAbsent(p.chaveParametro, () => TextEditingController(text: valorInicial));
    if (ctrl.text.isEmpty && valorInicial.isNotEmpty) {
      ctrl.text = valorInicial;
    }
    return ctrl;
  }

  void _sincronizarControllersComRascunho(int taskSeq) {
    final mapa = _controllersPorTask[taskSeq];
    if (mapa == null || mapa.isEmpty) return;
    final raw = _valoresPorTask['$taskSeq'];
    if (raw == null) return;
    for (final e in mapa.entries) {
      final entryRaw = raw[e.key];
      if (entryRaw is Map) {
        final v = ValorParametroRds.fromJson(Map<String, dynamic>.from(entryRaw));
        final novoTexto = v.naoTem ? '' : v.valor;
        if (e.value.text != novoTexto) {
          e.value.text = novoTexto;
        }
      }
    }
  }

  EstacaoPrimordial _resolverEstacaoTarefa(ExecucaoTarefaMovel exec, {TipoServicoOs? tipoServico}) {
    final siteUp = exec.site.trim().isNotEmpty ? exec.site.trim().toUpperCase() : widget.item.site.trim().toUpperCase();
    final tagUp = exec.actualObjectId.trim().toUpperCase();
    final key = '$siteUp::$tagUp';
    final tipo = tipoServico ?? _resolverTipoServico(exec: exec).efetivo;
    final permiteFallback = perfilServicoOs(tipo).permiteFallbackRdsPadrao;

    final emCache = _cacheEstacoes[key];
    if (emCache != null) {
      return sanitizarParametrosEstacaoDinamica(emCache, removerFallbackRds: !permiteFallback);
    }

    final catTotal = mesclarCatalogoEstacoes(kTodasEstacoesRdsBase, _cofre.rdsCatalogoIfs);
    final resolvida = resolverEstacaoRds(
      tagUp,
      catalogoExtras: catTotal,
      site: siteUp,
      nomeFallback: exec.actualObjectDescription.isNotEmpty ? exec.actualObjectDescription : exec.description,
      tagFallback: tagUp,
      permitirFallbackRdsPadrao: permiteFallback,
    );
    return sanitizarParametrosEstacaoDinamica(resolvida, removerFallbackRds: !permiteFallback);
  }

  Future<void> _carregarDetalhesEstacao(ExecucaoTarefaMovel exec) async {
    unawaited(_carregarEtapasTask(exec.taskSeq));
    final tagUp = exec.actualObjectId.trim().toUpperCase();
    if (tagUp.isEmpty) return;

    final siteUp = exec.site.trim().isNotEmpty ? exec.site.trim().toUpperCase() : widget.item.site.trim().toUpperCase();
    final key = '$siteUp::$tagUp';
    final tipo = _resolverTipoServico(exec: exec).efetivo;
    final permiteFallback = perfilServicoOs(tipo).permiteFallbackRdsPadrao;
    final baseEst = _resolverEstacaoTarefa(exec, tipoServico: tipo);
    _cacheEstacoes.putIfAbsent(key, () => baseEst);

    if (mounted) setState(() => _carregandoEstacao = true);
    try {
      final viva = await _rdsService.carregarEstacaoComParametrosVivos(baseEst);
      final limpa = sanitizarParametrosEstacaoDinamica(viva, removerFallbackRds: !permiteFallback);
      if (!mounted) return;
      setState(() {
        _cacheEstacoes[key] = limpa;
        _carregandoEstacao = false;
      });
    } catch (e) {
      AppLogger.i.warn(
        'OsRotaCard',
        'Parâmetros vivos indisponíveis offline/erro para $tagUp',
        erro: e,
      );
      if (mounted) setState(() => _carregandoEstacao = false);
    }
  }

  Future<void> _carregarEtapasTask(int taskSeq) async {
    if (_etapasPorTask.containsKey(taskSeq)) return;
    final etapas = await widget.service.listarEtapasDaTarefa(taskSeq);
    if (!mounted) return;
    setState(() => _etapasPorTask[taskSeq] = etapas);
  }

  String _estadoOtimistaRotaOffline(String acao, {String? estadoAntesPausa}) {
    switch (acao) {
      case 'em_rota':
        return 'ONROUTE';
      case 'cheguei':
        return 'WAITINGATLOCATION';
      case 'iniciar':
      case 'iniciar_direto':
        return 'WORKSTARTED';
      case 'retomar':
        return (estadoAntesPausa ?? '').trim().toUpperCase() == 'ONROUTE'
            ? 'ONROUTE'
            : 'WORKSTARTED';
      case 'pausar':
        return 'ONHOLD';
      default:
        return 'WORKSTARTED';
    }
  }

  void _sincronizarModoFocoRota(ExecucaoTarefaMovel exec, String estadoOuAcao) {
    final foco = ModoFocoController.instance;
    if (estadoOuAcao == 'pausar' || estadoOuAcao == 'ONHOLD' || estadoOuAcao == 'ONROUTE') {
      unawaited(foco.encerrarFoco(woNo: widget.item.woNo, taskSeq: exec.taskSeq));
      return;
    }
    final iniciou = {'iniciar', 'iniciar_direto', 'WORKSTARTED'}.contains(estadoOuAcao);
    if (!iniciou || !foco.modoFocoAtivo) return;
    final tag = exec.actualObjectId.trim().isNotEmpty ? exec.actualObjectId.trim() : exec.description;
    unawaited(
      foco.ativarFoco(
        tarefa: TarefaFocoAtiva(
          woNo: widget.item.woNo,
          taskSeq: exec.taskSeq,
          execSeq: exec.executionInstanceSeq,
          titulo: tag,
          subtitulo: 'Rota · Tar. ${exec.taskSeq}',
          ehRota: true,
          iniciadaEm: DateTime.now(),
        ),
        onReabrirTelaCheia: () {
          if (mounted) unawaited(_abrirTelaEstacao(exec));
        },
        onSalvarSegundoPlano: () async {
          widget.onChanged();
        },
        telaCheiaInicialmenteAberta: foco.telaCheiaAberta,
      ),
    );
    if (!foco.telaCheiaAberta && mounted) {
      unawaited(_abrirTelaEstacao(exec));
    }
  }

  ({List<ParametroRds> ativos, bool preservarOrdem}) _aplicarOrdemRdsRota(
    EstacaoPrimordial est,
    List<ParametroRds> filtrados,
  ) {
    final cfg = _cofre.obterRdsConfigEstacao(est.chaveUnica);
    final pers = aplicarPersonalizacaoParametrosRds(filtrados, cfg, estacaoId: est.id);
    return (ativos: pers.ativos, preservarOrdem: cfg != null && cfg.ordemChaves.isNotEmpty);
  }

  Future<void> _abrirTelaEstacao(ExecucaoTarefaMovel exec) async {
    final est = _resolverEstacaoTarefa(exec);
    final resTipo = _resolverTipoServico(exec: exec, est: est);
    final temEstacao = est.parametros.isNotEmpty;
    final valores = _lerValoresTask(exec.taskSeq, est);
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => OsRotaEstacaoScreen(
          item: widget.item,
          exec: exec,
          estadoInicial: _estadoAtualExec(exec),
          estadoAntesPausa: _prePausaEfetivo(exec),
          tipoEfetivo: resTipo.efetivo,
          tipoAutomatico: resTipo.automatico,
          alteradoManual: resTipo.manual,
          estacao: temEstacao ? est : null,
          parametrosBuilder: (tipoEsc) {
            final perfEsc = perfilServicoOs(tipoEsc);
            final estEsc = _resolverEstacaoTarefa(exec, tipoServico: tipoEsc);
            final filtrados = filtrarParametrosPorFamiliaRota(estEsc.parametros, perfEsc.id);
            return _aplicarOrdemRdsRota(estEsc, filtrados).ativos;
          },
          valores: valores,
          falhas: _falhasDaTarefa(exec),
          fotos: _fotosDaTarefa(exec.taskSeq),
          retornoBase: _retornoBase,
          service: widget.service,
          tecnicoNome: widget.tecnico.resourceId,
          syncEngine: widget.syncEngine,
          onExecutarPonto: (acao) async {
            await _baterPonto(exec, acao);
            return _estadoAtualExec(exec);
          },
          onConcluirTarefa: (_, iniciarRetorno) {
            final tipoVig = _resolverTipoServico(exec: exec, est: est).efetivo;
            final perfVig = perfilServicoOs(tipoVig);
            final estVig = temEstacao ? _resolverEstacaoTarefa(exec, tipoServico: tipoVig) : null;
            final paramsVig = estVig != null
                ? _aplicarOrdemRdsRota(
                    estVig,
                    filtrarParametrosPorFamiliaRota(
                      estVig.parametros,
                      perfVig.id,
                      filtroTestPointOverride: _filtroTpPorTask[exec.taskSeq],
                    ),
                  ).ativos
                : const <ParametroRds>[];
            return _enviarEConcluirEstacao(
              exec,
              estVig,
              paramsVig,
              iniciarRetornoBase: iniciarRetorno,
              jaValidouLacre: true,
            );
          },
          onMarcarIncompleta: () => _marcarIncompleta(exec),
          onCancelarTarefa: () => _cancelarTarefa(exec),
          onSalvarAntesDeModal: () async => widget.onSalvarAgora?.call(),
          onRetornoBase: (iniciar) => _baterRetornoBase(exec, iniciar: iniciar),
          onAlterarTipoServico: _alterarTipoServicoOverride,
          onAlterarValor: (p, v, naoTem) => setState(() => _salvarValorParam(exec.taskSeq, p, v, naoTem)),
          onFalhasAlteradas: (lista) {
            setState(() => _falhasPorTask['${exec.taskSeq}'] = List<String>.from(lista));
            widget.onChanged();
          },
          onFotoAnexada: (foto) {
            setState(() => _fotosPorTask.putIfAbsent('${exec.taskSeq}', () => []).add(foto));
            widget.onChanged();
          },
          onMsg: widget.onMsg,
        ),
      ),
    );
    _sincronizarControllersComRascunho(exec.taskSeq);
    unawaited(widget.onSalvarAgora?.call());
    if (mounted) setState(() {});
  }


  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final ordemSalva = _cofre.obterOrdemTarefasRota(widget.item.woNo);
    final atribuicoesOrdenadas = ordenarAtribuicoesRotaLivre(widget.item.atribuicoes, ordemSalva);

    final totalTar = atribuicoesOrdenadas.length;
    final concluidasTar = atribuicoesOrdenadas.where((a) {
      final st = _estadoAtualExec(a);
      return kEstadosFinaisExec.contains(st);
    }).length;
    final emAtendTar = atribuicoesOrdenadas.where((a) {
      final st = _estadoAtualExec(a);
      return {'ONROUTE', 'WAITINGATLOCATION', 'WORKSTARTED', 'ONHOLD'}.contains(st);
    }).length;
    final maxHorasAberto = atribuicoesOrdenadas.fold<double>(0, (mx, a) {
      final h = calcularHorasEmAtendimento(a.workStartIso, _estadoAtualExec(a));
      return h > mx ? h : mx;
    });

    final listaFiltrada = atribuicoesOrdenadas.where((a) {
      final st = _estadoAtualExec(a);
      if (_filtroLista == 'pendentes') return !kEstadosFinaisExec.contains(st);
      if (_filtroLista == 'em_andamento') {
        return {'ONROUTE', 'WAITINGATLOCATION', 'WORKSTARTED', 'ONHOLD'}.contains(st);
      }
      return true;
    }).toList();

    final osAtiva = !kEstadosOsConcluidos.contains(widget.item.woObjstate.toUpperCase());
    final rdLabel = widget.item.rounddefId.isNotEmpty ? widget.item.rounddefId : 'ROTA';
    final resTipoCard = _resolverTipoServico();
    final perfilCard = perfilServicoOs(resTipoCard.efetivo);
    final refRetorno = _referenciaExecParaRetorno(atribuicoesOrdenadas);
    final exibirRetornoBase =
        refRetorno != null && (concluidasTar > 0 || _retornoBase['ativo'] == true);

    return Card(
      margin: const EdgeInsets.only(bottom: 11),
      color: c.surface,
      elevation: widget.aberta ? 4 : 1,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: widget.aberta ? const Color(0xFF0EA5E9) : c.border,
          width: widget.aberta ? 1.4 : 1,
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: concluidasTar == totalTar && totalTar > 0 ? c.success : const Color(0xFF0EA5E9),
              width: 4.5,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                onTap: widget.onToggle,
                borderRadius: BorderRadius.circular(10),
                child: Row(
                  children: [
                    Column(
                      children: [
                        InkWell(
                          onTap: widget.index == 0 ? null : () => widget.onMover(true),
                          child: Icon(Icons.keyboard_arrow_up_rounded, size: 20, color: widget.index == 0 ? c.borderSubtle : c.textSecondary),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(color: c.chipBg, borderRadius: BorderRadius.circular(6)),
                          child: Text('${widget.index + 1}º', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: c.textSecondary)),
                        ),
                        InkWell(
                          onTap: widget.index == widget.total - 1 ? null : () => widget.onMover(false),
                          child: Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: widget.index == widget.total - 1 ? c.borderSubtle : c.textSecondary),
                        ),
                      ],
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'OS #${widget.item.woNo}',
                                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: c.textPrimary),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0EA5E9).withOpacity(0.18),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: const Color(0xFF0EA5E9).withOpacity(0.65)),
                                ),
                                child: Text(
                                  'ROTA · $rdLabel',
                                  style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Color(0xFF38BDF8)),
                                ),
                              ),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: (concluidasTar == totalTar ? c.success : c.accent).withOpacity(0.18),
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(color: (concluidasTar == totalTar ? c.success : c.accent).withOpacity(0.8)),
                                ),
                                child: Text(
                                  '$concluidasTar/$totalTar',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w900,
                                    color: c.isDark ? Colors.white : (concluidasTar == totalTar ? c.success : c.accent),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            widget.item.titulo,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, color: c.textSecondary, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 5),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              minHeight: 5,
                              value: totalTar == 0 ? 0 : concluidasTar / totalTar,
                              backgroundColor: c.borderSubtle,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                concluidasTar == totalTar ? c.success : const Color(0xFF0EA5E9),
                              ),
                            ),
                          ),
                          if (maxHorasAberto > 12) ...[
                            const SizedBox(height: 5),
                            Text(
                              '⏰ Atenção: tarefa aberta há ${maxHorasAberto.toStringAsFixed(0)}h nesta rota',
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: c.danger),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(widget.aberta ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: c.accentSoft),
                  ],
                ),
              ),
              if (widget.aberta) ...[
                const Divider(height: 18),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _chipFiltro('todas', 'Todas ($totalTar)', c),
                          _chipFiltro('pendentes', 'Pendentes (${totalTar - concluidasTar})', c),
                          _chipFiltro('em_andamento', 'Em andamento ($emAtendTar)', c),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    SeletorTipoServicoDiscreto(
                      tipoEfetivo: resTipoCard.efetivo,
                      tipoAutomatico: resTipoCard.automatico,
                      alteradoManual: resTipoCard.manual,
                      onSelecionarOverride: _alterarTipoServicoOverride,
                    ),
                  ],
                ),
                if (osAtiva) ...[
                  const SizedBox(height: 8),
                  _acoesTopoExpandido(c),
                ],
                const SizedBox(height: 10),
                for (var i = 0; i < listaFiltrada.length; i++)
                  _buildEstacaoTile(
                    exec: listaFiltrada[i],
                    idx: i,
                    totalVisivel: listaFiltrada.length,
                    atribuicoesCompletas: atribuicoesOrdenadas,
                    familia: perfilCard.id,
                    c: c,
                  ),
                if (exibirRetornoBase)
                  BarraRetornoBaseOpcional(
                    retornoBase: _retornoBase,
                    ocupado: _ocupadoRetorno,
                    onIniciarRetorno: () => _baterRetornoBase(refRetorno, iniciar: true),
                    onPararRetorno: () => _baterRetornoBase(refRetorno, iniciar: false),
                  ),
                if (osAtiva && totalTar > 0 && concluidasTar == totalTar) ...[
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.success,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _concluindoOs ? null : _concluirOsPaiParaWorkdone,
                    icon: _concluindoOs
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.fact_check_rounded),
                    label: const Text(
                      'Marcar OS de Rota como Serviço Concluído (WORKDONE)',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

}
