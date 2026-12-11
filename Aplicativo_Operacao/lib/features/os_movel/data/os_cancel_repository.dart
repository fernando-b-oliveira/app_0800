import '../../../core/logging/app_logger.dart';
import '../domain/formatar_falha_campo.dart';
import 'os_clock_repository.dart';
import 'os_ifs_transport.dart';

/// Repositório responsável por consulta de motivos oficiais e cancelamento
/// seguro de tarefas de trabalho (`JtExecutionInstance` + `JtTask`) e Ordens
/// de Serviço (`ActiveSeparate`) no IFS10.
class OsCancelRepository {
  final OsIfsTransport _t;
  final OsClockRepository _clockRepo;

  OsCancelRepository(this._t, this._clockRepo);

  /// Lista motivos oficiais de cancelamento do IFS10 com fallback local (`kMotivosCancelamentoOficiais`).
  Future<List<MotivoCancelamentoIfs>> listarMotivosCancelamento() async {
    for (final ep in const [
      'MaintEngApp.svc/CancelTaskCauseSet?\$top=50',
      'TechPortalTaskExecution.svc/CancelAssignmentSet?\$top=50',
    ]) {
      try {
        final res = await _t.req('GET', ep);
        final vals = ((res['value'] as List?) ?? const []).whereType<Map>();
        final out = <MotivoCancelamentoIfs>[];
        final vistos = <String>{};
        for (final v in vals) {
          final cid = (v['CancelTaskCause'] ?? v['CancelCause'] ?? v['CauseId'] ?? '')
              .toString()
              .trim()
              .toUpperCase();
          if (cid.isEmpty || cid == 'FPG' || vistos.contains(cid)) continue;
          final desc = (v['Description'] ??
                  v['CancelTaskCauseDesc'] ??
                  v['CancelCauseDesc'] ??
                  cid)
              .toString()
              .trim();
          vistos.add(cid);
          out.add(
            MotivoCancelamentoIfs(
              causeId: cid,
              description: desc.isEmpty ? cid : desc,
            ),
          );
        }
        if (out.isNotEmpty) {
          if (!vistos.contains('OUTROS')) {
            out.add(
              const MotivoCancelamentoIfs(
                causeId: 'OUTROS',
                description: 'Outros (descrever o B.O. abaixo)',
              ),
            );
          }
          return out;
        }
      } on Object catch (e) {
        AppLogger.i.debug(
          'OsCancelRepo',
          'Falha ao consultar motivos em $ep',
          detalhes: {'erro': '$e'},
        );
      }
    }
    return kMotivosCancelamentoOficiais;
  }

  Future<bool> _cancelarAtribuicaoExecucao({
    required int taskSeq,
    required int execSeq,
    required String causeId,
    required String comentario,
  }) async {
    for (final svc in const [
      'WorkTaskHandling.svc',
      'WorkTaskExecutionHandling.svc',
      'WorkAssignmentsHandling.svc',
    ]) {
      try {
        await _t.req('POST', '$svc/CancelWorkAssignmentWithoutSignOffReq', corpo: {
          'TaskSeq': taskSeq,
          'ExecutionInstanceSeq': execSeq,
          'CancelTaskCause': causeId,
          'CancelletionComment': comentario,
        });
        return true;
      } on Object catch (e) {
        AppLogger.i.debug(
          'OsCancelRepo',
          'Fallback CancelWorkAssignmentWithoutSignOffReq em $svc',
          detalhes: {'erro': '$e'},
        );
      }
    }

    try {
      await _t.req('POST', 'TechPortalTaskExecution.svc/CancelAssignment', corpo: {
        'TaskSeq': taskSeq,
        'ExecutionInstanceSeq': execSeq,
        'CancelCause': causeId,
        'CancelComment': comentario,
      });
      return true;
    } on Object catch (e) {
      AppLogger.i.debug('OsCancelRepo', 'Fallback TechPortal CancelAssignment', detalhes: {'erro': '$e'});
    }

    try {
      await _t.req('POST', 'TransferredTasksWorkAssignmentsHandling.svc/CancelAssignment', corpo: {
        'TaskSeq': taskSeq,
        'ExecutionInstanceSeq': execSeq,
        'CancelTaskCause': causeId,
        'CancelletionCmnt': comentario,
      });
      return true;
    } on Object catch (e) {
      AppLogger.i.debug('OsCancelRepo', 'Fallback TransferredTasks CancelAssignment', detalhes: {'erro': '$e'});
      try {
        await _t.req('POST', 'TransferredTasksWorkAssignmentsHandling.svc/CancelPoolTask', corpo: {
          'TaskSeq': taskSeq,
          'CancelTaskCause': causeId,
          'CancelletionCmnt': comentario,
        });
        return true;
      } on Object catch (e2) {
        AppLogger.i.debug('OsCancelRepo', 'Fallback CancelPoolTask', detalhes: {'erro': '$e2'});
      }
    }

    try {
      final virt = await _t.req('POST', 'MaintEngApp.svc/CancelAssignmentVirtualSet', corpo: {
        'TaskSeq': taskSeq,
        'ExecutionInstanceSeq': execSeq,
        'CancelCause': causeId,
        'CancelComment': comentario,
      });
      final objkey = virt['Objkey']?.toString() ?? '';
      if (objkey.isNotEmpty) {
        await _t.req(
          'POST',
          "MaintEngApp.svc/CancelAssignmentVirtualSet(Objkey='$objkey')/IfsApp.MaintEngApp.CancelAssignmentVirtual_CancelAssignment",
          corpo: {
            'TaskSeq': taskSeq,
            'ExecutionInstanceSeq': execSeq,
            'CancelCause': causeId,
            'CancelComment': comentario,
          },
        );
        return true;
      }
    } on Object catch (e) {
      AppLogger.i.debug('OsCancelRepo', 'Fallback CancelAssignmentVirtualSet', detalhes: {'erro': '$e'});
    }

    try {
      await _clockRepo.invocarAcaoExecucao(taskSeq, execSeq, 'JtExecutionInstance_Cancel');
      return true;
    } on Object catch (e) {
      AppLogger.i.debug('OsCancelRepo', 'Fallback JtExecutionInstance_Cancel', detalhes: {'erro': '$e'});
    }
    return false;
  }

  Future<bool> _cancelarTarefaUnitaria({
    required int taskSeq,
    required String causeId,
    required String comentario,
    List<String>? erros,
  }) async {
    try {
      await _t.req('POST', 'WorkTaskHandling.svc/CancelTask', corpo: {
        'TaskSeqList': '$taskSeq',
        'CancelTaskCause': causeId,
        'CancelletionCmnt': comentario,
      });
      return true;
    } on Object catch (e) {
      erros?.add('WorkTaskHandling/CancelTask: ${limparPrefixoException(e.toString())}');
      AppLogger.i.debug('OsCancelRepo', 'Fallback WorkTaskHandling.CancelTask', detalhes: {'erro': '$e'});
    }

    for (final (uT, ns) in [
      ('WorkTaskHandling.svc/JtTaskSet(TaskSeq=$taskSeq)', 'IfsApp.WorkTaskHandling'),
      ('MaintEngApp.svc/JtTaskSet(TaskSeq=$taskSeq)', 'IfsApp.MaintEngApp'),
    ]) {
      try {
        String etag = '*';
        try {
          final g = await _t.req('GET', '$uT?\$select=TaskSeq,Objstate');
          if (g['@odata.etag'] != null) etag = g['@odata.etag'].toString();
        } on Object catch (e) {
          AppLogger.i.debug('OsCancelRepo', 'ETag fallback JtTask_Cancel $taskSeq', detalhes: {'erro': '$e'});
        }
        await _t.req(
          'POST',
          '$uT/$ns.JtTask_Cancel',
          corpo: const <String, dynamic>{},
          extraHeaders: {'If-Match': etag},
        );
        return true;
      } catch (e) {
        erros?.add('$uT/JtTask_Cancel: ${limparPrefixoException(e.toString())}');
        AppLogger.i.debug('OsCancelRepo', 'Fallback $uT.JtTask_Cancel', detalhes: {'erro': '$e'});
      }
    }
    return false;
  }

  /// Cancela uma tarefa individual de trabalho (`JtExecutionInstance` + `JtTask`) no IFS10.
  Future<void> cancelarTarefaNoIfs({
    required int taskSeq,
    required int execSeq,
    String causeId = 'MOB',
    String comentario = 'Cancelada pelo técnico no app móvel',
  }) async {
    final cidUpper = causeId.trim().toUpperCase();
    final motivo = (cidUpper.isEmpty || cidUpper == 'OUTROS' || cidUpper == 'FPG') ? 'MOB' : cidUpper;
    final comment = comentario.trim().isEmpty
        ? 'Cancelada pelo técnico no app móvel'
        : comentario.trim();
    final erros = <String>[];

    var execCancelada = false;
    if (taskSeq > 0 && execSeq > 0) {
      execCancelada = await _cancelarAtribuicaoExecucao(
        taskSeq: taskSeq,
        execSeq: execSeq,
        causeId: motivo,
        comentario: comment,
      );
    }

    final cancelouTar = taskSeq > 0
        ? await _cancelarTarefaUnitaria(
            taskSeq: taskSeq,
            causeId: motivo,
            comentario: comment,
            erros: erros,
          )
        : false;

    if (!cancelouTar && !execCancelada) {
      final stTar = await _t.lerEstadoAtualTarefa(taskSeq, '');
      final stExec = execSeq > 0 ? await _t.lerEstadoAtualExecucao(taskSeq, execSeq, '') : '';
      if (!{'CANCELLED', 'CANCELED'}.contains(stTar) &&
          !{'CANCELLED', 'CANCELED'}.contains(stExec)) {
        throw Exception(
          erros.isNotEmpty
              ? formatarErroCascataIfs(erros)
              : 'Não foi possível cancelar a tarefa $taskSeq no IFS10.',
        );
      }
    }
  }

  /// Cancela no IFS10 uma OS ativa (gerada no app ou no desktop IFS10)
  /// passando motivo oficial (`CancelTaskCause`) + justificativa opcional e
  /// encerrando antes todas as atribuições móveis abertas e tarefas (`JtTask`).
  Future<void> cancelarOsNoIfs({
    required OrdemMovelItem item,
    required Future<List<TarefaMovel>> Function(int woNo) listarTarefasFn,
    String causeId = 'MOB',
    String comentario = 'Cancelada pelo técnico no app móvel',
  }) async {
    const motivoMob = 'MOB';
    final cidUpper = causeId.trim().toUpperCase();
    final motivo = (cidUpper.isEmpty || cidUpper == 'OUTROS' || cidUpper == 'FPG') ? motivoMob : cidUpper;
    final comment = comentario.trim().isEmpty
        ? 'Cancelada pelo técnico no app móvel'
        : comentario.trim();

    final execsParaCancelar = <(int taskSeq, int execSeq)>{};
    for (final ex in item.atribuicoes) {
      if (!kEstadosFinaisExec.contains(ex.objstate.toUpperCase()) &&
          ex.taskSeq > 0 &&
          ex.executionInstanceSeq > 0) {
        execsParaCancelar.add((ex.taskSeq, ex.executionInstanceSeq));
      }
    }
    if (!kEstadosFinaisExec.contains(item.objstate.toUpperCase()) &&
        item.taskSeq > 0 &&
        item.executionInstanceSeq > 0) {
      execsParaCancelar.add((item.taskSeq, item.executionInstanceSeq));
    }

    for (final (ts, es) in execsParaCancelar) {
      await _cancelarAtribuicaoExecucao(
        taskSeq: ts,
        execSeq: es,
        causeId: motivo,
        comentario: comment,
      );
    }

    final tarefas = await listarTarefasFn(item.woNo).catchError((_) => <TarefaMovel>[]);
    for (final t in tarefas) {
      if (kEstadosOsConcluidos.contains(t.objstate.toUpperCase())) continue;
      await _cancelarTarefaUnitaria(
        taskSeq: t.taskSeq,
        causeId: motivo,
        comentario: comment,
      );
    }

    bool cancelouWo = false;
    final errosWo = <String>[];

    // 1. ActiveSeparate_Cancel em ReportInWorkOrderHandling (GET sem $select) e MaintEngApp
    for (final (uWo, ns, usarSelect) in [
      ('ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=${item.woNo})', 'IfsApp.ReportInWorkOrderHandling', false),
      ('MaintEngApp.svc/ActiveSeparateSet(WoNo=${item.woNo})', 'IfsApp.MaintEngApp', true),
    ]) {
      try {
        var etag = '*';
        try {
          final g = await _t.req('GET', usarSelect ? '$uWo?\$select=WoNo,Objstate' : uWo);
          if (g['@odata.etag'] != null) etag = g['@odata.etag'].toString();
        } on Object catch (e) {
          AppLogger.i.debug('OsCancelRepo', 'ETag fallback ActiveSeparate_Cancel ${item.woNo}', detalhes: {'erro': '$e'});
        }
        await _t.req(
          'POST',
          '$uWo/$ns.ActiveSeparate_Cancel',
          corpo: const <String, dynamic>{},
          extraHeaders: {'If-Match': etag},
        );
        cancelouWo = true;
        break;
      } catch (e) {
        errosWo.add('$uWo: ${limparPrefixoException(e.toString())}');
      }
    }

    // 2. Fallback BulkCancelWo com motivo oficial
    if (!cancelouWo) {
      for (final epBulk in const [
        'WorkTaskHandling.svc/BulkCancelWo',
        'ReportInWorkOrderHandling.svc/BulkCancelWo',
      ]) {
        try {
          await _t.req('POST', epBulk, corpo: {
            'WoNo': item.woNo,
            'CancelTaskCause': motivo,
            'CancellationComment': comment,
          });
          cancelouWo = true;
          break;
        } catch (e) {
          errosWo.add('$epBulk: ${limparPrefixoException(e.toString())}');
        }
      }
    }

    // 3. Fallback supervisor (PrepareWorkOrderHandling)
    if (!cancelouWo) {
      final uPrep = 'PrepareWorkOrderHandling.svc/ActiveSeparateSet(WoNo=${item.woNo})';
      try {
        var etag = '*';
        try {
          final g = await _t.req('GET', '$uPrep?\$select=WoNo,Objstate');
          if (g['@odata.etag'] != null) etag = g['@odata.etag'].toString();
        } on Object catch (e) {
          AppLogger.i.debug('OsCancelRepo', 'ETag fallback PrepareWorkOrderHandling ${item.woNo}', detalhes: {'erro': '$e'});
        }
        await _t.req(
          'POST',
          '$uPrep/IfsApp.PrepareWorkOrderHandling.ActiveSeparate_Cancel',
          corpo: const <String, dynamic>{},
          extraHeaders: {'If-Match': etag},
        );
        cancelouWo = true;
      } catch (e) {
        errosWo.add('$uPrep: ${limparPrefixoException(e.toString())}');
      }
    }

    if (!cancelouWo) {
      final st = await _t.lerEstadoAtualOs(item.woNo, item.woObjstate);
      if (!{'CANCELLED', 'CANCELED'}.contains(st)) {
        throw Exception(
          errosWo.isNotEmpty
              ? formatarErroCascataIfs(errosWo)
              : 'Não foi possível cancelar a OS ${item.woNo} no IFS10.',
        );
      }
    }
  }
}
