import '../../medidas_rds/domain/estacoes_primordiais.dart';
import 'formatar_falha_campo.dart';

class FotoLocalPendente {
  final String idLocal;
  final String destino; // 'os' | 'tarefa'
  final String tarefaLocalId;
  final String localPath;
  final String nomeArquivo;
  final String shaHash;
  final int tamanhoBytes;
  final int? itemIdRemoto;
  final bool enviada;
  final String criadoEmIso;
  final String? erroUltimo;

  const FotoLocalPendente({
    required this.idLocal,
    required this.destino,
    this.tarefaLocalId = 'TAR_1',
    required this.localPath,
    required this.nomeArquivo,
    required this.shaHash,
    this.tamanhoBytes = 0,
    this.itemIdRemoto,
    this.enviada = false,
    required this.criadoEmIso,
    this.erroUltimo,
  });

  FotoLocalPendente copyWith({
    int? itemIdRemoto,
    bool? enviada,
    String? erroUltimo,
    bool limparErro = false,
  }) =>
      FotoLocalPendente(
        idLocal: idLocal,
        destino: destino,
        tarefaLocalId: tarefaLocalId,
        localPath: localPath,
        nomeArquivo: nomeArquivo,
        shaHash: shaHash,
        tamanhoBytes: tamanhoBytes,
        itemIdRemoto: itemIdRemoto ?? this.itemIdRemoto,
        enviada: enviada ?? this.enviada,
        criadoEmIso: criadoEmIso,
        erroUltimo: limparErro ? null : (erroUltimo ?? this.erroUltimo),
      );

  Map<String, dynamic> toJson() => {
        'idLocal': idLocal,
        'destino': destino,
        'tarefaLocalId': tarefaLocalId,
        'localPath': localPath,
        'nomeArquivo': nomeArquivo,
        'shaHash': shaHash,
        'tamanhoBytes': tamanhoBytes,
        if (itemIdRemoto != null) 'itemIdRemoto': itemIdRemoto,
        'enviada': enviada,
        'criadoEmIso': criadoEmIso,
        if (erroUltimo != null) 'erroUltimo': erroUltimo,
      };

  factory FotoLocalPendente.fromJson(Map<String, dynamic> j) => FotoLocalPendente(
        idLocal: (j['idLocal'] ?? '').toString(),
        destino: (j['destino'] ?? 'os').toString(),
        tarefaLocalId: (j['tarefaLocalId'] ?? 'TAR_1').toString(),
        localPath: (j['localPath'] ?? '').toString(),
        nomeArquivo: (j['nomeArquivo'] ?? '').toString(),
        shaHash: (j['shaHash'] ?? '').toString(),
        tamanhoBytes: int.tryParse('${j['tamanhoBytes'] ?? 0}') ?? 0,
        itemIdRemoto: j['itemIdRemoto'] == null ? null : int.tryParse('${j['itemIdRemoto']}'),
        enviada: j['enviada'] == true,
        criadoEmIso: (j['criadoEmIso'] ?? '').toString(),
        erroUltimo: j['erroUltimo']?.toString(),
      );
}

class TarefaOfflineLocal {
  final String localId;
  final int orderNo;
  final String description;
  final String actualObjectId;
  final List<String> falhasPainel;
  final int? remoteTaskSeq;
  final bool createdRemote;

  const TarefaOfflineLocal({
    required this.localId,
    required this.orderNo,
    required this.description,
    this.actualObjectId = '',
    this.falhasPainel = const [],
    this.remoteTaskSeq,
    this.createdRemote = false,
  });

  TarefaOfflineLocal copyWith({
    String? description,
    String? actualObjectId,
    List<String>? falhasPainel,
    int? remoteTaskSeq,
    bool? createdRemote,
  }) =>
      TarefaOfflineLocal(
        localId: localId,
        orderNo: orderNo,
        description: description ?? this.description,
        actualObjectId: actualObjectId ?? this.actualObjectId,
        falhasPainel: falhasPainel ?? this.falhasPainel,
        remoteTaskSeq: remoteTaskSeq ?? this.remoteTaskSeq,
        createdRemote: createdRemote ?? this.createdRemote,
      );

  Map<String, dynamic> toJson() => {
        'localId': localId,
        'orderNo': orderNo,
        'description': description,
        'actualObjectId': actualObjectId,
        'falhasPainel': falhasPainel,
        if (remoteTaskSeq != null) 'remoteTaskSeq': remoteTaskSeq,
        'createdRemote': createdRemote,
      };

  factory TarefaOfflineLocal.fromJson(Map<String, dynamic> j) => TarefaOfflineLocal(
        localId: (j['localId'] ?? 'TAR_1').toString(),
        orderNo: int.tryParse('${j['orderNo'] ?? 10}') ?? 10,
        description: (j['description'] ?? '').toString(),
        actualObjectId: (j['actualObjectId'] ?? '').toString(),
        falhasPainel: (j['falhasPainel'] is List ? j['falhasPainel'] as List : const [])
            .map((e) => e.toString())
            .toList(),
        remoteTaskSeq: j['remoteTaskSeq'] == null ? null : int.tryParse('${j['remoteTaskSeq']}'),
        createdRemote: j['createdRemote'] == true,
      );
}

class OsSyncCheckpoint {
  final int? remoteWoNo;
  final int? remoteTaskSeqPrincipal;
  final int? remoteExecSeqPrincipal;
  final bool errDescrLoGravada;
  final Map<String, bool> notasTarefasGravadas;
  final bool medidasEnviadas;
  final bool horariosConcluidos;
  final String ultimaEtapaNome;
  final int etapaAtual;
  final int totalEtapas;
  final String? ultimoErro;

  const OsSyncCheckpoint({
    this.remoteWoNo,
    this.remoteTaskSeqPrincipal,
    this.remoteExecSeqPrincipal,
    this.errDescrLoGravada = false,
    this.notasTarefasGravadas = const {},
    this.medidasEnviadas = false,
    this.horariosConcluidos = false,
    this.ultimaEtapaNome = '',
    this.etapaAtual = 0,
    this.totalEtapas = 7,
    this.ultimoErro,
  });

  OsSyncCheckpoint copyWith({
    int? remoteWoNo,
    int? remoteTaskSeqPrincipal,
    int? remoteExecSeqPrincipal,
    bool? errDescrLoGravada,
    Map<String, bool>? notasTarefasGravadas,
    bool? medidasEnviadas,
    bool? horariosConcluidos,
    String? ultimaEtapaNome,
    int? etapaAtual,
    int? totalEtapas,
    String? ultimoErro,
    bool limparErro = false,
  }) =>
      OsSyncCheckpoint(
        remoteWoNo: remoteWoNo ?? this.remoteWoNo,
        remoteTaskSeqPrincipal: remoteTaskSeqPrincipal ?? this.remoteTaskSeqPrincipal,
        remoteExecSeqPrincipal: remoteExecSeqPrincipal ?? this.remoteExecSeqPrincipal,
        errDescrLoGravada: errDescrLoGravada ?? this.errDescrLoGravada,
        notasTarefasGravadas: notasTarefasGravadas ?? this.notasTarefasGravadas,
        medidasEnviadas: medidasEnviadas ?? this.medidasEnviadas,
        horariosConcluidos: horariosConcluidos ?? this.horariosConcluidos,
        ultimaEtapaNome: ultimaEtapaNome ?? this.ultimaEtapaNome,
        etapaAtual: etapaAtual ?? this.etapaAtual,
        totalEtapas: totalEtapas ?? this.totalEtapas,
        ultimoErro: limparErro ? null : (ultimoErro ?? this.ultimoErro),
      );

  Map<String, dynamic> toJson() => {
        if (remoteWoNo != null) 'remoteWoNo': remoteWoNo,
        if (remoteTaskSeqPrincipal != null) 'remoteTaskSeqPrincipal': remoteTaskSeqPrincipal,
        if (remoteExecSeqPrincipal != null) 'remoteExecSeqPrincipal': remoteExecSeqPrincipal,
        'errDescrLoGravada': errDescrLoGravada,
        'notasTarefasGravadas': notasTarefasGravadas,
        'medidasEnviadas': medidasEnviadas,
        'horariosConcluidos': horariosConcluidos,
        'ultimaEtapaNome': ultimaEtapaNome,
        'etapaAtual': etapaAtual,
        'totalEtapas': totalEtapas,
        if (ultimoErro != null) 'ultimoErro': ultimoErro,
      };

  factory OsSyncCheckpoint.fromJson(Map<String, dynamic> j) {
    final notas = <String, bool>{};
    if (j['notasTarefasGravadas'] is Map) {
      (j['notasTarefasGravadas'] as Map).forEach((k, v) {
        notas[k.toString()] = v == true;
      });
    }
    return OsSyncCheckpoint(
      remoteWoNo: j['remoteWoNo'] == null ? null : int.tryParse('${j['remoteWoNo']}'),
      remoteTaskSeqPrincipal:
          j['remoteTaskSeqPrincipal'] == null ? null : int.tryParse('${j['remoteTaskSeqPrincipal']}'),
      remoteExecSeqPrincipal:
          j['remoteExecSeqPrincipal'] == null ? null : int.tryParse('${j['remoteExecSeqPrincipal']}'),
      errDescrLoGravada: j['errDescrLoGravada'] == true,
      notasTarefasGravadas: notas,
      medidasEnviadas: j['medidasEnviadas'] == true,
      horariosConcluidos: j['horariosConcluidos'] == true,
      ultimaEtapaNome: (j['ultimaEtapaNome'] ?? '').toString(),
      etapaAtual: int.tryParse('${j['etapaAtual'] ?? 0}') ?? 0,
      totalEtapas: int.tryParse('${j['totalEtapas'] ?? 7}') ?? 7,
      ultimoErro: j['ultimoErro']?.toString(),
    );
  }
}

class OsOfflineRegistro {
  final String localId; // OFF-AAAAMMDD-HHMMSS
  final String criadoEmIso;
  final String atualizadoEmIso;
  final ModoAberturaOs modoAbertura;
  final String diretriz;
  final String workTypeId;
  final String orgCode;
  final String site;
  final String mchCode;
  final String obsInicial;
  final String situacaoAcomp;
  final String priorityId;
  final bool enviarParaMeuCelular;
  final TecnicoMovel tecnico;
  final Map<String, dynamic> dados0800;
  final Map<String, dynamic> dadosAcomp;
  final Map<String, String> pontos;
  final Map<String, bool> pontosNaoTem;
  final Map<String, String> pontosBatidos;
  final Map<String, bool> pontosEditadosManual;
  final String relatoCampo;
  final bool semRelato;
  final List<TarefaOfflineLocal> tarefas;
  final List<FotoLocalPendente> fotos;
  final LancamentoRdsOffline? medidaVinculada;
  final bool finalizadaOffline;
  final String statusSync; // 'aguardando' | 'sincronizando' | 'parcial' | 'erro' | 'sincronizada'
  final OsSyncCheckpoint checkpoint;

  const OsOfflineRegistro({
    required this.localId,
    required this.criadoEmIso,
    required this.atualizadoEmIso,
    required this.modoAbertura,
    required this.diretriz,
    required this.workTypeId,
    required this.orgCode,
    required this.site,
    this.mchCode = '',
    this.obsInicial = '',
    this.situacaoAcomp = 'Acompanhamento',
    this.priorityId = '',
    this.enviarParaMeuCelular = true,
    required this.tecnico,
    this.dados0800 = const {},
    this.dadosAcomp = const {},
    this.pontos = const {},
    this.pontosNaoTem = const {},
    this.pontosBatidos = const {},
    this.pontosEditadosManual = const {},
    this.relatoCampo = '',
    this.semRelato = false,
    this.tarefas = const [],
    this.fotos = const [],
    this.medidaVinculada,
    this.finalizadaOffline = false,
    this.statusSync = 'aguardando',
    this.checkpoint = const OsSyncCheckpoint(),
  });

  static String gerarIdLocal([DateTime? ref]) {
    final dt = ref ?? DateTime.now();
    String p2(int n) => n.toString().padLeft(2, '0');
    final ms = (dt.millisecond ~/ 10).toString().padLeft(2, '0');
    return 'OFF-${dt.year}${p2(dt.month)}${p2(dt.day)}-${p2(dt.hour)}${p2(dt.minute)}${p2(dt.second)}$ms';
  }

  OsOfflineRegistro copyWith({
    String? atualizadoEmIso,
    ModoAberturaOs? modoAbertura,
    String? diretriz,
    String? workTypeId,
    String? orgCode,
    String? site,
    String? obsInicial,
    String? situacaoAcomp,
    TecnicoMovel? tecnico,
    Map<String, dynamic>? dados0800,
    Map<String, dynamic>? dadosAcomp,
    Map<String, String>? pontos,
    Map<String, bool>? pontosNaoTem,
    Map<String, String>? pontosBatidos,
    Map<String, bool>? pontosEditadosManual,
    String? relatoCampo,
    bool? semRelato,
    List<TarefaOfflineLocal>? tarefas,
    List<FotoLocalPendente>? fotos,
    LancamentoRdsOffline? medidaVinculada,
    bool? finalizadaOffline,
    String? statusSync,
    OsSyncCheckpoint? checkpoint,
  }) =>
      OsOfflineRegistro(
        localId: localId,
        criadoEmIso: criadoEmIso,
        atualizadoEmIso: atualizadoEmIso ?? DateTime.now().toIso8601String(),
        modoAbertura: modoAbertura ?? this.modoAbertura,
        diretriz: diretriz ?? this.diretriz,
        workTypeId: workTypeId ?? this.workTypeId,
        orgCode: orgCode ?? this.orgCode,
        site: site ?? this.site,
        mchCode: mchCode,
        obsInicial: obsInicial ?? this.obsInicial,
        situacaoAcomp: situacaoAcomp ?? this.situacaoAcomp,
        priorityId: priorityId,
        enviarParaMeuCelular: enviarParaMeuCelular,
        tecnico: tecnico ?? this.tecnico,
        dados0800: dados0800 ?? this.dados0800,
        dadosAcomp: dadosAcomp ?? this.dadosAcomp,
        pontos: pontos ?? this.pontos,
        pontosNaoTem: pontosNaoTem ?? this.pontosNaoTem,
        pontosBatidos: pontosBatidos ?? this.pontosBatidos,
        pontosEditadosManual: pontosEditadosManual ?? this.pontosEditadosManual,
        relatoCampo: relatoCampo ?? this.relatoCampo,
        semRelato: semRelato ?? this.semRelato,
        tarefas: tarefas ?? this.tarefas,
        fotos: fotos ?? this.fotos,
        medidaVinculada: medidaVinculada ?? this.medidaVinculada,
        finalizadaOffline: finalizadaOffline ?? this.finalizadaOffline,
        statusSync: statusSync ?? this.statusSync,
        checkpoint: checkpoint ?? this.checkpoint,
      );

  Map<String, dynamic> toJson() => {
        'localId': localId,
        'criadoEmIso': criadoEmIso,
        'atualizadoEmIso': atualizadoEmIso,
        'modoAbertura': modoAbertura.name,
        'diretriz': diretriz,
        'workTypeId': workTypeId,
        'orgCode': orgCode,
        'site': site,
        'mchCode': mchCode,
        'obsInicial': obsInicial,
        'situacaoAcomp': situacaoAcomp,
        'priorityId': priorityId,
        'enviarParaMeuCelular': enviarParaMeuCelular,
        'tecnico': tecnico.toJson(),
        'dados0800': dados0800,
        'dadosAcomp': dadosAcomp,
        'pontos': pontos,
        'pontosNaoTem': pontosNaoTem,
        'pontosBatidos': pontosBatidos,
        'pontosEditadosManual': pontosEditadosManual,
        'relatoCampo': relatoCampo,
        'semRelato': semRelato,
        'tarefas': tarefas.map((t) => t.toJson()).toList(),
        'fotos': fotos.map((f) => f.toJson()).toList(),
        if (medidaVinculada != null) 'medidaVinculada': medidaVinculada!.toJson(),
        'finalizadaOffline': finalizadaOffline,
        'statusSync': statusSync,
        'checkpoint': checkpoint.toJson(),
      };

  factory OsOfflineRegistro.fromJson(Map<String, dynamic> j) {
    final modoStr = (j['modoAbertura'] ?? 'chamado0800').toString();
    final modo = ModoAberturaOs.values.firstWhere(
      (e) => e.name == modoStr,
      orElse: () => ModoAberturaOs.chamado0800,
    );
    Map<String, String> strMap(dynamic raw) {
      final out = <String, String>{};
      if (raw is Map) raw.forEach((k, v) => out[k.toString()] = v.toString());
      return out;
    }

    Map<String, bool> boolMap(dynamic raw) {
      final out = <String, bool>{};
      if (raw is Map) raw.forEach((k, v) => out[k.toString()] = v == true);
      return out;
    }

    return OsOfflineRegistro(
      localId: (j['localId'] ?? '').toString(),
      criadoEmIso: (j['criadoEmIso'] ?? '').toString(),
      atualizadoEmIso: (j['atualizadoEmIso'] ?? '').toString(),
      modoAbertura: modo,
      diretriz: (j['diretriz'] ?? '').toString(),
      workTypeId: (j['workTypeId'] ?? '0800').toString(),
      orgCode: (j['orgCode'] ?? 'OCGR').toString(),
      site: (j['site'] ?? 'CGR').toString(),
      mchCode: (j['mchCode'] ?? '').toString(),
      obsInicial: (j['obsInicial'] ?? '').toString(),
      situacaoAcomp: (j['situacaoAcomp'] ?? 'Acompanhamento').toString(),
      priorityId: (j['priorityId'] ?? '').toString(),
      enviarParaMeuCelular: j['enviarParaMeuCelular'] != false,
      tecnico: j['tecnico'] is Map
          ? TecnicoMovel.fromJson(Map<String, dynamic>.from(j['tecnico'] as Map))
          : const TecnicoMovel(
              site: 'CGR',
              orgCode: 'OCGR',
              company: 'MSGAS',
              employeeId: '',
              resourceId: 'OFFLINE',
              resourceSeq: 0,
            ),
      dados0800: j['dados0800'] is Map ? Map<String, dynamic>.from(j['dados0800'] as Map) : const {},
      dadosAcomp: j['dadosAcomp'] is Map ? Map<String, dynamic>.from(j['dadosAcomp'] as Map) : const {},
      pontos: strMap(j['pontos']),
      pontosNaoTem: boolMap(j['pontosNaoTem']),
      pontosBatidos: strMap(j['pontosBatidos']),
      pontosEditadosManual: boolMap(j['pontosEditadosManual']),
      relatoCampo: (j['relatoCampo'] ?? '').toString(),
      semRelato: j['semRelato'] == true,
      tarefas: (j['tarefas'] is List ? j['tarefas'] as List : const [])
          .whereType<Map>()
          .map((t) => TarefaOfflineLocal.fromJson(Map<String, dynamic>.from(t)))
          .toList(),
      fotos: (j['fotos'] is List ? j['fotos'] as List : const [])
          .whereType<Map>()
          .map((f) => FotoLocalPendente.fromJson(Map<String, dynamic>.from(f)))
          .toList(),
      medidaVinculada: j['medidaVinculada'] is Map
          ? LancamentoRdsOffline.fromJson(Map<String, dynamic>.from(j['medidaVinculada'] as Map))
          : null,
      finalizadaOffline: j['finalizadaOffline'] == true,
      statusSync: (j['statusSync'] ?? 'aguardando').toString(),
      checkpoint: j['checkpoint'] is Map
          ? OsSyncCheckpoint.fromJson(Map<String, dynamic>.from(j['checkpoint'] as Map))
          : const OsSyncCheckpoint(),
    );
  }
}

class OsFilaSnapshot {
  final String atualizadoEmIso;
  final TecnicoMovel tecnico;
  final List<OrdemMovelItem> ordens;

  const OsFilaSnapshot({
    required this.atualizadoEmIso,
    required this.tecnico,
    required this.ordens,
  });

  Map<String, dynamic> toJson() => {
        'atualizadoEmIso': atualizadoEmIso,
        'tecnico': tecnico.toJson(),
        'ordens': ordens.map((o) => o.toJson()).toList(),
      };

  factory OsFilaSnapshot.fromJson(Map<String, dynamic> j) => OsFilaSnapshot(
        atualizadoEmIso: (j['atualizadoEmIso'] ?? '').toString(),
        tecnico: j['tecnico'] is Map
            ? TecnicoMovel.fromJson(Map<String, dynamic>.from(j['tecnico'] as Map))
            : const TecnicoMovel(
                site: 'CGR',
                orgCode: 'OCGR',
                company: 'MSGAS',
                employeeId: '',
                resourceId: '',
                resourceSeq: 0,
              ),
        ordens: (j['ordens'] is List ? j['ordens'] as List : const [])
            .whereType<Map>()
            .map((o) => OrdemMovelItem.fromJson(Map<String, dynamic>.from(o)))
            .toList(),
      );
}
