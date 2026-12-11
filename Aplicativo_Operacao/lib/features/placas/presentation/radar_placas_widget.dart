import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/geo/geo_utils.dart';
import '../data/placas_service.dart';
import '../domain/regioes.dart';

class RadarPlacasWidget extends StatelessWidget {
  final CoordenadaLida centro;
  final List<PlacaExistente> placas;
  final double raioMesmaM;

  const RadarPlacasWidget({
    super.key,
    required this.centro,
    required this.placas,
    this.raioMesmaM = 10.0,
  });

  static double raioDoRadar(List<PlacaExistente> placas) {
    final perto = placas.where((p) => p.distancia <= 120.0).toList();
    final double maxD = perto.isNotEmpty
        ? perto.map((p) => p.distancia).reduce(math.max)
        : (placas.isNotEmpty ? placas.first.distancia : 40.0);
    return math.min(320.0, math.max(40.0, (maxD * 1.25 / 10.0).ceil() * 10.0));
  }

  @override
  Widget build(BuildContext context) {
    final rMax = raioDoRadar(placas);
    return Center(
      child: SizedBox(
        width: 280,
        height: 280,
        child: CustomPaint(
          painter: _RadarPainter(
            centro: centro,
            placas: placas,
            raioMax: rMax,
            raioMesma: raioMesmaM,
          ),
        ),
      ),
    );
  }
}

class _RadarPainter extends CustomPainter {
  final CoordenadaLida centro;
  final List<PlacaExistente> placas;
  final double raioMax;
  final double raioMesma;

  _RadarPainter({
    required this.centro,
    required this.placas,
    required this.raioMax,
    required this.raioMesma,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = size.width / 2 - 12;
    final esc = (maxR - 8) / raioMax;

    final bgPaint = Paint()
      ..shader = const RadialGradient(
        colors: [Color(0xFF16314A), Color(0xFF0F2236)],
      ).createShader(Rect.fromCircle(center: center, radius: maxR));
    canvas.drawCircle(center, maxR, bgPaint);

    final borderPaint = Paint()
      ..color = const Color(0xFF24394D)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawCircle(center, maxR, borderPaint);

    final axisPaint = Paint()
      ..color = const Color(0xFF24394D).withOpacity(0.6)
      ..strokeWidth = 1.0;
    canvas.drawLine(
      Offset(center.dx, center.dy - maxR),
      Offset(center.dx, center.dy + maxR),
      axisPaint,
    );
    canvas.drawLine(
      Offset(center.dx - maxR, center.dy),
      Offset(center.dx + maxR, center.dy),
      axisPaint,
    );

    // Anéis de 10m (verde) e 30m (âmbar)
    final aneis = [
      MapEntry(raioMesma, const Color(0xFF22C55E)),
      const MapEntry(kRaioVizinhaM, Color(0xFFF59E0B)),
    ];
    for (final a in aneis) {
      if (a.key <= raioMax) {
        final rPx = a.key * esc;
        canvas.drawCircle(
          center,
          rPx,
          Paint()..color = a.value.withOpacity(0.12),
        );
        canvas.drawCircle(
          center,
          rPx,
          Paint()
            ..color = a.value
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
    }

    // Placas dentro do raio do radar
    for (final p in placas.where((x) => x.distancia <= raioMax)) {
      final rel = GeoUtils.posicaoRelativa(p.lat, p.lon, centro.lat, centro.lon);
      final cx = center.dx + (rel['dx']! * esc);
      final cy = center.dy + (rel['dy']! * esc);
      final cor = p.regiao?.cor ?? const Color(0xFF64748B);

      canvas.drawCircle(Offset(cx, cy), 7, Paint()..color = cor);
      canvas.drawCircle(
        Offset(cx, cy),
        7,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );

      final numStr = p.tag.split('-').last;
      final tp = TextPainter(
        text: TextSpan(
          text: numStr,
          style: const TextStyle(
            color: Color(0xFFE6EEF6),
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(cx - tp.width / 2, cy - 20));
    }

    // Ponto central (usuário/GPS)
    canvas.drawCircle(
      center,
      13,
      Paint()..color = const Color(0xFF3D8FD6).withOpacity(0.28),
    );
    canvas.drawCircle(center, 6, Paint()..color = const Color(0xFF3D8FD6));
    canvas.drawCircle(
      center,
      6,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );

    // Rótulo Norte (N) e Raio (R m)
    final tpN = TextPainter(
      text: const TextSpan(
        text: 'N',
        style: TextStyle(
          color: Color(0xFF9FB2C4),
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tpN.paint(canvas, Offset(center.dx - tpN.width / 2, 16));

    final tpR = TextPainter(
      text: TextSpan(
        text: '${raioMax.toInt()} m',
        style: const TextStyle(
          color: Color(0xFF9FB2C4),
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tpR.paint(canvas, Offset(size.width - tpR.width - 18, center.dy - 16));
  }

  @override
  bool shouldRepaint(covariant _RadarPainter oldDelegate) => true;
}
