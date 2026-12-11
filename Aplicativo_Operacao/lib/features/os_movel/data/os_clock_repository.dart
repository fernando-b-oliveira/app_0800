import '../../../core/logging/app_logger.dart';
import '../domain/formatar_falha_campo.dart';
import 'os_ifs_transport.dart';

part 'os_clock_conclusao_part.dart';

/// Repositório de ponto sequencial, workflow móvel (`WorkflowConfigId = 2`),
/// transições de `JtExecutionInstance`/`JtTask`/`ActiveSeparate` (máximo `WORKDONE`)
/// e conclusão parcial/incompleta no IFS10.
class OsClockRepository {
  final OsIfsTransport _t;

  OsClockRepository(this._t);

  Future<void> invocarAcaoExecucao(int taskSeq, int execSeq, String acao) =>
      _invocarAcaoExecucaoComCorpo(taskSeq, execSeq, acao, const <String, dynamic>{});

  /// Em atribuições baixadas para o móvel (todas as rotas de PM), `Travel`/`StartWork` comuns dão
  /// ORA-20110 NOSTATUSCHGALLOWSTATUSLOCKED e o TechPortal não enxerga a atribuição (404).
  /// Validado ao vivo em 04/12/2026 (perfil técnico, OS 38473): `MaintEngApp` `CustomTravel` e
  /// `CustomStartWork` passam pela trava. Por isso tentam primeiro; o caminho antigo vira fallback.
  Future<void> _invocarAcaoExecucao(int taskSeq, int execSeq, String acao) async {
    final agora = '${DateTime.now().toIso8601String().substring(0, 19)}Z';
    final custom = switch (acao) {
      'JtExecutionInstance_Travel' => ('JtExecutionInstance_CustomTravel', <String, dynamic>{'AssignmentStart': agora}),
      'JtExecutionInstance_StartWork' => (
          'JtExecutionInstance_CustomStartWork',
          <String, dynamic>{'WorkStart': agora, 'AssignmentStart': agora},
        ),
      _ => null,
    };
    if (custom != null) {
      try {
        await _invocarAcaoExecucaoComCorpo(taskSeq, execSeq, custom.$1, custom.$2);
        return;
      } on Object catch (e) {
        AppLogger.i.debug('OsClockRepo', '${custom.$1} indisponível, usando $acao', detalhes: {'erro': '$e'});
      }
    }
    await invocarAcaoExecucao(taskSeq, execSeq, acao);
  }

  Future<void> _invocarAcaoExecucaoComCorpo(
    int taskSeq,
    int execSeq,
    String acao,
    Map<String, dynamic> corpo,
  ) async {
    final sufixo = acao.startsWith('JtExecutionInstance_')
        ? acao.substring('JtExecutionInstance_'.length)
        : acao;
    final candidatos = acao.startsWith('JtExecutionInstance_Custom')
        ? [
            (
              ent: 'MaintEngApp.svc/JtExecutionInstanceSet(TaskSeq=$taskSeq,ExecutionInstanceSeq=$execSeq)',
              ns: 'IfsApp.MaintEngApp',
              nomeAcao: acao,
              usarSelect: true,
            ),
          ]
        : [
            (
              ent: 'WorkTaskHandling.svc/JtExecutionInstanceSet(TaskSeq=$taskSeq,ExecutionInstanceSeq=$execSeq)',
              ns: 'IfsApp.WorkTaskHandling',
              nomeAcao: acao,
              usarSelect: true,
            ),
            (
              ent: 'MaintEngApp.svc/JtExecutionInstanceSet(TaskSeq=$taskSeq,ExecutionInstanceSeq=$execSeq)',
              ns: 'IfsApp.MaintEngApp',
              nomeAcao: acao,
              usarSelect: true,
            ),
            (
              ent: 'WorkTaskExecutionHandling.svc/JtExecutionInstanceSet(TaskSeq=$taskSeq,ExecutionInstanceSeq=$execSeq)',
              ns: 'IfsApp.WorkTaskExecutionHandling',
              nomeAcao: acao,
              usarSelect: true,
            ),
            (
              ent: 'TechPortalTaskExecution.svc/AssignedAssignmentsSet(TaskSeq=$taskSeq,ExecutionInstanceSeq=$execSeq)',
              ns: 'IfsApp.TechPortalTaskExecution',
              nomeAcao: 'MyAssignmentEntity_$sufixo',
              usarSelect: false,
            ),
            (
              ent: 'TechPortalTaskExecution.svc/OngoingAssignmentsSet(TaskSeq=$taskSeq,ExecutionInstanceSeq=$execSeq)',
              ns: 'IfsApp.TechPortalTaskExecution',
              nomeAcao: 'MyAssignmentEntity_$sufixo',
              usarSelect: false,
            ),
          ];

    final erros = <String>[];
    for (final c in candidatos) {
      String etag = '*';
      try {
        final getUrl = c.usarSelect
            ? '${c.ent}?\$select=TaskSeq,ExecutionInstanceSeq,Objstate'
            : c.ent;
        final atual = await _t.req('GET', getUrl);
        if (atual['@odata.etag'] != null) etag = atual['@odata.etag'].toString();
      } on Object catch (e) {
        AppLogger.i.debug('OsClockRepo', 'ETag fallback em ${c.ent}', detalhes: {'erro': '$e'});
      }
      try {
        await _t.req('POST', '${c.ent}/${c.ns}.${c.nomeAcao}', corpo: corpo, extraHeaders: {'If-Match': etag});
        return;
      } catch (e) {
        erros.add('${c.ent}/${c.nomeAcao}: ${limparPrefixoException(e.toString())}');
      }
    }
    throw Exception(formatarErroCascataIfs(erros));
  }

  /// Devolve a atribuição móvel (`KeepReturn = Return`) no MWO (`MaintEngApp.svc/SetReturnWA`)
  /// para que a tarefa não fique presa em "Trabalho Concluído" aguardando clique manual em "Devolução".
  /// Best-effort: ignora falhas quando a OS/tarefa não possui registro ativo no MWO.
  Future<void> devolverAtribuicaoMovelNoIfs(int taskSeq, int execSeq) async {
    if (taskSeq <= 0 || execSeq <= 0) return;
    try {
      await _t.req('POST', 'MaintEngApp.svc/SetReturnWA', corpo: {
        'TaskSeq': taskSeq,
        'ExecutionInstanceSeq': execSeq,
      });
    } on Object catch (e) {
      AppLogger.i.debug(
        'OsClockRepo',
        'SetReturnWA opcional ignorado $taskSeq:$execSeq',
        detalhes: {'erro': '$e'},
      );
    }
  }

  /// Conclui a atribuição móvel da tarefa usando fluxo nativo `MSG_TEC_AURENA`
  /// (`TechPortalTaskExecution`, `WorkTaskHandling`, `WorkTaskExecutionHandling` e `MaintEngApp`),
  /// sem mascarar falhas reais atrás de projeções administrativas sem acesso,
  /// e em seguida executa a devolução móvel (`SetReturnWA`).
  Future<void> _concluirExecucaoNoIfs(
    int taskSeq,
    int execSeq, {
    String? isoFimTrabalho,
  }) async {
    await _executarConclusaoExecucaoNoIfs(
      taskSeq,
      execSeq,
      isoFimTrabalho: isoFimTrabalho,
    );
    await devolverAtribuicaoMovelNoIfs(taskSeq, execSeq);
  }

  Future<void> _executarConclusaoExecucaoNoIfs(
    int taskSeq,
    int execSeq, {
    String? isoFimTrabalho,
  }) async {
    final stAtual = await _t.lerEstadoAtualExecucao(taskSeq, execSeq, '');
    if (kEstadosFinaisExec.contains(stAtual)) return;

    final erros = <String>[];

    // CustomCompleteWork é o único caminho que passa pela trava MWO (ORA-20110) — validado ao vivo
    // em 04/12/2026 (214914 WORKSTARTED → COMPLETED). Sem hora informada (conclusão da rota), usa agora.
    if (isoFimTrabalho == null || isoFimTrabalho.isEmpty) {
      isoFimTrabalho = '${DateTime.now().toIso8601String().substring(0, 19)}Z';
    }
    {
      try {
        await _invocarAcaoExecucaoComCorpo(
          taskSeq,
          execSeq,
          'JtExecutionInstance_CustomCompleteWork',
          {'WorkFinish': isoFimTrabalho},
        );
        return;
      } catch (e) {
        erros.add(limparPrefixoException(e.toString()));
      }
    }

    // Em atribuições baixadas para o móvel (MWO), MaintEngApp.svc é a projeção liberada
    // enquanto WorkTaskHandling retorna ORA-20110: NOSTATUSCHGALLOWSTATUSLOCKED.
    try {
      final entMea = 'MaintEngApp.svc/JtExecutionInstanceSet(TaskSeq=$taskSeq,ExecutionInstanceSeq=$execSeq)';
      var etagMea = '*';
      try {
        final atualMea = await _t.req('GET', '$entMea?\$select=TaskSeq,ExecutionInstanceSeq,Objstate');
        final stMea = (atualMea['Objstate'] ?? '').toString().trim().toUpperCase();
        if (kEstadosFinaisExec.contains(stMea)) return;
        if (atualMea['@odata.etag'] != null) etagMea = atualMea['@odata.etag'].toString();
      } on Object catch (e) {
        AppLogger.i.debug('OsClockRepo', 'ETag fallback MaintEngApp $taskSeq:$execSeq', detalhes: {'erro': '$e'});
      }
      await _t.req(
        'POST',
        '$entMea/IfsApp.MaintEngApp.JtExecutionInstance_Complete',
        corpo: const <String, dynamic>{},
        extraHeaders: {'If-Match': etagMea},
      );
      return;
    } catch (e) {
      erros.add('MaintEngApp.svc/JtExecutionInstance_Complete: ${limparPrefixoException(e.toString())}');
    }

    for (final ent in [
      'TechPortalTaskExecution.svc/OngoingAssignmentsSet(TaskSeq=$taskSeq,ExecutionInstanceSeq=$execSeq)',
      'TechPortalTaskExecution.svc/AssignedAssignmentsSet(TaskSeq=$taskSeq,ExecutionInstanceSeq=$execSeq)',
    ]) {
      var etag = '*';
      var wfCfgId = 2;
      var recursoAusente = false;
      try {
        final atual = await _t.req('GET', ent);
        if (atual['@odata.etag'] != null) etag = atual['@odata.etag'].toString();
        final cfg = int.tryParse('${atual['WorkflowConfigId'] ?? 0}') ?? 0;
        if (cfg > 0) wfCfgId = cfg;
      } on Object catch (e) {
        final msgLow = e.toString().toLowerCase();
        if (msgLow.contains('odp_resource_notfound') || msgLow.contains('resource not found')) {
          recursoAusente = true;
          erros.add('$ent: ${limparPrefixoException(e.toString())}');
        } else {
          AppLogger.i.debug('OsClockRepo', 'WorkflowConfigId fallback em $ent', detalhes: {'erro': '$e'});
        }
      }
      if (recursoAusente) continue;
      try {
        await _t.req(
          'POST',
          '$ent/IfsApp.TechPortalTaskExecution.MyAssignmentEntity_CompleteAssignment',
          corpo: {'WorkflowConfigId': wfCfgId},
          extraHeaders: {'If-Match': etag},
        );
        return;
      } catch (e) {
        erros.add('$ent/MyAssignmentEntity_CompleteAssignment: ${limparPrefixoException(e.toString())}');
      }
      try {
        await _t.req(
          'POST',
          '$ent/IfsApp.TechPortalTaskExecution.MyAssignmentEntity_Complete',
          corpo: const <String, dynamic>{},
          extraHeaders: {'If-Match': etag},
        );
        return;
      } catch (e) {
        erros.add('$ent/MyAssignmentEntity_Complete: ${limparPrefixoException(e.toString())}');
      }
    }

    try {
      await _t.reqCascata('POST', const [
        'TechPortalTaskExecution.svc/CompleteAssignmentWithoutSignOffReq',
        'WorkTaskHandling.svc/CompleteAssignmentWithoutSignOffReq',
        'WorkTaskExecutionHandling.svc/CompleteAssignmentWithoutSignOffReq',
      ], corpo: {
        'TaskSeq': taskSeq,
        'ExecutionInstanceSeq': execSeq,
      });
      return;
    } catch (e) {
      erros.add(limparPrefixoException(e.toString()));
    }

    try {
      await _t.reqCascata('POST', const [
        'WorkTaskHandling.svc/CompleteWorkAssignmentWithoutSignOffReq',
        'WorkTaskExecutionHandling.svc/CompleteWorkAssignmentWithoutSignOffReq',
      ], corpo: {
        'TaskSeq': taskSeq,
        'ExecutionInstanceSeq': execSeq,
        'TimeToComplete': 0,
      });
      return;
    } catch (e) {
      erros.add(limparPrefixoException(e.toString()));
    }

    try {
      await _invocarAcaoExecucao(taskSeq, execSeq, 'JtExecutionInstance_Complete');
      return;
    } catch (e) {
      erros.add(limparPrefixoException(e.toString()));
    }

    final stPos = await _t.lerEstadoAtualExecucao(taskSeq, execSeq, '');
    if (kEstadosFinaisExec.contains(stPos)) return;
    throw Exception(formatarErroCascataIfs(erros));
  }

  /// Aplica PATCH resiliente de datas e classificação (`FixedStart`, `ActualStart`,
  /// `ActualFinish`, `PlannedStart`, `PlannedFinish`, `WorkTypeId`, `WorkStageId`, `PriorityId`)
  /// na tarefa (`JtTaskSet`), com fallback em blocos igual à `Extensao_IFS2`.
  Future<void> aplicarPatchDatasTarefaNoIFS(int taskSeq, Map<String, dynamic> patchData) async {
    if (taskSeq <= 0 || patchData.isEmpty) return;

    Future<bool> patchParcial(Map<String, dynamic> parcial) async {
      if (parcial.isEmpty) return true;
      for (final svc in const [
        'WorkTaskHandling.svc',
        'ReportInWorkOrderHandling.svc',
        'MaintEngApp.svc',
        'PrepareWorkOrderHandling.svc',
      ]) {
        final ent = '$svc/JtTaskSet(TaskSeq=$taskSeq)';
        String etag = '*';
        try {
          final g = await _t.req('GET', '$ent?\$select=TaskSeq,Objstate');
          if (g['@odata.etag'] != null) etag = g['@odata.etag'].toString();
        } on Object catch (e) {
          AppLogger.i.debug('OsClockRepo', 'ETag fallback tarefa $taskSeq em $svc', detalhes: {'erro': '$e'});
        }
        try {
          await _t.req('PATCH', ent, corpo: parcial, extraHeaders: {'If-Match': etag});
          return true;
        } on Object catch (e) {
          AppLogger.i.debug('OsClockRepo', 'Patch parcial tarefa $taskSeq em $svc falhou', detalhes: {'erro': '$e'});
        }
      }
      return false;
    }

    if (await patchParcial(patchData)) return;

    final blocoClass = <String, dynamic>{
      if (patchData['WorkTypeId'] != null) 'WorkTypeId': patchData['WorkTypeId'],
      if (patchData['WorkStageId'] != null) 'WorkStageId': patchData['WorkStageId'],
      if (patchData['PriorityId'] != null) 'PriorityId': patchData['PriorityId'],
    };
    if (blocoClass.isNotEmpty && !await patchParcial(blocoClass)) {
      for (final e in blocoClass.entries) {
        await patchParcial({e.key: e.value});
      }
    }

    final blocoPlan = <String, dynamic>{
      if (patchData['PlannedStart'] != null) 'PlannedStart': patchData['PlannedStart'],
      if (patchData['PlannedFinish'] != null) 'PlannedFinish': patchData['PlannedFinish'],
    };
    if (blocoPlan.isNotEmpty) {
      await patchParcial(blocoPlan);
    }

    final blocoReal = <String, dynamic>{
      if (patchData['FixedStart'] != null) 'FixedStart': patchData['FixedStart'],
      if (patchData['ActualStart'] != null) 'ActualStart': patchData['ActualStart'],
      if (patchData['ActualFinish'] != null) 'ActualFinish': patchData['ActualFinish'],
    };
    if (blocoReal.isNotEmpty && !await patchParcial(blocoReal)) {
      for (final e in blocoReal.entries) {
        await patchParcial({e.key: e.value});
      }
    }
  }

  Future<bool> _invocarTechPortalWorkflow({
    required int taskSeq,
    required int execSeq,
    required String acaoWorkflow,
    required String acaoSimples,
    bool passarWorkflowCfgBody = true,
  }) async {
    for (final ent in [
      'TechPortalTaskExecution.svc/OngoingAssignmentsSet(TaskSeq=$taskSeq,ExecutionInstanceSeq=$execSeq)',
      'TechPortalTaskExecution.svc/AssignedAssignmentsSet(TaskSeq=$taskSeq,ExecutionInstanceSeq=$execSeq)',
    ]) {
      var etag = '*';
      var wfCfg = 2;
      var recursoAusente = false;
      try {
        final g = await _t.req('GET', ent);
        if (g['@odata.etag'] != null) etag = g['@odata.etag'].toString();
        final cfg = int.tryParse('${g['WorkflowConfigId'] ?? 0}') ?? 0;
        if (cfg > 0) wfCfg = cfg;
      } on Object catch (e) {
        final msgLow = e.toString().toLowerCase();
        if (msgLow.contains('odp_resource_notfound') || msgLow.contains('resource not found')) {
          recursoAusente = true;
        } else {
          AppLogger.i.debug('OsClockRepo', 'WorkflowCfg fallback $taskSeq', detalhes: {'erro': '$e'});
        }
      }
      if (recursoAusente) continue;

      try {
        await _t.req(
          'POST',
          '$ent/IfsApp.TechPortalTaskExecution.$acaoWorkflow',
          corpo: passarWorkflowCfgBody ? {'WorkflowConfigId': wfCfg} : const <String, dynamic>{},
          extraHeaders: {'If-Match': etag},
        );
        return true;
      } on Object catch (e) {
        AppLogger.i.debug('OsClockRepo', '$acaoWorkflow fallback $taskSeq', detalhes: {'erro': '$e'});
      }

      if (acaoSimples.isNotEmpty) {
        try {
          await _t.req(
            'POST',
            '$ent/IfsApp.TechPortalTaskExecution.$acaoSimples',
            corpo: const <String, dynamic>{},
            extraHeaders: {'If-Match': etag},
          );
          return true;
        } on Object catch (e) {
          AppLogger.i.debug('OsClockRepo', '$acaoSimples fallback $taskSeq', detalhes: {'erro': '$e'});
        }
      }
    }
    return false;
  }

  String _formatarIsoLocalSemMs(String? rawIso) {
    final clean = (rawIso ?? '').trim();
    final m = RegExp(r'^(\d{4}-\d{2}-\d{2})T(\d{2}:\d{2}:\d{2})').firstMatch(clean);
    if (m != null) {
      return '${m.group(1)}T${m.group(2)}Z';
    }
    final dt = DateTime.tryParse(clean) ?? DateTime.now();
    final y = dt.year.toString().padLeft(4, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$y-$mo-${d}T$h:$min:${s}Z';
  }

  /// Bate ponto em tempo real na tarefa da rota seguindo `WorkflowConfigId = 2`:
  /// `'em_rota'`, `'cheguei'`, `'iniciar'`, `'iniciar_direto'`, `'pausar'`, `'retomar'`,
  /// `'retorno_iniciar'` e `'retorno_parar'` (opcionais de retorno à base MSGÁS).
  Future<String> executarPontoTarefaRota({
    required int taskSeq,
    required int execSeq,
    required String acao,
    required String currentState,
    String? timestampIso,
    String? estadoAntesPausa,
  }) async {
    if (acao == 'retorno_iniciar') {
      final startIso = _formatarIsoLocalSemMs(timestampIso);
      await _t.reqCascata('POST', const [
        'TechPortalTaskExecution.svc/StartReturnTravel',
        'MaintEngApp.svc/StartReturnTravel',
      ], corpo: {
        'TaskSeq': taskSeq,
        'ExecutionInstanceSeq': execSeq,
        'StartTime': startIso,
      });
      return 'RETURN_TRAVEL';
    }
    if (acao == 'retorno_parar') {
      final stopIso = _formatarIsoLocalSemMs(timestampIso);
      await _t.reqCascata('POST', const [
        'TechPortalTaskExecution.svc/StopReturnTravel',
        'MaintEngApp.svc/StopReturnTravel',
      ], corpo: {
        'TaskSeq': taskSeq,
        'ExecutionInstanceSeq': execSeq,
        'StopTime': stopIso,
        'TimeType': null,
        'Comment': 'Retorno à base MSGÁS',
      });
      return 'RETURN_DONE';
    }

    var st = await _t.lerEstadoAtualExecucao(taskSeq, execSeq, currentState);

    Future<void> aceitarSePreciso() async {
      if (st == 'ASSIGNED') {
        final ok = await _invocarTechPortalWorkflow(
          taskSeq: taskSeq,
          execSeq: execSeq,
          acaoWorkflow: 'MyAssignmentEntity_AcceptAssignment',
          acaoSimples: 'MyAssignmentEntity_Accept',
          passarWorkflowCfgBody: false,
        );
        if (!ok) {
          await _invocarAcaoExecucao(taskSeq, execSeq, 'JtExecutionInstance_Accept');
        }
        st = 'ACCEPTED';
      }
    }

    Future<void> emRota() async {
      await aceitarSePreciso();
      if ({'ASSIGNED', 'ACCEPTED', 'ONHOLD', 'PENDING'}.contains(st)) {
        var ok = false;
        if ({'ASSIGNED', 'ACCEPTED'}.contains(st)) {
          ok = await _invocarTechPortalWorkflow(
            taskSeq: taskSeq,
            execSeq: execSeq,
            acaoWorkflow: 'MyAssignmentEntity_StartTravelAssignment',
            acaoSimples: 'MyAssignmentEntity_Travel',
          );
        }
        if (!ok) {
          await _invocarAcaoExecucao(taskSeq, execSeq, 'JtExecutionInstance_Travel');
        }
        st = 'ONROUTE';
      }
    }

    Future<void> chegada() async {
      await emRota();
      if ({'ASSIGNED', 'ACCEPTED', 'ONROUTE'}.contains(st)) {
        final ok = await _invocarTechPortalWorkflow(
          taskSeq: taskSeq,
          execSeq: execSeq,
          acaoWorkflow: 'MyAssignmentEntity_ArrivedAssignment',
          acaoSimples: 'MyAssignmentEntity_Arrived',
        );
        if (!ok) {
          await _invocarAcaoExecucao(taskSeq, execSeq, 'JtExecutionInstance_Arrived');
        }
        st = 'WAITINGATLOCATION';
      }
    }

    Future<void> iniciar() async {
      await aceitarSePreciso();
      if ({'ASSIGNED', 'ACCEPTED', 'ONROUTE', 'WAITINGATLOCATION'}.contains(st)) {
        final ok = await _invocarTechPortalWorkflow(
          taskSeq: taskSeq,
          execSeq: execSeq,
          acaoWorkflow: 'MyAssignmentEntity_StartAssignment',
          acaoSimples: 'MyAssignmentEntity_StartWork',
        );
        if (!ok) {
          await _invocarAcaoExecucao(taskSeq, execSeq, 'JtExecutionInstance_StartWork');
        }
        st = 'WORKSTARTED';
      }
    }

    switch (acao) {
      case 'em_rota':
        await emRota();
        return await _t.lerEstadoAtualExecucao(taskSeq, execSeq, 'ONROUTE');
      case 'cheguei':
        await chegada();
        return await _t.lerEstadoAtualExecucao(taskSeq, execSeq, 'WAITINGATLOCATION');
      case 'iniciar':
        await iniciar();
        return await _t.lerEstadoAtualExecucao(taskSeq, execSeq, 'WORKSTARTED');
      case 'iniciar_direto':
        if ({'ASSIGNED', 'ACCEPTED', 'ONROUTE'}.contains(st)) {
          await chegada();
        }
        await iniciar();
        return await _t.lerEstadoAtualExecucao(taskSeq, execSeq, 'WORKSTARTED');
      case 'pausar':
        final epPausa = st == 'ONROUTE'
            ? 'TechPortalTaskExecution.svc/PauseTravelAssignment'
            : 'TechPortalTaskExecution.svc/PauseStartedAssignment';
        try {
          await _t.req('POST', epPausa, corpo: {
            'TaskSeq': taskSeq,
            'ExecutionInstanceSeq': execSeq,
            'WorkflowConfigId': 2,
          });
          final stPos = await _t.lerEstadoAtualExecucao(taskSeq, execSeq, 'ONHOLD');
          if (stPos == 'ONHOLD' || stPos == 'PENDING') {
            return stPos;
          }
          AppLogger.i.debug(
            'OsClockRepo',
            '$epPausa manteve estado $stPos; aplicando JtExecutionInstance_Pending',
          );
        } on Object catch (e) {
          AppLogger.i.debug('OsClockRepo', 'Fallback pausa via Pending', detalhes: {'erro': '$e'});
        }
        await _invocarAcaoExecucao(taskSeq, execSeq, 'JtExecutionInstance_Pending');
        return await _t.lerEstadoAtualExecucao(taskSeq, execSeq, 'ONHOLD');
      case 'retomar':
        var prePausa = (estadoAntesPausa ?? '').trim().toUpperCase();
        if (prePausa.isEmpty) {
          final dados = await _t.lerDadosExecucao(taskSeq, execSeq);
          if (dados != null) {
            final ws = (dados['WorkStart'] ?? '').toString().trim();
            prePausa = ws.isEmpty ? 'ONROUTE' : 'WORKSTARTED';
          }
        }
        if (prePausa == 'ONROUTE') {
          try {
            await _t.req('POST', 'TechPortalTaskExecution.svc/ContinueTravelAssignment', corpo: {
              'TaskSeq': taskSeq,
              'ExecutionInstanceSeq': execSeq,
              'WorkflowConfigId': 2,
            });
            final stPos = await _t.lerEstadoAtualExecucao(taskSeq, execSeq, '');
            if (stPos == 'ONROUTE' || stPos.isEmpty) {
              return 'ONROUTE';
            }
            if (stPos != 'ONHOLD' && stPos != 'PENDING') {
              return stPos;
            }
            AppLogger.i.debug(
              'OsClockRepo',
              'ContinueTravelAssignment manteve $stPos; forçando retomar viagem via emRota',
            );
          } on Object catch (e) {
            AppLogger.i.debug('OsClockRepo', 'Fallback retomar viagem via emRota', detalhes: {'erro': '$e'});
          }
          await emRota();
          return await _t.lerEstadoAtualExecucao(taskSeq, execSeq, 'ONROUTE');
        }
        final ordemEps = prePausa == 'WORKSTARTED'
            ? const ['TechPortalTaskExecution.svc/ContinuePausedAssignment']
            : const [
                'TechPortalTaskExecution.svc/ContinuePausedAssignment',
                'TechPortalTaskExecution.svc/ContinueTravelAssignment',
              ];
        for (final epCont in ordemEps) {
          try {
            await _t.req('POST', epCont, corpo: {
              'TaskSeq': taskSeq,
              'ExecutionInstanceSeq': execSeq,
              'WorkflowConfigId': 2,
            });
            final fallbackSt = epCont.contains('ContinueTravelAssignment') ? 'ONROUTE' : 'WORKSTARTED';
            return await _t.lerEstadoAtualExecucao(taskSeq, execSeq, fallbackSt);
          } on Object catch (e) {
            AppLogger.i.debug('OsClockRepo', 'Fallback retomar $epCont', detalhes: {'erro': '$e'});
          }
        }
        await iniciar();
        return await _t.lerEstadoAtualExecucao(taskSeq, execSeq, 'WORKSTARTED');
      default:
        return st;
    }
  }

  /// Lista motivos oficiais de tarefa incompleta do IFS10 com fallback local (`kMotivosIncompletoOficiais`).
  Future<List<MotivoIncompletoIfs>> listarMotivosIncompleto() async {
    try {
      final res = await _t.req('GET', 'TechPortalTaskExecution.svc/IncompletionCauseSet?\$top=50');
      final vals = ((res['value'] as List?) ?? const []).whereType<Map>();
      final out = <MotivoIncompletoIfs>[];
      for (final v in vals) {
        final cid = (v['IncompletionCause'] ?? v['CauseId'] ?? '').toString().trim().toUpperCase();
        if (cid.isEmpty) continue;
        final desc = (v['Description'] ?? cid).toString().trim();
        out.add(MotivoIncompletoIfs(causeId: cid, description: desc));
      }
      if (out.isNotEmpty) return out;
    } on Object catch (e) {
      AppLogger.i.debug('OsClockRepo', 'Usando lista local de motivos incompleto', detalhes: {'erro': '$e'});
    }
    return kMotivosIncompletoOficiais;
  }

  /// Marca atribuição de tarefa da rota como Incompleta (`INCOMPLETED`) usando os 11 motivos oficiais,
  /// encerra eventuais instâncias irmãs ativas do mesmo técnico e devolve via `SetReturnWA`.
  Future<String> marcarTarefaIncompletaNoIfs({
    required int taskSeq,
    required int execSeq,
    required String causeId,
    String comentario = '',
  }) async {
    final res = await _executarMarcarTarefaIncompletaNoIfs(
      taskSeq: taskSeq,
      execSeq: execSeq,
      causeId: causeId,
      comentario: comentario,
    );
    await devolverAtribuicaoMovelNoIfs(taskSeq, execSeq);
    await _processarInstanciasIrmasMesmoTecnico(taskSeq, execSeq, (irmSeq, _) async {
      await _executarMarcarTarefaIncompletaNoIfs(
        taskSeq: taskSeq,
        execSeq: irmSeq,
        causeId: causeId,
        comentario: comentario,
      );
      await devolverAtribuicaoMovelNoIfs(taskSeq, irmSeq);
    });
    return res;
  }

  Future<String> _executarMarcarTarefaIncompletaNoIfs({
    required int taskSeq,
    required int execSeq,
    required String causeId,
    String comentario = '',
  }) async {
    final cId = causeId.trim().toUpperCase();
    if (cId.isEmpty) {
      throw Exception('Selecione o motivo para marcar como Incompleta.');
    }
    final commentLimpo = comentario.trim();
    final erros = <String>[];

    try {
      await _t.req('POST', 'TechPortalTaskExecution.svc/ClockOutAndIncomplete', corpo: {
        'TaskSeq': taskSeq,
        'ExecutionInstanceSeq': execSeq,
        'IncompletionCause': cId,
        'IncompleteComment': commentLimpo.isNotEmpty ? commentLimpo : cId,
        'TimeToComplete': 0,
        'ModifedTimeToComplete': 0,
      });
      return 'INCOMPLETED';
    } catch (e) {
      erros.add('ClockOutAndIncomplete: ${limparPrefixoException(e.toString())}');
    }

    try {
      await _t.req('POST', 'WorkTaskHandling.svc/IncompleteWorkAssignmentWithoutSignOffReq', corpo: {
        'TaskSeq': taskSeq,
        'ExecutionInstanceSeq': execSeq,
        'IncompletionCause': cId,
        'IncompletionComment': commentLimpo.isNotEmpty ? commentLimpo : cId,
        'TimeToComplete': 0,
      });
      return 'INCOMPLETED';
    } catch (e) {
      erros.add('IncompleteWorkAssignmentWithoutSignOffReq: ${limparPrefixoException(e.toString())}');
    }

    try {
      await _invocarAcaoExecucao(taskSeq, execSeq, 'JtExecutionInstance_Incomplete');
      return 'INCOMPLETED';
    } catch (e) {
      erros.add('JtExecutionInstance_Incomplete: ${limparPrefixoException(e.toString())}');
    }

    final st = await _t.lerEstadoAtualExecucao(taskSeq, execSeq, '');
    if ({'INCOMPLETED', 'INCOMPLETE'}.contains(st)) return st;
    throw Exception(formatarErroCascataIfs(erros));
  }

  Future<String> executarPontoCampo(int taskSeq, int execSeq, String ponto, String currentState) async {
    final st = await _t.lerEstadoAtualExecucao(taskSeq, execSeq, currentState);
    if (kEstadosFinaisExec.contains(st) && (ponto == 'finalizar' || ponto == 'saida')) {
      return st;
    }
    if (ponto == 'saida') {
      if (const {'ONROUTE', 'WAITINGATLOCATION', 'WORKSTARTED', 'ONHOLD', 'PENDINGCOMPLETION'}.contains(st)) {
        return st;
      }
      if (st == 'ASSIGNED') await _invocarAcaoExecucao(taskSeq, execSeq, 'JtExecutionInstance_Accept');
      if ({'ASSIGNED', 'ACCEPTED'}.contains(st)) await _invocarAcaoExecucao(taskSeq, execSeq, 'JtExecutionInstance_Travel');
      return 'ONROUTE';
    }
    if (ponto == 'chegada') {
      if (st == 'ASSIGNED') await _invocarAcaoExecucao(taskSeq, execSeq, 'JtExecutionInstance_Accept');
      if ({'ASSIGNED', 'ACCEPTED'}.contains(st)) await _invocarAcaoExecucao(taskSeq, execSeq, 'JtExecutionInstance_Travel');
      if ({'ASSIGNED', 'ACCEPTED', 'ONROUTE'}.contains(st)) await _invocarAcaoExecucao(taskSeq, execSeq, 'JtExecutionInstance_Arrived');
      return 'WAITINGATLOCATION';
    }
    if (ponto == 'inicio_bo') {
      if (st == 'ASSIGNED') await _invocarAcaoExecucao(taskSeq, execSeq, 'JtExecutionInstance_Accept');
      if ({'ASSIGNED', 'ACCEPTED', 'ONROUTE', 'WAITINGATLOCATION'}.contains(st)) {
        await _invocarAcaoExecucao(taskSeq, execSeq, 'JtExecutionInstance_StartWork');
      }
      return 'WORKSTARTED';
    }
    if (ponto == 'finalizar') {
      if (st == 'ASSIGNED') await _invocarAcaoExecucao(taskSeq, execSeq, 'JtExecutionInstance_Accept');
      if ({'ASSIGNED', 'ACCEPTED', 'ONROUTE', 'WAITINGATLOCATION'}.contains(st)) {
        await _invocarAcaoExecucao(taskSeq, execSeq, 'JtExecutionInstance_StartWork');
      }
      await _concluirExecucaoNoIfs(taskSeq, execSeq);
      return 'COMPLETED';
    }
    return st;
  }
}
