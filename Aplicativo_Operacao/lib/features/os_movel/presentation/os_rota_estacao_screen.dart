import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/focus/modo_foco_controller.dart';
import '../../../core/focus/modo_foco_overlay.dart';
import '../../../core/storage/cofre_dispositivo_service.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/field_components.dart';
import '../../lacres/data/trocas_lacre_store.dart';
import '../../lacres/domain/lacre_regras.dart';
import '../../lacres/presentation/lacre_gate.dart';
import '../../lacres/presentation/troca_lacre_sheet.dart';
import '../../medidas_rds/domain/estacoes_primordiais.dart';
import '../../medidas_rds/presentation/widgets/station_measurement_form.dart';
import '../data/os_movel_service.dart';
import '../domain/classificar_servico_os.dart';
import '../domain/formatar_falha_campo.dart';
import 'bloco_falha_tarefa_painel.dart';
import 'widgets/rota_servico_controles.dart';

/// Tela focada de 1 ponto/estação da rota por vez, desenhada para uso em campo sob sol forte.
class OsRotaEstacaoScreen extends StatefulWidget {
  final OrdemMovelItem item;
  final ExecucaoTarefaMovel exec;
  final String estadoInicial;
  final String estadoAntesPausa;
  final TipoServicoOs tipoEfetivo;
  final TipoServicoOs tipoAutomatico;
  final bool alteradoManual;
  final EstacaoPrimordial? estacao;
  final List<ParametroRds> Function(TipoServicoOs tipo) parametrosBuilder;
  final Map<String, ValorParametroRds> valores;
  final List<String> falhas;
  final List<FotoMovelAnexada> fotos;
  final Map<String, dynamic> retornoBase;
  final OsMovelService service;
  final String tecnicoNome;
  final SyncEngine? syncEngine;
  final Future<String> Function(String acao) onExecutarPonto;
  final Future<bool> Function(String? notaInspecao, bool iniciarRetornoBase) onConcluirTarefa;
  final Future<bool> Function() onMarcarIncompleta;
  final Future<bool> Function()? onCancelarTarefa;
  final Future<void> Function()? onSalvarAntesDeModal;
  final Future<Map<String, dynamic>> Function(bool iniciar) onRetornoBase;
  final ValueChanged<String> onAlterarTipoServico;
  final void Function(ParametroRds p, String valor, bool confirmado) onAlterarValor;
  final ValueChanged<List<String>> onFalhasAlteradas;
  final ValueChanged<FotoMovelAnexada> onFotoAnexada;
  final ValueChanged<String> onMsg;

  const OsRotaEstacaoScreen({
    super.key,
    required this.item,
    required this.exec,
    required this.estadoInicial,
    this.estadoAntesPausa = '',
    required this.tipoEfetivo,
    required this.tipoAutomatico,
    required this.alteradoManual,
    required this.estacao,
    required this.parametrosBuilder,
    required this.valores,
    required this.falhas,
    required this.fotos,
    required this.retornoBase,
    required this.service,
    required this.tecnicoNome,
    this.syncEngine,
    required this.onExecutarPonto,
    required this.onConcluirTarefa,
    required this.onMarcarIncompleta,
    this.onCancelarTarefa,
    this.onSalvarAntesDeModal,
    required this.onRetornoBase,
    required this.onAlterarTipoServico,
    required this.onAlterarValor,
    required this.onFalhasAlteradas,
    required this.onFotoAnexada,
    required this.onMsg,
  });

  @override
  State<OsRotaEstacaoScreen> createState() => _OsRotaEstacaoScreenState();
}

class _OsRotaEstacaoScreenState extends State<OsRotaEstacaoScreen> {
  late String _estado = widget.estadoInicial;
  late String _estadoAntesPausa = widget.estadoAntesPausa.trim().toUpperCase();
  late TipoServicoOs _tipoEfetivo = widget.tipoEfetivo;
  late bool _alteradoManual = widget.alteradoManual;
  late List<String> _falhas = List<String>.from(widget.falhas);
  late final List<FotoMovelAnexada> _fotos = List<FotoMovelAnexada>.from(widget.fotos);
  late final Map<String, ValorParametroRds> _valores = Map<String, ValorParametroRds>.from(widget.valores);
  late Map<String, dynamic> _retornoBase = Map<String, dynamic>.from(widget.retornoBase);
  final Map<String, TextEditingController> _ctrls = {};
  bool _ocupado = false;
  bool _cvAberto = false;
  bool _iniciarRetornoAoConcluir = false;

  @override
  void initState() {
    super.initState();
    ModoFocoController.instance.marcarTelaCheiaAberta(
      true,
      woNo: widget.item.woNo,
      taskSeq: widget.exec.taskSeq,
    );
  }

  @override
  void dispose() {
    ModoFocoController.instance.marcarTelaCheiaAberta(
      false,
      woNo: widget.item.woNo,
      taskSeq: widget.exec.taskSeq,
    );
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _ctrlParam(ParametroRds p, String valorInicial) {
    return _ctrls.putIfAbsent(p.chaveParametro, () => TextEditingController(text: valorInicial));
  }

  Future<void> _acionarPonto(String acao) async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      if (acao == 'pausar') {
        _estadoAntesPausa = _estado.trim().toUpperCase();
      } else if (acao == 'retomar' || acao == 'iniciar' || acao == 'iniciar_direto') {
        _estadoAntesPausa = '';
      }
      await HapticFeedback.mediumImpact();
      final novo = await widget.onExecutarPonto(acao);
      if (mounted) setState(() => _estado = novo);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _acionarRetorno(bool iniciar) async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      await HapticFeedback.mediumImpact();
      final novoRet = await widget.onRetornoBase(iniciar);
      if (mounted) setState(() => _retornoBase = novoRet);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _concluir() async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      await widget.onSalvarAntesDeModal?.call();
      if (!mounted) return;
      if (!await LacreGate().liberarConclusao(context, _ctxLacre, descricao: '${widget.exec.description} ${widget.exec.actualObjectDescription}')) return;
      if (!mounted) return;
      // Lacre também na nota da tarefa: falhas primeiro, lacre por último (v3.8.4).
      final linhasLacre = await TrocasLacreStore().linhasNotaDaTarefa(widget.item.woNo, widget.exec.taskSeq);
      final notaFalhas = _falhas.isNotEmpty ? formatarNotaInspecaoPainel(_falhas, notaExistente: widget.exec.inspectionNote) : null;
      final nota = linhasLacre.isEmpty ? notaFalhas : mesclarLinhasLacreNaNota(notaFalhas ?? widget.exec.inspectionNote, linhasLacre);
      final concluiu = await widget.onConcluirTarefa(nota, _iniciarRetornoAoConcluir);
      if (concluiu && mounted) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  ContextoLacre get _ctxLacre => ContextoLacre(
        woNo: widget.item.woNo,
        taskSeq: widget.exec.taskSeq,
        contract: widget.exec.site.trim().isNotEmpty ? widget.exec.site.trim() : 'CGR',
        objetoTarefa: widget.exec.actualObjectId.trim(),
        usuario: widget.tecnicoNome,
        syncEngine: widget.syncEngine,
      );

  ({String texto, Color cor}) _rotuloEstado(FieldOpsColors c) {
    switch (_estado.toUpperCase()) {
      case 'WORKSTARTED':
        return (texto: 'EM EXECUÇÃO', cor: c.success);
      case 'WAITINGATLOCATION':
        return (texto: 'AGUARDANDO NO LOCAL', cor: c.accent);
      case 'ONROUTE':
        return (texto: 'EM ROTA', cor: const Color(0xFF0EA5E9));
      case 'ONHOLD':
      case 'PENDING':
        return (texto: 'PAUSADO', cor: c.warning);
      case 'COMPLETED':
        return (texto: 'CONCLUÍDA', cor: c.success);
      case 'INCOMPLETED':
        return (texto: 'INCOMPLETA', cor: c.danger);
      default:
        return (texto: 'ATRIBUÍDA', cor: c.textMuted);
    }
  }

  ({String acao, String label, IconData icon, Color cor})? _proximaAcaoPonto(FieldOpsColors c) {
    final st = _estado.toUpperCase();
    if (kEstadosFinaisExec.contains(st)) return null;
    if (st == 'ONHOLD' || st == 'PENDING') {
      final ehViagem = _estadoAntesPausa == 'ONROUTE' ||
          (_estadoAntesPausa.isEmpty && (widget.exec.workStartIso ?? '').trim().isEmpty);
      if (ehViagem) {
        return (
          acao: 'retomar',
          label: 'Retomar Viagem',
          icon: Icons.directions_car_filled_rounded,
          cor: const Color(0xFF0EA5E9),
        );
      }
      return (acao: 'retomar', label: 'Retomar Serviço', icon: Icons.play_arrow_rounded, cor: c.success);
    }
    if (st == 'ASSIGNED' || st == 'ACCEPTED') {
      return (acao: 'em_rota', label: 'Sair / Em Rota', icon: Icons.directions_car_filled_rounded, cor: const Color(0xFF0EA5E9));
    }
    if (st == 'ONROUTE') {
      return (acao: 'cheguei', label: 'Aguardando no Local', icon: Icons.place_rounded, cor: c.accent);
    }
    if (st == 'WAITINGATLOCATION') {
      return (acao: 'iniciar', label: 'Iniciar Serviço', icon: Icons.play_circle_fill_rounded, cor: c.success);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final perfil = perfilServicoOs(_tipoEfetivo);
    final paramsAtuais = widget.parametrosBuilder(_tipoEfetivo);
    final desbloqueado = permitirPreenchimentoEstacaoRota(_estado);
    final finalizada = kEstadosFinaisExec.contains(_estado.toUpperCase());
    final horas = calcularHorasEmAtendimento(widget.exec.workStartIso, _estado);
    final rot = _rotuloEstado(c);
    final prox = _proximaAcaoPonto(c);
    final tituloEstacao = widget.exec.actualObjectId.trim().isNotEmpty
        ? widget.exec.actualObjectId.trim()
        : '${perfil.rotuloCurto} · Tarefa ${widget.exec.taskSeq}';
    final subtitulo = widget.exec.actualObjectDescription.trim().isNotEmpty
        ? widget.exec.actualObjectDescription.trim()
        : widget.exec.description.trim();

    return AnimatedBuilder(
      animation: ModoFocoController.instance,
      builder: (context, _) {
        final foco = ModoFocoController.instance;
        if (foco.emPip && foco.tarefaAtiva != null) {
          return ModoFocoPipView(tarefa: foco.tarefaAtiva!);
        }
        return Scaffold(
          backgroundColor: c.bg,
          appBar: AppBar(
            backgroundColor: c.surface,
            foregroundColor: c.textPrimary,
            elevation: 0,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tituloEstacao,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
                ),
                Text(
                  'OS #${widget.item.woNo} · ${perfil.rotulo}',
                  style: TextStyle(fontSize: 11.5, color: c.textMuted, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            actions: [
              if (foco.focoEmExecucao &&
                  foco.tarefaAtiva?.mesmaTarefa(widget.item.woNo, widget.exec.taskSeq) == true)
                IconButton(
                  tooltip: 'Minimizar Modo Foco',
                  icon: const Icon(Icons.close_fullscreen_rounded, size: 20),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Center(
                  child: FieldStatusPill(text: rot.texto, color: rot.cor, dense: true),
                ),
              ),
            ],
          ),
          body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: SeletorTipoServicoDiscreto(
                tipoEfetivo: _tipoEfetivo,
                tipoAutomatico: widget.tipoAutomatico,
                alteradoManual: _alteradoManual,
                onSelecionarOverride: (ovId) {
                  widget.onAlterarTipoServico(ovId);
                  setState(() {
                    if (ovId.trim().isEmpty) {
                      _tipoEfetivo = widget.tipoAutomatico;
                      _alteradoManual = false;
                    } else {
                      _tipoEfetivo = tipoServicoOsPorId(ovId) ?? widget.tipoAutomatico;
                      _alteradoManual = true;
                    }
                  });
                },
              ),
            ),
            const SizedBox(height: 8),
            FieldSectionCard(
              title: subtitulo.isNotEmpty ? subtitulo : tituloEstacao,
              subtitle: widget.item.titulo,
              icon: Icons.location_on_rounded,
              accentColor: c.accent,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (horas > 12) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: c.danger.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: c.danger.withOpacity(0.7)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.warning_amber_rounded, color: c.danger, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Atendimento aberto há ${horas.toStringAsFixed(0)}h (>12h). Conclua ou pause para evitar inconsistência de ponto.',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.danger),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (prox != null) ...[
                    FieldPrimaryButton(
                      label: prox.label,
                      icon: prox.icon,
                      backgroundColor: prox.cor,
                      loading: _ocupado,
                      onPressed: () => _acionarPonto(prox.acao),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (!finalizada)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if ({'ASSIGNED', 'ACCEPTED'}.contains(_estado.toUpperCase()))
                          FieldSecondaryButton(
                            label: 'Aguardando no Local',
                            icon: Icons.place_rounded,
                            accentColor: const Color(0xFF7C3AED),
                            compact: true,
                            onPressed: _ocupado ? null : () => _acionarPonto('cheguei'),
                          ),
                        if (_estado.toUpperCase() != 'WORKSTARTED')
                          FieldSecondaryButton(
                            label: 'Iniciar Direto',
                            icon: Icons.flash_on_rounded,
                            accentColor: c.success,
                            compact: true,
                            onPressed: _ocupado ? null : () => _acionarPonto('iniciar_direto'),
                          ),
                        if (_estado.toUpperCase() == 'WORKSTARTED' || _estado.toUpperCase() == 'ONROUTE')
                          FieldSecondaryButton(
                            label: 'Pausar',
                            icon: Icons.pause_rounded,
                            accentColor: c.warning,
                            compact: true,
                            onPressed: _ocupado ? null : () => _acionarPonto('pausar'),
                          ),
                        if (desbloqueado && widget.exec.actualObjectId.trim().isNotEmpty)
                          FieldSecondaryButton(
                            label: 'Trocar lacre',
                            icon: Icons.lock_rounded,
                            accentColor: c.accent,
                            compact: true,
                            onPressed: _ocupado
                                ? null
                                : () async {
                                    await widget.onSalvarAntesDeModal?.call();
                                    if (!context.mounted) return;
                                    await abrirTrocaLacreSheet(context, _ctxLacre);
                                  },
                          ),
                        FieldSecondaryButton(
                          label: 'Incompleta',
                          icon: Icons.report_off_rounded,
                          accentColor: c.danger,
                          compact: true,
                          onPressed: _ocupado
                              ? null
                              : () async {
                                  final nav = Navigator.of(context);
                                  final ok = await widget.onMarcarIncompleta();
                                  if (ok && mounted) nav.pop(true);
                                },
                        ),
                        if (widget.onCancelarTarefa != null)
                          FieldSecondaryButton(
                            label: 'Cancelar',
                            icon: Icons.cancel_outlined,
                            accentColor: c.danger,
                            compact: true,
                            onPressed: _ocupado
                                ? null
                                : () async {
                                    final nav = Navigator.of(context);
                                    final ok = await widget.onCancelarTarefa!();
                                    if (ok && mounted) nav.pop(true);
                                  },
                          ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (!desbloqueado && !finalizada)
              FieldSectionCard(
                title: 'Preenchimento bloqueado',
                icon: Icons.lock_outline_rounded,
                accentColor: c.warning,
                child: Text(
                  perfil.mensagemTrava,
                  style: TextStyle(fontSize: 12.5, color: c.textSecondary, height: 1.35),
                ),
              )
            else if (widget.estacao != null)
              FieldSectionCard(
                title: '${perfil.prefixoObjeto} · ${perfil.rotulo}',
                subtitle: paramsAtuais.isNotEmpty
                    ? '${paramsAtuais.length} item(ns) no IFS10'
                    : 'Sem parâmetros cadastrados no IFS10',
                icon: Icons.speed_rounded,
                accentColor: Color(perfil.corHex),
                child: StationMeasurementForm(
                  parametros: paramsAtuais,
                  valores: _valores,
                  preservarOrdemRecebida: widget.estacao != null &&
                      (CofreDispositivoService().obterRdsConfigEstacao(widget.estacao!.chaveUnica)?.ordemChaves.isNotEmpty ?? false),
                  estacaoId: widget.estacao?.id,
                  controllerBuilder: _ctrlParam,
                  cvAbertoInicial: _cvAberto,
                  onCvAbertoChanged: (v) => setState(() => _cvAberto = v),
                  mensagemVazio: perfil.mensagemSemMedidas,
                  onAlterarValor: (p, val, naoTem) {
                    setState(() {
                      _valores[p.chaveParametro] = ValorParametroRds(
                        codigo: p.codigo,
                        valor: val,
                        naoTem: naoTem,
                      );
                    });
                    widget.onAlterarValor(p, val, naoTem);
                  },
                ),
              ),
            const SizedBox(height: 12),
            FieldSectionCard(
              title: 'Falha & Evidência Fotográfica',
              subtitle: 'Reporta direto na tarefa (painel de triagem + fila offline)',
              icon: Icons.report_problem_outlined,
              accentColor: c.warning,
              child: BlocoFalhaTarefaPainel(
                woNo: widget.item.woNo,
                taskSeq: widget.exec.taskSeq,
                estacaoTag: widget.exec.actualObjectId,
                habilitado: desbloqueado || finalizada,
                falhas: _falhas,
                fotos: _fotos,
                service: widget.service,
                tecnicoNome: widget.tecnicoNome,
                syncEngine: widget.syncEngine,
                onFalhasAlteradas: (lista) {
                  setState(() => _falhas = List<String>.from(lista));
                  widget.onFalhasAlteradas(lista);
                },
                onFotoAnexada: (foto) {
                  setState(() => _fotos.add(foto));
                  widget.onFotoAnexada(foto);
                },
                onMsg: widget.onMsg,
              ),
            ),
            if (finalizada || _retornoBase['ativo'] == true) ...[
              const SizedBox(height: 4),
              BarraRetornoBaseOpcional(
                retornoBase: _retornoBase,
                ocupado: _ocupado,
                onIniciarRetorno: () => _acionarRetorno(true),
                onPararRetorno: () => _acionarRetorno(false),
              ),
            ],
            const SizedBox(height: 12),
            FieldTechnicalDetailsTile(
              items: {
                'OS': '#${widget.item.woNo}',
                'Serviço': perfil.rotulo,
                'TaskSeq': '${widget.exec.taskSeq}',
                'ExecSeq': '${widget.exec.executionInstanceSeq}',
                'Objeto/TAG': widget.exec.actualObjectId,
                'Site/Org': '${widget.exec.site}/${widget.exec.orgCode}',
                if (widget.item.rounddefId.isNotEmpty) 'Rota': widget.item.rounddefId,
              },
            ),
            if (!finalizada && desbloqueado) ...[
              const SizedBox(height: 10),
              CheckboxListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                value: _iniciarRetornoAoConcluir,
                onChanged: _ocupado ? null : (v) => setState(() => _iniciarRetornoAoConcluir = v == true),
                title: Text(
                  'Após concluir, iniciar retorno p/ MSGÁS (opcional)',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.textPrimary),
                ),
                subtitle: Text(
                  'Deixe desmarcado se você ainda for seguir para outro ponto da rota.',
                  style: TextStyle(fontSize: 10.5, color: c.textMuted),
                ),
              ),
              const SizedBox(height: 8),
              FieldPrimaryButton(
                label: perfil.labelBotaoConcluir,
                icon: Icons.check_circle_rounded,
                backgroundColor: c.success,
                loading: _ocupado,
                onPressed: _concluir,
              ),
            ],
          ],
        ),
      ),
        );
      },
    );
  }
}
