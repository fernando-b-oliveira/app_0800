import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/metas_regras.dart';

/// Grid 2×2 de KPIs compactos para celular.
class MetaKpiGrid extends StatelessWidget {
  final IndicadoresMeta indicadores;
  final List<ResumoMensalMeta> resumoMeses;

  const MetaKpiGrid({
    super.key,
    required this.indicadores,
    required this.resumoMeses,
  });

  String _fmtPct(double? v) => v == null ? '--' : '${v.toStringAsFixed(1).replaceAll('.', ',')}%';

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final mesesComDados = resumoMeses.where((m) => m.indicadores.pctMeta != null).toList();
    final mesesNaMeta = mesesComDados.where((m) => (m.indicadores.pctMeta ?? 0) >= kMetaFaixaAlcancada).length;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _KpiMiniCard(
                icone: Icons.directions_car_filled_rounded,
                cor: const Color(0xFF0EA5E9),
                titulo: 'Viagens OK',
                valor: _fmtPct(indicadores.pctViagens),
                detalhe: '${indicadores.viagensOk} de ${indicadores.viagensOk + indicadores.viagensErro}',
                c: c,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiMiniCard(
                icone: Icons.build_circle_rounded,
                cor: const Color(0xFF10B981),
                titulo: 'Serviços OK',
                valor: _fmtPct(indicadores.pctServicos),
                detalhe: '${indicadores.servicosOk} de ${indicadores.servicosOk + indicadores.servicosErro}',
                c: c,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _KpiMiniCard(
                icone: Icons.timer_rounded,
                cor: const Color(0xFF8B5CF6),
                titulo: 'Até 8 horas',
                valor: '${indicadores.dentroDoTempo}',
                detalhe: '${indicadores.foraDoTempo} acima de 8h',
                c: c,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KpiMiniCard(
                icone: Icons.calendar_month_rounded,
                cor: const Color(0xFFF59E0B),
                titulo: 'Meses na Meta',
                valor: '$mesesNaMeta/${mesesComDados.length}',
                detalhe: '${indicadores.registros} apontamentos',
                c: c,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _KpiMiniCard extends StatelessWidget {
  final IconData icone;
  final Color cor;
  final String titulo;
  final String valor;
  final String detalhe;
  final FieldOpsColors c;

  const _KpiMiniCard({
    required this.icone,
    required this.cor,
    required this.titulo,
    required this.valor,
    required this.detalhe,
    required this.c,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: cor.withOpacity(0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icone, size: 15, color: cor),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  titulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c.textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            valor,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: c.textPrimary),
          ),
          const SizedBox(height: 2),
          Text(
            detalhe,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: c.textMuted, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// Dois anéis de diagnóstico lado a lado: Serviços com/sem viagem e Duração <= 8h / > 8h.
class MetaDiagnosticoAneisRow extends StatelessWidget {
  final IndicadoresMeta indicadores;

  const MetaDiagnosticoAneisRow({super.key, required this.indicadores});

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    return Row(
      children: [
        Expanded(
          child: _DonutCard(
            titulo: 'Serviços c/ Viagem',
            ok: indicadores.servicosComViagem,
            err: indicadores.servicosSemViagem,
            labelOk: 'Com viagem',
            labelErr: 'Sem viagem',
            corOk: const Color(0xFF0EA5E9),
            corErr: const Color(0xFFEF4444),
            c: c,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _DonutCard(
            titulo: 'Tempo até 8h',
            ok: indicadores.dentroDoTempo,
            err: indicadores.foraDoTempo,
            labelOk: 'Até 8h',
            labelErr: 'Acima 8h',
            corOk: const Color(0xFF10B981),
            corErr: const Color(0xFFF59E0B),
            c: c,
          ),
        ),
      ],
    );
  }
}

class _DonutCard extends StatelessWidget {
  final String titulo;
  final int ok;
  final int err;
  final String labelOk;
  final String labelErr;
  final Color corOk;
  final Color corErr;
  final FieldOpsColors c;

  const _DonutCard({
    required this.titulo,
    required this.ok,
    required this.err,
    required this.labelOk,
    required this.labelErr,
    required this.corOk,
    required this.corErr,
    required this.c,
  });

  @override
  Widget build(BuildContext context) {
    final total = ok + err;
    final pctOk = total > 0 ? (100.0 * ok) / total : null;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.borderSubtle),
      ),
      child: Column(
        children: [
          Text(
            titulo,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: c.textPrimary),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: 78,
            height: 78,
            child: CustomPaint(
              painter: _DonutPainter(
                ratioOk: total > 0 ? ok / total : 0,
                corOk: corOk,
                corErr: total > 0 ? corErr : c.borderSubtle,
              ),
              child: Center(
                child: Text(
                  pctOk == null ? '--' : '${pctOk.toStringAsFixed(0)}%',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: c.textPrimary),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _LegendaLinha(corOk, '$labelOk: $ok', c),
          const SizedBox(height: 3),
          _LegendaLinha(corErr, '$labelErr: $err', c),
        ],
      ),
    );
  }
}

class _LegendaLinha extends StatelessWidget {
  final Color cor;
  final String texto;
  final FieldOpsColors c;

  const _LegendaLinha(this.cor, this.texto, this.c);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: cor, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            texto,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: c.textSecondary),
          ),
        ),
      ],
    );
  }
}

class _DonutPainter extends CustomPainter {
  final double ratioOk;
  final Color corOk;
  final Color corErr;

  _DonutPainter({required this.ratioOk, required this.corOk, required this.corErr});

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 10.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - stroke) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final bgPaint = Paint()
      ..color = corErr
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(rect, 0, math.pi * 2, false, bgPaint);

    if (ratioOk > 0) {
      final okPaint = Paint()
        ..color = corOk
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * ratioOk.clamp(0.0, 1.0), false, okPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.ratioOk != ratioOk || old.corOk != corOk || old.corErr != corErr;
}

