import '../logging/app_logger.dart';
import 'dart:math' as math;
import 'regioes.dart';

class CoordenadaLida {
  final double lat;
  final double lon;
  final String formato;
  final int casas;

  const CoordenadaLida({
    required this.lat,
    required this.lon,
    this.formato = "decimal",
    this.casas = 6,
  });

  String formatar() => "${lat.toStringAsFixed(6)}, ${lon.toStringAsFixed(6)}";
}

class GeoUtils {
  static const double raioTerraMetros = 6371000.0;

  static double calcularDistanciaMetros(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const double rad = math.pi / 180.0;
    final double dLat = (lat2 - lat1) * rad;
    final double dLon = (lon2 - lon1) * rad;
    final double a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * rad) *
            math.cos(lat2 * rad) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return 2 * raioTerraMetros * math.asin(math.sqrt(a));
  }

  static Map<String, double> posicaoRelativa(
    double latAlvo,
    double lonAlvo,
    double latCentro,
    double lonCentro,
  ) {
    const double k = 111320.0;
    final double x =
        (lonAlvo - lonCentro) * k * math.cos(latCentro * math.pi / 180.0);
    final double y = -(latAlvo - latCentro) * k;
    final double dist =
        calcularDistanciaMetros(latCentro, lonCentro, latAlvo, lonAlvo);
    return {'dx': x, 'dy': y, 'distancia': dist};
  }

  static CaixaGeo filtroCaixa(double lat, double lon, double raioM) {
    final double dLat = raioM / 111320.0;
    final double dLon = raioM / (111320.0 * math.cos(lat * math.pi / 180.0));
    return CaixaGeo(
      latMin: lat - dLat,
      latMax: lat + dLat,
      lonMin: lon - dLon,
      lonMax: lon + dLon,
    );
  }

  static double _sinh(double x) => (math.exp(x) - math.exp(-x)) / 2.0;
  static double _cosh(double x) => (math.exp(x) + math.exp(-x)) / 2.0;

  static CoordenadaLida utmParaLatLon(
    double leste,
    double norte, {
    int zona = 21,
    String letra = "K",
  }) {
    const double a = 6378137.0;
    const double f = 1.0 / 298.257222101;
    const double k0 = 0.9996;
    const double n = f / (2.0 - f);
    final double A = (a / (1.0 + n)) * (1.0 + n * n / 4.0 + math.pow(n, 4) / 64.0);
    final List<double> beta = [
      n / 2.0 - 2.0 * n * n / 3.0 + 37.0 * math.pow(n, 3) / 96.0,
      n * n / 48.0 + math.pow(n, 3) / 15.0,
      17.0 * math.pow(n, 3) / 480.0,
    ];
    final List<double> delta = [
      2.0 * n - 2.0 * n * n / 3.0 - 2.0 * math.pow(n, 3),
      7.0 * n * n / 3.0 - 8.0 * math.pow(n, 3) / 5.0,
      56.0 * math.pow(n, 3) / 15.0,
    ];
    final bool sul = letra.toUpperCase().compareTo("N") < 0;
    final double E = leste - 500000.0;
    final double N = sul ? norte - 10000000.0 : norte;
    final double xi = N / (k0 * A);
    final double eta = E / (k0 * A);
    double xiL = xi;
    double etaL = eta;
    for (int j = 1; j <= 3; j++) {
      xiL -= beta[j - 1] * math.sin(2 * j * xi) * _cosh(2 * j * eta);
      etaL -= beta[j - 1] * math.cos(2 * j * xi) * _sinh(2 * j * eta);
    }
    final double chi = math.asin(math.sin(xiL) / _cosh(etaL));
    double phi = chi;
    for (int j = 1; j <= 3; j++) {
      phi += delta[j - 1] * math.sin(2 * j * chi);
    }
    final double lon0 = (zona * 6 - 183) * math.pi / 180.0;
    final double lon = lon0 + math.atan2(_sinh(etaL), math.cos(xiL));
    return CoordenadaLida(
      lat: phi * 180.0 / math.pi,
      lon: lon * 180.0 / math.pi,
      formato: "UTM $zona${letra.toUpperCase()}",
      casas: 6,
    );
  }

  static int _casas(String s) {
    final norm = s.replaceAll(",", ".");
    final m = RegExp(r'\.(\d+)').firstMatch(norm);
    return m != null ? m.group(1)!.length : 0;
  }

  static double? _num(String? s) {
    if (s == null) return null;
    return double.tryParse(s.replaceAll(",", ".").replaceAll("−", "-"));
  }

  static CoordenadaLida? _sane(
    double? lat,
    double? lon,
    String formato,
    int casas,
  ) {
    if (lat == null || lon == null || !lat.isFinite || !lon.isFinite) return null;
    if (lat.abs() <= 90.0 && lon.abs() <= 180.0) {
      return CoordenadaLida(lat: lat, lon: lon, formato: formato, casas: casas);
    }
    return null;
  }

  static CoordenadaLida? lerCoordenada(String? texto) {
    String t = (texto ?? "").trim();
    if (t.isEmpty) return null;
    try {
      t = Uri.decodeFull(t.replaceAll("+", " "));
    } on Object catch (e) {
      AppLogger.i.debug('GeoUtils', 'Fallback acionado', erro: e);
      t = t.replaceAll(RegExp(r'%2C', caseSensitive: false), ",");
    }

    // 1) Link do Google Maps
    if (RegExp(r'https?://|maps\.google|google\.com/maps', caseSensitive: false)
        .hasMatch(t)) {
      final padroes = [
        RegExp(
          r'[?&](?:q|query|ll|destination|center)=\s*([-+]?\d{1,3}(?:\.\d+)?)\s*,\s*([-+]?\d{1,3}(?:\.\d+)?)',
          caseSensitive: false,
        ),
        RegExp(r'!3d([-+]?\d{1,3}(?:\.\d+)?)!4d([-+]?\d{1,3}(?:\.\d+)?)'),
        RegExp(r'@([-+]?\d{1,3}(?:\.\d+)?),([-+]?\d{1,3}(?:\.\d+)?)'),
      ];
      for (final p in padroes) {
        final m = p.firstMatch(t);
        if (m != null) {
          final r = _sane(
            _num(m.group(1)),
            _num(m.group(2)),
            "link do Google Maps",
            math.min(_casas(m.group(1)!), _casas(m.group(2)!)),
          );
          if (r != null) return r;
        }
      }
    }

    // 2) UTM
    final utm = RegExp(
      r'(?:(\d{1,2})\s*([C-HJ-NP-X])\s+)?(\d{5,7}(?:[.,]\d+)?)\s*[;,\s]\s*(\d{6,8}(?:[.,]\d+)?)',
      caseSensitive: false,
    ).firstMatch(t);
    if (utm != null) {
      final leste = _num(utm.group(3));
      final norte = _num(utm.group(4));
      if (leste != null &&
          norte != null &&
          leste >= 100000 &&
          leste <= 900000 &&
          norte >= 1000000) {
        final zona = int.tryParse(utm.group(1) ?? "") ?? 21;
        final letra = utm.group(2) ?? "K";
        final p = utmParaLatLon(leste, norte, zona: zona, letra: letra);
        return _sane(p.lat, p.lon, p.formato, 6);
      }
    }

    // 3) Decimal
    final dec = RegExp(
          r'([-+−]?\d{1,3}(?:[.,]\d+)?)\s*(?:[;]|,\s|,(?=\s*[-+−]?\d)|\s)\s*([-+−]?\d{1,3}(?:[.,]\d+)?)',
        ).firstMatch(t) ??
        RegExp(r'([-+−]?\d{1,3}\.\d+)\s*,\s*([-+−]?\d{1,3}\.\d+)').firstMatch(t);
    if (dec != null) {
      final a = dec.group(1)!;
      final b = dec.group(2)!;
      return _sane(
        _num(a),
        _num(b),
        "decimal",
        math.min(_casas(a), _casas(b)),
      );
    }
    return null;
  }

  static List<String> alertasDaCoordenada(
    CoordenadaLida coord,
    RegiaoPlaca? regiao,
  ) {
    final av = <String>[];
    if (regiao != null) {
      if (!regiao.caixa.contem(coord.lat, coord.lon)) {
        if (regiao.caixa.contem(coord.lon, coord.lat)) {
          av.add("Latitude e longitude parecem invertidas (no lugar certo se trocar).");
        } else {
          final cidade = (regiao.id == "CRB" || regiao.id == "TLG")
              ? regiao.nome
              : "Campo Grande";
          av.add("A coordenada está fora de $cidade: confira a região escolhida.");
        }
      }
    }
    if ((coord.formato == "decimal" || coord.formato == "link do Google Maps") &&
        coord.casas < 5) {
      av.add(
        "Poucas casas decimais (${coord.casas}): a coordenada pode estar arredondada, confira a precisão.",
      );
    }
    return av;
  }
}
