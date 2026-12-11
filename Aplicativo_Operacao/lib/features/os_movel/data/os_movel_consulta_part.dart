part of 'os_movel_service.dart';

extension OsMovelConsultaExt on OsMovelService {
  Future<List<OrdemMovelItem>> listarAtribuicoesMoveis(
    TecnicoMovel tecnico, {
    List<OrdemMovelItem> cacheAnterior = const [],
    bool ignorarCacheDelta = false,
  }) async {
    const selsTask =
        'TaskSeq,OrderNo,WoNo,Description,LongDescription,Objstate,WorkTypeId,PriorityId,OrganizationId,OrganizationSite,ActualObjectId,ActualObjectDescription,PlannedStart,InspectionNote,Remark,TransferredToMobile';
    const selsTaskMaintEng =
        'TaskSeq,OrderNo,WoNo,Description,LongDescription,Objstate,WorkTypeId,PriorityId,OrganizationId,OrganizationSite,InspectionNote,Remark';
    const selsWorkOrder =
        'WoNo,WoStatusId,RegDate,Contract,OrgCode,ErrDescr,MchCode,WorkTypeId,ReportedBy,RounddefId';
    const selsWorkOrderSeguro =
        'WoNo,Objstate,RegDate,Contract,OrgCode,ErrDescr,MchCode,WorkTypeId,ReportedBy';
    const selsWo =
        'WoNo,Objstate,RegDate,Contract,OrgCode,ErrDescr,ErrDescrLo,MchCode,MchCodeDescription,PriorityId,WorkTypeId,ReportedBy';
    const selsWoMaintEng =
        'WoNo,Objstate,RegDate,Contract,OrgCode,ErrDescr,ErrDescrLo,MchCode,PriorityId,WorkTypeId,ReportedBy';
    const selsExecWt =
        'TaskSeq,ExecutionInstanceSeq,WoNo,Objstate,TaskObjState,ResourceSeq,ResourceId,AssignmentStart,AssignmentFinish,AllocatedStart,AllocatedFinish,WorkStart,WorkFinish,SentDate,DownloadedDate';
    const selsExecDesktop =
        'TaskSeq,ExecutionInstanceSeq,WoNo,Objstate,ResourceSeq,ResourceId,SentDate,DownloadedDate,MobileUser,AllocatedStart';
    const selsMwo =
        'MobileWorkOrderSeq,WoNo,TaskSeq,ExecutionInstanceSeq,EiStatusDb,TaskStatusDb,WoStatusDb,UserId,PersonId,Downloaded,DownloadedDate,PlannedStart,PlannedFinish,ErrDescr,TaskDescription';
    const selsMwoMaintEng =
        'MobileWorkOrderSeq,WoNo,TaskSeq,ExecutionInstanceSeq,UserId,Contract,AssignmentType,KeepReturn';

    const estadosAtivos = ['ASSIGNED', 'ACCEPTED', 'ONROUTE', 'WAITINGATLOCATION', 'WORKSTARTED', 'ONHOLD', 'PENDING'];
    final filtroEstadosWt = estadosAtivos
        .map((s) => "Objstate eq IfsApp.WorkTaskHandling.JtExecutionInstanceState'$s'")
        .join(' or ');
    final filtroEstadosMea = estadosAtivos
        .map((s) => "Objstate eq IfsApp.MaintEngApp.JtExecutionInstanceState'$s'")
        .join(' or ');
    final filtroEstadosWa = estadosAtivos
        .map((s) => "Objstate eq IfsApp.WorkAssignmentsHandling.JtExecutionInstanceState'$s'")
        .join(' or ');
    final filtroEstadosMwo = estadosAtivos.map((s) => "EiStatusDb eq '$s'").join(' or ');

    final userId = tecnico.resourceId.trim().toUpperCase();
    final filtroMwoTransf = userId.isNotEmpty
        ? "\$filter=${Uri.encodeComponent("UserId eq '${userId.replaceAll("'", "''")}' and ($filtroEstadosMwo)")}&"
        : "\$filter=${Uri.encodeComponent(filtroEstadosMwo)}&";

    final mwoFuture = _reqCascata('GET', [
      'MaintEngApp.svc/MobileWorkOrderSet?\$select=$selsMwoMaintEng&\$top=200',
      'TransferredTasksWorkAssignmentsHandling.svc/MobileWorkOrderSet?$filtroMwoTransf\$select=$selsMwo&\$orderby=MobileWorkOrderSeq desc&\$top=200',
    ]).catchError((Object e) {
      AppLogger.i.warn('OsMovelService', 'MobileWorkOrderSet indisponível', erro: e);
      return <String, dynamic>{'value': []};
    });

    final execAtivasFuture = tecnico.resourceSeq > 0
        ? _reqCascata(
            'GET',
            montarEndpointsExecAtivasIfs(
              resourceSeq: tecnico.resourceSeq,
              filtroEstadosWt: filtroEstadosWt,
              filtroEstadosMea: filtroEstadosMea,
              filtroEstadosWa: filtroEstadosWa,
              selsExecWt: selsExecWt,
              selsExecDesktop: selsExecDesktop,
            ),
          ).catchError((Object e) {
            AppLogger.i.warn('OsMovelService', 'Falha ao consultar execuções ativas', erro: e);
            return <String, dynamic>{'value': []};
          })
        : Future.value(<String, dynamic>{'value': []});

    final execConcluidasFuture = tecnico.resourceSeq > 0
        ? _reqCascata('GET', [
            "WorkTaskHandling.svc/JtExecutionInstanceSet?\$filter=${Uri.encodeComponent("ResourceSeq eq ${tecnico.resourceSeq} and SentDate ne null and (Objstate eq IfsApp.WorkTaskHandling.JtExecutionInstanceState'COMPLETED' or Objstate eq IfsApp.WorkTaskHandling.JtExecutionInstanceState'INCOMPLETED')")}&\$select=$selsExecWt&\$orderby=TaskSeq desc&\$top=40",
            'MaintEngApp.svc/CompletedAssignmentsSet?\$top=40',
            'TechPortalTaskExecution.svc/CompletedAssignmentsSet?\$top=40',
          ]).catchError((Object e) {
            AppLogger.i.warn('OsMovelService', 'Histórico de execuções indisponível', erro: e);
            return <String, dynamic>{'value': []};
          })
        : Future.value(<String, dynamic>{'value': []});

    final results = await Future.wait([mwoFuture, execAtivasFuture, execConcluidasFuture]);
    final mwoRows = filtrarMwoRowsDoTecnicoIfs(results[0]['value'], tecnico, userId);
    final execAtivasRows = filtrarExecAtivasDoTecnicoIfs(results[1]['value'], tecnico);
    final execConcluidasRows = normalizarConcluidasDoTecnicoIfs(results[2]['value'], tecnico);
    final outremExecKeys = <String>{};

    final execByKey = <String, Map<String, dynamic>>{
      for (final ex in execConcluidasRows) '${ex['TaskSeq']}:${ex['ExecutionInstanceSeq']}': ex,
      for (final ex in execAtivasRows) '${ex['TaskSeq']}:${ex['ExecutionInstanceSeq']}': ex,
    };

    // Proteção contra linhas KeepReturn='Keep' já concluídas/canceladas retornadas por MaintEngApp.svc/MobileWorkOrderSet
    final mwoSemExec = <Map<String, dynamic>>[];
    for (final m in mwoRows) {
      final k = '${m['TaskSeq']}:${m['ExecutionInstanceSeq']}';
      final stExplicito = (m['EiStatusDb'] ?? m['EiStatus'] ?? '').toString().trim();
      if (!execByKey.containsKey(k) && stExplicito.isEmpty) {
        mwoSemExec.add(m);
      }
    }
    if (mwoSemExec.isNotEmpty) {
      final tsSemExec = mwoSemExec
          .map((m) => int.tryParse('${m['TaskSeq'] ?? 0}') ?? 0)
          .where((n) => n > 0)
          .toSet()
          .toList();
      for (var i = 0; i < tsSemExec.length; i += 15) {
        final lote = tsSemExec.sublist(i, (i + 15).clamp(0, tsSemExec.length));
        final fltT = lote.map((n) => 'TaskSeq eq $n').join(' or ');
        final flt = tecnico.resourceSeq > 0 ? 'ResourceSeq eq ${tecnico.resourceSeq} and ($fltT)' : fltT;
        try {
          final rVerif = await _reqCascata('GET', [
            "WorkTaskHandling.svc/JtExecutionInstanceSet?\$filter=${Uri.encodeComponent(flt)}&\$select=$selsExecWt",
            "MaintEngApp.svc/JtExecutionInstanceSet?\$filter=${Uri.encodeComponent(flt)}",
          ]);
          for (final ex in ((rVerif['value'] as List?) ?? []).whereType<Map>()) {
            final mapEx = Map<String, dynamic>.from(ex);
            final k = '${mapEx['TaskSeq']}:${mapEx['ExecutionInstanceSeq']}';
            if (!pertenceAoTecnicoIfs(registro: mapEx, tecnico: tecnico)) {
              outremExecKeys.add(k);
              continue;
            }
            final stReal = normalizarEstadoExecIfs(mapEx['Objstate'] ?? mapEx['State']);
            if (stReal.isNotEmpty) mapEx['Objstate'] = stReal;
            final stTaskReal = normalizarEstadoTarefaIfs(mapEx['TaskObjState'] ?? mapEx['TaskStatusDb']);
            execByKey[k] = mapEx;
            if (!ehExecucaoEncerradaIfs(stReal) && !ehTarefaEncerradaIfs(stTaskReal) && !execAtivasRows.any((x) => '${x['TaskSeq']}:${x['ExecutionInstanceSeq']}' == k)) {
              execAtivasRows.add(mapEx);
            } else if ((stReal == 'COMPLETED' || stReal == 'INCOMPLETED' || stReal == 'INCOMPLETE') && !execConcluidasRows.any((x) => '${x['TaskSeq']}:${x['ExecutionInstanceSeq']}' == k)) {
              execConcluidasRows.add(mapEx);
            }
          }
        } catch (e) {
          AppLogger.i.warn('OsMovelService', 'Falha ao validar estado real de MobileWorkOrderSet', erro: e);
        }
      }
    }

    final todasExecRows = [...execAtivasRows, ...execConcluidasRows];

    final taskSeqs = <int>{
      ...todasExecRows.map((x) => int.tryParse('${x['TaskSeq'] ?? 0}') ?? 0),
      ...mwoRows.map((x) => int.tryParse('${x['TaskSeq'] ?? 0}') ?? 0),
    }..remove(0);

    final taskMap = <int, Map<String, dynamic>>{};
    final List<int> taskFaltantes;
    if (!ignorarCacheDelta && cacheAnterior.isNotEmpty) {
      final diffT = calcularDiffTarefasCacheIfs(cacheAnterior: cacheAnterior, taskSeqsAtuais: taskSeqs, todasExecRows: todasExecRows, mwoRows: mwoRows);
      taskMap.addAll(diffT.taskMapCache);
      taskFaltantes = diffT.taskSeqsFaltantes;
    } else {
      taskFaltantes = taskSeqs.toList();
    }
    await executarEmLotesParalelos(particionarIdsOData(taskFaltantes), (lote) async {
      final filtro = lote.map((n) => 'TaskSeq eq $n').join(' or ');
      try {
        final rt = await _reqCascata('GET', [
          "WorkTaskHandling.svc/JtTaskSet?\$filter=${Uri.encodeComponent(filtro)}&\$select=$selsTask",
          "WorkTaskHandling.svc/JtTaskSet?\$filter=${Uri.encodeComponent(filtro)}",
          "MaintEngApp.svc/JtTaskSet?\$filter=${Uri.encodeComponent(filtro)}&\$select=$selsTaskMaintEng",
        ]);
        for (final t in ((rt['value'] as List?) ?? []).cast<Map<String, dynamic>>()) {
          taskMap[int.tryParse('${t['TaskSeq'] ?? 0}') ?? 0] = t;
        }
      } catch (e) { AppLogger.i.warn('OsMovelService', 'Falha ao carregar lote de tarefas', erro: e); }
    });

    final woNos = <int>{
      ...todasExecRows.map((x) => int.tryParse('${x['WoNo'] ?? 0}') ?? 0),
      ...mwoRows.map((x) => int.tryParse('${x['WoNo'] ?? 0}') ?? 0),
      ...taskMap.values.map((t) => int.tryParse('${t['WoNo'] ?? 0}') ?? 0),
    }..remove(0);

    final woMap = <int, Map<String, dynamic>>{};
    final woList = woNos.toList();
    final List<int> woFaltantes;
    if (!ignorarCacheDelta && cacheAnterior.isNotEmpty) {
      final diffW = calcularDiffWoCacheIfs(cacheAnterior: cacheAnterior, woNosAtuais: woNos, todasExecRows: todasExecRows, mwoRows: mwoRows, taskMap: taskMap);
      woMap.addAll(diffW.woMapCache);
      woFaltantes = diffW.woNosFaltantes;
    } else {
      woFaltantes = woList;
    }
    await executarEmLotesParalelos(particionarIdsOData(woFaltantes), (lote) async {
      final filtro = lote.map((n) => 'WoNo eq $n').join(' or ');
      try {
        final rw = await _reqCascata('GET', [
          "WorkOrderHandling.svc/WorkOrderSet?\$filter=${Uri.encodeComponent(filtro)}&\$select=$selsWorkOrder",
          "WorkOrderHandling.svc/WorkOrderSet?\$filter=${Uri.encodeComponent(filtro)}&\$select=$selsWorkOrderSeguro",
          "MaintEngApp.svc/ActiveSeparateSet?\$filter=${Uri.encodeComponent(filtro)}&\$select=$selsWoMaintEng",
          "PrepareWorkOrderHandling.svc/ActiveSeparateSet?\$filter=${Uri.encodeComponent(filtro)}&\$select=$selsWo",
        ]);
        for (final w in ((rw['value'] as List?) ?? []).cast<Map<String, dynamic>>()) {
          woMap[int.tryParse('${w['WoNo'] ?? 0}') ?? 0] = w;
        }
      } catch (e) { AppLogger.i.warn('OsMovelService', 'Falha ao carregar cabeçalho de OS em lote', erro: e); }
    });

    final semErrDescrLo = woMap.entries.where((e) => e.value['_doCacheDelta'] != true && (e.value['ErrDescrLo'] ?? '').toString().trim().isEmpty).map((e) => e.key).toList();
    await executarEmLotesParalelos(particionarIdsOData(semErrDescrLo), (lote) async {
      final flt = lote.map((n) => 'WoNo eq $n').join(' or ');
      try {
        final rLo = await _req('GET', "MaintEngApp.svc/ActiveSeparateSet?\$filter=${Uri.encodeComponent(flt)}&\$select=WoNo,ErrDescrLo");
        for (final row in ((rLo['value'] as List?) ?? []).whereType<Map>()) {
          final n = int.tryParse('${row['WoNo'] ?? 0}') ?? 0;
          final lo = row['ErrDescrLo']?.toString() ?? '';
          if (n > 0 && lo.isNotEmpty && woMap[n] != null) woMap[n] = Map<String, dynamic>.from(woMap[n]!)..['ErrDescrLo'] = lo;
        }
      } on Object catch (e) { AppLogger.i.debug('OsMovelService', 'Enriquecimento opcional ErrDescrLo indisponível', erro: e); }
    });

    final faltantesHist = woList.where((n) => !woMap.containsKey(n)).toList();
    await executarEmLotesParalelos(particionarIdsOData(faltantesHist), (lote) async {
      final filtro = lote.map((n) => 'WoNo eq $n').join(' or ');
      try {
        final rh = await _req('GET', "HistoricalWorkOrderHandling.svc/HistoricalSeparateSet?\$filter=${Uri.encodeComponent(filtro)}&\$select=WoNo,Objstate,Contract,OrgCode,ErrDescr,ErrDescrLo,MchCode,MchCodeDescription");
        for (final h in ((rh['value'] as List?) ?? []).cast<Map<String, dynamic>>()) {
          woMap[int.tryParse('${h['WoNo'] ?? 0}') ?? 0] = h;
        }
      } catch (e) { AppLogger.i.debug('OsMovelService', 'HistoricalSeparateSet indisponível', erro: e); }
    });

    final mwoPorChave = <String, Map<String, dynamic>>{
      for (final m in mwoRows) '${m['TaskSeq']}:${m['ExecutionInstanceSeq']}': m,
    };
    final porWo = <int, OrdemMovelItem>{};
    final atribPorWo = <int, List<ExecucaoTarefaMovel>>{};

    void adicionar(Map<String, dynamic>? ex, Map<String, dynamic>? mwo) {
      final taskSeq = int.tryParse('${ex?['TaskSeq'] ?? mwo?['TaskSeq'] ?? 0}') ?? 0;
      final execSeq = int.tryParse('${ex?['ExecutionInstanceSeq'] ?? mwo?['ExecutionInstanceSeq'] ?? 0}') ?? 0;
      if (taskSeq == 0 || execSeq == 0) return;
      final t = taskMap[taskSeq] ?? const {};
      final woNo = int.tryParse('${ex?['WoNo'] ?? mwo?['WoNo'] ?? t['WoNo'] ?? 0}') ?? 0;
      if (woNo == 0) return;
      final w = woMap[woNo] ?? const {};
      final rawObj = ex?['Objstate'] ?? ex?['State'] ?? mwo?['EiStatusDb'] ?? mwo?['EiStatus'] ?? 'ASSIGNED';
      final objstateNorm = normalizarEstadoExecIfs(rawObj);
      final objstate = objstateNorm.isNotEmpty ? objstateNorm : 'ASSIGNED';
      final taskStNorm = normalizarEstadoTarefaIfs(t['Objstate'] ?? ex?['TaskObjState'] ?? mwo?['TaskStatusDb']);
      final woStNorm = normalizarEstadoWoIfs(w['Objstate'] ?? w['WoStatusId'] ?? mwo?['WoStatusDb']);
      if (ehExecucaoCanceladaIfs(objstate) || taskStNorm == 'CANCELLED' || woStNorm == 'CANCELLED') return;
      if (!ehExecucaoEncerradaIfs(objstate) &&
          (ehWoEncerradaIfs(woStNorm) || (ehTarefaEncerradaIfs(taskStNorm) && mwo == null))) {
        return;
      }
      final enviada = mwo != null || ((ex?['SentDate'] != null || ex?['DownloadedDate'] != null) && t['TransferredToMobile'] != false);

      final execObj = ExecucaoTarefaMovel(
        taskSeq: taskSeq,
        executionInstanceSeq: execSeq,
        orderNo: int.tryParse('${t['OrderNo'] ?? 0}') ?? 0,
        objstate: objstate,
        taskObjstate: taskStNorm,
        workTypeId: (t['WorkTypeId'] ?? w['WorkTypeId'] ?? '').toString().trim().toUpperCase(),
        description: (t['Description'] ?? mwo?['TaskDescription'] ?? 'Tarefa $taskSeq').toString(),
        longDescription: (t['LongDescription'] ?? '').toString(),
        actualObjectId: (t['ActualObjectId'] ?? t['ObjectId'] ?? w['MchCode'] ?? '').toString(),
        actualObjectDescription: (t['ActualObjectDescription'] ?? w['MchCodeDescription'] ?? '').toString(),
        site: (t['OrganizationSite'] ?? w['Contract'] ?? mwo?['Contract'] ?? tecnico.site).toString(),
        orgCode: (t['OrganizationId'] ?? w['OrgCode'] ?? tecnico.orgCode).toString(),
        inspectionNote: (t['InspectionNote'] ?? '').toString(),
        remark: (t['Remark'] ?? '').toString(),
        workStartIso: ex?['WorkStart']?.toString(),
        workFinishIso: ex?['WorkFinish']?.toString(),
        allocatedStartIso: (ex?['AllocatedStart'] ?? ex?['AssignmentStart'] ?? mwo?['PlannedStart'])?.toString(),
        sentDateIso: (ex?['SentDate'] ?? mwo?['SentDate'])?.toString(),
        downloadedDateIso: (ex?['DownloadedDate'] ?? mwo?['DownloadedDate'])?.toString(),
        enviadaParaCelular: enviada,
      );

      final listaAtrib = atribPorWo.putIfAbsent(woNo, () => <ExecucaoTarefaMovel>[]);
      if (!listaAtrib.any((x) => x.taskSeq == taskSeq && x.executionInstanceSeq == execSeq)) {
        listaAtrib.add(execObj);
      }

      final existente = porWo[woNo];
      if (existente != null) {
        final ativaNova = !ehExecucaoEncerradaIfs(objstate) && !ehTarefaEncerradaIfs(taskStNorm) && !ehWoEncerradaIfs(woStNorm);
        final ativaAntiga = !ehExecucaoEncerradaIfs(existente.objstate);
        final pNova = prioridadeEstadoExecIfs(objstate);
        final pAntiga = prioridadeEstadoExecIfs(existente.objstate);
        if (ativaNova && (!ativaAntiga || pNova > pAntiga || (pNova == pAntiga && taskSeq > existente.taskSeq))) {
          existente.taskSeq = taskSeq;
          existente.executionInstanceSeq = execSeq;
          existente.objstate = objstate;
        }
        if (enviada) existente.enviadaParaCelular = true;
        return;
      }

      porWo[woNo] = OrdemMovelItem(
        chave: '$woNo',
        woNo: woNo,
        taskSeq: taskSeq,
        executionInstanceSeq: execSeq,
        objstate: objstate,
        woObjstate: woStNorm,
        enviadaParaCelular: enviada,
        titulo: (w['ErrDescr'] ?? t['Description'] ?? mwo?['TaskDescription'] ?? 'OS $woNo').toString(),
        falhaOriginal: (w['ErrDescrLo'] ?? t['LongDescription'] ?? '').toString(),
        mchCode: (w['MchCode'] ?? t['ActualObjectId'] ?? t['ObjectId'] ?? '').toString(),
        mchDesc: (w['MchCodeDescription'] ?? t['ActualObjectDescription'] ?? '').toString(),
        site: (w['Contract'] ?? t['OrganizationSite'] ?? mwo?['Contract'] ?? tecnico.site).toString(),
        orgCode: (w['OrgCode'] ?? t['OrganizationId'] ?? tecnico.orgCode).toString(),
        rounddefId: (w['RounddefId'] ?? '').toString().trim(),
        workTypeId: (w['WorkTypeId'] ?? t['WorkTypeId'] ?? '').toString().trim().toUpperCase(),
      );
    }

    for (final ex in execAtivasRows) {
      adicionar(ex, mwoPorChave['${ex['TaskSeq']}:${ex['ExecutionInstanceSeq']}']);
    }
    for (final m in mwoRows) {
      final chaveMwo = '${m['TaskSeq']}:${m['ExecutionInstanceSeq']}';
      if (outremExecKeys.contains(chaveMwo)) continue;
      final exMatch = execByKey[chaveMwo];
      final stExpl = normalizarEstadoExecIfs(m['EiStatusDb'] ?? m['EiStatus']);
      final stRes = normalizarEstadoExecIfs(exMatch?['Objstate'] ?? exMatch?['State'] ?? stExpl);
      if ((exMatch == null && stExpl.isEmpty) || ehExecucaoCanceladaIfs(stRes)) continue;
      adicionar(exMatch, m);
    }
    for (final ex in execConcluidasRows) {
      adicionar(ex, mwoPorChave['${ex['TaskSeq']}:${ex['ExecutionInstanceSeq']}']);
    }
    return finalizarListaOrdensMoveisIfs(porWo, atribPorWo);
  }
}
