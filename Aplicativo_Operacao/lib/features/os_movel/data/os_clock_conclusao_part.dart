part of 'os_clock_repository.dart';

/// Extensão de conclusão de tarefas e ordens de serviço no IFS10 (`WORKDONE`),
/// separada de `os_clock_repository.dart` para manter os módulos enxutos e escaláveis.
extension OsClockRepositoryConclusaoExt on OsClockRepository {
  /// Helper compartilhado para avançar uma `JtTask` até `WORKDONE` (nunca `FINISHED`).
  Future<void> garantirTarefaWorkDone(int taskSeq, String objstateInicial) async {
    final stT = await _t.lerEstadoAtualTarefa(taskSeq, objstateInicial);
    if (kEstadosOsConcluidos.contains(stT)) return;
    final uT = 'WorkTaskHandling.svc/JtTaskSet(TaskSeq=$taskSeq)';
    if (stT != 'WORKSTARTED') {
      final iniciouTar = await _t.invocarListaComEtag(
        uT,
        'IfsApp.WorkTaskHandling',
        const ['JtTask_StartWork'],
      );
      if (!iniciouTar) {
        await _t.invocarListaComEtag(
          'TechPortalTaskExecution.svc/WorkTaskSet(TaskSeq=$taskSeq)',
          'IfsApp.TechPortalTaskExecution',
          const ['WorkTaskEntity_StartWork'],
        );
      }
    }
    var tarWorkDone = false;
    try {
      await _t.req('POST', 'WorkTaskHandling.svc/JtTaskWorkDone', corpo: {'TaskSeq': taskSeq});
      tarWorkDone = true;
    } on Object catch (e) {
      AppLogger.i.debug('OsClockRepo', 'JtTaskWorkDone fallback $taskSeq', detalhes: {'erro': '$e'});
    }
    if (!tarWorkDone) {
      tarWorkDone = await _t.invocarListaComEtag(
        uT,
        'IfsApp.WorkTaskHandling',
        const ['JtTask_EndWork', 'JtTask_WorkDone', 'JtTask_SetWorkDone'],
      );
    }
    var stPosT = await _t.lerEstadoAtualTarefa(taskSeq, tarWorkDone ? 'WORKDONE' : stT);
    if (!kEstadosOsConcluidos.contains(stPosT)) {
      await _t.invocarListaComEtag(
        'TechPortalTaskExecution.svc/WorkTaskSet(TaskSeq=$taskSeq)',
        'IfsApp.TechPortalTaskExecution',
        const ['WorkTaskEntity_EndWork'],
      );
      stPosT = await _t.lerEstadoAtualTarefa(taskSeq, stPosT);
    }
    if (!kEstadosOsConcluidos.contains(stPosT)) {
      var riOk = false;
      try {
        await _t.req('POST', 'ReportInWorkOrderHandling.svc/JtTaskWorkDone', corpo: {'TaskSeq': taskSeq});
        riOk = true;
      } on Object catch (e) {
        AppLogger.i.debug('OsClockRepo', 'ReportIn JtTaskWorkDone fallback $taskSeq', detalhes: {'erro': '$e'});
      }
      if (!riOk) {
        await _t.invocarListaComEtag(
          'ReportInWorkOrderHandling.svc/JtTaskSet(TaskSeq=$taskSeq)',
          'IfsApp.ReportInWorkOrderHandling',
          const ['JtTask_EndWork'],
        );
      }
      stPosT = await _t.lerEstadoAtualTarefa(taskSeq, stPosT);
    }
    if (!kEstadosOsConcluidos.contains(stPosT)) {
      await _t.invocarListaComEtag(
        'WorkTaskExecutionHandling.svc/JtTaskSet(TaskSeq=$taskSeq)',
        'IfsApp.WorkTaskExecutionHandling',
        const ['JtTask_EndWork'],
      );
    }
  }

  /// Helper compartilhado para transicionar o cabeçalho da OS até `WORKDONE` (nunca `FINISHED`).
  Future<void> garantirOsWorkDone(int woNo, String woObjstateInicial) async {
    final stWo = await _t.lerEstadoAtualOs(woNo, woObjstateInicial);
    if (kEstadosOsConcluidos.contains(stWo)) return;

    final entRiwo = 'ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=$woNo)';
    await _t.invocarListaComEtag(
      entRiwo,
      'IfsApp.ReportInWorkOrderHandling',
      const ['ActiveSeparate_Work'],
    );
    var stApos = await _t.lerEstadoAtualOs(woNo, stWo);
    if (!kEstadosOsConcluidos.contains(stApos)) {
      if (!{'RELEASED', 'STARTED'}.contains(stApos)) {
        await _t.invocarListaComEtag(
          entRiwo,
          'IfsApp.ReportInWorkOrderHandling',
          const ['ActiveSeparate_Release', 'ActiveSeparate_StartOrder'],
        );
        final stPosRel = await _t.lerEstadoAtualOs(woNo, stApos);
        if (stPosRel != 'STARTED' && !kEstadosOsConcluidos.contains(stPosRel)) {
          await _t.invocarListaComEtag(
            entRiwo,
            'IfsApp.ReportInWorkOrderHandling',
            const ['ActiveSeparate_StartOrder'],
          );
        }
      } else {
        await _t.invocarListaComEtag(
          entRiwo,
          'IfsApp.ReportInWorkOrderHandling',
          const ['ActiveSeparate_StartOrder'],
        );
      }
      await _t.invocarListaComEtag(
        entRiwo,
        'IfsApp.ReportInWorkOrderHandling',
        const ['ActiveSeparate_Work'],
      );
      stApos = await _t.lerEstadoAtualOs(woNo, stApos);
    }
    if (!kEstadosOsConcluidos.contains(stApos)) {
      final entMea = 'MaintEngApp.svc/ActiveSeparateSet(WoNo=$woNo)';
      await _t.invocarListaComEtag(
        entMea,
        'IfsApp.MaintEngApp',
        const ['ActiveSeparate_Work'],
      );
      stApos = await _t.lerEstadoAtualOs(woNo, stApos);
      if (!kEstadosOsConcluidos.contains(stApos)) {
        await _t.invocarListaComEtag(
          entMea,
          'IfsApp.MaintEngApp',
          const ['ActiveSeparate_StartOrder'],
        );
        await _t.invocarListaComEtag(
          entMea,
          'IfsApp.MaintEngApp',
          const ['ActiveSeparate_Work'],
        );
        stApos = await _t.lerEstadoAtualOs(woNo, stApos);
      }
    }
    if (!kEstadosOsConcluidos.contains(stApos)) {
      final entWo = 'PrepareWorkOrderHandling.svc/ActiveSeparateSet(WoNo=$woNo)';
      const ns = 'IfsApp.PrepareWorkOrderHandling';
      await _t.invocarListaComEtag(
        entWo,
        ns,
        const ['ActiveSeparate_WorkDone', 'ActiveSeparate_SetWorkDone', 'ActiveSeparate_ReportWorkDone'],
      );
      final stPrep = await _t.lerEstadoAtualOs(woNo, stApos);
      if (!kEstadosOsConcluidos.contains(stPrep)) {
        await _t.invocarListaComEtag(
          entWo,
          ns,
          const ['ActiveSeparate_StartOrder', 'ActiveSeparate_StartWork', 'ActiveSeparate_Start'],
        );
        await _t.invocarListaComEtag(
          entWo,
          ns,
          const ['ActiveSeparate_WorkDone', 'ActiveSeparate_SetWorkDone', 'ActiveSeparate_ReportWorkDone'],
        );
      }
    }
  }

  Future<void> _avancarEConcluirExecucaoNoIfs(int taskSeq, int execSeq, String stExec) async {
    if (kEstadosFinaisExec.contains(stExec)) {
      await devolverAtribuicaoMovelNoIfs(taskSeq, execSeq);
      return;
    }
    if (stExec == 'ASSIGNED') {
      await executarPontoTarefaRota(
        taskSeq: taskSeq,
        execSeq: execSeq,
        acao: 'iniciar_direto',
        currentState: stExec,
      );
    } else if ({'ACCEPTED', 'ONROUTE', 'WAITINGATLOCATION'}.contains(stExec)) {
      await executarPontoTarefaRota(
        taskSeq: taskSeq,
        execSeq: execSeq,
        acao: 'iniciar',
        currentState: stExec,
      );
    } else if (stExec == 'ONHOLD') {
      await executarPontoTarefaRota(
        taskSeq: taskSeq,
        execSeq: execSeq,
        acao: 'retomar',
        currentState: stExec,
      );
    }
    await _concluirExecucaoNoIfs(taskSeq, execSeq);
  }

  /// Processa eventuais `ExecutionInstanceSeq` duplicadas do mesmo técnico (`ResourceSeq`)
  /// na mesma `TaskSeq`, evitando que uma instância órfã impeça `JtTask`/`ActiveSeparate` de fechar.
  Future<void> _processarInstanciasIrmasMesmoTecnico(
    int taskSeq,
    int execSeqPrincipal,
    Future<void> Function(int irmSeq, String irmSt) aoProcessarIrma,
  ) async {
    if (taskSeq <= 0 || execSeqPrincipal <= 0) return;
    try {
      final res = await _t.reqCascata('GET', [
        'WorkTaskHandling.svc/JtExecutionInstanceSet?\$filter=TaskSeq%20eq%20$taskSeq&\$select=TaskSeq,ExecutionInstanceSeq,ResourceSeq,Objstate',
        'MaintEngApp.svc/JtExecutionInstanceSet?\$filter=TaskSeq%20eq%20$taskSeq&\$select=TaskSeq,ExecutionInstanceSeq,ResourceSeq,Objstate',
      ]);
      final rows = ((res['value'] as List?) ?? const []).whereType<Map>().toList();
      if (rows.length <= 1) return;
      final principal = rows.cast<Map?>().firstWhere(
        (r) => int.tryParse('${r?['ExecutionInstanceSeq'] ?? 0}') == execSeqPrincipal,
        orElse: () => null,
      );
      final resourceSeq = int.tryParse('${principal?['ResourceSeq'] ?? 0}') ?? 0;
      if (resourceSeq <= 0) return;

      for (final r in rows) {
        final irmSeq = int.tryParse('${r['ExecutionInstanceSeq'] ?? 0}') ?? 0;
        final irmRes = int.tryParse('${r['ResourceSeq'] ?? 0}') ?? 0;
        final irmSt = (r['Objstate'] ?? '').toString().trim().toUpperCase();
        if (irmSeq <= 0 || irmSeq == execSeqPrincipal || irmRes != resourceSeq) continue;
        if (kEstadosFinaisExec.contains(irmSt)) {
          if (irmSt != 'CANCELLED' && irmSt != 'CANCELED') {
            await devolverAtribuicaoMovelNoIfs(taskSeq, irmSeq);
          }
          continue;
        }
        try {
          await aoProcessarIrma(irmSeq, irmSt);
        } on Object catch (e) {
          AppLogger.i.debug(
            'OsClockRepo',
            'Falha ao processar instância irmã $taskSeq:$irmSeq',
            detalhes: {'erro': '$e'},
          );
        }
      }
    } on Object catch (e) {
      AppLogger.i.debug('OsClockRepo', 'Consulta de instâncias irmãs ignorada $taskSeq', detalhes: {'erro': '$e'});
    }
  }

  Future<bool> concluirTarefaRotaNoIfs({
    required int woNo,
    required int taskSeq,
    required int execSeq,
    required Future<String> Function({required int taskSeq, required String nota}) gravarNotaInspecaoFn,
    required Future<List<TarefaMovel>> Function(int woNo) listarTarefasFn,
    String? notaInspecao,
    bool tentarConcluirOsSeTodasFinais = true,
  }) async {
    if (notaInspecao != null && notaInspecao.trim().isNotEmpty) {
      await gravarNotaInspecaoFn(taskSeq: taskSeq, nota: notaInspecao);
    }

    final stExec = await _t.lerEstadoAtualExecucao(taskSeq, execSeq, '');
    await _avancarEConcluirExecucaoNoIfs(taskSeq, execSeq, stExec);
    await _processarInstanciasIrmasMesmoTecnico(
      taskSeq,
      execSeq,
      (irmSeq, irmSt) => _avancarEConcluirExecucaoNoIfs(taskSeq, irmSeq, irmSt),
    );

    await garantirTarefaWorkDone(taskSeq, '');

    if (tentarConcluirOsSeTodasFinais && woNo > 0) {
      try {
        final tarefas = await listarTarefasFn(woNo);
        final todasFinais = tarefas.isNotEmpty &&
            tarefas.every((t) => kEstadosOsConcluidos.contains(t.objstate.toUpperCase()));
        if (todasFinais) {
          await concluirOsRotaParaWorkdoneNoIfs(woNo);
          final stOsPos = await _t.lerEstadoAtualOs(woNo, '');
          return kEstadosOsConcluidos.contains(stOsPos);
        }
      } on Object catch (e) {
        AppLogger.i.debug('OsClockRepo', 'Falha ao checar fechamento global da OS $woNo', detalhes: {'erro': '$e'});
      }
    }
    return false;
  }

  /// Transiciona a OS de Rota para `WORKDONE` (nunca estado definitivo),
  /// tornando-a imediatamente visível no painel desktop (`buscarListaWorkdone`).
  Future<void> concluirOsRotaParaWorkdoneNoIfs(int woNo) async {
    if (woNo <= 0) return;
    await garantirOsWorkDone(woNo, '');
  }

  /// Sincroniza de uma só vez os horários confirmados pelo técnico:
  /// 1) grava datas e classificação em `JtTaskSet`;
  /// 2) conclui execução móvel com os horários informados;
  /// 3) grava `ErrDescrLo` padronizado em CRLF;
  /// 4) garante status máximo `WORKDONE` (`Serviço Concluído`), NUNCA `FINISHED`.
  /// (Aba `Lançamento` é ignorada conforme regra operacional.)
  Future<void> sincronizarHorariosEConcluirNoIFS({
    required OrdemMovelItem item,
    required String textoErrDescrLo,
    required bool is0800,
    required bool isAcomp,
    required Map<String, dynamic> dados0800,
    required Map<String, dynamic> dadosAcomp,
    required Map<String, String> pontos,
    required Future<List<TarefaMovel>> Function(int woNo) listarTarefasFn,
    required Future<void> Function(int woNo, String texto) gravarDescricaoFalhaFn,
    Map<String, bool> pontosNaoTem = const {},
    void Function(String etapa)? aoProgresso,
  }) async {
    final dataBase = (is0800
            ? dados0800['data']?.toString()
            : (isAcomp ? dadosAcomp['data']?.toString() : dados0800['data']?.toString())) ??
        DateTime.now().toIso8601String().substring(0, 10);

    final seq = resolverSequenciaCronologicaIso(
      dataYmd: dataBase,
      horaChamada: is0800 ? dados0800['horaChamada']?.toString() : null,
      semHoraChamada: !is0800 || dados0800['semHoraChamada'] == true,
      pontos: pontos,
      pontosNaoTem: pontosNaoTem,
    );
    final patchDatas = montarPatchDatasTarefa(
      is0800: is0800,
      isAcomp: isAcomp,
      dados0800: dados0800,
      dadosAcomp: dadosAcomp,
      pontos: pontos,
      pontosNaoTem: pontosNaoTem,
    );

    aoProgresso?.call('1/4 · Gravando datas e classificação nas tarefas...');
    final tarefas = await listarTarefasFn(item.woNo).catchError((_) => <TarefaMovel>[]);
    final idsTarefasAtivas = <int>{
      if (item.taskSeq > 0) item.taskSeq,
      ...tarefas
          .where((t) => !kEstadosOsConcluidos.contains(t.objstate.toUpperCase()))
          .map((t) => t.taskSeq),
    };

    for (final t in tarefas) {
      if ({'NEW', 'UNDERPREPARATION'}.contains(t.objstate.toUpperCase())) {
        await _t.invocarListaComEtag(
          'WorkTaskHandling.svc/JtTaskSet(TaskSeq=${t.taskSeq})',
          'IfsApp.WorkTaskHandling',
          const ['JtTask_Release', 'JtTask_Prepare'],
        );
      }
    }
    final patchPreConclusao = Map<String, dynamic>.from(patchDatas)
      ..remove('ActualStart')
      ..remove('ActualFinish');
    if (patchPreConclusao.isNotEmpty) {
      for (final ts in idsTarefasAtivas) {
        await aplicarPatchDatasTarefaNoIFS(ts, patchPreConclusao);
      }
    }

    aoProgresso?.call('2/4 · Atualizando execução móvel no IFS...');
    if (item.taskSeq > 0 && item.executionInstanceSeq > 0) {
      var st = await _t.lerEstadoAtualExecucao(item.taskSeq, item.executionInstanceSeq, item.objstate);
      if (!kEstadosFinaisExec.contains(st)) {
        if (st == 'ASSIGNED') {
          try {
            await _invocarAcaoExecucao(item.taskSeq, item.executionInstanceSeq, 'JtExecutionInstance_Accept');
            st = 'ACCEPTED';
          } on Object catch (e) {
            AppLogger.i.debug('OsClockRepo', 'Accept fallback', detalhes: {'erro': '$e'});
          }
        }
        if ({'ASSIGNED', 'ACCEPTED'}.contains(st)) {
          var viajou = false;
          if (seq.isoViagem != null) {
            try {
              await _invocarAcaoExecucaoComCorpo(
                item.taskSeq,
                item.executionInstanceSeq,
                'JtExecutionInstance_CustomTravel',
                {'AssignmentStart': seq.isoViagem},
              );
              viajou = true;
              st = 'ONROUTE';
            } on Object catch (e) {
              AppLogger.i.debug('OsClockRepo', 'CustomTravel fallback', detalhes: {'erro': '$e'});
            }
          }
          if (!viajou) {
            try {
              await _invocarAcaoExecucao(item.taskSeq, item.executionInstanceSeq, 'JtExecutionInstance_Travel');
              st = 'ONROUTE';
            } on Object catch (e) {
              AppLogger.i.debug('OsClockRepo', 'Travel fallback', detalhes: {'erro': '$e'});
            }
          }
        }
        if ({'ASSIGNED', 'ACCEPTED', 'ONROUTE'}.contains(st)) {
          try {
            await _invocarAcaoExecucao(item.taskSeq, item.executionInstanceSeq, 'JtExecutionInstance_Arrived');
            st = 'WAITINGATLOCATION';
          } on Object catch (e) {
            AppLogger.i.debug('OsClockRepo', 'Arrived fallback', detalhes: {'erro': '$e'});
          }
        }
        if ({'ASSIGNED', 'ACCEPTED', 'ONROUTE', 'WAITINGATLOCATION'}.contains(st)) {
          var iniciou = false;
          if (seq.isoInicioTrabalho != null) {
            try {
              await _invocarAcaoExecucaoComCorpo(
                item.taskSeq,
                item.executionInstanceSeq,
                'JtExecutionInstance_CustomStartWork',
                {
                  'WorkStart': seq.isoInicioTrabalho,
                  'AssignmentStart': seq.isoViagem ?? seq.isoInicioTrabalho,
                },
              );
              iniciou = true;
              st = 'WORKSTARTED';
            } on Object catch (e) {
              AppLogger.i.debug('OsClockRepo', 'CustomStartWork fallback', detalhes: {'erro': '$e'});
            }
          }
          if (!iniciou) {
            try {
              await _invocarAcaoExecucao(item.taskSeq, item.executionInstanceSeq, 'JtExecutionInstance_StartWork');
              st = 'WORKSTARTED';
            } on Object catch (e) {
              AppLogger.i.debug('OsClockRepo', 'StartWork fallback', detalhes: {'erro': '$e'});
            }
          }
        }

        await _concluirExecucaoNoIfs(
          item.taskSeq,
          item.executionInstanceSeq,
          isoFimTrabalho: seq.isoFimTrabalho,
        );
      }
    }

    aoProgresso?.call('3/4 · Salvando Descrição da Falha e datas finais na OS...');
    for (final ts in idsTarefasAtivas) {
      await aplicarPatchDatasTarefaNoIFS(ts, patchDatas);
    }
    await gravarDescricaoFalhaFn(item.woNo, textoErrDescrLo);

    aoProgresso?.call('4/4 · Marcando como Serviço Concluído (WORKDONE)...');
    for (final t in tarefas) {
      await garantirTarefaWorkDone(t.taskSeq, t.objstate);
    }

    await garantirOsWorkDone(item.woNo, item.woObjstate);
  }
}
