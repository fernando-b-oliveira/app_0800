// Modelos de dominio de OS Movel.
enum ModoAberturaOs {
  chamado0800,
  acompEmergencial,
  generica,
}

class TecnicoMovel {
  final String site;
  final String orgCode;
  final String company;
  final String employeeId;
  final String resourceId;
  final int resourceSeq;
  final int resourceGroupSeq;
  final String resourceParentId;

  const TecnicoMovel({
    required this.site,
    required this.orgCode,
    required this.company,
    required this.employeeId,
    required this.resourceId,
    required this.resourceSeq,
    this.resourceGroupSeq = 0,
    this.resourceParentId = '',
  });

  Map<String, dynamic> toJson() => {
        'site': site,
        'orgCode': orgCode,
        'company': company,
        'employeeId': employeeId,
        'resourceId': resourceId,
        'resourceSeq': resourceSeq,
        'resourceGroupSeq': resourceGroupSeq,
        'resourceParentId': resourceParentId,
      };

  factory TecnicoMovel.fromJson(Map<String, dynamic> j) => TecnicoMovel(
        site: (j['site'] ?? 'CGR').toString(),
        orgCode: (j['orgCode'] ?? 'OCGR').toString(),
        company: (j['company'] ?? 'MSGAS').toString(),
        employeeId: (j['employeeId'] ?? '').toString(),
        resourceId: (j['resourceId'] ?? '').toString(),
        resourceSeq: int.tryParse('${j['resourceSeq'] ?? 0}') ?? 0,
        resourceGroupSeq: int.tryParse('${j['resourceGroupSeq'] ?? 0}') ?? 0,
        resourceParentId: (j['resourceParentId'] ?? '').toString(),
      );
}

class TarefaMovel {
  final int taskSeq;
  final int orderNo;
  final String description;
  final String objstate;
  final String actualObjectId;
  final String actualObjectDescription;
  final String organizationId;
  final String organizationSite;
  final String remark;
  final String inspectionNote;

  const TarefaMovel({
    required this.taskSeq,
    required this.orderNo,
    required this.description,
    required this.objstate,
    required this.actualObjectId,
    required this.actualObjectDescription,
    required this.organizationId,
    required this.organizationSite,
    required this.remark,
    this.inspectionNote = '',
  });

  Map<String, dynamic> toJson() => {
        'taskSeq': taskSeq,
        'orderNo': orderNo,
        'description': description,
        'objstate': objstate,
        'actualObjectId': actualObjectId,
        'actualObjectDescription': actualObjectDescription,
        'organizationId': organizationId,
        'organizationSite': organizationSite,
        'remark': remark,
        'inspectionNote': inspectionNote,
      };

  factory TarefaMovel.fromJson(Map<String, dynamic> j) => TarefaMovel(
        taskSeq: int.tryParse('${j['taskSeq'] ?? 0}') ?? 0,
        orderNo: int.tryParse('${j['orderNo'] ?? 0}') ?? 0,
        description: (j['description'] ?? '').toString(),
        objstate: (j['objstate'] ?? '').toString(),
        actualObjectId: (j['actualObjectId'] ?? '').toString(),
        actualObjectDescription: (j['actualObjectDescription'] ?? '').toString(),
        organizationId: (j['organizationId'] ?? '').toString(),
        organizationSite: (j['organizationSite'] ?? '').toString(),
        remark: (j['remark'] ?? '').toString(),
        inspectionNote: (j['inspectionNote'] ?? '').toString(),
      );
}

class ExecucaoTarefaMovel {
  final int taskSeq;
  final int executionInstanceSeq;
  final int orderNo;
  final String objstate;
  final String taskObjstate;
  final String workTypeId;
  final String description;
  final String longDescription;
  final String actualObjectId;
  final String actualObjectDescription;
  final String site;
  final String orgCode;
  final String inspectionNote;
  final String remark;
  final String? workStartIso;
  final String? workFinishIso;
  final String? allocatedStartIso;
  final String? sentDateIso;
  final String? downloadedDateIso;
  final bool enviadaParaCelular;

  const ExecucaoTarefaMovel({
    required this.taskSeq,
    required this.executionInstanceSeq,
    this.orderNo = 0,
    required this.objstate,
    this.taskObjstate = '',
    this.workTypeId = '',
    required this.description,
    this.longDescription = '',
    this.actualObjectId = '',
    this.actualObjectDescription = '',
    this.site = 'CGR',
    this.orgCode = 'OCGR',
    this.inspectionNote = '',
    this.remark = '',
    this.workStartIso,
    this.workFinishIso,
    this.allocatedStartIso,
    this.sentDateIso,
    this.downloadedDateIso,
    this.enviadaParaCelular = true,
  });

  ExecucaoTarefaMovel copyWith({
    String? objstate,
    String? taskObjstate,
    String? workTypeId,
    String? inspectionNote,
    String? remark,
    String? workStartIso,
    String? workFinishIso,
    bool? enviadaParaCelular,
  }) =>
      ExecucaoTarefaMovel(
        taskSeq: taskSeq,
        executionInstanceSeq: executionInstanceSeq,
        orderNo: orderNo,
        objstate: objstate ?? this.objstate,
        taskObjstate: taskObjstate ?? this.taskObjstate,
        workTypeId: workTypeId ?? this.workTypeId,
        description: description,
        longDescription: longDescription,
        actualObjectId: actualObjectId,
        actualObjectDescription: actualObjectDescription,
        site: site,
        orgCode: orgCode,
        inspectionNote: inspectionNote ?? this.inspectionNote,
        remark: remark ?? this.remark,
        workStartIso: workStartIso ?? this.workStartIso,
        workFinishIso: workFinishIso ?? this.workFinishIso,
        allocatedStartIso: allocatedStartIso,
        sentDateIso: sentDateIso,
        downloadedDateIso: downloadedDateIso,
        enviadaParaCelular: enviadaParaCelular ?? this.enviadaParaCelular,
      );

  Map<String, dynamic> toJson() => {
        'taskSeq': taskSeq,
        'executionInstanceSeq': executionInstanceSeq,
        'orderNo': orderNo,
        'objstate': objstate,
        'taskObjstate': taskObjstate,
        if (workTypeId.isNotEmpty) 'workTypeId': workTypeId,
        'description': description,
        'longDescription': longDescription,
        'actualObjectId': actualObjectId,
        'actualObjectDescription': actualObjectDescription,
        'site': site,
        'orgCode': orgCode,
        'inspectionNote': inspectionNote,
        'remark': remark,
        if (workStartIso != null) 'workStartIso': workStartIso,
        if (workFinishIso != null) 'workFinishIso': workFinishIso,
        if (allocatedStartIso != null) 'allocatedStartIso': allocatedStartIso,
        if (sentDateIso != null) 'sentDateIso': sentDateIso,
        if (downloadedDateIso != null) 'downloadedDateIso': downloadedDateIso,
        'enviadaParaCelular': enviadaParaCelular,
      };

  factory ExecucaoTarefaMovel.fromJson(Map<String, dynamic> j) => ExecucaoTarefaMovel(
        taskSeq: int.tryParse('${j['taskSeq'] ?? 0}') ?? 0,
        executionInstanceSeq: int.tryParse('${j['executionInstanceSeq'] ?? 0}') ?? 0,
        orderNo: int.tryParse('${j['orderNo'] ?? 0}') ?? 0,
        objstate: (j['objstate'] ?? '').toString(),
        taskObjstate: (j['taskObjstate'] ?? '').toString(),
        workTypeId: (j['workTypeId'] ?? '').toString(),
        description: (j['description'] ?? '').toString(),
        longDescription: (j['longDescription'] ?? '').toString(),
        actualObjectId: (j['actualObjectId'] ?? '').toString(),
        actualObjectDescription: (j['actualObjectDescription'] ?? '').toString(),
        site: (j['site'] ?? 'CGR').toString(),
        orgCode: (j['orgCode'] ?? 'OCGR').toString(),
        inspectionNote: (j['inspectionNote'] ?? '').toString(),
        remark: (j['remark'] ?? '').toString(),
        workStartIso: j['workStartIso']?.toString(),
        workFinishIso: j['workFinishIso']?.toString(),
        allocatedStartIso: j['allocatedStartIso']?.toString(),
        sentDateIso: j['sentDateIso']?.toString(),
        downloadedDateIso: j['downloadedDateIso']?.toString(),
        enviadaParaCelular: j['enviadaParaCelular'] != false,
      );
}

class EtapaTarefaMovel {
  final int taskSeq;
  final int taskStepSeq;
  final int orderNo;
  final String description;
  final String objstate;
  final String inspectionNote;
  final String remark;
  final String objectId;
  final String objectSite;

  const EtapaTarefaMovel({
    required this.taskSeq,
    required this.taskStepSeq,
    this.orderNo = 0,
    required this.description,
    required this.objstate,
    this.inspectionNote = '',
    this.remark = '',
    this.objectId = '',
    this.objectSite = '',
  });
}

class MotivoIncompletoIfs {
  final String causeId;
  final String description;

  const MotivoIncompletoIfs({required this.causeId, required this.description});
}

/// 11 motivos oficiais de tarefa incompleta obtidos ao vivo de `TechPortalTaskExecution.svc/IncompletionCauseSet`.
const List<MotivoIncompletoIfs> kMotivosIncompletoOficiais = [
  MotivoIncompletoIfs(causeId: 'REM', description: 'Remanejamento de rota / reprogramação'),
  MotivoIncompletoIfs(causeId: 'NFI', description: 'Não finalizado no turno'),
  MotivoIncompletoIfs(causeId: 'REP', description: 'Reprogramado pela operação'),
  MotivoIncompletoIfs(causeId: 'HOR', description: 'Horário de acesso encerrado'),
  MotivoIncompletoIfs(causeId: 'ROT', description: 'Alteração de rota em campo'),
  MotivoIncompletoIfs(causeId: 'FMA', description: 'Falta de material / equipamento'),
  MotivoIncompletoIfs(causeId: 'EME', description: 'Desvio para atendimento emergencial (0800)'),
  MotivoIncompletoIfs(causeId: 'CNF', description: 'Cliente não encontrado / local fechado'),
  MotivoIncompletoIfs(causeId: 'TOM', description: 'Condição climática / tombamento / acesso bloqueado'),
  MotivoIncompletoIfs(causeId: 'CAU', description: 'Aguardando autorização / liberação de segurança'),
  MotivoIncompletoIfs(causeId: 'OUT', description: 'Outro motivo (descrever na inspeção)'),
];

class MotivoCancelamentoIfs {
  final String causeId;
  final String description;

  const MotivoCancelamentoIfs({required this.causeId, required this.description});
}

/// Motivos oficiais de cancelamento do IFS10 (`CancelTaskCauseSet` / `CancelAssignmentSet`),
/// sem `FPG` (Fatura Paga) e com opção `OUTROS` (mapeada p/ `MOB` + descrição obrigatória).
const List<MotivoCancelamentoIfs> kMotivosCancelamentoOficiais = [
  MotivoCancelamentoIfs(causeId: 'MOB', description: 'Teste Mobilidade'),
  MotivoCancelamentoIfs(causeId: 'REPROG', description: 'Reprogramação'),
  MotivoCancelamentoIfs(causeId: 'SNS', description: 'Serviço não necessário'),
  MotivoCancelamentoIfs(causeId: 'ENO', description: 'Equipamento não operante'),
  MotivoCancelamentoIfs(causeId: 'GED', description: 'Gerado em duplicidade'),
  MotivoCancelamentoIfs(causeId: 'SNR', description: 'Serviço não realizado'),
  MotivoCancelamentoIfs(causeId: 'ERRO_CAD', description: 'Erro de cadastro'),
  MotivoCancelamentoIfs(causeId: 'EME', description: 'Emergência'),
  MotivoCancelamentoIfs(causeId: 'OUTROS', description: 'Outros (descrever o B.O. abaixo)'),
];

class FotoMovelAnexada {
  final int itemId;
  final String nome;
  final String? localPath;

  const FotoMovelAnexada({required this.itemId, required this.nome, this.localPath});

  Map<String, dynamic> toJson() => {
        'itemId': itemId,
        'nome': nome,
        if (localPath != null) 'localPath': localPath,
      };

  factory FotoMovelAnexada.fromJson(Map<String, dynamic> j) => FotoMovelAnexada(
        itemId: int.tryParse('${j['itemId'] ?? 0}') ?? 0,
        nome: (j['nome'] ?? '').toString(),
        localPath: j['localPath']?.toString(),
      );
}

class OrdemMovelItem {
  final String chave;
  final int woNo;
  int taskSeq;
  int executionInstanceSeq;
  String objstate;
  String woObjstate;
  bool enviadaParaCelular;
  String titulo;
  final String falhaOriginal;
  final String mchCode;
  final String mchDesc;
  final String site;
  final String orgCode;
  final String rounddefId;
  final String workTypeId;
  final List<ExecucaoTarefaMovel> atribuicoes;
  List<TarefaMovel>? tarefas;

  OrdemMovelItem({
    required this.chave,
    required this.woNo,
    required this.taskSeq,
    required this.executionInstanceSeq,
    required this.objstate,
    required this.woObjstate,
    required this.enviadaParaCelular,
    required this.titulo,
    required this.falhaOriginal,
    required this.mchCode,
    required this.mchDesc,
    required this.site,
    required this.orgCode,
    this.rounddefId = '',
    this.workTypeId = '',
    this.atribuicoes = const [],
    this.tarefas,
  });

  Map<String, dynamic> toJson() => {
        'chave': chave,
        'woNo': woNo,
        'taskSeq': taskSeq,
        'executionInstanceSeq': executionInstanceSeq,
        'objstate': objstate,
        'woObjstate': woObjstate,
        'enviadaParaCelular': enviadaParaCelular,
        'titulo': titulo,
        'falhaOriginal': falhaOriginal,
        'mchCode': mchCode,
        'mchDesc': mchDesc,
        'site': site,
        'orgCode': orgCode,
        'rounddefId': rounddefId,
        if (workTypeId.isNotEmpty) 'workTypeId': workTypeId,
        'atribuicoes': atribuicoes.map((e) => e.toJson()).toList(),
        if (tarefas != null) 'tarefas': tarefas!.map((t) => t.toJson()).toList(),
      };

  factory OrdemMovelItem.fromJson(Map<String, dynamic> j) => OrdemMovelItem(
        chave: (j['chave'] ?? '').toString(),
        woNo: int.tryParse('${j['woNo'] ?? 0}') ?? 0,
        taskSeq: int.tryParse('${j['taskSeq'] ?? 0}') ?? 0,
        executionInstanceSeq: int.tryParse('${j['executionInstanceSeq'] ?? 0}') ?? 0,
        objstate: (j['objstate'] ?? '').toString(),
        woObjstate: (j['woObjstate'] ?? '').toString(),
        enviadaParaCelular: j['enviadaParaCelular'] == true,
        titulo: (j['titulo'] ?? '').toString(),
        falhaOriginal: (j['falhaOriginal'] ?? '').toString(),
        mchCode: (j['mchCode'] ?? '').toString(),
        mchDesc: (j['mchDesc'] ?? '').toString(),
        site: (j['site'] ?? 'CGR').toString(),
        orgCode: (j['orgCode'] ?? 'OCGR').toString(),
        rounddefId: (j['rounddefId'] ?? '').toString(),
        workTypeId: (j['workTypeId'] ?? '').toString(),
        atribuicoes: (j['atribuicoes'] is List ? j['atribuicoes'] as List : const [])
            .whereType<Map>()
            .map((e) => ExecucaoTarefaMovel.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        tarefas: j['tarefas'] is List
            ? (j['tarefas'] as List)
                .whereType<Map>()
                .map((e) => TarefaMovel.fromJson(Map<String, dynamic>.from(e)))
                .toList()
            : null,
      );
}

class PassoPonto {
  final String id;
  final String rotulo;
  final int corHex;
  const PassoPonto(this.id, this.rotulo, this.corHex);
}

class RotuloEstadoExec {
  final String texto;
  final int corHex;
  const RotuloEstadoExec(this.texto, this.corHex);
}

class ResultadoValidacaoCampo {
  final bool valido;
  final Set<String> chavesFaltantes;
  final List<String> mensagens;

  const ResultadoValidacaoCampo({
    required this.valido,
    required this.chavesFaltantes,
    required this.mensagens,
  });
}

/// Lista oficial de ocorrências do 0800 idêntica ao módulo do painel da extensão.
const List<String> kOcorrencias0800 = [
  'Cheiro de Gás',
  'Falta de Gás',
  'Vazamento de Gás',
  'Incêndio',
  'Pressão alterada',
  'Solic. Acompanhamento',
  'Trote',
  'Teste de comunicação',
  'Outros',
];

const List<String> kSituacoesAcomp = [
  'Acompanhamento',
  'Ligação de Água',
  'Reparo de rede de água',
  'Obra de terceiros',
  'Outros',
];

const Map<String, RotuloEstadoExec> kRotulosEstadoExecPt = {
  'ASSIGNED': RotuloEstadoExec('Atribuído', 0xFF0284C7),
  'ACCEPTED': RotuloEstadoExec('Aceito', 0xFF0369A1),
  'ONROUTE': RotuloEstadoExec('Em Rota', 0xFFD97706),
  'WAITINGATLOCATION': RotuloEstadoExec('Aguardando no Local', 0xFF7C3AED),
  'WORKSTARTED': RotuloEstadoExec('Em Atendimento', 0xFF16A34A),
  'PENDINGCOMPLETION': RotuloEstadoExec('Pend. Conclusão', 0xFFEA580C),
  'ONHOLD': RotuloEstadoExec('Pausado', 0xFFEA580C),
  'COMPLETED': RotuloEstadoExec('Concluído', 0xFF059669),
  'INCOMPLETED': RotuloEstadoExec('Incompleto', 0xFFDC2626),
  'INCOMPLETE': RotuloEstadoExec('Incompleto', 0xFFDC2626),
  'CANCELLED': RotuloEstadoExec('Cancelado', 0xFF64748B),
  'CANCELED': RotuloEstadoExec('Cancelado', 0xFF64748B),
};

RotuloEstadoExec rotuloEstadoExec(String objstate) {
  final key = objstate.trim().toUpperCase();
  return kRotulosEstadoExecPt[key] ??
      RotuloEstadoExec(objstate.isEmpty ? 'Desconhecido' : objstate, 0xFF64748B);
}

const Set<String> kEstadosFinaisExec = {'COMPLETED', 'INCOMPLETED', 'INCOMPLETE', 'CANCELLED', 'CANCELED'};
const Set<String> kEstadosOsConcluidos = {'WORKDONE', 'REPORTED', 'FINISHED', 'CANCELLED', 'CANCELED'};
const Set<String> kEstadosTarefaConcluidos = {'WORKDONE', 'REPORTED', 'FINISHED', 'CANCELLED', 'CANCELED'};

List<OrdemMovelItem> filtrarAtribuicoesPorAba(
  List<OrdemMovelItem> itens,
  String aba, {
  Set<int> wosEmRetorno = const {},
}) {
  bool ehConcluida(OrdemMovelItem it) {
    final woSt = it.woObjstate.trim().toUpperCase();
    final exSt = it.objstate.trim().toUpperCase();
    if (wosEmRetorno.contains(it.woNo) &&
        !const {'FINISHED', 'CANCELLED', 'CANCELED'}.contains(woSt)) {
      return false;
    }
    if (kEstadosOsConcluidos.contains(woSt)) return true;

    if (it.atribuicoes.isNotEmpty) {
      final todasFinais = it.atribuicoes.every(
        (a) =>
            kEstadosFinaisExec.contains(a.objstate.trim().toUpperCase()) ||
            kEstadosTarefaConcluidos.contains(a.taskObjstate.trim().toUpperCase()),
      );
      if (todasFinais) return true;
      return false;
    }

    return kEstadosFinaisExec.contains(exSt);
  }

  if (aba == 'concluidas') {
    return itens.where(ehConcluida).toList();
  }
  final ativas = itens.where((it) => !ehConcluida(it)).toList();
  if (aba == 'celular') {
    return ativas
        .where((it) => it.enviadaParaCelular || it.atribuicoes.any((a) => a.enviadaParaCelular))
        .toList();
  }
  return ativas;
}

List<String> moverOrdemLista(List<String> chaves, String chave, bool subir) {
  final arr = List<String>.from(chaves);
  final i = arr.indexOf(chave);
  final j = i + (subir ? -1 : 1);
  if (i < 0 || j < 0 || j >= arr.length) return arr;
  final tmp = arr[i];
  arr[i] = arr[j];
  arr[j] = tmp;
  return arr;
}

List<OrdemMovelItem> aplicarOrdemLista(List<OrdemMovelItem> itens, List<String> ordem) {
  final lista = List<OrdemMovelItem>.from(itens);
  if (ordem.isEmpty) return lista;
  final pos = <String, int>{for (var i = 0; i < ordem.length; i++) ordem[i]: i};
  lista.sort((a, b) => (pos[a.chave] ?? 9999).compareTo(pos[b.chave] ?? 9999));
  return lista;
}

/// Calcula o próximo ponto pendente usando exclusivamente o rascunho local
/// enquanto a OS estiver ativa, permitindo editar/limpar pontos livremente
/// sem disparo imediato de transições irreversíveis no IFS10.
PassoPonto? proximoPontoSequencial(
  Map<String, String> pontos,
  String objstate, {
  Map<String, bool> pontosNaoTem = const {},
}) {
  final st = objstate.trim().toUpperCase();
  if (kEstadosFinaisExec.contains(st)) return null;

  bool preenchido(String k) =>
      (pontos[k] ?? '').trim().isNotEmpty || pontosNaoTem[k] == true;

  if (!preenchido('saida')) {
    return const PassoPonto('saida', '1/4 · Bater Saída da MSGÁS', 0xFF0284C7);
  }
  if (!preenchido('chegada')) {
    return const PassoPonto('chegada', '2/4 · Bater Chegada no Local', 0xFF7C3AED);
  }
  if (!preenchido('inicioBo')) {
    return const PassoPonto('inicio_bo', '3/4 · Bater Início do Diagnóstico', 0xFFD97706);
  }
  if (!preenchido('fim')) {
    return const PassoPonto('finalizar', '4/4 · Bater Saída do Local (Fim)', 0xFF059669);
  }
  return null;
}

