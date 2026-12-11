enum SyncJobTipo {
  criarOs,
  rotaPonto,
  osMovelPonto,
  rotaMedida,
  rdsAvulso,
  notaInspecaoTarefa,
  trocaLacre,
  fotoOs,
  fotoTarefa,
  pdfOs,
  rotaConcluirEstacao,
  osMovelConcluir,
}

enum SyncJobEstrategiaReconciliacao {
  consultarOsPorChaveNatural,
  consultarMedicaoPorTimestamp,
  idempotentePorEstadoAtual,
  idempotentePorEtapaOuNota,
}

extension SyncJobTipoX on SyncJobTipo {
  /// Garante ordem determinística de dependências ao sincronizar alterações offline.
  int get prioridadeDependencia {
    switch (this) {
      case SyncJobTipo.criarOs:
        return 1;
      case SyncJobTipo.rotaPonto:
      case SyncJobTipo.osMovelPonto:
        return 10;
      case SyncJobTipo.rotaMedida:
        return 20;
      case SyncJobTipo.rdsAvulso:
        return 25;
      case SyncJobTipo.notaInspecaoTarefa:
        return 30;
      case SyncJobTipo.trocaLacre:
        return 35;
      case SyncJobTipo.fotoOs:
      case SyncJobTipo.fotoTarefa:
        return 40;
      case SyncJobTipo.pdfOs:
        return 42;
      case SyncJobTipo.rotaConcluirEstacao:
        return 50;
      case SyncJobTipo.osMovelConcluir:
        return 60;
    }
  }

  /// Indica jobs que criam novos registros no IFS10 e exigem reconciliação se interrompidos.
  bool get ehJobCriacao =>
      this == SyncJobTipo.criarOs ||
      this == SyncJobTipo.rotaMedida ||
      this == SyncJobTipo.rdsAvulso;

  /// Estratégia obrigatória de reconciliação pós-crash declarada por tipo (`ARQ-14`).
  SyncJobEstrategiaReconciliacao get estrategiaReconciliacao {
    switch (this) {
      case SyncJobTipo.criarOs:
        return SyncJobEstrategiaReconciliacao.consultarOsPorChaveNatural;
      case SyncJobTipo.rotaMedida:
      case SyncJobTipo.rdsAvulso:
        return SyncJobEstrategiaReconciliacao.consultarMedicaoPorTimestamp;
      case SyncJobTipo.rotaPonto:
      case SyncJobTipo.osMovelPonto:
      case SyncJobTipo.rotaConcluirEstacao:
      case SyncJobTipo.osMovelConcluir:
        return SyncJobEstrategiaReconciliacao.idempotentePorEstadoAtual;
      case SyncJobTipo.notaInspecaoTarefa:
      case SyncJobTipo.trocaLacre:
      case SyncJobTipo.fotoOs:
      case SyncJobTipo.fotoTarefa:
      case SyncJobTipo.pdfOs:
        return SyncJobEstrategiaReconciliacao.idempotentePorEtapaOuNota;
    }
  }
}

enum SyncJobStatus { pendente, emExecucao, erroRegra, concluido }

class SyncJob {
  final String id;
  final String idempotencyKey;
  final SyncJobTipo tipo;
  final String chaveAlvo; // ex: 'WO_38184' ou 'WO_38184_TASK_214153'
  final String descricaoHumana;
  final Map<String, dynamic> payload;
  final String criadoEmIso;
  final int tentativas;
  final SyncJobStatus status;
  final String? ultimoErro;
  final String? iniciadoEmIso;
  final String? proximoIntentoIso;
  final bool possivelmenteEnviado;
  final SyncJob? sucessor;

  const SyncJob({
    required this.id,
    required this.idempotencyKey,
    required this.tipo,
    required this.chaveAlvo,
    required this.descricaoHumana,
    required this.payload,
    required this.criadoEmIso,
    this.tentativas = 0,
    this.status = SyncJobStatus.pendente,
    this.ultimoErro,
    this.iniciadoEmIso,
    this.proximoIntentoIso,
    this.possivelmenteEnviado = false,
    this.sucessor,
  });

  SyncJob copyWith({
    String? chaveAlvo,
    Map<String, dynamic>? payload,
    int? tentativas,
    SyncJobStatus? status,
    String? ultimoErro,
    bool limparErro = false,
    String? iniciadoEmIso,
    bool limparIniciadoEm = false,
    String? proximoIntentoIso,
    bool limparProximoIntento = false,
    bool? possivelmenteEnviado,
    SyncJob? sucessor,
    bool limparSucessor = false,
  }) =>
      SyncJob(
        id: id,
        idempotencyKey: idempotencyKey,
        tipo: tipo,
        chaveAlvo: chaveAlvo ?? this.chaveAlvo,
        descricaoHumana: descricaoHumana,
        payload: payload ?? this.payload,
        criadoEmIso: criadoEmIso,
        tentativas: tentativas ?? this.tentativas,
        status: status ?? this.status,
        ultimoErro: limparErro ? null : (ultimoErro ?? this.ultimoErro),
        iniciadoEmIso: limparIniciadoEm ? null : (iniciadoEmIso ?? this.iniciadoEmIso),
        proximoIntentoIso: limparProximoIntento ? null : (proximoIntentoIso ?? this.proximoIntentoIso),
        possivelmenteEnviado: possivelmenteEnviado ?? this.possivelmenteEnviado,
        sucessor: limparSucessor ? null : (sucessor ?? this.sucessor),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'idempotencyKey': idempotencyKey,
        'tipo': tipo.name,
        'chaveAlvo': chaveAlvo,
        'descricaoHumana': descricaoHumana,
        'payload': payload,
        'criadoEmIso': criadoEmIso,
        'tentativas': tentativas,
        'status': status.name,
        if (ultimoErro != null) 'ultimoErro': ultimoErro,
        if (iniciadoEmIso != null) 'iniciadoEmIso': iniciadoEmIso,
        if (proximoIntentoIso != null) 'proximoIntentoIso': proximoIntentoIso,
        if (possivelmenteEnviado) 'possivelmenteEnviado': true,
        if (sucessor != null) 'sucessor': sucessor!.toJson(),
      };

  factory SyncJob.fromJson(Map<String, dynamic> j) {
    final tipoStr = (j['tipo'] ?? 'notaInspecaoTarefa').toString();
    final stStr = (j['status'] ?? 'pendente').toString();
    return SyncJob(
      id: (j['id'] ?? '').toString(),
      idempotencyKey: (j['idempotencyKey'] ?? '').toString(),
      tipo: SyncJobTipo.values.firstWhere((e) => e.name == tipoStr, orElse: () => SyncJobTipo.notaInspecaoTarefa),
      chaveAlvo: (j['chaveAlvo'] ?? '').toString(),
      descricaoHumana: (j['descricaoHumana'] ?? '').toString(),
      payload: j['payload'] is Map ? Map<String, dynamic>.from(j['payload'] as Map) : const {},
      criadoEmIso: (j['criadoEmIso'] ?? '').toString(),
      tentativas: int.tryParse('${j['tentativas'] ?? 0}') ?? 0,
      status: SyncJobStatus.values.firstWhere((e) => e.name == stStr, orElse: () => SyncJobStatus.pendente),
      ultimoErro: j['ultimoErro']?.toString(),
      iniciadoEmIso: j['iniciadoEmIso']?.toString(),
      proximoIntentoIso: j['proximoIntentoIso']?.toString(),
      possivelmenteEnviado: j['possivelmenteEnviado'] == true,
      sucessor: j['sucessor'] is Map
          ? SyncJob.fromJson(Map<String, dynamic>.from(j['sucessor'] as Map))
          : null,
    );
  }
}
