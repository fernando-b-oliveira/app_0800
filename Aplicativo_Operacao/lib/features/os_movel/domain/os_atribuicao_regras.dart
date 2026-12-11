import 'formatar_falha_campo.dart';

/// Remove caracteres de controle (\r, \n, \t) e espaços extras de identificadores do IFS.
String limparIdentificadorIfs(dynamic valor) {
  if (valor == null) return '';
  return valor.toString().replaceAll(RegExp(r'[\r\n\t]+'), '').trim();
}

String _normalizarChaveEstado(dynamic bruto) {
  var s = limparIdentificadorIfs(bruto).toUpperCase();
  if (s.isEmpty) return '';
  const mapaAcentos = <String, String>{
    'Á': 'A',
    'À': 'A',
    'Â': 'A',
    'Ã': 'A',
    'Ä': 'A',
    'É': 'E',
    'È': 'E',
    'Ê': 'E',
    'Ë': 'E',
    'Í': 'I',
    'Ì': 'I',
    'Î': 'I',
    'Ï': 'I',
    'Ó': 'O',
    'Ò': 'O',
    'Ô': 'O',
    'Õ': 'O',
    'Ö': 'O',
    'Ú': 'U',
    'Ù': 'U',
    'Û': 'U',
    'Ü': 'U',
    'Ç': 'C',
  };
  mapaAcentos.forEach((k, v) {
    s = s.replaceAll(k, v);
  });
  return s.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Normaliza estados de execução de tarefa (`JtExecutionInstance` / `CompletedAssignmentsSet`)
/// alinhando rótulos PT-BR e aliases aos códigos DB canônicos do IFS10 (`kRotulosEstadoExecPt`).
String normalizarEstadoExecIfs(dynamic bruto) {
  final s = _normalizarChaveEstado(bruto);
  if (s.isEmpty) return '';
  const aliases = <String, String>{
    'WORKSTARTED': 'WORKSTARTED',
    'WORK STARTED': 'WORKSTARTED',
    'EM ATENDIMENTO': 'WORKSTARTED',
    'INICIADO': 'WORKSTARTED',
    'INICIADA': 'WORKSTARTED',
    'EM ANDAMENTO': 'WORKSTARTED',
    'EM EXECUCAO': 'WORKSTARTED',
    'TRABALHO INICIADO': 'WORKSTARTED',
    'STARTED': 'WORKSTARTED',
    'WAITINGATLOCATION': 'WAITINGATLOCATION',
    'WAITING AT LOCATION': 'WAITINGATLOCATION',
    'NO LOCAL': 'WAITINGATLOCATION',
    'CHEGOU': 'WAITINGATLOCATION',
    'ARRIVED': 'WAITINGATLOCATION',
    'ONROUTE': 'ONROUTE',
    'ON ROUTE': 'ONROUTE',
    'EM ROTA': 'ONROUTE',
    'A CAMINHO': 'ONROUTE',
    'PENDINGCOMPLETION': 'PENDINGCOMPLETION',
    'PENDING COMPLETION': 'PENDINGCOMPLETION',
    'PEND. CONCLUSAO': 'PENDINGCOMPLETION',
    'PENDENTE CONCLUSAO': 'PENDINGCOMPLETION',
    'PENDING': 'PENDING',
    'PENDENTE': 'PENDING',
    'AGUARDANDO': 'PENDING',
    'ONHOLD': 'ONHOLD',
    'ON HOLD': 'ONHOLD',
    'PAUSADO': 'ONHOLD',
    'PAUSADA': 'ONHOLD',
    'EM ESPERA': 'ONHOLD',
    'ACCEPTED': 'ACCEPTED',
    'ACEITO': 'ACCEPTED',
    'ACEITA': 'ACCEPTED',
    'ASSIGNED': 'ASSIGNED',
    'ATRIBUIDO': 'ASSIGNED',
    'ATRIBUIDA': 'ASSIGNED',
    'INCOMPLETED': 'INCOMPLETED',
    'INCOMPLETE': 'INCOMPLETED',
    'INCOMPLETO': 'INCOMPLETED',
    'INCOMPLETA': 'INCOMPLETED',
    'NAO CONCLUIDO': 'INCOMPLETED',
    'NAO CONCLUIDA': 'INCOMPLETED',
    'COMPLETED': 'COMPLETED',
    'CONCLUIDO': 'COMPLETED',
    'CONCLUIDA': 'COMPLETED',
    'FINALIZADO': 'COMPLETED',
    'FINALIZADA': 'COMPLETED',
    'EXECUTADO': 'COMPLETED',
    'CANCELLED': 'CANCELLED',
    'CANCELED': 'CANCELLED',
    'CANCELADO': 'CANCELLED',
    'CANCELADA': 'CANCELLED',
  };
  return aliases[s] ?? s.replaceAll(' ', '');
}

/// Normaliza estados da tarefa de trabalho (`JtTask` / `WorkTask`) inclusive PT-BR.
String normalizarEstadoTarefaIfs(dynamic bruto) {
  final s = _normalizarChaveEstado(bruto);
  if (s.isEmpty) return '';
  const aliases = <String, String>{
    'NEW': 'NEW',
    'NOVA': 'NEW',
    'NOVO': 'NEW',
    'UNDERPREPARATION': 'UNDERPREPARATION',
    'UNDER PREPARATION': 'UNDERPREPARATION',
    'EM PREPARACAO': 'UNDERPREPARATION',
    'PREPARED': 'PREPARED',
    'PREPARADO': 'PREPARED',
    'PREPARADA': 'PREPARED',
    'RELEASED': 'RELEASED',
    'LIBERADO': 'RELEASED',
    'LIBERADA': 'RELEASED',
    'WORKSTARTED': 'WORKSTARTED',
    'WORK STARTED': 'WORKSTARTED',
    'TRABALHO INICIADO': 'WORKSTARTED',
    'EM EXECUCAO': 'WORKSTARTED',
    'WORKDONE': 'WORKDONE',
    'WORK DONE': 'WORKDONE',
    'TRABALHO CONCLUIDO': 'WORKDONE',
    'TRABALHO TERMINADO': 'WORKDONE',
    'CONCLUIDO': 'WORKDONE',
    'CONCLUIDA': 'WORKDONE',
    'REPORTED': 'REPORTED',
    'REPORTADO': 'REPORTED',
    'REPORTADA': 'REPORTED',
    'FINISHED': 'FINISHED',
    'TERMINADO': 'FINISHED',
    'TERMINADA': 'FINISHED',
    'FINALIZADO': 'FINISHED',
    'FINALIZADA': 'FINISHED',
    'CANCELLED': 'CANCELLED',
    'CANCELED': 'CANCELLED',
    'CANCELADO': 'CANCELLED',
    'CANCELADA': 'CANCELLED',
  };
  return aliases[s] ?? s.replaceAll(' ', '');
}

/// Normaliza estados da Ordem de Serviço (`ActiveSeparate` / `WorkOrder`) inclusive PT-BR.
String normalizarEstadoWoIfs(dynamic bruto) {
  final s = _normalizarChaveEstado(bruto);
  if (s.isEmpty) return '';
  const aliases = <String, String>{
    'FAULTREPORT': 'FAULTREPORT',
    'FAULT REPORT': 'FAULTREPORT',
    'SOLICITACAO DE SERVICO': 'FAULTREPORT',
    'WORKREQUEST': 'WORKREQUEST',
    'WORK REQUEST': 'WORKREQUEST',
    'UNDERPREPARATION': 'UNDERPREPARATION',
    'UNDER PREPARATION': 'UNDERPREPARATION',
    'EM PREPARACAO': 'UNDERPREPARATION',
    'PREPARED': 'PREPARED',
    'PREPARADO': 'PREPARED',
    'PREPARADA': 'PREPARED',
    'RELEASED': 'RELEASED',
    'LIBERADO': 'RELEASED',
    'LIBERADA': 'RELEASED',
    'STARTED': 'STARTED',
    'INICIADO': 'STARTED',
    'INICIADA': 'STARTED',
    'WORKSTARTED': 'STARTED',
    'WORKDONE': 'WORKDONE',
    'WORK DONE': 'WORKDONE',
    'TRABALHO CONCLUIDO': 'WORKDONE',
    'CONCLUIDO': 'WORKDONE',
    'CONCLUIDA': 'WORKDONE',
    'REPORTED': 'REPORTED',
    'REPORTADO': 'REPORTED',
    'REPORTADA': 'REPORTED',
    'FINISHED': 'FINISHED',
    'TERMINADO': 'FINISHED',
    'FINALIZADO': 'FINISHED',
    'CANCELLED': 'CANCELLED',
    'CANCELED': 'CANCELLED',
    'CANCELADO': 'CANCELLED',
    'CANCELADA': 'CANCELLED',
  };
  return aliases[s] ?? s.replaceAll(' ', '');
}

bool ehExecucaoCanceladaIfs(dynamic bruto) {
  return normalizarEstadoExecIfs(bruto) == 'CANCELLED';
}

bool ehExecucaoEncerradaIfs(dynamic bruto) {
  final st = normalizarEstadoExecIfs(bruto);
  return st.isNotEmpty && kEstadosFinaisExec.contains(st);
}

bool ehTarefaEncerradaIfs(dynamic bruto) {
  final st = normalizarEstadoTarefaIfs(bruto);
  return st.isNotEmpty && kEstadosTarefaConcluidos.contains(st);
}

bool ehWoEncerradaIfs(dynamic bruto) {
  final st = normalizarEstadoWoIfs(bruto);
  return st.isNotEmpty && kEstadosOsConcluidos.contains(st);
}

/// Verifica se o registro OData pertence ao técnico logado considerando ResourceSeq
/// e identificadores textuais (ResourceId, UserId, PersonId, EmployeeId, EmpNo).
///
/// Quando [exigirIdentificador] é true (ex.: MobileWorkOrderSet em sessões multiusuário),
/// registros sem nenhum vínculo identificável são rejeitados caso o técnico possua identidade definida.
bool pertenceAoTecnicoIfs({
  required Map<String, dynamic> registro,
  required TecnicoMovel tecnico,
  bool exigirIdentificador = false,
}) {
  final rSeq = int.tryParse(limparIdentificadorIfs(registro['ResourceSeq'])) ?? 0;
  if (rSeq > 0) {
    if (tecnico.resourceSeq > 0) {
      return rSeq == tecnico.resourceSeq;
    }
    return false;
  }

  final idsTecnico = <String>{
    limparIdentificadorIfs(tecnico.resourceId).toUpperCase(),
    limparIdentificadorIfs(tecnico.employeeId).toUpperCase(),
  }..removeWhere((e) => e.isEmpty);

  final idsRegistro = <String>[
    limparIdentificadorIfs(registro['ResourceId']).toUpperCase(),
    limparIdentificadorIfs(registro['UserId']).toUpperCase(),
    limparIdentificadorIfs(registro['PersonId']).toUpperCase(),
    limparIdentificadorIfs(registro['EmployeeId']).toUpperCase(),
    limparIdentificadorIfs(registro['EmpNo']).toUpperCase(),
  ].where((e) => e.isNotEmpty).toList();

  if (idsRegistro.isNotEmpty) {
    if (idsTecnico.isEmpty) return false;
    return idsRegistro.any(idsTecnico.contains);
  }

  if (exigirIdentificador && (tecnico.resourceSeq > 0 || idsTecnico.isNotEmpty)) {
    return false;
  }
  return true;
}

/// Prioridade do estado da execução para sumarização no card pai da OS:
/// estados em andamento vencem 'ASSIGNED', que vence encerrados.
int prioridadeEstadoExecIfs(String objstate) {
  switch (normalizarEstadoExecIfs(objstate)) {
    case 'WORKSTARTED':
      return 70;
    case 'WAITINGATLOCATION':
      return 60;
    case 'ONROUTE':
      return 50;
    case 'PENDINGCOMPLETION':
    case 'PENDING':
      return 40;
    case 'ONHOLD':
      return 35;
    case 'ACCEPTED':
      return 30;
    case 'ASSIGNED':
      return 20;
    case 'INCOMPLETED':
    case 'INCOMPLETE':
      return 3;
    case 'COMPLETED':
      return 2;
    case 'CANCELLED':
    case 'CANCELED':
      return 1;
    case '':
      return 0;
    default:
      return 10;
  }
}

bool _ehOrdemMovelEncerrada(OrdemMovelItem o) {
  if (ehWoEncerradaIfs(o.woObjstate)) return true;
  if (o.atribuicoes.isNotEmpty) {
    return o.atribuicoes.every(
      (a) => ehExecucaoEncerradaIfs(a.objstate) || ehTarefaEncerradaIfs(a.taskObjstate),
    );
  }
  return ehExecucaoEncerradaIfs(o.objstate);
}

/// Ordena OS ativas primeiro, depois encerradas; dentro de cada grupo, ordena por woNo desc
/// (paridade com despacho_servicos.js) e desempata por taskSeq desc.
List<OrdemMovelItem> ordenarOrdensMoveisIfs(List<OrdemMovelItem> itens) {
  final copia = List<OrdemMovelItem>.from(itens);
  copia.sort((a, b) {
    final encA = _ehOrdemMovelEncerrada(a);
    final encB = _ehOrdemMovelEncerrada(b);
    if (encA != encB) return encA ? 1 : -1;
    final cmpWo = b.woNo.compareTo(a.woNo);
    if (cmpWo != 0) return cmpWo;
    return b.taskSeq.compareTo(a.taskSeq);
  });
  return copia;
}

/// Constrói os endpoints em cascata para consultar execuções ativas do técnico,
/// priorizando filtro de `TaskObjState` aberto + `CreatedDate desc` (`despacho_servicos.js:171`)
/// com fallbacks para `WorkTaskHandling`, `MaintEngApp` (sem `SentDate`) e `WorkAssignmentsHandling`.
List<String> montarEndpointsExecAtivasIfs({
  required int resourceSeq,
  required String filtroEstadosWt,
  required String filtroEstadosMea,
  required String filtroEstadosWa,
  required String selsExecWt,
  required String selsExecDesktop,
}) {
  return [
    "WorkTaskHandling.svc/JtExecutionInstanceSet?\$filter=${Uri.encodeComponent("ResourceSeq eq $resourceSeq and SentDate ne null and ($filtroEstadosWt) and (TaskObjState eq 'RELEASED' or TaskObjState eq 'WORKSTARTED' or TaskObjState eq 'PREPARED' or TaskObjState eq 'UNDERPREPARATION' or TaskObjState eq 'NEW')")}&\$select=$selsExecWt&\$orderby=CreatedDate desc&\$top=500",
    "WorkTaskHandling.svc/JtExecutionInstanceSet?\$filter=${Uri.encodeComponent("ResourceSeq eq $resourceSeq and SentDate ne null and ($filtroEstadosWt)")}&\$select=$selsExecWt&\$orderby=TaskSeq desc,ExecutionInstanceSeq desc&\$top=500",
    "MaintEngApp.svc/JtExecutionInstanceSet?\$filter=${Uri.encodeComponent("ResourceSeq eq $resourceSeq and ($filtroEstadosMea)")}&\$orderby=TaskSeq desc&\$top=500",
    "WorkAssignmentsHandling.svc/JtExecutionInstanceSet?\$filter=${Uri.encodeComponent("ResourceSeq eq $resourceSeq and SentDate ne null and ($filtroEstadosWa)")}&\$select=$selsExecDesktop&\$orderby=TaskSeq desc&\$top=500",
  ];
}

/// Filtra registros de `MobileWorkOrderSet` pertencentes estritamente ao técnico logado.
List<Map<String, dynamic>> filtrarMwoRowsDoTecnicoIfs(
  dynamic bruto,
  TecnicoMovel tecnico,
  String userId,
) {
  return ((bruto as List?) ?? [])
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .where((m) =>
          (userId.isEmpty && tecnico.resourceSeq <= 0) ||
          pertenceAoTecnicoIfs(registro: m, tecnico: tecnico, exigirIdentificador: true))
      .toList();
}

/// Filtra e normaliza execuções ativas de `JtExecutionInstanceSet`, removendo itens de outros
/// técnicos, execuções já encerradas (inclusive PT-BR) e tarefas encerradas.
List<Map<String, dynamic>> filtrarExecAtivasDoTecnicoIfs(
  dynamic bruto,
  TecnicoMovel tecnico,
) {
  return ((bruto as List?) ?? [])
      .whereType<Map>()
      .map((e) {
        final m = Map<String, dynamic>.from(e);
        final st = normalizarEstadoExecIfs(m['Objstate'] ?? m['State']);
        if (st.isNotEmpty) m['Objstate'] = st;
        return m;
      })
      .where((ex) =>
          pertenceAoTecnicoIfs(registro: ex, tecnico: tecnico) &&
          !ehExecucaoEncerradaIfs(ex['Objstate']) &&
          !ehExecucaoEncerradaIfs(ex['State']) &&
          !ehTarefaEncerradaIfs(ex['TaskObjState'] ?? ex['TaskStatusDb']))
      .toList();
}

/// Normaliza execuções concluídas (incluindo `CompletedAssignmentsSet` em PT-BR com `Objstate: null`),
/// descarta canceladas e garante propriedade do técnico.
List<Map<String, dynamic>> normalizarConcluidasDoTecnicoIfs(
  dynamic bruto,
  TecnicoMovel tecnico,
) {
  return ((bruto as List?) ?? [])
      .whereType<Map>()
      .map((e) {
        final m = Map<String, dynamic>.from(e);
        final st = normalizarEstadoExecIfs(m['Objstate'] ?? m['State']);
        m['Objstate'] = st.isNotEmpty ? st : 'COMPLETED';
        return m;
      })
      .where((ex) => pertenceAoTecnicoIfs(registro: ex, tecnico: tecnico) && !ehExecucaoCanceladaIfs(ex['Objstate']))
      .toList();
}

/// Reordena in-place o mapa de OS agrupadas para manter ordem determinística
/// (ativas primeiro, depois concluídas; `woNo` desc).
void reordenarMapaOrdensMoveisIfs(Map<int, OrdemMovelItem> porWo) {
  final ordenadas = ordenarOrdensMoveisIfs(porWo.values.toList());
  porWo
    ..clear()
    ..addEntries(ordenadas.map((o) => MapEntry(o.woNo, o)));
}

/// Consolida múltiplas `ExecutionInstanceSeq` da mesma `TaskSeq` em um único item
/// representativo (evita cards duplicados na rota quando há reenvio/reatribuição).
List<ExecucaoTarefaMovel> consolidarAtribuicoesPorTaskSeq(List<ExecucaoTarefaMovel> atribs) {
  if (atribs.length <= 1) return List<ExecucaoTarefaMovel>.from(atribs);
  final grupos = <int, List<ExecucaoTarefaMovel>>{};
  final saida = <ExecucaoTarefaMovel>[];
  for (final a in atribs) {
    if (a.taskSeq <= 0) {
      saida.add(a);
      continue;
    }
    grupos.putIfAbsent(a.taskSeq, () => <ExecucaoTarefaMovel>[]).add(a);
  }
  for (final grupo in grupos.values) {
    if (grupo.length == 1) {
      saida.add(grupo.first);
      continue;
    }
    final ativas = grupo
        .where(
          (a) =>
              !ehExecucaoEncerradaIfs(a.objstate) &&
              (!ehTarefaEncerradaIfs(a.taskObjstate) || a.enviadaParaCelular),
        )
        .toList();
    final candidatas = List<ExecucaoTarefaMovel>.from(ativas.isNotEmpty ? ativas : grupo);
    candidatas.sort((a, b) {
      final pCmp = prioridadeEstadoExecIfs(b.objstate).compareTo(prioridadeEstadoExecIfs(a.objstate));
      if (pCmp != 0) return pCmp;
      if (a.enviadaParaCelular != b.enviadaParaCelular) {
        return b.enviadaParaCelular ? 1 : -1;
      }
      final dlA = (a.downloadedDateIso ?? '').trim().isNotEmpty;
      final dlB = (b.downloadedDateIso ?? '').trim().isNotEmpty;
      if (dlA != dlB) return dlB ? 1 : -1;
      return a.executionInstanceSeq.compareTo(b.executionInstanceSeq);
    });
    saida.add(candidatas.first);
  }
  return saida;
}

/// Consolida atribuições por OS (ocultando histórico concluído quando há atribuições ativas),
/// ordena as atribuições internas e retorna as OS ordenadas (`ativas` primeiro, `woNo desc`).
List<OrdemMovelItem> finalizarListaOrdensMoveisIfs(
  Map<int, OrdemMovelItem> porWo,
  Map<int, List<ExecucaoTarefaMovel>> atribPorWo,
) {
  final lista = porWo.entries.map((entry) {
    final it = entry.value;
    var atribs = consolidarAtribuicoesPorTaskSeq(atribPorWo[entry.key] ?? const []);
    final ativasDaOs = atribs
        .where(
          (a) =>
              !ehExecucaoEncerradaIfs(a.objstate) &&
              (!ehTarefaEncerradaIfs(a.taskObjstate) || a.enviadaParaCelular),
        )
        .toList();
    if (ativasDaOs.isNotEmpty) {
      atribs = ativasDaOs;
    }
    atribs.sort((a, b) {
      final oa = a.orderNo > 0 ? a.orderNo : a.taskSeq;
      final ob = b.orderNo > 0 ? b.orderNo : b.taskSeq;
      final cO = oa.compareTo(ob);
      return cO != 0 ? cO : a.taskSeq.compareTo(b.taskSeq);
    });
    return OrdemMovelItem(
      chave: it.chave,
      woNo: it.woNo,
      taskSeq: it.taskSeq,
      executionInstanceSeq: it.executionInstanceSeq,
      objstate: it.objstate,
      woObjstate: it.woObjstate,
      enviadaParaCelular: it.enviadaParaCelular,
      titulo: it.titulo,
      falhaOriginal: it.falhaOriginal,
      mchCode: it.mchCode,
      mchDesc: it.mchDesc,
      site: it.site,
      orgCode: it.orgCode,
      rounddefId: it.rounddefId,
      workTypeId: it.workTypeId,
      atribuicoes: atribs,
    );
  }).toList();
  return ordenarOrdensMoveisIfs(lista);
}

/// Executa tarefas assíncronas em ondas paralelas limitadas por [maxConcorrencia]
/// para acelerar carregamentos em lotes sem sobrecarregar o servidor OData.
Future<List<R>> executarEmLotesParalelos<T, R>(
  List<T> itens,
  Future<R> Function(T item) tarefa, {
  int maxConcorrencia = 3,
}) async {
  if (itens.isEmpty) return const [];
  final conc = maxConcorrencia < 1 ? 1 : maxConcorrencia;
  final out = <R>[];
  for (var i = 0; i < itens.length; i += conc) {
    final fim = i + conc > itens.length ? itens.length : i + conc;
    final janela = itens.sublist(i, fim);
    out.addAll(await Future.wait(janela.map(tarefa)));
  }
  return out;
}

/// Compara tarefas da sonda atual com o snapshot anterior e separa apenas
/// as tarefas novas ou alteradas que precisam ser consultadas em `JtTaskSet`.
({Map<int, Map<String, dynamic>> taskMapCache, List<int> taskSeqsFaltantes})
    calcularDiffTarefasCacheIfs({
  required List<OrdemMovelItem> cacheAnterior,
  required Set<int> taskSeqsAtuais,
  required List<Map<String, dynamic>> todasExecRows,
  required List<Map<String, dynamic>> mwoRows,
}) {
  if (cacheAnterior.isEmpty || taskSeqsAtuais.isEmpty) {
    return (taskMapCache: const {}, taskSeqsFaltantes: taskSeqsAtuais.toList());
  }

  final cacheTask = <int, ({int woNo, ExecucaoTarefaMovel atrib})>{};
  for (final o in cacheAnterior) {
    for (final a in o.atribuicoes) {
      cacheTask.putIfAbsent(a.taskSeq, () => (woNo: o.woNo, atrib: a));
    }
  }

  final estadoSondaTask = <int, String>{};
  for (final ex in todasExecRows) {
    final ts = int.tryParse('${ex['TaskSeq'] ?? 0}') ?? 0;
    final st = normalizarEstadoTarefaIfs(ex['TaskObjState'] ?? ex['TaskStatusDb']);
    if (ts > 0 && st.isNotEmpty) estadoSondaTask[ts] = st;
  }
  for (final m in mwoRows) {
    final ts = int.tryParse('${m['TaskSeq'] ?? 0}') ?? 0;
    final st = normalizarEstadoTarefaIfs(m['TaskStatusDb']);
    if (ts > 0 && st.isNotEmpty && !estadoSondaTask.containsKey(ts)) {
      estadoSondaTask[ts] = st;
    }
  }

  final reaproveitadas = <int, Map<String, dynamic>>{};
  final faltantes = <int>[];

  for (final ts in taskSeqsAtuais) {
    final cached = cacheTask[ts];
    if (cached == null || cached.woNo <= 0) {
      faltantes.add(ts);
      continue;
    }
    final a = cached.atrib;
    final descOk = a.description.trim().isNotEmpty && !a.description.startsWith('Tarefa ');
    final siteOk = a.site.trim().isNotEmpty;
    final stCache = normalizarEstadoTarefaIfs(a.taskObjstate);
    final stSonda = estadoSondaTask[ts] ?? '';
    final estadoOk = stSonda.isEmpty || (stCache.isNotEmpty && stCache == stSonda);
    if (!descOk || !siteOk || !estadoOk) {
      faltantes.add(ts);
      continue;
    }
    reaproveitadas[ts] = <String, dynamic>{
      'TaskSeq': a.taskSeq,
      'WoNo': cached.woNo,
      'OrderNo': a.orderNo,
      'Description': a.description,
      'LongDescription': a.longDescription,
      'Objstate': stSonda.isNotEmpty ? stSonda : stCache,
      'WorkTypeId': a.workTypeId,
      'ActualObjectId': a.actualObjectId,
      'ActualObjectDescription': a.actualObjectDescription,
      'OrganizationSite': a.site,
      'OrganizationId': a.orgCode,
      'InspectionNote': a.inspectionNote,
      'Remark': a.remark,
      'TransferredToMobile': a.enviadaParaCelular,
    };
  }

  return (taskMapCache: reaproveitadas, taskSeqsFaltantes: faltantes);
}

/// Compara cabeçalhos das OS atuais com o snapshot em cache:
/// reutiliza OS intactas (sem download de `WorkOrderSet`/`ErrDescrLo`),
/// solicita apenas OS novas ou com alteração de estado e aponta OS expurgadas.
({
  Map<int, Map<String, dynamic>> woMapCache,
  List<int> woNosFaltantes,
  Set<int> woNosExpurgados,
}) calcularDiffWoCacheIfs({
  required List<OrdemMovelItem> cacheAnterior,
  required Set<int> woNosAtuais,
  required List<Map<String, dynamic>> todasExecRows,
  required List<Map<String, dynamic>> mwoRows,
  required Map<int, Map<String, dynamic>> taskMap,
}) {
  if (cacheAnterior.isEmpty) {
    return (
      woMapCache: const {},
      woNosFaltantes: woNosAtuais.toList(),
      woNosExpurgados: const <int>{},
    );
  }

  final cacheWo = <int, OrdemMovelItem>{
    for (final o in cacheAnterior) o.woNo: o,
  };
  final expurgados = cacheWo.keys.where((w) => !woNosAtuais.contains(w)).toSet();

  // Mapeia atribuições observadas na sonda por OS -> chave -> estado exec/tarefa normalizados
  final sondaPorWo = <int, Map<String, ({String obj, String taskObj})>>{};
  for (final ex in todasExecRows) {
    final ts = int.tryParse('${ex['TaskSeq'] ?? 0}') ?? 0;
    final es = int.tryParse('${ex['ExecutionInstanceSeq'] ?? 0}') ?? 0;
    final wo = int.tryParse('${ex['WoNo'] ?? taskMap[ts]?['WoNo'] ?? 0}') ?? 0;
    if (wo <= 0 || ts <= 0 || es <= 0) continue;
    final obj = normalizarEstadoExecIfs(ex['Objstate'] ?? ex['State']);
    final tObj = normalizarEstadoTarefaIfs(taskMap[ts]?['Objstate'] ?? ex['TaskObjState']);
    sondaPorWo.putIfAbsent(wo, () => {})['$ts:$es'] = (obj: obj, taskObj: tObj);
  }
  for (final m in mwoRows) {
    final ts = int.tryParse('${m['TaskSeq'] ?? 0}') ?? 0;
    final es = int.tryParse('${m['ExecutionInstanceSeq'] ?? 0}') ?? 0;
    final wo = int.tryParse('${m['WoNo'] ?? taskMap[ts]?['WoNo'] ?? 0}') ?? 0;
    if (wo <= 0 || ts <= 0 || es <= 0) continue;
    final mapWo = sondaPorWo.putIfAbsent(wo, () => {});
    mapWo.putIfAbsent('$ts:$es', () {
      return (
        obj: normalizarEstadoExecIfs(m['EiStatusDb'] ?? m['EiStatus']),
        taskObj: normalizarEstadoTarefaIfs(taskMap[ts]?['Objstate'] ?? m['TaskStatusDb']),
      );
    });
  }

  final woMapCache = <int, Map<String, dynamic>>{};
  final faltantes = <int>[];

  for (final woNo in woNosAtuais) {
    final cached = cacheWo[woNo];
    if (cached == null ||
        cached.titulo.trim().isEmpty ||
        cached.titulo.trim() == 'OS $woNo' ||
        cached.woObjstate.trim().isEmpty) {
      faltantes.add(woNo);
      continue;
    }

    final mapaCacheAtribs = <String, ExecucaoTarefaMovel>{
      for (final a in cached.atribuicoes) '${a.taskSeq}:${a.executionInstanceSeq}': a,
    };
    final mapaSonda = sondaPorWo[woNo] ?? const {};
    var intacta = mapaSonda.isNotEmpty && mapaSonda.length == mapaCacheAtribs.length;
    if (intacta) {
      for (final entry in mapaSonda.entries) {
        final ca = mapaCacheAtribs[entry.key];
        if (ca == null) {
          intacta = false;
          break;
        }
        final objCache = normalizarEstadoExecIfs(ca.objstate);
        final tObjCache = normalizarEstadoTarefaIfs(ca.taskObjstate);
        if (entry.value.obj.isNotEmpty && entry.value.obj != objCache) {
          intacta = false;
          break;
        }
        if (entry.value.taskObj.isNotEmpty && entry.value.taskObj != tObjCache) {
          intacta = false;
          break;
        }
      }
    }

    if (!intacta) {
      faltantes.add(woNo);
      continue;
    }

    woMapCache[woNo] = <String, dynamic>{
      'WoNo': cached.woNo,
      'Objstate': cached.woObjstate,
      'WoStatusId': cached.woObjstate,
      'ErrDescr': cached.titulo,
      'ErrDescrLo': cached.falhaOriginal,
      'MchCode': cached.mchCode,
      'MchCodeDescription': cached.mchDesc,
      'Contract': cached.site,
      'OrgCode': cached.orgCode,
      'RounddefId': cached.rounddefId,
      'WorkTypeId': cached.workTypeId,
      '_doCacheDelta': true,
    };
  }

  return (
    woMapCache: woMapCache,
    woNosFaltantes: faltantes,
    woNosExpurgados: expurgados,
  );
}

/// Fatia IDs numéricos em lotes máximos (ex.: 15 por filtro OData `or`).
List<List<int>> particionarIdsOData(List<int> ids, {int tamanhoLote = 15}) {
  if (ids.isEmpty) return const [];
  final tam = tamanhoLote < 1 ? 1 : tamanhoLote;
  final lotes = <List<int>>[];
  for (var i = 0; i < ids.length; i += tam) {
    final fim = i + tam > ids.length ? ids.length : i + tam;
    lotes.add(ids.sublist(i, fim));
  }
  return lotes;
}

/// Verifica se o cache em memória de [TecnicoMovel] ainda é válido para a sessão atual.
bool cacheTecnicoValido(
  TecnicoMovel? cache,
  String cacheUsuario,
  DateTime? cacheEm,
  String usuarioSessaoAtual, {
  Duration ttl = const Duration(minutes: 5),
  DateTime? agora,
}) {
  if (cache == null || cacheEm == null) return false;
  final ref = agora ?? DateTime.now();
  if (ref.difference(cacheEm).abs() > ttl) return false;
  final uAtual = limparIdentificadorIfs(usuarioSessaoAtual).toUpperCase();
  if (uAtual.isEmpty) return true;
  final uCache = limparIdentificadorIfs(cacheUsuario).toUpperCase();
  final rId = limparIdentificadorIfs(cache.resourceId).toUpperCase();
  final eId = limparIdentificadorIfs(cache.employeeId).toUpperCase();
  return uAtual == uCache || uAtual == rId || uAtual == eId;
}


