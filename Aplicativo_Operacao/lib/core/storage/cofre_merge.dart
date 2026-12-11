import 'cofre_models.dart';

/// Remove payloads Base64 pesados e limita campos gigantes para manter o cofre leve em disco.
Map<String, dynamic> sanitizarDetalhesCompactos(Map<String, dynamic> raw) {
  final out = <String, dynamic>{};
  var encontrouFoto = false;

  raw.forEach((k, v) {
    final keyStr = k.toString();
    final keyLower = keyStr.toLowerCase();
    if (keyLower.contains('fotobase64') ||
        keyLower.contains('imagembase64') ||
        keyLower.contains('dataurl') ||
        keyLower == 'foto_b64') {
      if (v != null && v.toString().trim().isNotEmpty) {
        encontrouFoto = true;
      }
      return;
    }

    if (v is String) {
      final t = v.trim();
      if (t.startsWith('data:image/') || t.startsWith('data:application/')) {
        encontrouFoto = true;
        return;
      }
      if (t.length > 8000 && !t.contains(' ')) {
        encontrouFoto = true;
        return;
      }
      if (t.length > 16000) {
        out[keyStr] = '${t.substring(0, 16000)}... [cortado]';
      } else {
        out[keyStr] = v;
      }
    } else if (v is Map) {
      out[keyStr] = sanitizarDetalhesCompactos(Map<String, dynamic>.from(v));
    } else if (v is List) {
      final novaLista = <dynamic>[];
      for (final item in v) {
        if (item is Map) {
          novaLista.add(sanitizarDetalhesCompactos(Map<String, dynamic>.from(item)));
        } else if (item is String &&
            (item.trim().startsWith('data:image/') ||
                (item.trim().length > 8000 && !item.trim().contains(' ')))) {
          encontrouFoto = true;
        } else {
          novaLista.add(item);
        }
      }
      out[keyStr] = novaLista;
    } else {
      out[keyStr] = v;
    }
  });

  if (encontrouFoto) {
    out['temFoto'] = true;
  }
  return out;
}

int scoreRascunhoOs(Map<String, dynamic> m) {
  var s = 0;
  if (m['pontos'] is Map) s += (m['pontos'] as Map).length * 4;
  if ((m['relatoCampo'] ?? '').toString().trim().isNotEmpty) s += 3;
  if ((m['falhaDescr'] ?? '').toString().trim().isNotEmpty) s += 2;
  if (m['dados0800'] is Map) {
    for (final v in (m['dados0800'] as Map).values) {
      if (v.toString().trim().isNotEmpty) s++;
    }
  }
  if (m['dadosAcomp'] is Map) {
    for (final v in (m['dadosAcomp'] as Map).values) {
      if (v.toString().trim().isNotEmpty) s++;
    }
  }
  if (m['fotos'] is List) s += (m['fotos'] as List).length * 2;
  if (m['rdsValoresPorTask'] is Map) {
    for (final taskMap in (m['rdsValoresPorTask'] as Map).values) {
      if (taskMap is Map) {
        for (final v in taskMap.values) {
          if (v.toString().trim().isNotEmpty) s += 2;
        }
      }
    }
  }
  if (m['falhasTarefas'] is Map) {
    for (final l in (m['falhasTarefas'] as Map).values) {
      if (l is List) s += l.length * 3;
    }
  }
  if (m['fotosTarefas'] is Map) {
    for (final l in (m['fotosTarefas'] as Map).values) {
      if (l is List) s += l.length * 2;
    }
  }
  if (m['rotaEstados'] is Map) s += (m['rotaEstados'] as Map).length;
  if (m['rotaEstadosAntesPausa'] is Map) s += (m['rotaEstadosAntesPausa'] as Map).length;
  if (m['retornoBase'] is Map &&
      ((m['retornoBase'] as Map)['estado'] ?? '').toString().trim().isNotEmpty) {
    s += 3;
  }
  return s;
}

int _scoreLancamentoRds(Map<String, dynamic> m) {
  final st = (m['status'] ?? 'pendente').toString();
  final base = st == 'enviado' ? 3000 : (st == 'parcial' ? 2000 : 1000);
  final env = (m['enviadosCodigos'] is List) ? (m['enviadosCodigos'] as List).length * 10 : 0;
  var preench = 0;
  if (m['valores'] is Map) {
    for (final v in (m['valores'] as Map).values) {
      if (v is Map && (v['naoTem'] == true || (v['valor'] ?? '').toString().trim().isNotEmpty)) {
        preench++;
      }
    }
  }
  return base + env + preench;
}

DateTime _parseIsoSafe(String? s) =>
    DateTime.tryParse(s ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0);

/// Mescla dois snapshots de cofre sem perda de histórico nem trabalho em andamento.
Map<String, dynamic> mesclarCofres(
  Map<String, dynamic> local,
  Map<String, dynamic> externo, {
  int maxEventos = kMaxEventosHistorico,
}) {
  // 1. Histórico por ID
  final mapHist = <String, Map<String, dynamic>>{};
  for (final src in [externo, local]) {
    final lista = src['historico'] is List ? src['historico'] as List : const [];
    for (final raw in lista) {
      if (raw is! Map) continue;
      final m = Map<String, dynamic>.from(raw);
      final id = (m['id'] ?? '').toString().trim().isNotEmpty
          ? m['id'].toString()
          : '${m['modulo']}_${m['tipo']}_${m['referencia']}_${m['em']}';
      m['id'] = id;
      if (m['detalhes'] is Map) {
        m['detalhes'] = sanitizarDetalhesCompactos(Map<String, dynamic>.from(m['detalhes'] as Map));
      }
      final prev = mapHist[id];
      if (prev == null) {
        mapHist[id] = m;
      } else {
        final prevDetLen = (prev['detalhes'] is Map) ? (prev['detalhes'] as Map).length : 0;
        final newDetLen = (m['detalhes'] is Map) ? (m['detalhes'] as Map).length : 0;
        if (newDetLen >= prevDetLen) {
          mapHist[id] = m;
        }
      }
    }
  }
  final histOrdenado = mapHist.values.toList()
    ..sort((a, b) => (b['em'] ?? '').toString().compareTo((a['em'] ?? '').toString()));
  final histFinal =
      histOrdenado.length > maxEventos ? histOrdenado.sublist(0, maxEventos) : histOrdenado;

  // 2. Rascunhos OS
  final osRasc = <String, dynamic>{};
  for (final src in [externo, local]) {
    final map = src['osRascunhos'];
    if (map is! Map) continue;
    for (final entry in map.entries) {
      if (entry.value is! Map) continue;
      final k = entry.key.toString();
      final m = Map<String, dynamic>.from(entry.value as Map);
      final prev = osRasc[k];
      if (prev == null) {
        osRasc[k] = m;
      } else {
        final prevM = Map<String, dynamic>.from(prev as Map);
        final dtNew = _parseIsoSafe(m['atualizadoEmIso']?.toString());
        final dtPrev = _parseIsoSafe(prevM['atualizadoEmIso']?.toString());
        if (dtNew.isAfter(dtPrev)) {
          osRasc[k] = m;
        } else if (dtNew.isAtSameMomentAs(dtPrev) && scoreRascunhoOs(m) >= scoreRascunhoOs(prevM)) {
          osRasc[k] = m;
        }
      }
    }
  }

  // 3. OS criadas no app (união)
  final criadas = <int>{};
  for (final src in [externo, local]) {
    final l = src['osCriadasApp'] is List ? src['osCriadasApp'] as List : const [];
    for (final e in l) {
      final n = int.tryParse('$e');
      if (n != null && n > 0) criadas.add(n);
    }
  }
  final criadasSorted = criadas.toList()..sort();

  // 4. Ordem OS e Ordem de Tarefas por OS de Rota
  final locOrdem = (local['osOrdem'] is List ? local['osOrdem'] as List : const []).map((e) => '$e').toList();
  final extOrdem = (externo['osOrdem'] is List ? externo['osOrdem'] as List : const []).map((e) => '$e').toList();
  final osOrdem = locOrdem.isNotEmpty ? locOrdem : extOrdem;

  final rotaOrdem = <String, List<String>>{};
  for (final src in [externo, local]) {
    final m = src['ordemTarefasRota'];
    if (m is! Map) continue;
    m.forEach((k, v) {
      if (v is List) {
        final lista = v.map((e) => '$e'.trim()).where((s) => s.isNotEmpty).toList();
        if (lista.isNotEmpty) rotaOrdem[k.toString()] = lista;
      }
    });
  }

  // 5. Lançamentos RDS
  final rdsMap = <String, Map<String, dynamic>>{};
  for (final src in [externo, local]) {
    final l = src['rdsLancamentos'] is List ? src['rdsLancamentos'] as List : const [];
    for (final raw in l) {
      if (raw is! Map) continue;
      final m = Map<String, dynamic>.from(raw);
      final id = (m['id'] ?? '').toString();
      if (id.isEmpty) continue;
      final prev = rdsMap[id];
      if (prev == null || _scoreLancamentoRds(m) >= _scoreLancamentoRds(prev)) {
        rdsMap[id] = m;
      }
    }
  }
  final rdsList = rdsMap.values.toList()
    ..sort((a, b) => (b['criadoEmIso'] ?? b['dataHoraIso'] ?? '')
        .toString()
        .compareTo((a['criadoEmIso'] ?? a['dataHoraIso'] ?? '').toString()));

  // 6. Rascunho contínuo de coleta RDS
  Map<String, dynamic>? rdsRasc;
  final rLoc = local['rdsRascunhoColeta'] is Map
      ? Map<String, dynamic>.from(local['rdsRascunhoColeta'] as Map)
      : null;
  final rExt = externo['rdsRascunhoColeta'] is Map
      ? Map<String, dynamic>.from(externo['rdsRascunhoColeta'] as Map)
      : null;
  if (rLoc != null && rExt != null) {
    final dtL = _parseIsoSafe(rLoc['atualizadoEmIso']?.toString());
    final dtE = _parseIsoSafe(rExt['atualizadoEmIso']?.toString());
    rdsRasc = dtE.isAfter(dtL) ? rExt : rLoc;
  } else {
    rdsRasc = rLoc ?? rExt;
  }

  // 7. Fila Offline e Lixeira de Placas
  final filaMap = <String, Map<String, dynamic>>{};
  for (final src in [externo, local]) {
    final l = src['placasFilaOffline'] is List ? src['placasFilaOffline'] as List : const [];
    for (final raw in l) {
      if (raw is! Map) continue;
      final m = Map<String, dynamic>.from(raw);
      final id = (m['id'] ?? '${m['tipo']}_${m['em']}').toString();
      m['id'] = id;
      filaMap[id] = m;
    }
  }
  final filaList = filaMap.values.toList()
    ..sort((a, b) => (b['em'] ?? '').toString().compareTo((a['em'] ?? '').toString()));

  final lixMap = <String, Map<String, dynamic>>{};
  for (final src in [externo, local]) {
    final l = src['placasLixeira'] is List ? src['placasLixeira'] as List : const [];
    for (final raw in l) {
      if (raw is! Map) continue;
      final m = sanitizarDetalhesCompactos(Map<String, dynamic>.from(raw));
      final id = (m['id'] ?? '${m['tipo']}_${m['tag']}_${m['woNo']}_${m['excluidoEm']}').toString();
      m['id'] = id;
      lixMap[id] = m;
    }
  }
  final lixList = lixMap.values.toList()
    ..sort((a, b) =>
        (b['excluidoEm'] ?? '').toString().compareTo((a['excluidoEm'] ?? '').toString()));

  // 8. Preferências
  final pLoc = local['preferencias'] is Map
      ? Map<String, dynamic>.from(local['preferencias'] as Map)
      : <String, dynamic>{};
  final pExt = externo['preferencias'] is Map
      ? Map<String, dynamic>.from(externo['preferencias'] as Map)
      : <String, dynamic>{};
  Map<String, dynamic> prefsEscolhida;
  if (pLoc.isEmpty && pExt.isNotEmpty) {
    prefsEscolhida = pExt;
  } else if (pExt.isEmpty && pLoc.isNotEmpty) {
    prefsEscolhida = pLoc;
  } else {
    final dtPL = _parseIsoSafe(pLoc['atualizadoEmIso']?.toString());
    final dtPE = _parseIsoSafe(pExt['atualizadoEmIso']?.toString());
    prefsEscolhida = dtPE.isAfter(dtPL) ? pExt : (pLoc.isNotEmpty ? pLoc : pExt);
  }

  // 8b. Catálogo sincronizado de estações RDS do IFS10 (união por SITE::TAG)
  final catMap = <String, Map<String, dynamic>>{};
  for (final src in [externo, local]) {
    final l = src['rdsCatalogoIfs'] is List ? src['rdsCatalogoIfs'] as List : const [];
    for (final raw in l) {
      if (raw is! Map) continue;
      final m = Map<String, dynamic>.from(raw);
      final tag = (m['tagPadrao'] ?? m['id'] ?? '').toString().trim().toUpperCase();
      if (tag.isEmpty) continue;
      final site = (m['site'] ?? 'CGR').toString().trim().toUpperCase();
      final k = '$site::$tag';
      final prev = catMap[k];
      final qtdParams = (m['parametros'] is List) ? (m['parametros'] as List).length : 0;
      final prevParams = (prev?['parametros'] is List) ? (prev!['parametros'] as List).length : -1;
      if (prev == null || qtdParams >= prevParams) {
        catMap[k] = m;
      }
    }
  }
  final catList = catMap.values.toList()
    ..sort((a, b) {
      final sa = (a['site'] ?? 'CGR').toString().compareTo((b['site'] ?? 'CGR').toString());
      if (sa != 0) return sa;
      return (a['tagPadrao'] ?? '').toString().compareTo((b['tagPadrao'] ?? '').toString());
    });

  return {
    'versaoSchema': 2,
    'atualizadoEmIso': DateTime.now().toIso8601String(),
    'preferencias': PreferenciasApp.fromJson(prefsEscolhida).toJson(),
    'historico': histFinal,
    'osRascunhos': osRasc,
    'osCriadasApp': criadasSorted,
    'osOrdem': osOrdem,
    if (rotaOrdem.isNotEmpty) 'ordemTarefasRota': rotaOrdem,
    'rdsLancamentos': rdsList,
    if (rdsRasc != null) 'rdsRascunhoColeta': rdsRasc,
    if (catList.isNotEmpty) 'rdsCatalogoIfs': catList,
    'placasFilaOffline': filaList,
    'placasLixeira': lixList,
  };
}
