import 'package:flutter/material.dart';

import '../../../core/focus/modo_foco_controller.dart';
import '../../../core/focus/modo_foco_overlay.dart';
import '../../../core/theme/app_theme.dart';
import '../domain/formatar_falha_campo.dart';

/// Ativa o Modo Foco para uma OS Avulsa / 0800 e abre [OsFocoFullscreenScreen].
void acionarModoFocoOsAvulsa({
  required BuildContext context,
  required OrdemMovelItem item,
  required VoidCallback onSalvarSegundoPlano,
  required Widget Function(BuildContext context) cardExpandidoBuilder,
}) {
  final foco = ModoFocoController.instance;
  if (!foco.modoFocoAtivo) return;

  Future<void> abrirTela() async {
    if (!context.mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => OsFocoFullscreenScreen(
          woNo: item.woNo,
          taskSeq: item.taskSeq,
          titulo: item.titulo,
          subtitulo: item.mchCode.isNotEmpty ? item.mchCode : 'OS Avulsa / 0800',
          builder: (ctx, _) => cardExpandidoBuilder(ctx),
        ),
      ),
    );
  }

  foco.ativarFoco(
    tarefa: TarefaFocoAtiva(
      woNo: item.woNo,
      taskSeq: item.taskSeq,
      execSeq: item.executionInstanceSeq,
      titulo: item.titulo,
      subtitulo: item.mchCode.isNotEmpty ? item.mchCode : 'OS Avulsa / 0800',
      ehRota: false,
      iniciadaEm: DateTime.now(),
    ),
    onReabrirTelaCheia: () => abrirTela(),
    onSalvarSegundoPlano: () async => onSalvarSegundoPlano(),
    telaCheiaInicialmenteAberta: foco.telaCheiaAberta,
  );
  if (!foco.telaCheiaAberta && context.mounted) {
    abrirTela();
  }
}

/// Atalhos diretos para bater "Aguardando no Local" ou "Serviço Iniciado direto" em qualquer OS Avulsa/0800.
class OsAtalhosPontoRapido extends StatelessWidget {
  final String estadoAtual;
  final bool temChegada;
  final bool temInicio;
  final ValueChanged<String> onAcionarPasso;

  const OsAtalhosPontoRapido({
    super.key,
    required this.estadoAtual,
    required this.temChegada,
    required this.temInicio,
    required this.onAcionarPasso,
  });

  @override
  Widget build(BuildContext context) {
    final st = estadoAtual.trim().toUpperCase();
    if (kEstadosFinaisExec.contains(st)) return const SizedBox.shrink();
    final mostrarAguardando = !temChegada && st != 'WAITINGATLOCATION' && st != 'WORKSTARTED';
    final mostrarIniciar = !temInicio && st != 'WORKSTARTED';
    if (!mostrarAguardando && !mostrarIniciar) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          if (mostrarAguardando)
            ActionChip(
              avatar: const Icon(Icons.place_rounded, size: 15, color: Color(0xFF7C3AED)),
              label: const Text('Aguardando no Local', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              backgroundColor: const Color(0xFF7C3AED).withOpacity(0.14),
              onPressed: () => onAcionarPasso('chegada'),
            ),
          if (mostrarIniciar)
            ActionChip(
              avatar: const Icon(Icons.bolt_rounded, size: 15, color: Color(0xFF16A34A)),
              label: const Text('Serviço Iniciado direto', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
              backgroundColor: const Color(0xFF16A34A).withOpacity(0.16),
              onPressed: () => onAcionarPasso('inicio_bo'),
            ),
        ],
      ),
    );
  }
}

/// Tela cheia dedicada do Modo Foco para OS Avulsa / 0800 em andamento (`WORKSTARTED`).
/// Exibe barra superior com ação de minimizar (mantendo foco e proteção em 2º plano ativos)
/// e encapsula o conteúdo interativo da OS sem duplicar lógica de negócio.
class OsFocoFullscreenScreen extends StatefulWidget {
  final int woNo;
  final int taskSeq;
  final String titulo;
  final String subtitulo;
  final Widget Function(BuildContext context, VoidCallback fecharTelaCheia) builder;

  const OsFocoFullscreenScreen({
    super.key,
    required this.woNo,
    required this.taskSeq,
    required this.titulo,
    required this.subtitulo,
    required this.builder,
  });

  @override
  State<OsFocoFullscreenScreen> createState() => _OsFocoFullscreenScreenState();
}

class _OsFocoFullscreenScreenState extends State<OsFocoFullscreenScreen> {
  @override
  void initState() {
    super.initState();
    ModoFocoController.instance.marcarTelaCheiaAberta(
      true,
      woNo: widget.woNo,
      taskSeq: widget.taskSeq,
    );
  }

  @override
  void dispose() {
    ModoFocoController.instance.marcarTelaCheiaAberta(
      false,
      woNo: widget.woNo,
      taskSeq: widget.taskSeq,
    );
    super.dispose();
  }

  void _fecharTelaCheia() {
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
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
            backgroundColor: c.heroGradStart,
            foregroundColor: Colors.white,
            leading: IconButton(
              tooltip: 'Minimizar Modo Foco',
              icon: const Icon(Icons.close_fullscreen_rounded),
              onPressed: _fecharTelaCheia,
            ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.shield_rounded, size: 14, color: Color(0xFF86EFAC)),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        'OS #${widget.woNo} · EM FOCO',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900),
                      ),
                    ),
                  ],
                ),
                Text(
                  widget.titulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, color: Colors.white70, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            actions: [
              TextButton.icon(
                onPressed: _fecharTelaCheia,
                icon: const Icon(Icons.picture_in_picture_alt_rounded, size: 16, color: Colors.white),
                label: const Text('Minimizar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
              ),
            ],
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: widget.builder(context, _fecharTelaCheia),
            ),
          ),
        );
      },
    );
  }
}
