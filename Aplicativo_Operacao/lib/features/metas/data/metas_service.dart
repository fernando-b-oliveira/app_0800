import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/network/ifs_client.dart';
import '../../../core/network/ifs_error.dart';
import '../../../core/network/ifs_gateway.dart';
import '../domain/metas_regras.dart';

class ResultadoConsultaMetas {
  final String employeeId;
  final int ano;
  final List<Map<String, dynamic>> registrosBrutos;
  final List<ApontamentoMeta> apontamentos;
  final DateTime atualizadoEm;
  final bool veioDeCache;
  final String? aviso;

  const ResultadoConsultaMetas({
    required this.employeeId,
    required this.ano,
    required this.registrosBrutos,
    required this.apontamentos,
    required this.atualizadoEm,
    required this.veioDeCache,
    this.aviso,
  });
}

/// Serviço de leitura das metas individuais do técnico logado (`WorkTaskClockingsHandling.svc/JtTaskClockingSet`).
/// Filtra estritamente por `EmployeeId` do usuário autenticado e mantém cache local isolado por usuário e ano.
class MetasService {
  final IfsGateway _ifs;

  MetasService({IfsGateway? ifs}) : _ifs = ifs ?? IfsClient();

  static const String _selectCampos =
      'ClockingSeq,TaskSeq,ClockingType,ClockingCategory,EmployeeId,StartTime,StopTime,WorkHours,Site,TaskDescription,OrganizationId';

  static String montarEndpoint({
    required String employeeId,
    required int ano,
    bool comExpand = true,
    bool comFiltroOrg = true,
  }) {
    final emp = employeeId.trim().toUpperCase().replaceAll("'", "''");
    final partes = <String>[
      "EmployeeId eq '$emp'",
      'StartTime ge $ano-01-01T00:00:00Z',
      'StartTime lt ${ano + 1}-01-01T00:00:00Z',
      "ClockingType eq IfsApp.WorkTaskClockingsHandling.JtTaskClockingType'ClockedOut'",
      if (comFiltroOrg)
        '(${kOrgsMeta.map((o) => "OrganizationId eq '$o'").join(' or ')})',
    ];
    final expandPart = comExpand ? '&\$expand=TaskSeqRef(\$select=WorkTypeId)' : '';
    return 'WorkTaskClockingsHandling.svc/JtTaskClockingSet'
        '?\$select=$_selectCampos'
        '$expandPart'
        '&\$filter=${Uri.encodeComponent(partes.join(' and '))}';
  }

  static String normalizarProximoLink(String rawNext) {
    final s = rawNext.trim();
    if (s.isEmpty) return '';
    final idx = s.indexOf('/projection/v1/');
    if (idx >= 0) {
      return s.substring(idx + '/projection/v1/'.length);
    }
    final idxSvc = s.indexOf('WorkTaskClockingsHandling.svc/');
    if (idxSvc >= 0) {
      return s.substring(idxSvc);
    }
    return s;
  }

  String _chaveCache(String employeeId, int ano) {
    final safeUser = employeeId.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9._-]'), '_');
    return 'metas_cache_v2_${safeUser}_$ano';
  }

  Future<ResultadoConsultaMetas?> lerCache({
    required String employeeId,
    required int ano,
  }) async {
    final emp = employeeId.trim().toUpperCase();
    if (emp.isEmpty) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_chaveCache(emp, ano));
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final cachedEmp = (decoded['employeeId'] ?? '').toString().trim().toUpperCase();
      if (cachedEmp != emp) return null;
      final regs = ((decoded['registros'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final dt = DateTime.tryParse((decoded['atualizadoEmIso'] ?? '').toString()) ??
          DateTime.now();
      return ResultadoConsultaMetas(
        employeeId: emp,
        ano: ano,
        registrosBrutos: regs,
        apontamentos: analisarApontamentosMeta(regs, filtroEmployeeId: emp),
        atualizadoEm: dt,
        veioDeCache: true,
      );
    } on Object catch (e) {
      AppLogger.i.warn('MetasService', 'Falha ao ler cache local de metas', erro: e);
      return null;
    }
  }

  Future<void> _salvarCache({
    required String employeeId,
    required int ano,
    required List<Map<String, dynamic>> registros,
    required DateTime atualizadoEm,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _chaveCache(employeeId, ano),
        jsonEncode({
          'employeeId': employeeId,
          'ano': ano,
          'atualizadoEmIso': atualizadoEm.toIso8601String(),
          'registros': registros,
        }),
      );
    } on Object catch (e) {
      AppLogger.i.warn('MetasService', 'Falha ao gravar cache local de metas', erro: e);
    }
  }

  Future<List<Map<String, dynamic>>> _buscarPaginado(String endpointInicial) async {
    final todos = <Map<String, dynamic>>[];
    String? ep = endpointInicial;
    var guard = 0;
    while (ep != null && ep.isNotEmpty && guard < 40) {
      guard++;
      final r = await _ifs.httpIfs('GET', ep);
      if (r['ok'] != true) {
        final st = int.tryParse('${r['status'] ?? 0}') ?? 0;
        final msg = (r['erro'] ?? 'HTTP $st').toString();
        throw IfsError(
          kind: st == 401
              ? IfsErrorKind.sessionExpired
              : (st == 403
                  ? IfsErrorKind.forbidden403
                  : (st >= 500
                      ? IfsErrorKind.server5xx
                      : (st == 0 ? IfsErrorKind.offline : IfsErrorKind.businessRule400))),
          status: st,
          message: msg,
        );
      }
      final json = r['json'];
      if (json is Map) {
        final vals = (json['value'] as List?) ?? const [];
        for (final v in vals) {
          if (v is Map) todos.add(Map<String, dynamic>.from(v));
        }
        final next = (json['@odata.nextLink'] ?? '').toString();
        ep = next.isNotEmpty ? normalizarProximoLink(next) : null;
      } else {
        ep = null;
      }
    }
    return todos;
  }

  Future<ResultadoConsultaMetas> carregarMetas({
    required String employeeId,
    required int ano,
    bool forcarRede = false,
  }) async {
    final emp = employeeId.trim().toUpperCase();
    if (emp.isEmpty) {
      throw const IfsError(
        kind: IfsErrorKind.businessRule400,
        status: 400,
        message: 'Identificação do técnico indisponível na sessão.',
      );
    }

    if (!forcarRede) {
      final cache = await lerCache(employeeId: emp, ano: ano);
      if (cache != null) return cache;
    }

    final tentativas = <({bool expand, bool org})>[
      (expand: true, org: true),
      (expand: true, org: false),
      (expand: false, org: false),
    ];

    Object? ultimoErro;
    for (final t in tentativas) {
      try {
        final ep = montarEndpoint(
          employeeId: emp,
          ano: ano,
          comExpand: t.expand,
          comFiltroOrg: t.org,
        );
        final regs = await _buscarPaginado(ep);
        final agora = DateTime.now();
        await _salvarCache(
          employeeId: emp,
          ano: ano,
          registros: regs,
          atualizadoEm: agora,
        );
        return ResultadoConsultaMetas(
          employeeId: emp,
          ano: ano,
          registrosBrutos: regs,
          apontamentos: analisarApontamentosMeta(regs, filtroEmployeeId: emp),
          atualizadoEm: agora,
          veioDeCache: false,
        );
      } on IfsError catch (e) {
        ultimoErro = e;
        if (e.status == 400 || e.status == 500) {
          AppLogger.i.debug('MetasService', 'Fallback consulta metas (expand=${t.expand}, org=${t.org})', detalhes: {'erro': e.message});
          continue;
        }
        rethrow;
      }
    }
    if (ultimoErro != null) throw ultimoErro;
    throw const IfsError(
      kind: IfsErrorKind.unknown,
      status: 0,
      message: 'Não foi possível consultar os apontamentos de metas.',
    );
  }
}
