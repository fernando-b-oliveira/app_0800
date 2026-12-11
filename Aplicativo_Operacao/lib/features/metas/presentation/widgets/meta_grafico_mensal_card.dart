import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/metas_regras.dart';

class MetaGraficoMensalCard extends StatelessWidget {
  final int ano;
  final List<ResumoMensalMeta> resumoMeses;
  final int? mesSelecionado;
  final ValueChanged<int?> onSelecionarMes;

  const MetaGraficoMensalCard({
    super.key,
    required this.ano,
    required this.resumoMeses,
    required this.mesSelecionado,
    required this.onSelecionarMes,
  });

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Evolução Mensal · $ano',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                ),
              ),
              Text(
                mesSelecionado != null ? 'Toque p/ limpar' : 'Toque no mês',
                style: TextStyle(fontSize: 10.5, color: c.accent, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 152,
            child: LayoutBuilder(
              builder: (ctx, constraints) {
                final largura = math.max(constraints.maxWidth, 430.0);
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: largura,
                    height: 152,
                    child: Stack(
                      children: [
                        // Linha de referência 75% (meta alcançada)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 24 + (96 * 0.75),
                          child: Row(
                            children: [
                              Expanded(
                                child: Container(
                                  height: 1,
                                  color: const Color(0xFF22C55E).withOpacity(0.45),
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Text(
                                '75%',
                                style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFF22C55E)),
                              ),
                            ],
                          ),
                        ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (final m in resumoMeses)
                              Expanded(
                                child: _BarraMes(
                                  resumo: m,
                                  selecionado: mesSelecionado == m.mes,
                                  onTap: m.indicadores.pctMeta == null
                                      ? null
                                      : () => onSelecionarMes(mesSelecionado == m.mes ? null : m.mes),
                                  c: c,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _BarraMes extends StatelessWidget {
  final ResumoMensalMeta resumo;
  final bool selecionado;
  final VoidCallback? onTap;
  final FieldOpsColors c;

  const _BarraMes({
    required this.resumo,
    required this.selecionado,
    required this.onTap,
    required this.c,
  });

  @override
  Widget build(BuildContext context) {
    final pct = resumo.indicadores.pctMeta;
    final nivel = nivelMeta(pct);
    final altura = pct == null ? 6.0 : (96.0 * (pct / 100.0)).clamp(10.0, 96.0);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              pct == null ? '' : '${pct.round()}%',
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w800,
                color: selecionado ? c.accent : c.textSecondary,
              ),
            ),
            const SizedBox(height: 3),
            AnimatedContainer(
              duration: const Duration(milliseconds: 350),
              height: altura,
              decoration: BoxDecoration(
                color: pct == null ? c.borderSubtle.withOpacity(0.5) : nivel.cor,
                borderRadius: BorderRadius.circular(5),
                border: selecionado ? Border.all(color: Colors.white, width: 1.6) : null,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              resumo.nome,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: selecionado ? FontWeight.w900 : FontWeight.w700,
                color: selecionado ? c.accent : c.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
