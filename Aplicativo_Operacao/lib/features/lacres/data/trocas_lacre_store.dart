import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/troca_lacre.dart';

/// Persistência local das trocas (estado por etapa) e das respostas do gate "Trocou lacre?".
class TrocasLacreStore {
  static const _kTrocas = 'lacres_trocas_v1';
  static const _kGate = 'lacres_gate_v1';

  Future<List<TrocaLacre>> listar() async {
    final sp = await SharedPreferences.getInstance();
    try {
      final raw = jsonDecode(sp.getString(_kTrocas) ?? '[]');
      return (raw as List).whereType<Map>().map((m) => TrocaLacre.fromJson(Map<String, dynamic>.from(m))).toList();
    } on Object {
      return [];
    }
  }

  Future<void> salvar(TrocaLacre t) async {
    final lista = await listar();
    final i = lista.indexWhere((x) => x.id == t.id);
    if (i >= 0) {
      lista[i] = t;
    } else {
      lista.add(t);
    }
    // Mantém as 200 mais recentes (histórico local enxuto).
    final corte = lista.length > 200 ? lista.sublist(lista.length - 200) : lista;
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_kTrocas, jsonEncode(corte.map((e) => e.toJson()).toList()));
  }

  Future<TrocaLacre?> porId(String id) async {
    for (final t in await listar()) {
      if (t.id == id) return t;
    }
    return null;
  }

  Future<List<TrocaLacre>> daTarefa(int woNo, int taskSeq) async =>
      (await listar()).where((t) => t.woNo == woNo && t.taskSeq == taskSeq).toList();

  static String _chave(int woNo, int taskSeq) => '${woNo}_$taskSeq';

  /// Linha de conferência ("Não trocou") registrada para a tarefa, ou vazio.
  Future<String> conferenciaDaTarefa(int woNo, int taskSeq) async {
    final sp = await SharedPreferences.getInstance();
    try {
      final m = jsonDecode(sp.getString(_kGate) ?? '{}') as Map;
      return '${m[_chave(woNo, taskSeq)] ?? ''}';
    } on Object {
      return '';
    }
  }

  Future<void> registrarConferencia(int woNo, int taskSeq, String linha) async {
    final sp = await SharedPreferences.getInstance();
    Map m;
    try {
      m = jsonDecode(sp.getString(_kGate) ?? '{}') as Map;
    } on Object {
      m = {};
    }
    m[_chave(woNo, taskSeq)] = linha;
    await sp.setString(_kGate, jsonEncode(m));
  }

  static const _kFotos = 'lacres_fotos_pendentes_v1';

  Future<Map<String, dynamic>> _lerFotos() async {
    final sp = await SharedPreferences.getInstance();
    try {
      return Map<String, dynamic>.from(jsonDecode(sp.getString(_kFotos) ?? '{}') as Map);
    } on Object {
      return {};
    }
  }

  /// Foto do lacre guardada até a conclusão (sobe depois das fotos de falha).
  Future<void> guardarFoto(int woNo, int taskSeq, Map<String, dynamic> foto) async {
    final m = await _lerFotos();
    final l = List<dynamic>.from((m[_chave(woNo, taskSeq)] as List?) ?? const []);
    if (!l.any((x) => x is Map && x['hash'] == foto['hash'])) l.add(foto);
    m[_chave(woNo, taskSeq)] = l;
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_kFotos, jsonEncode(m));
  }

  Future<List<Map<String, dynamic>>> fotosPendentes(int woNo, int taskSeq) async =>
      (((await _lerFotos())[_chave(woNo, taskSeq)] as List?) ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();

  Future<void> limparFotos(int woNo, int taskSeq) async {
    final m = await _lerFotos()..remove(_chave(woNo, taskSeq));
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_kFotos, jsonEncode(m));
  }

  /// Linhas de lacre da tarefa para mesclar na nota da conclusão (trocas + conferência).
  Future<List<String>> linhasNotaDaTarefa(int woNo, int taskSeq) async => [
        ...(await daTarefa(woNo, taskSeq)).map((t) => t.linhaNota),
        await conferenciaDaTarefa(woNo, taskSeq),
      ].where((l) => l.trim().isNotEmpty).toList();
}
