import 'formatar_falha_campo.dart';

/// Estado tipado dos 4 pontos de campo (`saida`, `chegada`, `inicioBo`, `fim`),
/// incluindo flags "Não tem" e timestamps reais batidos para controle de edição manual.
class OsPontosDraft {
  final Map<String, String> pontos;
  final Map<String, bool> pontosNaoTem;
  final Map<String, String> pontosBatidos;
  final Map<String, bool> pontosEditadosManual;

  OsPontosDraft({
    Map<String, String>? pontos,
    Map<String, bool>? pontosNaoTem,
    Map<String, String>? pontosBatidos,
    Map<String, bool>? pontosEditadosManual,
  })  : pontos = pontos ?? <String, String>{},
        pontosNaoTem = pontosNaoTem ?? <String, bool>{},
        pontosBatidos = pontosBatidos ?? <String, String>{},
        pontosEditadosManual = pontosEditadosManual ?? <String, bool>{};

  factory OsPontosDraft.fromDynamicMap(Map<String, dynamic> map) {
    final pts = <String, String>{};
    if (map['pontos'] is Map) {
      (map['pontos'] as Map).forEach((k, v) {
        if (v != null && v.toString().isNotEmpty) pts[k.toString()] = v.toString();
      });
    }
    final nt = <String, bool>{};
    if (map['pontosNaoTem'] is Map) {
      (map['pontosNaoTem'] as Map).forEach((k, v) {
        if (v == true) nt[k.toString()] = true;
      });
    }
    final bat = <String, String>{};
    if (map['pontosBatidos'] is Map) {
      (map['pontosBatidos'] as Map).forEach((k, v) {
        if (v != null && v.toString().isNotEmpty) bat[k.toString()] = v.toString();
      });
    }
    final ed = <String, bool>{};
    if (map['pontosEditadosManual'] is Map) {
      (map['pontosEditadosManual'] as Map).forEach((k, v) {
        if (v == true) ed[k.toString()] = true;
      });
    }
    return OsPontosDraft(
      pontos: pts,
      pontosNaoTem: nt,
      pontosBatidos: bat,
      pontosEditadosManual: ed,
    );
  }
}

/// Dados estruturados do protocolo de atendimento 0800 (Emergência).
class OsDados0800Draft {
  final String data;
  final String local;
  final String horaChamada;
  final bool semHoraChamada;
  final String cliente;
  final bool semCliente;
  final String autor;
  final bool semAutor;
  final String telAutor;
  final bool semTelAutor;
  final String ocorrencia;
  final bool semOcorrencia;
  final Map<String, dynamic> extras;

  const OsDados0800Draft({
    this.data = '',
    this.local = 'CGR',
    this.horaChamada = '',
    this.semHoraChamada = false,
    this.cliente = '',
    this.semCliente = false,
    this.autor = '',
    this.semAutor = false,
    this.telAutor = '',
    this.semTelAutor = false,
    this.ocorrencia = '',
    this.semOcorrencia = false,
    this.extras = const {},
  });

  factory OsDados0800Draft.fromMap(Map<String, dynamic>? m) {
    final map = m ?? const <String, dynamic>{};
    const conhecidas = {
      'data',
      'local',
      'horaChamada',
      'semHoraChamada',
      'cliente',
      'semCliente',
      'autor',
      'semAutor',
      'telAutor',
      'semTelAutor',
      'ocorrencia',
      'semOcorrencia',
    };
    final ext = <String, dynamic>{};
    map.forEach((k, v) {
      if (!conhecidas.contains(k)) ext[k] = v;
    });
    return OsDados0800Draft(
      data: (map['data'] ?? '').toString(),
      local: (map['local'] ?? 'CGR').toString(),
      horaChamada: (map['horaChamada'] ?? '').toString(),
      semHoraChamada: map['semHoraChamada'] == true,
      cliente: (map['cliente'] ?? '').toString(),
      semCliente: map['semCliente'] == true,
      autor: (map['autor'] ?? '').toString(),
      semAutor: map['semAutor'] == true,
      telAutor: (map['telAutor'] ?? '').toString(),
      semTelAutor: map['semTelAutor'] == true,
      ocorrencia: (map['ocorrencia'] ?? '').toString(),
      semOcorrencia: map['semOcorrencia'] == true,
      extras: ext,
    );
  }

  Map<String, dynamic> toMap() => {
        ...extras,
        if (data.isNotEmpty) 'data': data,
        if (local.isNotEmpty) 'local': local,
        if (horaChamada.isNotEmpty) 'horaChamada': horaChamada,
        if (semHoraChamada) 'semHoraChamada': true,
        if (cliente.isNotEmpty) 'cliente': cliente,
        if (semCliente) 'semCliente': true,
        if (autor.isNotEmpty) 'autor': autor,
        if (semAutor) 'semAutor': true,
        if (telAutor.isNotEmpty) 'telAutor': telAutor,
        if (semTelAutor) 'semTelAutor': true,
        if (ocorrencia.isNotEmpty) 'ocorrencia': ocorrencia,
        if (semOcorrencia) 'semOcorrencia': true,
      };
}

/// Dados estruturados do protocolo de Acompanhamento / Obra.
class OsDadosAcompDraft {
  final String data;
  final String endereco;
  final String situacao;
  final String tipoManut;
  final String estagio;
  final Map<String, dynamic> extras;

  const OsDadosAcompDraft({
    this.data = '',
    this.endereco = '',
    this.situacao = 'Acompanhamento',
    this.tipoManut = 'ACOMP',
    this.estagio = 'S_DANO',
    this.extras = const {},
  });

  factory OsDadosAcompDraft.fromMap(Map<String, dynamic>? m) {
    final map = m ?? const <String, dynamic>{};
    const conhecidas = {'data', 'endereco', 'situacao', 'tipoManut', 'estagio'};
    final ext = <String, dynamic>{};
    map.forEach((k, v) {
      if (!conhecidas.contains(k)) ext[k] = v;
    });
    return OsDadosAcompDraft(
      data: (map['data'] ?? '').toString(),
      endereco: (map['endereco'] ?? '').toString(),
      situacao: (map['situacao'] ?? 'Acompanhamento').toString(),
      tipoManut: (map['tipoManut'] ?? 'ACOMP').toString(),
      estagio: (map['estagio'] ?? 'S_DANO').toString(),
      extras: ext,
    );
  }

  Map<String, dynamic> toMap() => {
        ...extras,
        if (data.isNotEmpty) 'data': data,
        if (endereco.isNotEmpty) 'endereco': endereco,
        if (situacao.isNotEmpty) 'situacao': situacao,
        if (tipoManut.isNotEmpty) 'tipoManut': tipoManut,
        if (estagio.isNotEmpty) 'estagio': estagio,
      };
}

/// Representação fortemente tipada do rascunho de uma OS / Rota no cofre local.
///
/// Substitui os acessos soltos a `Map<String, dynamic>` em serialização e restauração,
/// preservando compatibilidade bidirecional via [fromMap], [toStorageJson] e [toRuntimeMap].
class OsDraft {
  final String tecnicoNome;
  final OsPontosDraft pontosDraft;
  final List<FotoMovelAnexada> fotos;
  final bool is0800;
  final bool isAcomp;
  final OsDados0800Draft dados0800;
  final OsDadosAcompDraft dadosAcomp;
  final String relatoCampo;
  final bool semRelato;
  final String falhaDescr;
  final String ultimoTextoEnviado;
  final int? tarefaSel;
  final Map<String, String> rotaEstados;
  final Map<String, String> rotaEstadosAntesPausa;
  final Map<String, Map<String, dynamic>> rdsValoresPorTask;
  final Map<String, List<String>> falhasTarefas;
  final Map<String, List<FotoMovelAnexada>> fotosTarefas;
  final Set<String> faltantes;
  final String tipoServicoOverride;
  final Map<String, dynamic> retornoBase;

  const OsDraft({
    this.tecnicoNome = '',
    required this.pontosDraft,
    this.fotos = const [],
    this.is0800 = false,
    this.isAcomp = false,
    this.dados0800 = const OsDados0800Draft(),
    this.dadosAcomp = const OsDadosAcompDraft(),
    this.relatoCampo = '',
    this.semRelato = false,
    this.falhaDescr = '',
    this.ultimoTextoEnviado = '',
    this.tarefaSel,
    this.rotaEstados = const {},
    this.rotaEstadosAntesPausa = const {},
    this.rdsValoresPorTask = const {},
    this.falhasTarefas = const {},
    this.fotosTarefas = const {},
    this.faltantes = const {},
    this.tipoServicoOverride = '',
    this.retornoBase = const {},
  });

  factory OsDraft.fromMap(Map<String, dynamic> m) {
    final ptsDraft = OsPontosDraft.fromDynamicMap(m);

    final fotos = <FotoMovelAnexada>[];
    if (m['fotos'] is List) {
      for (final f in m['fotos'] as List) {
        if (f is FotoMovelAnexada) {
          fotos.add(f);
        } else if (f is Map) {
          fotos.add(FotoMovelAnexada.fromJson(Map<String, dynamic>.from(f)));
        }
      }
    }

    final rotaEstados = <String, String>{};
    if (m['rotaEstados'] is Map) {
      (m['rotaEstados'] as Map).forEach((rk, rv) {
        if (rv != null) rotaEstados[rk.toString()] = rv.toString();
      });
    }

    final rotaEstadosAntesPausa = <String, String>{};
    if (m['rotaEstadosAntesPausa'] is Map) {
      (m['rotaEstadosAntesPausa'] as Map).forEach((rk, rv) {
        if (rv != null) rotaEstadosAntesPausa[rk.toString()] = rv.toString();
      });
    }

    final rdsValoresPorTask = <String, Map<String, dynamic>>{};
    if (m['rdsValoresPorTask'] is Map) {
      (m['rdsValoresPorTask'] as Map).forEach((tk, tv) {
        if (tv is Map) {
          rdsValoresPorTask[tk.toString()] = Map<String, dynamic>.from(tv);
        }
      });
    }

    final falhasTarefas = <String, List<String>>{};
    if (m['falhasTarefas'] is Map) {
      (m['falhasTarefas'] as Map).forEach((fk, fv) {
        if (fv is List) {
          falhasTarefas[fk.toString()] = fv.map((e) => e.toString()).toList();
        }
      });
    }

    final fotosTarefas = <String, List<FotoMovelAnexada>>{};
    if (m['fotosTarefas'] is Map) {
      (m['fotosTarefas'] as Map).forEach((fk, fv) {
        if (fv is List) {
          fotosTarefas[fk.toString()] = [
            for (final item in fv)
              if (item is FotoMovelAnexada)
                item
              else if (item is Map)
                FotoMovelAnexada.fromJson(Map<String, dynamic>.from(item)),
          ];
        }
      });
    }

    final faltantes = <String>{};
    if (m['faltantes'] is Set) {
      for (final x in m['faltantes'] as Set) {
        faltantes.add(x.toString());
      }
    } else if (m['faltantes'] is List) {
      for (final x in m['faltantes'] as List) {
        faltantes.add(x.toString());
      }
    }

    return OsDraft(
      tecnicoNome: (m['tecnicoNome'] ?? '').toString(),
      pontosDraft: ptsDraft,
      fotos: fotos,
      is0800: m['is0800'] == true,
      isAcomp: m['isAcomp'] == true,
      dados0800: OsDados0800Draft.fromMap(
        m['dados0800'] is Map ? Map<String, dynamic>.from(m['dados0800'] as Map) : null,
      ),
      dadosAcomp: OsDadosAcompDraft.fromMap(
        m['dadosAcomp'] is Map ? Map<String, dynamic>.from(m['dadosAcomp'] as Map) : null,
      ),
      relatoCampo: (m['relatoCampo'] ?? '').toString(),
      semRelato: m['semRelato'] == true,
      falhaDescr: (m['falhaDescr'] ?? '').toString(),
      ultimoTextoEnviado: (m['ultimoTextoEnviado'] ?? '').toString(),
      tarefaSel: m['tarefaSel'] is int ? m['tarefaSel'] as int : int.tryParse('${m['tarefaSel'] ?? ''}'),
      rotaEstados: rotaEstados,
      rotaEstadosAntesPausa: rotaEstadosAntesPausa,
      rdsValoresPorTask: rdsValoresPorTask,
      falhasTarefas: falhasTarefas,
      fotosTarefas: fotosTarefas,
      faltantes: faltantes,
      tipoServicoOverride: (m['tipoServicoOverride'] ?? '').toString().trim(),
      retornoBase: m['retornoBase'] is Map
          ? Map<String, dynamic>.from(m['retornoBase'] as Map)
          : const {},
    );
  }

  /// Mapa vivo usado em runtime pelos widgets de OS e Rota.
  Map<String, dynamic> toRuntimeMap() => {
        'tecnicoNome': tecnicoNome,
        'pontos': Map<String, String>.from(pontosDraft.pontos),
        'pontosNaoTem': Map<String, bool>.from(pontosDraft.pontosNaoTem),
        'pontosBatidos': Map<String, String>.from(pontosDraft.pontosBatidos),
        'pontosEditadosManual': Map<String, bool>.from(pontosDraft.pontosEditadosManual),
        'fotos': List<FotoMovelAnexada>.from(fotos),
        'is0800': is0800,
        'isAcomp': isAcomp,
        'dados0800': dados0800.toMap(),
        'dadosAcomp': dadosAcomp.toMap(),
        'relatoCampo': relatoCampo,
        'semRelato': semRelato,
        'falhaDescr': falhaDescr,
        'ultimoTextoEnviado': ultimoTextoEnviado,
        'tarefaSel': tarefaSel,
        'rotaEstados': Map<String, String>.from(rotaEstados),
        'rotaEstadosAntesPausa': Map<String, String>.from(rotaEstadosAntesPausa),
        'rdsValoresPorTask': {
          for (final e in rdsValoresPorTask.entries) e.key: Map<String, dynamic>.from(e.value),
        },
        'falhasTarefas': {
          for (final e in falhasTarefas.entries) e.key: List<String>.from(e.value),
        },
        'fotosTarefas': {
          for (final e in fotosTarefas.entries) e.key: List<FotoMovelAnexada>.from(e.value),
        },
        'faltantes': Set<String>.from(faltantes),
        'tipoServicoOverride': tipoServicoOverride,
        'retornoBase': Map<String, dynamic>.from(retornoBase),
      };

  /// Mapa pronto para persistência JSON no cofre criptografado.
  Map<String, dynamic> toStorageJson({DateTime? atualizadoEm}) => {
        'atualizadoEmIso': (atualizadoEm ?? DateTime.now()).toIso8601String(),
        'tecnicoNome': tecnicoNome,
        'pontos': pontosDraft.pontos,
        'pontosNaoTem': pontosDraft.pontosNaoTem,
        'pontosBatidos': pontosDraft.pontosBatidos,
        'pontosEditadosManual': pontosDraft.pontosEditadosManual,
        'fotos': fotos.map((f) => f.toJson()).toList(),
        'is0800': is0800,
        'isAcomp': isAcomp,
        'dados0800': dados0800.toMap(),
        'dadosAcomp': dadosAcomp.toMap(),
        'relatoCampo': relatoCampo,
        'semRelato': semRelato,
        'falhaDescr': falhaDescr,
        'ultimoTextoEnviado': ultimoTextoEnviado,
        'tarefaSel': tarefaSel,
        'rotaEstados': rotaEstados,
        if (rotaEstadosAntesPausa.isNotEmpty) 'rotaEstadosAntesPausa': rotaEstadosAntesPausa,
        'rdsValoresPorTask': rdsValoresPorTask,
        'falhasTarefas': falhasTarefas,
        'fotosTarefas': {
          for (final e in fotosTarefas.entries) e.key: e.value.map((f) => f.toJson()).toList(),
        },
        if (tipoServicoOverride.isNotEmpty) 'tipoServicoOverride': tipoServicoOverride,
        if (retornoBase.isNotEmpty) 'retornoBase': retornoBase,
      };

  bool get temAndamento =>
      pontosDraft.pontos.values.any((v) => v.trim().isNotEmpty) ||
      pontosDraft.pontosNaoTem.values.any((v) => v) ||
      relatoCampo.trim().isNotEmpty ||
      semRelato ||
      fotos.isNotEmpty ||
      falhasTarefas.values.any((l) => l.isNotEmpty) ||
      fotosTarefas.values.any((l) => l.isNotEmpty) ||
      rdsValoresPorTask.values.any((m) => m.isNotEmpty) ||
      retornoBase.isNotEmpty;
}
