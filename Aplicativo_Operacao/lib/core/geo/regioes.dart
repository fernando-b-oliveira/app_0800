import 'package:flutter/material.dart';

const String kNivelPlaca = "SINALIZAÇÃO";
const double kRaioMesmaPlacaM = 10.0;
const double kRaioVizinhaM = 30.0;

class CaixaGeo {
  final double latMin;
  final double latMax;
  final double lonMin;
  final double lonMax;

  const CaixaGeo({
    required this.latMin,
    required this.latMax,
    required this.lonMin,
    required this.lonMax,
  });

  bool contem(double lat, double lon) =>
      lat >= latMin && lat <= latMax && lon >= lonMin && lon <= lonMax;
}

const CaixaGeo kCaixaCampoGrande = CaixaGeo(
  latMin: -20.75,
  latMax: -20.25,
  lonMin: -54.95,
  lonMax: -54.35,
);

class RegiaoPlaca {
  final String id;
  final String nome;
  final String nomePlaca;
  final String site;
  final String prefixo;
  final String pai;
  final CaixaGeo caixa;
  final Color cor;

  const RegiaoPlaca({
    required this.id,
    required this.nome,
    required this.nomePlaca,
    required this.site,
    required this.prefixo,
    required this.pai,
    required this.caixa,
    required this.cor,
  });
}

const List<RegiaoPlaca> kRegioes = [
  RegiaoPlaca(
    id: "PRO",
    nome: "Prosa",
    nomePlaca: "Prosa",
    site: "CGR",
    prefixo: "CGR-PRO-",
    pai: "CGR-PROSA",
    caixa: kCaixaCampoGrande,
    cor: Color(0xFFF97316),
  ),
  RegiaoPlaca(
    id: "SEG",
    nome: "Segredo",
    nomePlaca: "Segredo",
    site: "CGR",
    prefixo: "CGR-SEG-",
    pai: "CGR-SEGREDO",
    caixa: kCaixaCampoGrande,
    cor: Color(0xFFA855F7),
  ),
  RegiaoPlaca(
    id: "PIM",
    nome: "Periférica-Imbirussu",
    nomePlaca: "Periferica-Imbirussu",
    site: "CGR",
    prefixo: "CGR-PIM-",
    pai: "CGR-PERIFÉRICA",
    caixa: kCaixaCampoGrande,
    cor: Color(0xFF14B8A6),
  ),
  RegiaoPlaca(
    id: "LAN",
    nome: "Lagoa-Anhanduizinho",
    nomePlaca: "Lagoa-Anhanduizinho",
    site: "CGR",
    prefixo: "CGR-LAN-",
    pai: "CGR-LAGOA",
    caixa: kCaixaCampoGrande,
    cor: Color(0xFF3B82F6),
  ),
  RegiaoPlaca(
    id: "BAN",
    nome: "Bandeira",
    nomePlaca: "Bandeira",
    site: "CGR",
    prefixo: "CGR-BAN-",
    pai: "CGR-BANDEIRA",
    caixa: kCaixaCampoGrande,
    cor: Color(0xFFEAB308),
  ),
  RegiaoPlaca(
    id: "CNO",
    nome: "Centro Norte",
    nomePlaca: "Centro Norte",
    site: "CGR",
    prefixo: "CGR-CNO-",
    pai: "CGR-CENTRO NORTE",
    caixa: kCaixaCampoGrande,
    cor: Color(0xFFEC4899),
  ),
  RegiaoPlaca(
    id: "CSU",
    nome: "Centro Sul",
    nomePlaca: "Centro Sul",
    site: "CGR",
    prefixo: "CGR-CSU-",
    pai: "CGR-CENTRO SUL",
    caixa: kCaixaCampoGrande,
    cor: Color(0xFF22C55E),
  ),
  RegiaoPlaca(
    id: "CVE",
    nome: "Centro Velho",
    nomePlaca: "Centro Velho",
    site: "CGR",
    prefixo: "CGR-CVE-",
    pai: "CGR-CENTRO VELHO",
    caixa: kCaixaCampoGrande,
    cor: Color(0xFFEF4444),
  ),
  RegiaoPlaca(
    id: "CRB",
    nome: "Corumbá",
    nomePlaca: "Corumba",
    site: "CRB",
    prefixo: "CRB-CRB-",
    pai: "CRB-MONITORAMENTO DE REDE",
    caixa: CaixaGeo(latMin: -19.25, latMax: -18.8, lonMin: -57.85, lonMax: -57.45),
    cor: Color(0xFF06B6D4),
  ),
  RegiaoPlaca(
    id: "TLG",
    nome: "Três Lagoas",
    nomePlaca: "Reg. Central",
    site: "TLG",
    prefixo: "TLG-PRC-",
    pai: "TLG- CENTRAL",
    caixa: CaixaGeo(latMin: -20.95, latMax: -20.6, lonMin: -51.95, lonMax: -51.5),
    cor: Color(0xFF84CC16),
  ),
];

RegiaoPlaca? regiaoPorId(String? id) {
  if (id == null) return null;
  for (final r in kRegioes) {
    if (r.id == id) return r;
  }
  return null;
}

RegiaoPlaca? regiaoPorCaixa(double lat, double lon) {
  for (final r in kRegioes) {
    if (r.site != "CGR" && r.caixa.contem(lat, lon)) {
      return r;
    }
  }
  return null;
}

RegiaoPlaca? regiaoDaTag(String? tag) {
  final t = (tag ?? "").toUpperCase().trim();
  for (final r in kRegioes) {
    if (t.startsWith(r.prefixo)) {
      final resto = t.substring(r.prefixo.length);
      if (RegExp(r'^\d+$').hasMatch(resto)) return r;
    }
  }
  return null;
}

bool ehTagDePlaca(String? tag) => regiaoDaTag(tag) != null;
