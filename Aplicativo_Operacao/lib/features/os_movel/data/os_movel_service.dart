import 'dart:io';
import '../../../core/logging/app_logger.dart';
import '../../../core/network/ifs_error.dart';
import '../../../core/network/ifs_gateway.dart';
import '../domain/formatar_falha_campo.dart';
import '../domain/os_atribuicao_regras.dart';
import 'os_cancel_repository.dart';
import 'os_clock_repository.dart';
import 'os_document_repository.dart';
import 'os_fault_media_repository.dart';
import 'os_ifs_transport.dart';

part 'os_movel_consulta_part.dart';
part 'os_movel_abertura_part.dart';

class OsMovelService {
  final OsIfsTransport _transport;
  late final OsClockRepository _clockRepo = OsClockRepository(_transport);
  late final OsFaultMediaRepository _faultMediaRepo = OsFaultMediaRepository(_transport);
  late final OsCancelRepository _cancelRepo = OsCancelRepository(_transport, _clockRepo);
  late final OsDocumentRepository _docRepo = OsDocumentRepository(_transport);
  TecnicoMovel? _tecnicoCache;
  String _tecnicoCacheUsuario = '';
  DateTime? _tecnicoCacheEm;

  OsMovelService({IfsGateway? ifs}) : _transport = OsIfsTransport(ifs: ifs);

  void invalidarCacheTecnico() {
    _tecnicoCache = null;
    _tecnicoCacheUsuario = '';
    _tecnicoCacheEm = null;
  }

  IfsGateway get _ifs => _transport.ifs;

  Future<Map<String, dynamic>> _req(String metodo, String ep, {dynamic corpo, Map<String, String>? extraHeaders}) =>
      _transport.req(metodo, ep, corpo: corpo, extraHeaders: extraHeaders);

  Future<Map<String, dynamic>> _reqCascata(String metodo, List<String> endpoints, {dynamic corpo, Map<String, String>? extraHeaders}) =>
      _transport.reqCascata(metodo, endpoints, corpo: corpo, extraHeaders: extraHeaders);

  Future<({int groupSeq, String parentId})> _resolverGrupoRecurso(
    int resourceSeq, {
    int groupSeqInicial = 0,
  }) async {
    var groupSeq = groupSeqInicial;
    var parentId = '';
    if (groupSeq <= 0 && resourceSeq > 0) {
      try {
        final rConn = await _req(
          'GET',
          "MaintEngApp.svc/ResourceConnectionSet?\$filter=${Uri.encodeComponent('ResourceSeq eq $resourceSeq')}&\$top=10",
        );
        final rows = ((rConn['value'] as List?) ?? const []).whereType<Map>();
        int fallbackSeq = 0;
        for (final row in rows) {
          final pSeq = int.tryParse('${row['PrimaryParentResourceSeq'] ?? 0}') ?? 0;
          if (pSeq <= 0) continue;
          if ((row['ConnectionType'] ?? '').toString().toUpperCase() == 'COMPANY') {
            groupSeq = pSeq;
            break;
          }
          if (fallbackSeq == 0) fallbackSeq = pSeq;
        }
        if (groupSeq <= 0 && fallbackSeq > 0) {
          groupSeq = fallbackSeq;
        }
      } on Object catch (e) { AppLogger.i.debug('OsMovelService', 'Fallback em operação opcional', erro: e); }
    }
    if (groupSeq > 0) {
      try {
        final rGrp = await _reqCascata('GET', [
          'MaintEngApp.svc/ResourceSet(ResourceSeq=$groupSeq)?\$select=ResourceSeq,ResourceId',
          'TechPortalTaskExecution.svc/Reference_Resource(ResourceSeq=$groupSeq)?\$select=ResourceSeq,ResourceId',
        ]);
        parentId = (rGrp['ResourceId'] ?? '').toString().trim();
      } on Object catch (e) { AppLogger.i.debug('OsMovelService', 'Fallback em operação opcional', erro: e); }
    }
    return (groupSeq: groupSeq, parentId: parentId);
  }

  Future<TecnicoMovel> identificarTecnicoLogado({bool forcarRefresh = false}) async {
    if (!forcarRefresh && cacheTecnicoValido(_tecnicoCache, _tecnicoCacheUsuario, _tecnicoCacheEm, _ifs.usuarioSessao)) {
      return _tecnicoCache!;
    }
    final def = await _reqCascata('GET', const [
      'TechPortalTaskExecution.svc/GetUserDefaults()',
      'MaintEngApp.svc/GetUserDefaults()',
    ]);
    Map<String, dynamic>? emp;
    final empId = limparIdentificadorIfs(def['EmployeeId'] ?? def['EmpNo']);
    if (empId.isNotEmpty) {
      try {
        final r = await _req(
          'GET',
          "MaintEngApp.svc/MaintPersonEmployeeSet?\$filter=${Uri.encodeComponent("EmpNo eq '${empId.replaceAll("'", "''")}'")}&\$top=1",
        );
        final vals = (r['value'] as List?) ?? [];
        if (vals.isNotEmpty && vals[0] is Map<String, dynamic>) emp = vals[0] as Map<String, dynamic>;
      } on Object catch (e) { AppLogger.i.debug('OsMovelService', 'Fallback em operação opcional', erro: e); }
    }
    var resIdRaw = limparIdentificadorIfs(def['ResourceId'] ?? def['UserId']);
    var resSeq = int.tryParse(limparIdentificadorIfs(def['ResourceSeq'] ?? emp?['ResourceSeq'] ?? 0)) ?? 0;
    if ((limparIdentificadorIfs(def['ResourceId']).isEmpty && resSeq > 0) ||
        (resSeq <= 0 && (resIdRaw.isNotEmpty || empId.isNotEmpty))) {
      try {
        final alvo = resIdRaw.isNotEmpty ? resIdRaw : empId;
        final flt = resSeq > 0 ? 'ResourceSeq eq $resSeq' : "ResourceId eq '${alvo.replaceAll("'", "''")}'";
        final rRes = await _req('GET', "MaintEngApp.svc/ResourceSet?\$filter=${Uri.encodeComponent(flt)}&\$select=ResourceSeq,ResourceId&\$top=1");
        final vRes = (rRes['value'] as List?) ?? [];
        if (vRes.isNotEmpty && vRes[0] is Map) {
          final rid = limparIdentificadorIfs(vRes[0]['ResourceId']);
          if (rid.isNotEmpty) resIdRaw = rid;
          if (resSeq <= 0) resSeq = int.tryParse(limparIdentificadorIfs(vRes[0]['ResourceSeq'])) ?? 0;
        }
      } on Object catch (e) { AppLogger.i.debug('OsMovelService', 'Fallback ResourceSet indisponível', erro: e); }
    }
    final resFinal = resIdRaw.isNotEmpty ? resIdRaw : empId;
    if (resFinal.isNotEmpty) _ifs.usuarioSessao = resFinal.toUpperCase();
    final grpInicial = int.tryParse(limparIdentificadorIfs(def['ResourceGroupSeq'] ?? 0)) ?? 0;
    final grpInfo = await _resolverGrupoRecurso(resSeq, groupSeqInicial: grpInicial);
    final tec = TecnicoMovel(
      site: (def['Site'] ?? emp?['Contract'] ?? 'CGR').toString(),
      orgCode: (emp?['OrgCode'] ?? def['MaintOrg'] ?? def['Site'] ?? 'OCGR').toString(),
      company: (emp?['Company'] ?? def['CompanyId'] ?? 'MSGAS').toString(),
      employeeId: empId.isNotEmpty ? empId : limparIdentificadorIfs(emp?['EmpNo']),
      resourceId: resFinal,
      resourceSeq: resSeq,
      resourceGroupSeq: grpInfo.groupSeq,
      resourceParentId: grpInfo.parentId,
    );
    _tecnicoCache = tec;
    _tecnicoCacheUsuario = _ifs.usuarioSessao.trim().toUpperCase();
    _tecnicoCacheEm = DateTime.now();
    return tec;
  }

  /// Lista os Tipos de Serviço (`WorkTypeId`) reais do IFS10 usando projeções liberadas
  /// em `MSG_TEC_AURENA`, mantendo os mais comuns no topo e `kTiposServicoIfsPadrao` offline.
  Future<List<({String id, String label})>> listarTiposServicoOficiaisIfs() async {
    try {
      final res = await _reqCascata('GET', const [
        'MaintEngApp.svc/WorkTypeSet?\$top=200',
        'TechPortalTaskExecution.svc/Reference_WorkTypeEntity?\$top=200',
      ]);
      final raw = (res['value'] as List?) ?? const [];
      final mapa = <String, String>{};
      for (final row in raw) {
        if (row is! Map) continue;
        final id = (row['WorkTypeId'] ?? '').toString().trim().toUpperCase();
        if (id.isEmpty || id == 'TESTE') continue;
        final desc = (row['Description'] ?? '').toString().trim();
        mapa[id] = desc.isNotEmpty ? '$id · $desc' : id;
      }
      if (mapa.isEmpty) return kTiposServicoIfsPadrao;

      final ordenados = <({String id, String label})>[];
      final inseridos = <String>{};
      for (final p in kTiposServicoIfsPadrao) {
        if (p.id.isEmpty) continue;
        final lbl = mapa[p.id];
        if (lbl != null) {
          ordenados.add((id: p.id, label: lbl));
          inseridos.add(p.id);
        }
      }
      final extras = mapa.entries.where((e) => !inseridos.contains(e.key)).toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      for (final e in extras) {
        ordenados.add((id: e.key, label: e.value));
      }
      ordenados.add(const (id: '', label: 'Sem tipo padrão'));
      return ordenados;
    } on Object catch (e) {
      AppLogger.i.debug('OsMovelService', 'Fallback acionado', erro: e);
      return kTiposServicoIfsPadrao;
    }
  }

  /// Lista as Organizações de Manutenção (`OrgCode`) oficiais no IFS10 (`MaintEngApp.svc`),
  /// filtrando pelo site informado com fallback local `kOrgsManutIfsPadrao`.
  Future<List<({String orgCode, String label})>> listarOrgsManutencaoIfs({String site = 'CGR'}) async {
    final sSite = site.trim().toUpperCase().isNotEmpty ? site.trim().toUpperCase() : 'CGR';
    List<({String orgCode, String label})> fallbackSite() {
      final doSite = kOrgsManutIfsPadrao
          .where((o) => o.site == sSite)
          .map((o) => (orgCode: o.orgCode, label: o.label))
          .toList();
      return doSite.isNotEmpty
          ? doSite
          : kOrgsManutIfsPadrao.map((o) => (orgCode: o.orgCode, label: o.label)).toList();
    }

    try {
      final res = await _req('GET', 'MaintEngApp.svc/OrganizationSet?\$top=200');
      final raw = (res['value'] as List?) ?? const [];
      final doSite = <String, String>{};
      final todas = <String, String>{};
      for (final row in raw) {
        if (row is! Map) continue;
        final org = (row['OrgCode'] ?? '').toString().trim().toUpperCase();
        if (org.isEmpty) continue;
        final desc = (row['Description'] ?? '').toString().trim();
        final lbl = desc.isNotEmpty ? '$org · $desc' : org;
        todas.putIfAbsent(org, () => lbl);
        final contract = (row['Contract'] ?? '').toString().trim().toUpperCase();
        if (contract == sSite) {
          doSite[org] = lbl;
        }
      }
      final alvo = doSite.isNotEmpty ? doSite : todas;
      if (alvo.isEmpty) return fallbackSite();

      final ordenados = <({String orgCode, String label})>[];
      final inseridos = <String>{};
      for (final p in kOrgsManutIfsPadrao) {
        final lbl = alvo[p.orgCode];
        if (lbl != null && inseridos.add(p.orgCode)) {
          ordenados.add((orgCode: p.orgCode, label: lbl));
        }
      }
      final extras = alvo.entries.where((e) => !inseridos.contains(e.key)).toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      for (final e in extras) {
        ordenados.add((orgCode: e.key, label: e.value));
      }
      return ordenados;
    } on Object catch (e) {
      AppLogger.i.debug('OsMovelService', 'Fallback acionado', erro: e);
      return fallbackSite();
    }
  }

  Future<void> _patchActiveSeparateNoIfs(int woNo, Map<String, dynamic> corpo) =>
      _transport.patchActiveSeparateNoIfs(woNo, corpo);

  /// Atualiza a diretriz (`ErrDescr`) de uma OS criada no dispositivo móvel.
  Future<String> atualizarDiretrizOsNoIFS({
    required int woNo,
    required String novaDiretriz,
    int? taskSeqPrincipal,
    String? diretrizAnterior,
  }) async {
    final limpa = novaDiretriz.trim().replaceAll(RegExp(r'\s+'), ' ');
    final finalTxt = limpa.length > 60 ? limpa.substring(0, 60).trimRight() : limpa;
    if (finalTxt.isEmpty) {
      throw Exception('A diretriz não pode ficar em branco.');
    }

    await _patchActiveSeparateNoIfs(woNo, {'ErrDescr': finalTxt});

    if (taskSeqPrincipal != null && taskSeqPrincipal > 0) {
      for (final svc in const ['WorkTaskHandling.svc', 'MaintEngApp.svc']) {
        try {
          final entT = '$svc/JtTaskSet(TaskSeq=$taskSeqPrincipal)';
          String etagT = '*';
          try {
            final gT = await _req('GET', '$entT?\$select=TaskSeq,Description');
            if (gT['@odata.etag'] != null) etagT = gT['@odata.etag'].toString();
          } on Object catch (e) { AppLogger.i.debug('OsMovelService', 'Fallback em operação opcional', erro: e); }
          await _req(
            'PATCH',
            entT,
            corpo: {'Description': finalTxt},
            extraHeaders: {'If-Match': etagT},
          );
          break;
        } on Object catch (e) { AppLogger.i.debug('OsMovelService', 'Fallback em operação opcional', erro: e); }
      }
    }

    return finalTxt;
  }

  /// Lista motivos oficiais de cancelamento do IFS10 (com fallback local).
  Future<List<MotivoCancelamentoIfs>> listarMotivosCancelamento() =>
      _cancelRepo.listarMotivosCancelamento();

  /// Cancela uma tarefa de trabalho individual (`JtExecutionInstance` + `JtTask`) no IFS10.
  Future<void> cancelarTarefaNoIfs({
    required int taskSeq,
    required int execSeq,
    String causeId = 'MOB',
    String comentario = 'Cancelada pelo técnico no app móvel',
  }) =>
      _cancelRepo.cancelarTarefaNoIfs(
        taskSeq: taskSeq,
        execSeq: execSeq,
        causeId: causeId,
        comentario: comentario,
      );

  /// Cancela no IFS10 qualquer OS ativa com motivo oficial + justificativa opcional.
  Future<void> cancelarOsNoIfs({
    required OrdemMovelItem item,
    String causeId = 'MOB',
    String comentario = 'Cancelada pelo técnico no app móvel',
  }) =>
      _cancelRepo.cancelarOsNoIfs(
        item: item,
        listarTarefasFn: listarTarefasDaOS,
        causeId: causeId,
        comentario: comentario,
      );

  /// Cancela no IFS10 uma OS aberta pelo próprio aplicativo móvel (compatibilidade legada).
  Future<void> cancelarOsCriadaNoAppNoIFS({required OrdemMovelItem item}) =>
      cancelarOsNoIfs(item: item);

  Future<void> aplicarPatchDatasTarefaNoIFS(int taskSeq, Map<String, dynamic> patchData) =>
      _clockRepo.aplicarPatchDatasTarefaNoIFS(taskSeq, patchData);

  Future<String> executarPontoCampo(int taskSeq, int execSeq, String ponto, String currentState) =>
      _clockRepo.executarPontoCampo(taskSeq, execSeq, ponto, currentState);

  Future<void> gravarDescricaoFalhaNaOS(int woNo, String texto) =>
      _faultMediaRepo.gravarDescricaoFalhaNaOS(woNo, texto);

  Future<void> salvarRascunhoParcialNoIFS(
    int woNo,
    String texto, {
    int? taskSeq,
    Map<String, dynamic>? patchDatas,
  }) =>
      _faultMediaRepo.salvarRascunhoParcialNoIFS(
        woNo,
        texto,
        taskSeq: taskSeq,
        patchDatas: patchDatas,
        patchDatasFn: aplicarPatchDatasTarefaNoIFS,
      );

  /// Adiciona uma tarefa extra de trabalho (JtTaskSet) na OS em campo.
  Future<int> adicionarTarefaExtraNaOs({
    required int woNo,
    required String description,
    required TecnicoMovel tecnico,
    String? site,
    String? orgCode,
    String mchCode = '',
  }) async {
    final existentes = await listarTarefasDaOS(woNo).catchError((_) => <TarefaMovel>[]);
    final maiorOrdem = existentes.fold<int>(0, (acc, t) => t.orderNo > acc ? t.orderNo : acc);
    final novoOrderNo = maiorOrdem + 10;
    final sSite = (site != null && site.trim().isNotEmpty) ? site.trim() : tecnico.site;
    final sOrg = (orgCode != null && orgCode.trim().isNotEmpty) ? orgCode.trim() : tecnico.orgCode;
    final reportedBy = tecnico.resourceId.isNotEmpty ? tecnico.resourceId : tecnico.employeeId;

    final rt = await _criarTarefaComSchemaAdequado(
      woNo: woNo,
      orderNo: novoOrderNo,
      description: description,
      site: sSite,
      orgCode: sOrg,
      reportedBy: reportedBy,
      mchCode: mchCode,
    );
    final ts = int.tryParse('${rt['TaskSeq'] ?? 0}') ?? 0;
    if (ts > 0) {
      final liberou = await _invocarListaComEtag(
        'WorkTaskHandling.svc/JtTaskSet(TaskSeq=$ts)',
        'IfsApp.WorkTaskHandling',
        const ['JtTask_Release', 'JtTask_Prepare'],
      );
      if (!liberou) {
        await _invocarListaComEtag(
          'MaintEngApp.svc/JtTaskSet(TaskSeq=$ts)',
          'IfsApp.MaintEngApp',
          const ['JtTask_Release', 'JtTask_Prepare'],
        );
      }
    }
    return ts;
  }

  Future<List<TarefaMovel>> listarTarefasDaOS(int woNo) async {
    const sels =
        'TaskSeq,OrderNo,Description,Objstate,ActualObjectId,ActualObjectDescription,OrganizationId,OrganizationSite,InspectionNote,Remark';
    const selsFallback = 'TaskSeq,OrderNo,Description,Objstate,OrganizationId,OrganizationSite,InspectionNote,Remark';
    const selsMinimo = 'TaskSeq,OrderNo,Description,Objstate,OrganizationId,OrganizationSite,Remark';
    final r = await _reqCascata('GET', [
      "WorkTaskHandling.svc/JtTaskSet?\$filter=${Uri.encodeComponent('WoNo eq $woNo')}&\$select=$sels&\$orderby=OrderNo asc",
      "WorkTaskHandling.svc/JtTaskSet?\$filter=${Uri.encodeComponent('WoNo eq $woNo')}",
      "MaintEngApp.svc/JtTaskSet?\$filter=${Uri.encodeComponent('WoNo eq $woNo')}&\$select=$selsFallback&\$orderby=OrderNo asc",
      "MaintEngApp.svc/JtTaskSet?\$filter=${Uri.encodeComponent('WoNo eq $woNo')}&\$select=$selsMinimo&\$orderby=OrderNo asc",
    ]);
    return ((r['value'] as List?) ?? []).cast<Map<String, dynamic>>().map((t) => TarefaMovel(
      taskSeq: int.tryParse('${t['TaskSeq'] ?? 0}') ?? 0,
      orderNo: int.tryParse('${t['OrderNo'] ?? 0}') ?? 0,
      description: (t['Description'] ?? '').toString(),
      objstate: (t['Objstate'] ?? '').toString(),
      actualObjectId: (t['ActualObjectId'] ?? t['ObjectId'] ?? '').toString(),
      actualObjectDescription: (t['ActualObjectDescription'] ?? '').toString(),
      organizationId: (t['OrganizationId'] ?? '').toString(),
      organizationSite: (t['OrganizationSite'] ?? '').toString(),
      remark: (t['Remark'] ?? '').toString(),
      inspectionNote: (t['InspectionNote'] ?? '').toString(),
    )).toList();
  }

  Future<String> sinalizarFalhaParaAnalise({
    required int taskSeq,
    required String descricao,
    String notaAtual = '',
    String remarkAtual = '',
    String tecnicoNome = '',
  }) =>
      _faultMediaRepo.sinalizarFalhaParaAnalise(
        taskSeq: taskSeq,
        descricao: descricao,
        notaAtual: notaAtual,
        remarkAtual: remarkAtual,
        tecnicoNome: tecnicoNome,
      );

  Future<FotoMovelAnexada> enviarFotoParaOsETarefa({
    required int woNo,
    int? taskSeq,
    required File file,
  }) =>
      _faultMediaRepo.enviarFotoParaOsETarefa(woNo: woNo, taskSeq: taskSeq, file: file);

  Future<bool> _invocarListaComEtag(String entUrl, String ns, List<String> acoes) =>
      _transport.invocarListaComEtag(entUrl, ns, acoes);

  Future<void> sincronizarHorariosEConcluirNoIFS({
    required OrdemMovelItem item,
    required String textoErrDescrLo,
    required bool is0800,
    required bool isAcomp,
    required Map<String, dynamic> dados0800,
    required Map<String, dynamic> dadosAcomp,
    required Map<String, String> pontos,
    Map<String, bool> pontosNaoTem = const {},
    void Function(String etapa)? aoProgresso,
  }) =>
      _clockRepo.sincronizarHorariosEConcluirNoIFS(
        item: item,
        textoErrDescrLo: textoErrDescrLo,
        is0800: is0800,
        isAcomp: isAcomp,
        dados0800: dados0800,
        dadosAcomp: dadosAcomp,
        pontos: pontos,
        listarTarefasFn: listarTarefasDaOS,
        gravarDescricaoFalhaFn: gravarDescricaoFalhaNaOS,
        pontosNaoTem: pontosNaoTem,
        aoProgresso: aoProgresso,
      );

  // ==================== MÉTODOS DE TAREFA INDIVIDUAIS (ROTA + TRIAGEM PAINEL + FOTO JtTask) ====================

  Future<FotoMovelAnexada> enviarFotoParaTarefaRota({required int woNo, required int taskSeq, required File file}) =>
      _faultMediaRepo.enviarFotoParaTarefaRota(woNo: woNo, taskSeq: taskSeq, file: file);

  /// Anexa um documento PDF (DocClass='PDF') na OS (`ActiveSeparate`) ou Tarefa (`JtTask`) via `DocumentHome.svc`.
  Future<DocumentoPdfAnexado> enviarPdfParaOs({
    required int woNo,
    int? taskSeq,
    required File file,
    required String tituloPersonalizado,
  }) =>
      _docRepo.enviarPdfParaOs(
        woNo: woNo,
        taskSeq: taskSeq,
        file: file,
        tituloPersonalizado: tituloPersonalizado,
      );

  Future<String> gravarNotaInspecaoNoIfs({required int taskSeq, required String nota}) =>
      _faultMediaRepo.gravarNotaInspecaoNoIfs(taskSeq: taskSeq, nota: nota);

  Future<String> executarPontoTarefaRota({
    required int taskSeq,
    required int execSeq,
    required String acao,
    required String currentState,
    String? timestampIso,
    String? estadoAntesPausa,
  }) =>
      _clockRepo.executarPontoTarefaRota(
        taskSeq: taskSeq,
        execSeq: execSeq,
        acao: acao,
        currentState: currentState,
        timestampIso: timestampIso,
        estadoAntesPausa: estadoAntesPausa,
      );

  Future<List<MotivoIncompletoIfs>> listarMotivosIncompleto() => _clockRepo.listarMotivosIncompleto();

  Future<String> marcarTarefaIncompletaNoIfs({required int taskSeq, required int execSeq, required String causeId, String comentario = ''}) =>
      _clockRepo.marcarTarefaIncompletaNoIfs(taskSeq: taskSeq, execSeq: execSeq, causeId: causeId, comentario: comentario);

  Future<List<EtapaTarefaMovel>> listarEtapasDaTarefa(int taskSeq) async {
    if (taskSeq <= 0) return const [];
    try {
      final res = await _reqCascata('GET', [
        "WorkTaskHandling.svc/JtTaskStepSet?\$filter=${Uri.encodeComponent('TaskSeq eq $taskSeq')}&\$orderby=OrderNo asc",
        "TechPortalTaskExecution.svc/StepsSet?\$filter=${Uri.encodeComponent('TaskSeq eq $taskSeq')}",
      ]);
      final raw = ((res['value'] as List?) ?? const []).whereType<Map>();
      return raw.map((e) {
        return EtapaTarefaMovel(
          taskSeq: int.tryParse('${e['TaskSeq'] ?? taskSeq}') ?? taskSeq,
          taskStepSeq: int.tryParse('${e['TaskStepSeq'] ?? 0}') ?? 0,
          orderNo: int.tryParse('${e['OrderNo'] ?? 0}') ?? 0,
          description: (e['Description'] ?? '').toString(),
          objstate: (e['Objstate'] ?? 'NOTDONE').toString().toUpperCase(),
          inspectionNote: (e['InspectionNote'] ?? '').toString(),
          remark: (e['Remark'] ?? '').toString(),
          objectId: (e['ObjectId'] ?? '').toString(),
          objectSite: (e['ObjectSite'] ?? '').toString(),
        );
      }).where((s) => s.taskStepSeq > 0).toList();
    } on Object catch (e) {
      AppLogger.i.debug('OsMovelService', 'Fallback acionado', erro: e);
      return const [];
    }
  }

  Future<void> atualizarEtapaTarefaNoIfs({
    required int taskSeq,
    required int taskStepSeq,
    required bool concluida,
  }) async {
    final acaoTp = concluida ? 'TaskStepEntity_Complete' : 'TaskStepEntity_InComplete';
    final acaoWt = concluida ? 'JtTaskStep_Complete' : 'JtTaskStep_InComplete';
    final erros = <String>[];

    for (final (ent, ns, act) in [
      (
        'TechPortalTaskExecution.svc/StepsSet(TaskSeq=$taskSeq,TaskStepSeq=$taskStepSeq)',
        'IfsApp.TechPortalTaskExecution',
        acaoTp,
      ),
      (
        'WorkTaskHandling.svc/JtTaskStepSet(TaskSeq=$taskSeq,TaskStepSeq=$taskStepSeq)',
        'IfsApp.WorkTaskHandling',
        acaoWt,
      ),
    ]) {
      try {
        var etag = '*';
        try {
          final g = await _req('GET', ent);
          if (g['@odata.etag'] != null) etag = g['@odata.etag'].toString();
        } on Object catch (e) { AppLogger.i.debug('OsMovelService', 'Fallback em operação opcional', erro: e); }
        await _req('POST', '$ent/$ns.$act', corpo: const <String, dynamic>{}, extraHeaders: {'If-Match': etag});
        return;
      } catch (e) {
        erros.add('$ent/$act: ${limparPrefixoException(e.toString())}');
      }
    }
    throw Exception(formatarErroCascataIfs(erros));
  }

  /// Conclui uma estação individual da OS de Rota: grava `InspectionNote` se fornecida,
  /// encerra a atribuição móvel, transiciona a `JtTask` para `WORKDONE` (nunca Finished) e,
  /// se todas as tarefas da OS estiverem finais, avança a OS pai para `WORKDONE`.
  Future<bool> concluirTarefaRotaNoIfs({
    required int woNo,
    required int taskSeq,
    required int execSeq,
    String? notaInspecao,
    bool tentarConcluirOsSeTodasFinais = true,
  }) =>
      _clockRepo.concluirTarefaRotaNoIfs(
        woNo: woNo,
        taskSeq: taskSeq,
        execSeq: execSeq,
        gravarNotaInspecaoFn: gravarNotaInspecaoNoIfs,
        listarTarefasFn: listarTarefasDaOS,
        notaInspecao: notaInspecao,
        tentarConcluirOsSeTodasFinais: tentarConcluirOsSeTodasFinais,
      );

  Future<void> concluirOsRotaParaWorkdoneNoIfs(int woNo) =>
      _clockRepo.concluirOsRotaParaWorkdoneNoIfs(woNo);

  /// Reconciliação anti-duplicidade pós-crash no IFS10 (`F28`).
  Future<({int woNo, int taskSeq, int execSeq})?> reconciliarOsPosCrash({
    required String diretriz,
    required TecnicoMovel tecnico,
    String mchCode = '',
    DateTime? referenciaTemporal,
  }) =>
      _transport.reconciliarOsPosCrash(
        diretriz: diretriz,
        tecnico: tecnico,
        mchCode: mchCode,
        referenciaTemporal: referenciaTemporal,
        listarTarefasFn: listarTarefasDaOS,
        listarAtribuicoesFn: listarAtribuicoesMoveis,
      );

  /// Alias legado para compatibilidade de chamadas existentes.
  Future<({int woNo, int taskSeq, int execSeq})?> buscarOsRecenteAntiDuplicidade({
    required String diretriz,
    required TecnicoMovel tecnico,
  }) =>
      reconciliarOsPosCrash(diretriz: diretriz, tecnico: tecnico);
}
