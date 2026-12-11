import '../../../core/logging/app_logger.dart';
import '../../../core/network/ifs_client.dart';
import '../../../core/network/ifs_error.dart';
import '../../../core/network/ifs_gateway.dart';
import '../../../core/network/ifs_result.dart';
import '../domain/formatar_falha_campo.dart';

/// Camada de transporte OData/IFS10 compartilhada pelos repositórios de OS Móvel e Rota.
///
/// Concentra classificação tipada de erros ([IfsError]), leitura resiliente de estados
/// (`JtExecutionInstance`, `JtTask`, `ActiveSeparate`), aquisição de ETag e PATCH em cascata.
class OsIfsTransport {
  final IfsGateway ifs;

  OsIfsTransport({IfsGateway? ifs}) : ifs = ifs ?? IfsClient();

  Future<Map<String, dynamic>> req(
    String metodo,
    String ep, {
    dynamic corpo,
    Map<String, String>? extraHeaders,
  }) async {
    final r = await ifs.httpIfs(metodo, ep, corpo: corpo, extraHeaders: extraHeaders);
    if (r['ok'] != true) {
      final cls = classificarErroIfs(
        status: (r['status'] as int?) ?? 0,
        erro: (r['erro'] ?? '').toString(),
        endpoint: ep.split('?').first,
      );
      if (cls.kind == IfsErrorKind.offline ||
          cls.kind == IfsErrorKind.tls ||
          cls.kind == IfsErrorKind.sessionExpired) {
        throw cls;
      }
      throw Exception(r['erro']?.toString().isNotEmpty == true ? r['erro'] : 'Erro HTTP ${r['status']}');
    }
    final json = r['json'];
    return json is Map<String, dynamic> ? json : <String, dynamic>{};
  }

  Future<Map<String, dynamic>> reqCascata(
    String metodo,
    List<String> endpoints, {
    dynamic corpo,
    Map<String, String>? extraHeaders,
  }) async {
    final erros = <String>[];
    for (final ep in endpoints) {
      final r = await ifs.httpIfs(metodo, ep, corpo: corpo, extraHeaders: extraHeaders);
      if (r['ok'] == true) {
        final json = r['json'];
        return json is Map<String, dynamic> ? json : <String, dynamic>{};
      }
      final cls = classificarErroIfs(
        status: (r['status'] as int?) ?? 0,
        erro: (r['erro'] ?? '').toString(),
        endpoint: ep.split('?').first,
      );
      if (cls.abortaCascata) {
        throw cls;
      }
      final msg = r['erro']?.toString().isNotEmpty == true ? r['erro'].toString() : 'HTTP ${r['status']}';
      erros.add('${ep.split('?').first}: $msg');
    }
    throw Exception(formatarErroCascataIfs(erros));
  }

  Future<String> lerEstadoAtualExecucao(int taskSeq, int execSeq, String fallback) async {
    for (final url in [
      'WorkTaskHandling.svc/JtExecutionInstanceSet(TaskSeq=$taskSeq,ExecutionInstanceSeq=$execSeq)?\$select=Objstate',
      'TechPortalTaskExecution.svc/OngoingAssignmentsSet(TaskSeq=$taskSeq,ExecutionInstanceSeq=$execSeq)',
      'TechPortalTaskExecution.svc/AssignedAssignmentsSet(TaskSeq=$taskSeq,ExecutionInstanceSeq=$execSeq)',
      'MaintEngApp.svc/JtExecutionInstanceSet(TaskSeq=$taskSeq,ExecutionInstanceSeq=$execSeq)?\$select=Objstate',
      'WorkTaskExecutionHandling.svc/JtExecutionInstanceSet(TaskSeq=$taskSeq,ExecutionInstanceSeq=$execSeq)?\$select=Objstate',
    ]) {
      try {
        final r = await req('GET', url);
        final st = (r['Objstate'] ?? '').toString().trim().toUpperCase();
        if (st.isNotEmpty) return st;
      } on Object catch (e) {
        AppLogger.i.debug('OsIfsTransport', 'Sonda exec $taskSeq:$execSeq em $url falhou', detalhes: {'erro': '$e'});
      }
    }
    return fallback.trim().toUpperCase();
  }

  /// Lê estado e timestamps principais da atribuição (`Objstate`, `WorkStart`, `AssignmentStart`)
  /// para inferir com segurança se a pausa ocorreu em viagem (`WorkStart == null`) ou após iniciar serviço.
  Future<Map<String, dynamic>?> lerDadosExecucao(int taskSeq, int execSeq) async {
    for (final url in [
      'MaintEngApp.svc/JtExecutionInstanceSet(TaskSeq=$taskSeq,ExecutionInstanceSeq=$execSeq)?\$select=Objstate,WorkStart,AssignmentStart',
      'WorkTaskHandling.svc/JtExecutionInstanceSet(TaskSeq=$taskSeq,ExecutionInstanceSeq=$execSeq)?\$select=Objstate,WorkStart,AssignmentStart',
      'TechPortalTaskExecution.svc/OngoingAssignmentsSet(TaskSeq=$taskSeq,ExecutionInstanceSeq=$execSeq)',
    ]) {
      try {
        final r = await req('GET', url);
        if (r.isNotEmpty) return r;
      } on Object catch (e) {
        AppLogger.i.debug('OsIfsTransport', 'Dados exec $taskSeq:$execSeq em $url falhou', detalhes: {'erro': '$e'});
      }
    }
    return null;
  }

  Future<String> lerEstadoAtualTarefa(int taskSeq, String fallback) async {
    for (final svc in const [
      'WorkTaskHandling.svc',
      'MaintEngApp.svc',
    ]) {
      try {
        final r = await req(
          'GET',
          '$svc/JtTaskSet(TaskSeq=$taskSeq)?\$select=Objstate',
        );
        final st = (r['Objstate'] ?? '').toString().trim().toUpperCase();
        if (st.isNotEmpty) return st;
      } on Object catch (e) {
        AppLogger.i.debug('OsIfsTransport', 'Sonda tarefa $taskSeq em $svc falhou', detalhes: {'erro': '$e'});
      }
    }
    return fallback.trim().toUpperCase();
  }

  /// Lê estado atual da OS testando `ReportInWorkOrderHandling` (SEM `$select`) antes dos fallbacks.
  Future<String> lerEstadoAtualOs(int woNo, String fallback) async {
    for (final url in [
      'ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=$woNo)',
      'MaintEngApp.svc/ActiveSeparateSet(WoNo=$woNo)?\$select=Objstate',
      'PrepareWorkOrderHandling.svc/ActiveSeparateSet(WoNo=$woNo)?\$select=Objstate',
    ]) {
      try {
        final r = await req('GET', url);
        final st = (r['Objstate'] ?? '').toString().trim().toUpperCase();
        if (st.isNotEmpty) return st;
      } on Object catch (e) {
        AppLogger.i.debug('OsIfsTransport', 'Sonda OS $woNo em $url falhou', detalhes: {'erro': '$e'});
      }
    }
    return fallback.trim().toUpperCase();
  }

  /// Aplica `PATCH` no cabeçalho da OS (`ActiveSeparateSet`), priorizando
  /// `ReportInWorkOrderHandling.svc` (GET sem `$select` para obter ETag) compatível com `MSG_TEC_AURENA`.
  Future<void> patchActiveSeparateNoIfs(int woNo, Map<String, dynamic> corpo) async {
    final tentativas = [
      (ent: 'ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=$woNo)', usarSelectNoGet: false),
      (ent: 'MaintEngApp.svc/ActiveSeparateSet(WoNo=$woNo)', usarSelectNoGet: true),
      (ent: 'PrepareWorkOrderHandling.svc/ActiveSeparateSet(WoNo=$woNo)', usarSelectNoGet: true),
    ];
    final erros = <String>[];
    for (final t in tentativas) {
      var etag = '*';
      try {
        final getUrl = t.usarSelectNoGet ? '${t.ent}?\$select=WoNo' : t.ent;
        final atual = await req('GET', getUrl);
        if (atual['@odata.etag'] != null) etag = atual['@odata.etag'].toString();
      } on Object catch (e) {
        AppLogger.i.debug('OsIfsTransport', 'ETag fallback em ${t.ent}', detalhes: {'erro': '$e'});
      }
      try {
        await req('PATCH', t.ent, corpo: corpo, extraHeaders: {'If-Match': etag});
        return;
      } catch (e) {
        erros.add('${t.ent}: ${limparPrefixoException(e.toString())}');
      }
    }
    throw Exception(formatarErroCascataIfs(erros));
  }

  Future<bool> invocarListaComEtag(String entUrl, String ns, List<String> acoes) async {
    String etag = '*';
    try {
      final atual = await req('GET', entUrl);
      if (atual['@odata.etag'] != null) etag = atual['@odata.etag'].toString();
    } on Object catch (e) {
      AppLogger.i.debug('OsIfsTransport', 'ETag fallback em $entUrl', detalhes: {'erro': '$e'});
    }
    for (final a in acoes) {
      try {
        await req('POST', '$entUrl/$ns.$a', corpo: <String, dynamic>{}, extraHeaders: {'If-Match': etag});
        return true;
      } on Object catch (e) {
        AppLogger.i.debug('OsIfsTransport', 'Ação $ns.$a falhou em $entUrl', detalhes: {'erro': '$e'});
      }
    }
    return false;
  }

  static String _escaparODataLiteral(String s) => s.replaceAll("'", "''");

  static bool _mesmaJanelaTemporal(
    String? regDateRaw,
    DateTime referenciaLocal, {
    DateTime? agoraReferencia,
  }) {
    final txt = (regDateRaw ?? '').trim();
    if (txt.isEmpty) return true;
    final dtUtc = DateTime.tryParse(txt);
    if (dtUtc == null) return true;
    final agora = agoraReferencia ?? DateTime.now();

    final minUtc = referenciaLocal.toUtc().subtract(const Duration(minutes: 10));
    final maxUtc = agora.toUtc().add(const Duration(minutes: 20));
    if (!dtUtc.toUtc().isBefore(minUtc) && !dtUtc.toUtc().isAfter(maxUtc)) {
      return true;
    }

    final semZ = txt.endsWith('Z') ? txt.substring(0, txt.length - 1) : txt;
    final dtWall = DateTime.tryParse(semZ);
    if (dtWall != null) {
      final refWall = DateTime(
        referenciaLocal.year,
        referenciaLocal.month,
        referenciaLocal.day,
        referenciaLocal.hour,
        referenciaLocal.minute,
        referenciaLocal.second,
      );
      final agoraWall = DateTime(
        agora.year,
        agora.month,
        agora.day,
        agora.hour,
        agora.minute,
        agora.second,
      );
      final minWall = refWall.subtract(const Duration(minutes: 10));
      final maxWall = agoraWall.add(const Duration(minutes: 20));
      if (!dtWall.isBefore(minWall) && !dtWall.isAfter(maxWall)) {
        return true;
      }
    }
    return false;
  }

  /// Reconciliação anti-duplicidade pós-crash (`F28`) compatível com `MSG_TEC_AURENA` e `SEC-08`.
  ///
  /// - `MchCode` é opcional (chamados `0800` frequentemente não possuem objeto).
  /// - Nunca assume "não existe" quando a consulta GET falha por rede/TLS/401/403/5xx.
  /// - Lança `IfsError(businessRule400)` em ambiguidade (`>= 2` OS semelhantes na janela).
  Future<({int woNo, int taskSeq, int execSeq})?> reconciliarOsPosCrash({
    required String diretriz,
    required TecnicoMovel tecnico,
    String mchCode = '',
    DateTime? referenciaTemporal,
    required Future<List<TarefaMovel>> Function(int woNo) listarTarefasFn,
    required Future<List<OrdemMovelItem>> Function(TecnicoMovel tec) listarAtribuicoesFn,
  }) async {
    final dirLimpa = diretriz.trim();
    if (dirLimpa.isEmpty) return null;

    final dirEsc = _escaparODataLiteral(dirLimpa);
    final mchClean = mchCode.trim().toUpperCase();
    final fltPartes = <String>["ErrDescr eq '$dirEsc'"];
    if (mchClean.isNotEmpty) {
      fltPartes.add("MchCode eq '${_escaparODataLiteral(mchClean)}'");
    }
    final flt = Uri.encodeComponent(fltPartes.join(' and '));

    final candidatosEp = [
      'WorkOrderHandling.svc/WorkOrderSet?\$filter=$flt&\$select=WoNo,ErrDescr,Objstate,RegDate,MchCode,ReportedBy&\$orderby=WoNo desc&\$top=10',
      'MaintEngApp.svc/ActiveSeparateSet?\$filter=$flt&\$orderby=WoNo desc&\$top=10',
      // SEC-08: sem parametro de projecao na consulta ao endpoint de ReportInWorkOrderHandling.
      'ReportInWorkOrderHandling.svc/ActiveSeparateSet?\$filter=$flt&\$orderby=WoNo desc&\$top=10',
    ];

    Map<String, dynamic>? okPayload;
    IfsError? ultimoErro;
    for (final ep in candidatosEp) {
      final res = await ifs.requestTipado('GET', ep);
      if (res case Ok<IfsResponse<Map<String, dynamic>>>(value: final r)) {
        okPayload = r.data;
        break;
      }
      final err = res.errorOrNull!;
      ultimoErro = err;
      if (err.abortaCascata) {
        throw err;
      }
    }

    if (okPayload == null) {
      throw ultimoErro ??
          const IfsError(
            kind: IfsErrorKind.server5xx,
            status: 500,
            message: 'Falha ao consultar IFS10 para reconciliação pós-crash de OS.',
          );
    }

    final rawList = ((okPayload['value'] as List?) ?? const []).whereType<Map>();
    final repTec = tecnico.resourceId.trim().toUpperCase();
    final empTec = tecnico.employeeId.trim().toUpperCase();
    final matchesPorWo = <int, Map<String, dynamic>>{};

    for (final m in rawList) {
      final row = Map<String, dynamic>.from(m);
      final wo = int.tryParse('${row['WoNo'] ?? 0}') ?? 0;
      if (wo <= 0) continue;

      final objState = (row['Objstate'] ?? '').toString().trim().toUpperCase();
      if (objState == 'CANCELLED' || objState == 'CANCELED') continue;

      final errRow = (row['ErrDescr'] ?? '').toString().trim();
      if (errRow.isNotEmpty && errRow.toLowerCase() != dirLimpa.toLowerCase()) continue;

      final repRow = (row['ReportedBy'] ?? '').toString().trim().toUpperCase();
      if (repRow.isNotEmpty &&
          (repTec.isNotEmpty || empTec.isNotEmpty) &&
          repRow != repTec &&
          repRow != empTec) {
        continue;
      }

      if (mchClean.isNotEmpty) {
        final mchRow = (row['MchCode'] ?? '').toString().trim().toUpperCase();
        if (mchRow.isNotEmpty && mchRow != mchClean) continue;
      }

      if (referenciaTemporal != null &&
          !_mesmaJanelaTemporal(row['RegDate']?.toString(), referenciaTemporal)) {
        continue;
      }

      matchesPorWo[wo] = row;
    }

    if (matchesPorWo.isEmpty) {
      return null;
    }

    if (matchesPorWo.length >= 2) {
      throw const IfsError(
        kind: IfsErrorKind.businessRule400,
        status: 400,
        endpoint: 'WorkOrderHandling.svc/WorkOrderSet',
        message: 'Encontradas múltiplas OS semelhantes no IFS10 — verifique no IFS antes de reenviar.',
      );
    }

    final woUnico = matchesPorWo.keys.single;
    var taskSeq = 0;
    var execSeq = 0;
    try {
      final tSeqs = await listarTarefasFn(woUnico);
      if (tSeqs.isNotEmpty) taskSeq = tSeqs.first.taskSeq;
    } on Object catch (e) {
      AppLogger.i.debug('OsIfsTransport', 'Falha ao resolver tarefas na reconciliação OS #$woUnico', erro: e);
    }
    try {
      final execs = await listarAtribuicoesFn(tecnico);
      for (final ex in execs) {
        if (ex.woNo == woUnico) {
          execSeq = ex.executionInstanceSeq;
          if (taskSeq <= 0) taskSeq = ex.taskSeq;
          break;
        }
      }
    } on Object catch (e) {
      AppLogger.i.debug('OsIfsTransport', 'Falha ao resolver atribuição na reconciliação OS #$woUnico', erro: e);
    }
    return (woNo: woUnico, taskSeq: taskSeq, execSeq: execSeq);
  }
}
