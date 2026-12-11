import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'modo_foco_controller.dart';

/// Switches do Modo Foco para a seção "SEGUNDO PLANO, BATERIA & NOTIFICAÇÕES" das Configurações.
class ModoFocoConfigSwitches extends StatelessWidget {
  final ModoFocoController? controller;

  const ModoFocoConfigSwitches({super.key, this.controller});

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final foco = controller ?? ModoFocoController.instance;
    return AnimatedBuilder(
      animation: foco,
      builder: (ctx, _) => Column(
        children: [
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            secondary: Icon(
              Icons.center_focus_strong_rounded,
              color: foco.modoFocoAtivo ? c.accent : c.textMuted,
            ),
            title: Text(
              'Modo Foco em Tarefa Iniciada',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
            ),
            subtitle: Text(
              'Abre a tarefa em tela cheia ao iniciar o serviço, protege rascunhos em 2º plano e exibe pop-up flutuante.',
              style: TextStyle(fontSize: 11.5, color: c.textSecondary),
            ),
            value: foco.modoFocoAtivo,
            activeTrackColor: c.accent,
            onChanged: (val) => unawaited(foco.definirModoFocoAtivo(val)),
          ),
          SwitchListTile.adaptive(
            contentPadding: const EdgeInsets.only(left: 16),
            secondary: Icon(
              Icons.picture_in_picture_alt_rounded,
              color: foco.modoFocoAtivo && foco.pipAutomatico ? c.accent : c.textMuted,
            ),
            title: Text(
              'Picture-in-Picture automático',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: foco.modoFocoAtivo ? c.textPrimary : c.textMuted,
              ),
            ),
            subtitle: Text(
              'Ao sair do app durante tarefa iniciada, reduz para mini-janela estilo vídeo; fechar no X mantém salvo em 2º plano.',
              style: TextStyle(fontSize: 11.5, color: c.textSecondary),
            ),
            value: foco.pipAutomatico,
            activeTrackColor: c.accent,
            onChanged: foco.modoFocoAtivo
                ? (val) => unawaited(foco.definirPipAutomatico(val))
                : null,
          ),
        ],
      ),
    );
  }
}

/// Camada global do Modo Foco:
/// - Quando em Picture-in-Picture (`emPip == true`), exibe [ModoFocoPipView].
/// - Quando fora da tela cheia dentro do app, exibe o pop-up flutuante arrastável
///   com duplo clique para reabrir e botão X para ocultar apenas o pop-up visual.
class ModoFocoOverlay extends StatelessWidget {
  final Widget child;
  final ModoFocoController? controller;

  const ModoFocoOverlay({
    super.key,
    required this.child,
    this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final ctrl = controller ?? ModoFocoController.instance;
    return AnimatedBuilder(
      animation: ctrl,
      builder: (context, _) {
        final tarefa = ctrl.tarefaAtiva;
        if (ctrl.emPip && tarefa != null) {
          return ModoFocoPipView(tarefa: tarefa);
        }
        return Stack(
          children: [
            child,
            if (ctrl.exibirPopUpInterno && tarefa != null)
              _ModoFocoPopItFlutuante(
                tarefa: tarefa,
                onDuploClique: ctrl.reabrirTelaCheia,
                onFecharVisual: ctrl.ocultarPopUpVisual,
              ),
          ],
        );
      },
    );
  }
}

class ModoFocoPipView extends StatefulWidget {
  final TarefaFocoAtiva tarefa;

  const ModoFocoPipView({super.key, required this.tarefa});

  @override
  State<ModoFocoPipView> createState() => _ModoFocoPipViewState();
}

class _ModoFocoPipViewState extends State<ModoFocoPipView> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _formatarDuracao(DateTime inicio) {
    final d = DateTime.now().difference(inicio);
    final h = d.inHours.toString().padLeft(2, '0');
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final osLabel = widget.tarefa.ehRota
        ? 'ROTA · OS #${widget.tarefa.woNo}'
        : 'OS #${widget.tarefa.woNo}';
    final mq = MediaQuery.of(context);
    return MediaQuery(
      data: mq.copyWith(textScaler: TextScaler.noScaling),
      child: Material(
        color: const Color(0xFF0B1324),
        child: SafeArea(
          minimum: const EdgeInsets.all(8),
          child: LayoutBuilder(
            builder: (ctx, constraints) {
              final largura = math.max(260.0, constraints.maxWidth);
              return Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: largura,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0EA5E9),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'EM FOCO',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                osLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Text(
                              _formatarDuracao(widget.tarefa.iniciadaEm),
                              style: const TextStyle(
                                color: Color(0xFF38BDF8),
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          widget.tarefa.titulo,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                          ),
                        ),
                        if (widget.tarefa.subtitulo.trim().isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            widget.tarefa.subtitulo,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white60, fontSize: 10),
                          ),
                        ],
                        const SizedBox(height: 6),
                        const Row(
                          children: [
                            Icon(Icons.shield_rounded, color: Color(0xFF22C55E), size: 12),
                            SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                'Serviço Iniciado · Protegido em 2º plano',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Color(0xFF86EFAC),
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ModoFocoPopItFlutuante extends StatefulWidget {
  final TarefaFocoAtiva tarefa;
  final VoidCallback onDuploClique;
  final VoidCallback onFecharVisual;

  const _ModoFocoPopItFlutuante({
    required this.tarefa,
    required this.onDuploClique,
    required this.onFecharVisual,
  });

  @override
  State<_ModoFocoPopItFlutuante> createState() => _ModoFocoPopItFlutuanteState();
}

class _ModoFocoPopItFlutuanteState extends State<_ModoFocoPopItFlutuante> {
  double? _left;
  double? _top;

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final size = MediaQuery.of(context).size;
    final largura = (size.width * 0.62).clamp(210.0, 270.0);
    final left = (_left ?? (size.width - largura - 12)).clamp(8.0, size.width - largura - 8.0);
    final top = (_top ?? (size.height - 168.0)).clamp(56.0, size.height - 110.0);

    return Positioned(
      left: left,
      top: top,
      width: largura,
      child: Material(
        elevation: 10,
        borderRadius: BorderRadius.circular(14),
        color: c.surface,
        child: Stack(
          children: [
            GestureDetector(
              key: const ValueKey('modo_foco_pop_it'),
              behavior: HitTestBehavior.opaque,
              onPanUpdate: (d) {
                setState(() {
                  _left = (left + d.delta.dx).clamp(8.0, size.width - largura - 8.0);
                  _top = (top + d.delta.dy).clamp(56.0, size.height - 110.0);
                });
              },
              onDoubleTap: widget.onDuploClique,
              child: Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 28, 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: c.accent, width: 1.4),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.center_focus_strong_rounded, color: c.accent, size: 15),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            'EM FOCO · OS #${widget.tarefa.woNo}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              color: c.accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      widget.tarefa.titulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Duplo clique para ampliar',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: c.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: GestureDetector(
                key: const ValueKey('modo_foco_pop_it_fechar'),
                behavior: HitTestBehavior.opaque,
                onTap: widget.onFecharVisual,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(Icons.close_rounded, size: 16, color: c.textMuted),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
