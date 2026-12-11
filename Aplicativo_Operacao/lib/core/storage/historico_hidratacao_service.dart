import 'dart:async';
import 'dart:convert';
import '../logging/app_logger.dart';
import '../network/ifs_client.dart';
import '../network/ifs_error.dart';
import '../network/ifs_gateway.dart';
import 'cofre_dispositivo_service.dart';

class HidratacaoHistoricoResultado {
  final bool ok;
  final bool doCache;
  final DateTime? atualizadoEm;
  final int novosEventos;
  final int totalOs;
  final int totalRds;
  final String? erro;
  final DateTime inicio;
  final DateTime fim;

  const HidratacaoHistoricoResultado({
    required this.ok,
    required this.doCache,
    required this.atualizadoEm,
    required this.novosEventos,
    required this.totalOs,
    required this.totalRds,
    required this.inicio,
    required this.fim,
    this.erro,
  });
}

class MetaCacheHistoricoIfs {
  final String usuario;
  final DateTime inicio;
  final DateTime fim;
  final DateTime atualizadoEm;
  final int totalOs;
  final int totalRds;
  final List<String> modulos;

  const MetaCacheHistoricoIfs({
    required this.usuario,
    required this.inicio,
    required this.fim,
    required this.atualizadoEm,
    required this.totalOs,
    required this.totalRds,
    this.modulos = const [],
  });
}

class _FaixaCacheHistorico {
  final DateTime inicio;
  final DateTime fim;
  final DateTime atualizadoEm;
  final int totalOs;
  final int totalRds;
  final Set<String> modulos;

  const _FaixaCacheHistorico({
    required this.inicio,
    required this.fim,
    required this.atualizadoEm,
    required this.totalOs,
    required this.totalRds,
    required this.modulos,
  });

  bool cobreModulo(String? modulo) {
    if (modulo == null || modulo.isEmpty) {
      return modulos.contains('os_movel') && modulos.contains('medidas_rds');
    }
    return modulos.contains(modulo);
  }

  Map<String, dynamic> toJson() => {
        'inicioIso': inicio.toIso8601String(),
        'fimIso': fim.toIso8601String(),
        'atualizadoEmIso': atualizadoEm.toIso8601String(),
        'totalOs': totalOs,
        'totalRds': totalRds,
        'modulos': modulos.toList()..sort(),
      };

  static _FaixaCacheHistorico? tryFromJson(dynamic raw) {
    if (raw is! Map) return null;
    final ini = DateTime.tryParse((raw['inicioIso'] ?? '').toString());
    final fim = DateTime.tryParse((raw['fimIso'] ?? '').toString());
    final at = DateTime.tryParse((raw['atualizadoEmIso'] ?? '').toString());
    if (ini == null || fim == null || at == null) return null;
    final mods = ((raw['modulos'] as List?) ?? const [])
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toSet();
    return _FaixaCacheHistorico(
      inicio: ini,
      fim: fim,
      atualizadoEm: at,
      totalOs: int.tryParse('${raw['totalOs'] ?? 0}') ?? 0,
      totalRds: int.tryParse('${raw['totalRds'] ?? 0}') ?? 0,
      modulos: mods,
    );
  }
}

/// Serviço core de hidratação sob demanda e cache local do histórico oficial do técnico no IFS10.
///
/// Utiliza exclusivamente endpoints compatíveis com `MSG_TEC_AURENA` (`JtExecutionInstanceSet`,
/// `WorkOrderSet`, `JtTaskSet`, `EquipmentObjectMeasSet`) e mescla resultados de forma
/// idempotente no [CofreDispositivoService], mantendo independência entre camadas (`ARQ-01`).
class HistoricoHidratacaoService {
  static const String nomeArquivoCache = 'historico_hidratacao_cache.json';

  final IfsGateway _ifs;
  final CofreDispositivoService _cofre;
  final DateTime Function() _agoraFn;
  final Duration ttlCache;

  final Map<String, ({int resourceSeq, String resourceId})> _tecnicoSessaoCache = {};

  HistoricoHidratacaoService({
    IfsGateway? ifs,
    CofreDispositivoService? cofre,
    DateTime Function()? agoraFn,
    this.ttlCache = const Duration(minutes: 15),
  })  : _ifs = ifs ?? IfsClient(),
        _cofre = cofre ?? CofreDispositivoService(),
        _agoraFn = agoraFn ?? DateTime.now;

  static String _limparId(dynamic raw) =>
      (raw ?? '').toString().replaceAll(RegExp(r'[\r\n\t]+'), ' ').trim().toUpperCase();

  static String _escOData(String raw) => raw.replaceAll("'", "''");

  static String _fmtODataUtc(DateTime dt) {
    final u = dt.toUtc();
    String p2(int n) => n.toString().padLeft(2, '0');
    return '${u.year.toString().padLeft(4, '0')}-${p2(u.month)}-${p2(u.day)}T${p2(u.hour)}:${p2(u.minute)}:${p2(u.second)}Z';
  }

  String _chaveUsuarioAtual([String? fallbackResourceId]) {
    final candidatos = [
      fallbackResourceId ?? '',
      _ifs.usuarioSessao,
      _cofre.obterUsuarioSessaoAtual(),
    ];
    for (final c in candidatos) {
      final limpo = _limparId(c);
      if (limpo.isNotEmpty) return limpo;
    }
    return 'TECNICO';
  }

  Future<Map<String, List<_FaixaCacheHistorico>>> _lerTabelaCache() async {
    final raw = await _cofre.lerArquivoFatiadoRaw(nomeArquivoCache);
    if (raw == null || raw.trim().isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final out = <String, List<_FaixaCacheHistorico>>{};
      decoded.forEach((k, v) {
        final key = _limparId(k);
        if (key.isEmpty || v is! List) return;
        final faixas = <_FaixaCacheHistorico>[];
        for (final item in v) {
          final f = _FaixaCacheHistorico.tryFromJson(item);
          if (f != null) faixas.add(f);
        }
        if (faixas.isNotEmpty) out[key] = faixas;
      });
      return out;
    } on Object catch (e) {
      AppLogger.i.warn('HistoricoHidratacao', 'Cache de cobertura inválido; ignorando', erro: e);
      return {};
    }
  }

  Future<void> _gravarTabelaCache(Map<String, List<_FaixaCacheHistorico>> tabela) async {
    final jsonMap = <String, dynamic>{};
    tabela.forEach((k, v) {
      jsonMap[k] = v.map((e) => e.toJson()).toList();
    });
    await _cofre.gravarArquivoFatiadoRaw(nomeArquivoCache, jsonEncode(jsonMap));
  }

  Future<MetaCacheHistoricoIfs?> lerMetaCache([String? usuario]) async {
    await _cofre.inicializarERestaurar();
    final chave = _chaveUsuarioAtual(usuario);
    final tabela = await _lerTabelaCache();
    final faixas = tabela[chave];
    if (faixas == null || faixas.isEmpty) return null;
    final ordenadas = List<_FaixaCacheHistorico>.from(faixas)
      ..sort((a, b) => b.atualizadoEm.compareTo(a.atualizadoEm));
    final recent = ordenadas.first;
    return MetaCacheHistoricoIfs(
      usuario: chave,
      inicio: recent.inicio,
      fim: recent.fim,
      atualizadoEm: recent.atualizadoEm,
      totalOs: recent.totalOs,
      totalRds: recent.totalRds,
      modulos: recent.modulos.toList()..sort(),
    );
  }

  Future<({int resourceSeq, String resourceId})> _resolverTecnico({
    int? resourceSeqOverride,
    String? resourceIdOverride,
  }) async {
    final idOvr = _limparId(resourceIdOverride);
    if ((resourceSeqOverride ?? 0) > 0 && idOvr.isNotEmpty) {
      return (resourceSeq: resourceSeqOverride!, resourceId: idOvr);
    }
    final sessKey = _chaveUsuarioAtual(idOvr);
    final emMem = _tecnicoSessaoCache[sessKey];
    if (emMem != null && (resourceSeqOverride == null || emMem.resourceSeq == resourceSeqOverride)) {
      return emMem;
    }

    var resSeq = resourceSeqOverride ?? 0;
    var resId = idOvr;

    Map<String, dynamic> defJson = const {};
    for (final ep in const [
      'MaintEngApp.svc/GetUserDefaults()',
      'TechPortalTaskExecution.svc/GetUserDefaults()',
    ]) {
      final resp = await _ifs.requestTipado('GET', ep);
      final okResp = resp.fold(
        ok: (v) {
          defJson = v.json ?? const {};
          return true;
        },
        err: (e) {
          if (e.abortaCascata) throw e;
          return false;
        },
      );
      if (okResp) break;
    }

    if (resId.isEmpty) {
      resId = _limparId(defJson['ResourceId'] ?? defJson['UserId'] ?? defJson['EmployeeId']);
    }
    if (resSeq <= 0) {
      resSeq = int.tryParse(_limparId(defJson['ResourceSeq'])) ?? 0;
    }

    if ((resSeq <= 0 && resId.isNotEmpty) || (resId.isEmpty && resSeq > 0)) {
      final filtro = resSeq > 0 ? 'ResourceSeq eq $resSeq' : "ResourceId eq '${_escOData(resId)}'";
      for (final svc in const ['MaintEngApp.svc', 'TechPortalTaskExecution.svc']) {
        final ep = "$svc/ResourceSet?\$filter=${Uri.encodeComponent(filtro)}&\$select=ResourceSeq,ResourceId&\$top=1";
        final resp = await _ifs.requestTipado('GET', ep);
        final achou = resp.fold(
          ok: (v) {
            final vals = ((v.json?['value'] as List?) ?? const []).whereType<Map>();
            if (vals.isEmpty) return false;
            final r = vals.first;
            final seqLido = int.tryParse(_limparId(r['ResourceSeq'])) ?? 0;
            final idLido = _limparId(r['ResourceId']);
            if (seqLido > 0) resSeq = seqLido;
            if (idLido.isNotEmpty) resId = idLido;
            return seqLido > 0 || idLido.isNotEmpty;
          },
          err: (e) {
            if (e.abortaCascata) throw e;
            return false;
          },
        );
        if (achou) break;
      }
    }

    if (resId.isEmpty) resId = _chaveUsuarioAtual();
    final resolvido = (resourceSeq: resSeq, resourceId: resId);
    if (resSeq > 0) {
      _tecnicoSessaoCache[sessKey] = resolvido;
      _tecnicoSessaoCache[resId] = resolvido;
    }
    return resolvido;
  }

  Future<List<T>> _executarLotes<T, R>(
    List<R> itens,
    Future<List<T>> Function(R lote) worker, {
    int maxConcorrencia = 3,
  }) async {
    if (itens.isEmpty) return <T>[];
    final out = <T>[];
    for (var i = 0; i < itens.length; i += maxConcorrencia) {
      final fim = (i + maxConcorrencia) > itens.length ? itens.length : (i + maxConcorrencia);
      final parte = await Future.wait(itens.sublist(i, fim).map(worker));
      for (final p in parte) {
        out.addAll(p);
      }
    }
    return out;
  }

  Future<List<EventoHistoricoDispositivo>> _buscarOsConcluidasIfs({
    required int resourceSeq,
    required String resourceId,
    required DateTime inicio,
    required DateTime fim,
  }) async {
    if (resourceSeq <= 0) return const [];
    final isoIni = _fmtODataUtc(inicio);
    final isoFim = _fmtODataUtc(fim);
    const selsExec = 'TaskSeq,ExecutionInstanceSeq,WoNo,Objstate,TaskObjState,ResourceSeq,WorkStart,WorkFinish';
    final epPrimario = "WorkTaskHandling.svc/JtExecutionInstanceSet?"
        "\$filter=${Uri.encodeComponent("ResourceSeq eq $resourceSeq and WorkFinish ge $isoIni and WorkFinish le $isoFim")}"
        "&\$select=$selsExec&\$orderby=WorkFinish desc&\$top=200";

    List<Map<String, dynamic>> execRows = const [];
    final rPrim = await _ifs.requestTipado('GET', epPrimario);
    var usouFallback = false;
    rPrim.fold(
      ok: (v) {
        execRows = ((v.json?['value'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      },
      err: (e) {
        if (e.kind == IfsErrorKind.sessionExpired ||
            e.kind == IfsErrorKind.offline ||
            e.kind == IfsErrorKind.tls) {
          throw e;
        }
        usouFallback = true;
      },
    );

    if (usouFallback) {
      final rFb = await _ifs.requestTipado('GET', 'MaintEngApp.svc/CompletedAssignmentsSet?\$top=200');
      final fbRows = rFb.fold(
        ok: (v) => ((v.json?['value'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList(),
        err: (e) {
          if (e.kind == IfsErrorKind.sessionExpired ||
              e.kind == IfsErrorKind.offline ||
              e.kind == IfsErrorKind.tls) {
            throw e;
          }
          AppLogger.i.warn('HistoricoHidratacao', 'Fallback CompletedAssignmentsSet indisponível', erro: e);
          return <Map<String, dynamic>>[];
        },
      );
      execRows = fbRows.where((r) {
        final seqLinha = int.tryParse('${r['ResourceSeq'] ?? 0}') ?? 0;
        if (seqLinha > 0 && seqLinha != resourceSeq) return false;
        final dtStr = (r['WorkFinish'] ?? r['AssignmentFinish'] ?? r['ActualFinish'] ?? '').toString();
        final dt = DateTime.tryParse(dtStr);
        if (dt == null) return false;
        return !dt.isBefore(inicio) && !dt.isAfter(fim);
      }).toList();
    }

    if (execRows.isEmpty) return const [];

    final woIds = <int>{};
    for (final r in execRows) {
      final wo = int.tryParse('${r['WoNo'] ?? 0}') ?? 0;
      if (wo > 0) woIds.add(wo);
    }

    final woChunks = <List<int>>[];
    final woList = woIds.toList()..sort();
    for (var i = 0; i < woList.length; i += 20) {
      woChunks.add(woList.sublist(i, (i + 20) > woList.length ? woList.length : (i + 20)));
    }

    final woListMaps = await _executarLotes<Map<String, dynamic>, List<int>>(
      woChunks,
      (chunk) async {
        final flt = chunk.map((w) => 'WoNo eq $w').join(' or ');
        final ep = "WorkOrderHandling.svc/WorkOrderSet?\$filter=${Uri.encodeComponent(flt)}"
            "&\$select=WoNo,ErrDescr,MchCode,MchCodeDescription,Contract,WorkTypeId,WoStatusId,Objstate";
        final resp = await _ifs.requestTipado('GET', ep);
        return resp.fold(
          ok: (v) => ((v.json?['value'] as List?) ?? const [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList(),
          err: (e) {
            AppLogger.i.debug('HistoricoHidratacao', 'WorkOrderSet em lote sem retorno', erro: e);
            return const <Map<String, dynamic>>[];
          },
        );
      },
    );
    final woMap = <int, Map<String, dynamic>>{
      for (final w in woListMaps)
        if ((int.tryParse('${w['WoNo'] ?? 0}') ?? 0) > 0) int.parse('${w['WoNo']}'): w,
    };

    final missingTaskIds = execRows
        .where((r) => !woMap.containsKey(int.tryParse('${r['WoNo'] ?? 0}') ?? 0))
        .map((r) => int.tryParse('${r['TaskSeq'] ?? 0}') ?? 0)
        .where((t) => t > 0)
        .toSet()
        .toList()
      ..sort();

    final taskChunks = <List<int>>[];
    for (var i = 0; i < missingTaskIds.length; i += 20) {
      taskChunks.add(missingTaskIds.sublist(i, (i + 20) > missingTaskIds.length ? missingTaskIds.length : (i + 20)));
    }
    final taskRows = await _executarLotes<Map<String, dynamic>, List<int>>(
      taskChunks,
      (chunk) async {
        final flt = chunk.map((t) => 'TaskSeq eq $t').join(' or ');
        final ep = "WorkTaskHandling.svc/JtTaskSet?\$filter=${Uri.encodeComponent(flt)}"
            "&\$select=TaskSeq,WoNo,Description,ActualObjectId,ActualObjectDescription,OrganizationSite,WorkTypeId";
        final resp = await _ifs.requestTipado('GET', ep);
        return resp.fold(
          ok: (v) => ((v.json?['value'] as List?) ?? const [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList(),
          err: (e) {
            AppLogger.i.debug('HistoricoHidratacao', 'JtTaskSet em lote sem retorno', erro: e);
            return const <Map<String, dynamic>>[];
          },
        );
      },
    );
    final taskMap = <int, Map<String, dynamic>>{
      for (final t in taskRows)
        if ((int.tryParse('${t['TaskSeq'] ?? 0}') ?? 0) > 0) int.parse('${t['TaskSeq']}'): t,
    };

    final eventos = <EventoHistoricoDispositivo>[];
    final idsVistos = <String>{};
    for (final ex in execRows) {
      final taskSeq = int.tryParse('${ex['TaskSeq'] ?? 0}') ?? 0;
      final execSeq = int.tryParse('${ex['ExecutionInstanceSeq'] ?? 0}') ?? 0;
      final tk = taskMap[taskSeq] ?? const <String, dynamic>{};
      final woNo = int.tryParse('${ex['WoNo'] ?? tk['WoNo'] ?? 0}') ?? 0;
      if (woNo <= 0 || taskSeq <= 0) continue;

      final idEvento = 'IFS_OS_${woNo}_$taskSeq';
      if (!idsVistos.add(idEvento)) continue;

      final w = woMap[woNo] ?? const <String, dynamic>{};
      final errDescr = (w['ErrDescr'] ?? tk['Description'] ?? '').toString().trim();
      final mchCode = (w['MchCode'] ?? tk['ActualObjectId'] ?? '').toString().trim();
      final workTypeId = (w['WorkTypeId'] ?? tk['WorkTypeId'] ?? '').toString().trim();
      final site = (w['Contract'] ?? tk['OrganizationSite'] ?? '').toString().trim();
      final stRaw = (ex['Objstate'] ?? ex['State'] ?? '').toString().trim().toUpperCase();
      final finishRaw = (ex['WorkFinish'] ?? ex['AssignmentFinish'] ?? ex['WorkStart'] ?? '').toString().trim();
      final dtEm = DateTime.tryParse(finishRaw)?.toLocal() ?? fim;

      final statusEv = (stRaw == 'CANCELLED' || stRaw == 'CANCELED')
          ? 'cancelado'
          : (stRaw == 'INCOMPLETED' ? 'parcial' : 'ok');

      eventos.add(
        EventoHistoricoDispositivo(
          id: idEvento,
          modulo: 'os_movel',
          tipo: 'OS_CONCLUIDA_IFS',
          titulo: errDescr.isNotEmpty ? 'OS #$woNo — $errDescr' : 'OS #$woNo',
          subtitulo: [
            if (mchCode.isNotEmpty) mchCode,
            if (workTypeId.isNotEmpty) workTypeId,
            if (execSeq > 0) 'Exec #$execSeq',
          ].join(' · '),
          status: statusEv,
          em: dtEm.toIso8601String(),
          usuario: resourceId,
          dispositivo: 'IFS10 (Nuvem)',
          referencia: '$woNo',
          detalhes: {
            'woNo': woNo,
            'taskSeq': taskSeq,
            if (execSeq > 0) 'executionInstanceSeq': execSeq,
            if (mchCode.isNotEmpty) 'mchCode': mchCode,
            if (site.isNotEmpty) 'site': site,
            if (workTypeId.isNotEmpty) 'workTypeId': workTypeId,
            if (ex['WorkStart'] != null) 'workStart': ex['WorkStart'].toString(),
            if (finishRaw.isNotEmpty) 'workFinish': finishRaw,
            'origem': 'IFS10',
          },
        ),
      );
    }
    return eventos;
  }

  Future<List<EventoHistoricoDispositivo>> _buscarMedidasRdsIfs({
    required String resourceId,
    required DateTime inicio,
    required DateTime fim,
  }) async {
    if (resourceId.trim().isEmpty) return const [];
    final isoIni = _fmtODataUtc(inicio);
    final isoFim = _fmtODataUtc(fim);
    final resEsc = _escOData(resourceId.trim().toUpperCase());
    final ep = "MaintEngApp.svc/EquipmentObjectMeasSet?"
        "\$filter=${Uri.encodeComponent("RegDate ge $isoIni and RegDate le $isoFim and contains(Remark,'$resEsc')")}"
        "&\$orderby=RegDate desc&\$top=200";

    final resp = await _ifs.requestTipado('GET', ep);
    final rows = resp.fold(
      ok: (v) => ((v.json?['value'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList(),
      err: (e) {
        if (e.kind == IfsErrorKind.sessionExpired ||
            e.kind == IfsErrorKind.offline ||
            e.kind == IfsErrorKind.tls) {
          throw e;
        }
        AppLogger.i.warn('HistoricoHidratacao', 'Consulta EquipmentObjectMeasSet indisponível', erro: e);
        return <Map<String, dynamic>>[];
      },
    );

    if (rows.isEmpty) return const [];

    final grupos = <String, List<Map<String, dynamic>>>{};
    for (final r in rows) {
      final mchCode = (r['MchCode'] ?? '').toString().trim();
      final contract = (r['Contract'] ?? '').toString().trim();
      final regStr = (r['RegDate'] ?? r['RegistrationDate'] ?? '').toString().trim();
      final dt = DateTime.tryParse(regStr);
      if (mchCode.isEmpty || dt == null) continue;
      final bucket5 = dt.toUtc().millisecondsSinceEpoch ~/ 300000;
      final chave = '$contract|$mchCode|$bucket5';
      grupos.putIfAbsent(chave, () => <Map<String, dynamic>>[]).add(r);
    }

    final eventos = <EventoHistoricoDispositivo>[];
    grupos.forEach((chave, lista) {
      final parts = chave.split('|');
      final contract = parts[0];
      final mchCode = parts[1];
      final bucket5 = parts[2];

      DateTime? maiorDt;
      final leituras = <Map<String, dynamic>>[];
      final resumo = <String>[];
      for (final r in lista) {
        final dt = DateTime.tryParse((r['RegDate'] ?? r['RegistrationDate'] ?? '').toString());
        if (dt != null && (maiorDt == null || dt.isAfter(maiorDt))) {
          maiorDt = dt;
        }
        final param = (r['ParameterCode'] ?? '').toString().trim();
        final valor = r['RecordedValue'] ?? r['MeasuredValue'] ?? r['Value'];
        final unit = (r['UnitCode'] ?? '').toString().trim();
        if (param.isNotEmpty && valor != null) {
          leituras.add({
            'codigo': param,
            'valor': '$valor',
            if (unit.isNotEmpty) 'unidade': unit,
            if (r['ValuesSeq'] != null) 'valuesSeq': r['ValuesSeq'],
          });
          if (resumo.length < 4) {
            resumo.add('$param: $valor${unit.isNotEmpty ? ' $unit' : ''}');
          }
        }
      }

      final mchSafe = mchCode.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final dtLocal = (maiorDt ?? fim).toLocal();
      eventos.add(
        EventoHistoricoDispositivo(
          id: 'IFS_RDS_${mchSafe}_$bucket5',
          modulo: 'medidas_rds',
          tipo: 'RDS_ENVIADO_IFS',
          titulo: '$mchCode — Medição RDS (${leituras.length})',
          subtitulo: resumo.join(' · '),
          status: 'ok',
          em: dtLocal.toIso8601String(),
          usuario: resourceId,
          dispositivo: 'IFS10 (Nuvem)',
          referencia: mchCode,
          detalhes: {
            'mchCode': mchCode,
            if (contract.isNotEmpty) 'site': contract,
            'qtdOk': leituras.length,
            'origem': 'IFS10',
            'medicoes': leituras,
          },
        ),
      );
    });

    return eventos;
  }

  Future<HidratacaoHistoricoResultado> hidratarPeriodo({
    required DateTime inicio,
    required DateTime fim,
    bool forcar = false,
    String? modulo,
    int? resourceSeqOverride,
    String? resourceIdOverride,
  }) async {
    await _cofre.inicializarERestaurar();
    final iniNorm = inicio.isAfter(fim) ? fim : inicio;
    final fimNorm = inicio.isAfter(fim) ? inicio : fim;
    final agora = _agoraFn();

    final chaveUsuarioPrelim = _chaveUsuarioAtual(resourceIdOverride);
    final tabela = await _lerTabelaCache();
    final faixasUsuario = List<_FaixaCacheHistorico>.from(tabela[chaveUsuarioPrelim] ?? const []);

    if (!forcar) {
      for (final f in faixasUsuario) {
        final fresco = agora.difference(f.atualizadoEm) <= ttlCache;
        final cobreDatas = !iniNorm.isBefore(f.inicio) && !fimNorm.isAfter(f.fim);
        if (fresco && cobreDatas && f.cobreModulo(modulo)) {
          return HidratacaoHistoricoResultado(
            ok: true,
            doCache: true,
            atualizadoEm: f.atualizadoEm,
            novosEventos: 0,
            totalOs: f.totalOs,
            totalRds: f.totalRds,
            inicio: f.inicio,
            fim: f.fim,
          );
        }
      }
    }

    try {
      final tec = await _resolverTecnico(
        resourceSeqOverride: resourceSeqOverride,
        resourceIdOverride: resourceIdOverride,
      );
      final chaveTec = _chaveUsuarioAtual(tec.resourceId);

      // Revalida cache após resolver resourceId definitivo (ex.: troca de perfil)
      final faixasDef = List<_FaixaCacheHistorico>.from(tabela[chaveTec] ?? const []);
      if (!forcar && chaveTec != chaveUsuarioPrelim) {
        for (final f in faixasDef) {
          final fresco = agora.difference(f.atualizadoEm) <= ttlCache;
          final cobreDatas = !iniNorm.isBefore(f.inicio) && !fimNorm.isAfter(f.fim);
          if (fresco && cobreDatas && f.cobreModulo(modulo)) {
            return HidratacaoHistoricoResultado(
              ok: true,
              doCache: true,
              atualizadoEm: f.atualizadoEm,
              novosEventos: 0,
              totalOs: f.totalOs,
              totalRds: f.totalRds,
              inicio: f.inicio,
              fim: f.fim,
            );
          }
        }
      }

      final quererOs = modulo == null || modulo.isEmpty || modulo == 'os_movel';
      final quererRds = modulo == null || modulo.isEmpty || modulo == 'medidas_rds';

      final osEvents = quererOs
          ? await _buscarOsConcluidasIfs(
              resourceSeq: tec.resourceSeq,
              resourceId: tec.resourceId,
              inicio: iniNorm,
              fim: fimNorm,
            )
          : const <EventoHistoricoDispositivo>[];

      final rdsEvents = quererRds
          ? await _buscarMedidasRdsIfs(
              resourceId: tec.resourceId,
              inicio: iniNorm,
              fim: fimNorm,
            )
          : const <EventoHistoricoDispositivo>[];

      final combinados = [...osEvents, ...rdsEvents];
      final novos = await _cofre.mesclarEventosHistoricoExternos(combinados);

      final modsCobertos = <String>{
        if (quererOs) 'os_movel',
        if (quererRds) 'medidas_rds',
      };

      // Atualiza intervalos em cache unindo apenas faixas frescas que se sobrepõem/tocam.
      final atualizados = <_FaixaCacheHistorico>[];
      var mergedIni = iniNorm;
      var mergedFim = fimNorm;
      var maxOs = osEvents.length;
      var maxRds = rdsEvents.length;
      final mergedMods = Set<String>.from(modsCobertos);

      for (final f in faixasDef) {
        final fresco = agora.difference(f.atualizadoEm) <= ttlCache;
        if (!fresco) continue;
        final sobrepoe = !f.fim.isBefore(mergedIni.subtract(const Duration(minutes: 5))) &&
            !f.inicio.isAfter(mergedFim.add(const Duration(minutes: 5)));
        if (sobrepoe && f.modulos.containsAll(modsCobertos)) {
          if (f.inicio.isBefore(mergedIni)) mergedIni = f.inicio;
          if (f.fim.isAfter(mergedFim)) mergedFim = f.fim;
          if (f.totalOs > maxOs) maxOs = f.totalOs;
          if (f.totalRds > maxRds) maxRds = f.totalRds;
          mergedMods.addAll(f.modulos);
        } else {
          atualizados.add(f);
        }
      }
      atualizados.insert(
        0,
        _FaixaCacheHistorico(
          inicio: mergedIni,
          fim: mergedFim,
          atualizadoEm: agora,
          totalOs: maxOs,
          totalRds: maxRds,
          modulos: mergedMods,
        ),
      );
      if (atualizados.length > 10) {
        atualizados.removeRange(10, atualizados.length);
      }
      tabela[chaveTec] = atualizados;
      await _gravarTabelaCache(tabela);

      return HidratacaoHistoricoResultado(
        ok: true,
        doCache: false,
        atualizadoEm: agora,
        novosEventos: novos,
        totalOs: osEvents.length,
        totalRds: rdsEvents.length,
        inicio: iniNorm,
        fim: fimNorm,
      );
    } on IfsError catch (e) {
      AppLogger.i.warn('HistoricoHidratacao', 'Falha ao hidratar histórico do IFS10', erro: e);
      return HidratacaoHistoricoResultado(
        ok: false,
        doCache: false,
        atualizadoEm: null,
        novosEventos: 0,
        totalOs: 0,
        totalRds: 0,
        inicio: iniNorm,
        fim: fimNorm,
        erro: e.mensagemAmigavel,
      );
    } on Object catch (e) {
      AppLogger.i.warn('HistoricoHidratacao', 'Erro inesperado ao hidratar histórico', erro: e);
      return HidratacaoHistoricoResultado(
        ok: false,
        doCache: false,
        atualizadoEm: null,
        novosEventos: 0,
        totalOs: 0,
        totalRds: 0,
        inicio: iniNorm,
        fim: fimNorm,
        erro: e.toString(),
      );
    }
  }

  Future<HidratacaoHistoricoResultado> hidratarUltimosDias(
    int dias, {
    bool forcar = false,
    String? modulo,
    int? resourceSeqOverride,
    String? resourceIdOverride,
  }) {
    final agora = _agoraFn();
    final d = dias < 1 ? 1 : dias;
    final inicioDia = DateTime(agora.year, agora.month, agora.day).subtract(Duration(days: d - 1));
    return hidratarPeriodo(
      inicio: inicioDia,
      fim: agora,
      forcar: forcar,
      modulo: modulo,
      resourceSeqOverride: resourceSeqOverride,
      resourceIdOverride: resourceIdOverride,
    );
  }

  Future<HidratacaoHistoricoResultado> hidratarDiaEspecifico(
    DateTime dia, {
    bool forcar = false,
    String? modulo,
    int? resourceSeqOverride,
    String? resourceIdOverride,
  }) {
    final inicio = DateTime(dia.year, dia.month, dia.day, 0, 0, 0);
    final fim = DateTime(dia.year, dia.month, dia.day, 23, 59, 59);
    return hidratarPeriodo(
      inicio: inicio,
      fim: fim,
      forcar: forcar,
      modulo: modulo,
      resourceSeqOverride: resourceSeqOverride,
      resourceIdOverride: resourceIdOverride,
    );
  }

  /// Hidrata automaticamente em segundo plano (padrão 15 dias) se não houver eventos locais
  /// do módulo no aparelho e houver cookies ativos do IFS10.
  Future<HidratacaoHistoricoResultado?> hidratarInicialSeVazio({
    required String modulo,
    int diasPadrao = 15,
  }) async {
    if (modulo != 'os_movel' && modulo != 'medidas_rds') return null;
    await _cofre.inicializarERestaurar();
    if (_cofre.listarHistorico(modulo: modulo).isNotEmpty) return null;
    if (!_ifs.temCookies) return null;
    return hidratarUltimosDias(diasPadrao, modulo: modulo);
  }
}
