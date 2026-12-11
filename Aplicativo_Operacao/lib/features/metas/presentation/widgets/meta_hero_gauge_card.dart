import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/metas_regras.dart';

/// Card principal com Gauge circular do alcance da meta e régua de faixas (70% / 75% / 80%).
class MetaHeroGaugeCard extends StatelessWidget {
  final IndicadoresMeta indicadores;
  final String periodoRotulo;
  final String employeeId;

  const MetaHeroGaugeCard({
    super.key,
    required this.indicadores,
    required this.periodoRotulo,
    required this.employeeId,
  });

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final pct = indicadores.pctMeta;
    final nivel = nivelMeta(pct);
    final pctTxt = pct != null ? '${pct.toStringAsFixed(1).replaceAll('.', ',')}%' : '--';
    final progress = pct != null ? (pct / 100.0).clamp(0.0, 1.0) : 0.0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: c.isDark
              ? [const Color(0xFF0F172A), const Color(0xFF1E293B)]
              : [Colors.white, const Color(0xFFF1F5F9)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: nivel.cor.withOpacity(0.45), width: 1.4),
        boxShadow: [
          BoxShadow(
            color: nivel.cor.withOpacity(c.isDark ? 0.14 : 0.10),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ALCANCE DA META · $employeeId',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        color: c.textMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      periodoRotulo,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: nivel.cor,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  nivel.rotulo,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: nivel.tinta,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 156,
            width: 220,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: progress),
              duration: const Duration(milliseconds: 650),
              curve: Curves.easeOutCubic,
              builder: (context, val, _) {
                return CustomPaint(
                  painter: _MetaGaugePainter(
                    progress: val,
                    color: nivel.cor,
                    trackColor: c.borderSubtle,
                  ),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 18),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            pctTxt,
                            style: TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w900,
                              color: pct != null ? nivel.cor : c.textMuted,
                              height: 1.05,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${indicadores.metaOk} OK · ${indicadores.metaErro} erros',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: c.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          _ReguaFaixasMeta(pct: pct, c: c),
        ],
      ),
    );
  }
}

class _ReguaFaixasMeta extends StatelessWidget {
  final double? pct;
  final FieldOpsColors c;

  const _ReguaFaixasMeta({required this.pct, required this.c});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: c.inputBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.borderSubtle),
      ),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          spacing: 10,
          runSpacing: 6,
          alignment: WrapAlignment.spaceAround,
          children: [
            _FaixaBadge('Mínima', '70%', const Color(0xFFF59E0B), (pct ?? 0) >= 70, c),
            _FaixaBadge('Alcançada', '75%', const Color(0xFF22C55E), (pct ?? 0) >= 75, c),
            _FaixaBadge('Acima', '80%+', const Color(0xFF16A34A), (pct ?? 0) >= 80, c),
          ],
        ),
      ),
    );
  }
}

class _FaixaBadge extends StatelessWidget {
  final String titulo;
  final String valor;
  final Color cor;
  final bool atingida;
  final FieldOpsColors c;

  const _FaixaBadge(this.titulo, this.valor, this.cor, this.atingida, this.c);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          atingida ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
          size: 14,
          color: atingida ? cor : c.textMuted,
        ),
        const SizedBox(width: 4),
        Text(
          '$titulo $valor',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: atingida ? FontWeight.w800 : FontWeight.w600,
            color: atingida ? c.textPrimary : c.textMuted,
          ),
        ),
      ],
    );
  }
}

class _MetaGaugePainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color trackColor;

  _MetaGaugePainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 14.0;
    final center = Offset(size.width / 2, size.height * 0.58);
    final radius = math.min(size.width / 2, size.height * 0.58) - stroke;
    final rect = Rect.fromCircle(center: center, radius: radius);

    const startAngle = math.pi * 0.80;
    const sweepTotal = math.pi * 1.40;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, startAngle, sweepTotal, false, trackPaint);

    if (progress > 0) {
      final fillPaint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, startAngle, sweepTotal * progress, false, fillPaint);
    }

    // Marcador de referência dos 75% (Meta alcançada)
    const metaAngle = startAngle + sweepTotal * 0.75;
    final p1 = Offset(
      center.dx + (radius - stroke * 0.65) * math.cos(metaAngle),
      center.dy + (radius - stroke * 0.65) * math.sin(metaAngle),
    );
    final p2 = Offset(
      center.dx + (radius + stroke * 0.65) * math.cos(metaAngle),
      center.dy + (radius + stroke * 0.65) * math.sin(metaAngle),
    );
    final markPaint = Paint()
      ..color = Colors.white.withOpacity(0.85)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(p1, p2, markPaint);
  }

  @override
  bool shouldRepaint(covariant _MetaGaugePainter old) =>
      old.progress != progress || old.color != color || old.trackColor != trackColor;
}
