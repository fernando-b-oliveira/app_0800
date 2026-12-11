part of 'placas_service.dart';

extension PlacasOsExt on PlacasService {
  Future<List<Map<String, dynamic>>> buscarOsDaPlaca(String tag) async {
    final filtro = "MchCode eq '${tag.replaceAll("'", "''")}'";
    final encFiltro = Uri.encodeComponent(filtro);
    const selWo = 'WoNo,RegDate,ErrDescr,WoStatusId,WorkTypeId,ReportedBy,MchCode';
    final r = await _ifs.httpIfs(
      'GET',
      'WorkOrderHandling.svc/WorkOrderSet?\$filter=$encFiltro&\$orderby=RegDate desc&\$select=$selWo&\$top=50',
    );
    if (r['ok'] == true) {
      final v = (r['json']?['value'] as List?) ?? [];
      return v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }

    final rMaint = await _ifs.httpIfs(
      'GET',
      'MaintEngApp.svc/ActiveSeparateSet?\$filter=$encFiltro&\$orderby=RegDate desc&\$select=WoNo,RegDate,ErrDescr,Objstate,WorkTypeId,ReportedBy,MchCode&\$top=50',
    );
    if (rMaint['ok'] != true) return [];
    final vMaint = (rMaint['json']?['value'] as List?) ?? [];
    return vMaint.whereType<Map>().map((e) {
      final m = Map<String, dynamic>.from(e);
      m['WoStatusId'] ??= m['Objstate'];
      return m;
    }).toList();
  }

  Future<Map<String, dynamic>> abrirOsPlaca({
    required String tag,
    String site = 'CGR',
    required String servico,
    required String obs,
    CoordenadaLida? coord,
    String? fotoBase64,
    String? fotoLocalPath,
    void Function(String id, String estado, String texto)? aoEtapa,
    bool Function()? isCancelado,
  }) async {
    bool cancelado() => isCancelado?.call() == true;
    final errDescr = '$servico - $tag';
    final partesObs = <String>[
      if (obs.trim().isNotEmpty) obs.trim(),
      if (coord != null) 'Local: ${coord.formatar()}',
      'App Placas',
    ];
    final obsCompleta = partesObs.join(' | ');

    aoEtapa?.call('os1', 'rodando', 'Criando OS ($servico) vinculada a $tag...');

    int? woNo;
    String ultimoErro = 'Falha ao criar OS';

    var reportedBy = _ifs.usuarioSessao.trim().toUpperCase();
    if (reportedBy.isEmpty || reportedBy == 'DISPOSITIVO LOCAL') {
      try {
        final rDef = await _ifs.httpIfs('GET', 'TechPortalTaskExecution.svc/GetUserDefaults()');
        if (rDef['ok'] == true && rDef['json'] is Map) {
          final jd = rDef['json'] as Map;
          final cand = (jd['ResourceId'] ?? jd['EmployeeId'] ?? '').toString().trim().toUpperCase();
          if (cand.isNotEmpty) reportedBy = cand;
        }
      } on Object catch (e) {
        AppLogger.i.debug('PlacasService', 'GetUserDefaults opcional em abrirOsPlaca', erro: e);
      }
    }
    if (reportedBy.isEmpty || reportedBy == 'DISPOSITIVO LOCAL') {
      final cofreUser = CofreDispositivoService().obterUsuarioSessaoAtual().trim().toUpperCase();
      if (cofreUser.isNotEmpty && cofreUser != 'DISPOSITIVO LOCAL') {
        reportedBy = cofreUser;
      }
    }
    if (reportedBy.isEmpty || reportedBy == 'DISPOSITIVO LOCAL') {
      reportedBy = 'MWO';
    }

    // 1. Fluxo oficial técnico MSG_TEC_AURENA: TechPortalTaskExecution.svc/NewWorkSet
    try {
      const chavesInvalidasVirtual = {
        'Objkey',
        'Objgrants',
        'luname',
        'keyref',
        'Contract',
        'OrganizationSite',
        'OrganizationId',
        'MchCode',
        'MchCodeContract',
        'ErrDescr',
        'ErrDescrLo',
      };
      final baseDefaults = <String, dynamic>{};
      final def = await _ifs.httpIfs(
        'GET',
        'TechPortalTaskExecution.svc/NewWorkSet/IfsApp.TechPortalTaskExecution.NewWorkVirtual_Default()',
      );
      if (def['ok'] == true && def['json'] is Map) {
        (def['json'] as Map).forEach((k, v) {
          final ks = k.toString();
          if (v == null || ks.startsWith('@odata') || chavesInvalidasVirtual.contains(ks)) {
            return;
          }
          baseDefaults[ks] = v;
        });
      }

      for (final option in const ['RequestWork', 'CreateWork']) {
        final corpoVirt = <String, dynamic>{
          ...baseDefaults,
          ...montarPayloadNovaOsTechPortal(
            site: site,
            orgCode: 'NAV',
            diretriz: errDescr,
            workTypeId: '',
            mchCode: tag,
            errDescrLo: obsCompleta,
            modo0800: false,
            assignToMe: false,
            newWorkOption: option,
          ),
        };
        final rVirt = await _ifs.httpIfs('POST', 'TechPortalTaskExecution.svc/NewWorkSet', corpo: corpoVirt);
        final objkey = (rVirt['json']?['Objkey'] ?? '').toString().trim();
        if (rVirt['ok'] == true && objkey.isNotEmpty) {
          final etagVirt = (rVirt['json']?['@odata.etag'] ?? '*').toString();
          final rCreate = await _ifs.httpIfs(
            'POST',
            "TechPortalTaskExecution.svc/NewWorkSet(Objkey='${Uri.encodeComponent(objkey)}')/IfsApp.TechPortalTaskExecution.NewWorkVirtual_CreateNewWork",
            corpo: const <String, dynamic>{},
            extraHeaders: {'If-Match': etagVirt},
          );
          final criado = int.tryParse('${rCreate['json']?['WoNo'] ?? 0}') ?? 0;
          if (rCreate['ok'] == true && criado > 0) {
            woNo = criado;
            break;
          }
          if (rCreate['erro'] != null && rCreate['erro'].toString().isNotEmpty) {
            ultimoErro = rCreate['erro'].toString();
          }
        } else if (rVirt['erro'] != null && rVirt['erro'].toString().isNotEmpty) {
          ultimoErro = rVirt['erro'].toString();
        }
      }
    } catch (e) {
      AppLogger.i.warn('PlacasService', 'TechPortal NewWorkSet falhou ao abrir OS em placa', erro: e);
    }

    // 2. Fallback técnico: MaintEngApp.svc/ActiveSeparateSet (sem Company/ConnectionType)
    if (woNo == null) {
      final corpoMaint = montarPayloadNovaOsMaintEngApp(
        site: site,
        orgCode: 'NAV',
        diretriz: errDescr,
        reportedBy: reportedBy,
        agoraIso: '${DateTime.now().toIso8601String().split('.').first}Z',
        workTypeId: '',
        mchCode: tag,
        errDescrLo: obsCompleta,
        modo0800: false,
      );
      final rMaint = await _ifs.httpIfs('POST', 'MaintEngApp.svc/ActiveSeparateSet', corpo: corpoMaint);
      final criado = int.tryParse('${rMaint['json']?['WoNo'] ?? 0}') ?? 0;
      if (rMaint['ok'] == true && criado > 0) {
        woNo = criado;
      } else if (rMaint['erro'] != null && rMaint['erro'].toString().isNotEmpty) {
        ultimoErro = rMaint['erro'].toString();
      }
    }

    // 3. Fallback supervisor MSG_FULL: FaultReportHandling.svc/ActiveSeparateSet
    if (woNo == null) {
      final corpoFull = {
        'Contract': site,
        'MchCode': tag,
        'MchCodeContract': site,
        'Company': 'MSGAS',
        'FaultRepFlag': 1,
        'ConnectionType': 'Equipment',
        'OrgCode': 'NAV',
        'RegDate': '${DateTime.now().toIso8601String().split('.').first}Z',
        'ErrDescr': errDescr,
      };
      final rFull = await _ifs.httpIfs('POST', 'FaultReportHandling.svc/ActiveSeparateSet', corpo: corpoFull);
      final criado = int.tryParse('${rFull['json']?['WoNo'] ?? 0}') ?? 0;
      if (rFull['ok'] == true && criado > 0) {
        woNo = criado;
      } else if (rFull['erro'] != null && rFull['erro'].toString().isNotEmpty) {
        ultimoErro = rFull['erro'].toString();
      }
    }

    if (woNo == null) {
      aoEtapa?.call('os1', 'erro', 'Falha ao criar OS: $ultimoErro');
      return {'ok': false, 'erro': ultimoErro};
    }
    aoEtapa?.call('os1', 'ok', 'OS Nº $woNo criada no IFS');

    if (cancelado()) {
      return {'ok': false, 'cancelado': true, 'woNo': woNo, 'obsGravada': false, 'fotoAnexada': false};
    }

    aoEtapa?.call('os2', 'rodando', 'Gravando observações na OS #$woNo...');
    bool obsOk = false;
    // 1. ReportInWorkOrderHandling (GET SEM $select por SEC-08!)
    final gRep = await _ifs.httpIfs('GET', 'ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=$woNo)');
    if (gRep['ok'] == true) {
      final etagRep = gRep['json']?['@odata.etag']?.toString() ?? '*';
      final pRep = await _ifs.httpIfs(
        'PATCH',
        'ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=$woNo)',
        corpo: {'ErrDescrLo': obsCompleta},
        extraHeaders: {'If-Match': etagRep},
      );
      obsOk = pRep['ok'] == true;
    }
    // 2. MaintEngApp
    if (!obsOk) {
      final gMaint = await _ifs.httpIfs('GET', 'MaintEngApp.svc/ActiveSeparateSet(WoNo=$woNo)?\$select=WoNo');
      final etagMaint = gMaint['json']?['@odata.etag']?.toString() ?? '*';
      final pMaint = await _ifs.httpIfs(
        'PATCH',
        'MaintEngApp.svc/ActiveSeparateSet(WoNo=$woNo)',
        corpo: {'ErrDescrLo': obsCompleta},
        extraHeaders: {'If-Match': etagMaint},
      );
      obsOk = pMaint['ok'] == true;
    }
    // 3. FaultReportHandling (MSG_FULL)
    if (!obsOk) {
      final pFault = await _ifs.httpIfs(
        'PATCH',
        'FaultReportHandling.svc/ActiveSeparateSet(WoNo=$woNo)',
        corpo: {'ErrDescrLo': obsCompleta},
        extraHeaders: {'If-Match': '*'},
      );
      obsOk = pFault['ok'] == true;
    }
    aoEtapa?.call(
      'os2',
      obsOk ? 'ok' : 'aviso',
      obsOk ? 'Observações gravadas na OS #$woNo' : 'Aviso ao gravar observação longa',
    );

    if (cancelado()) {
      return {'ok': false, 'cancelado': true, 'woNo': woNo, 'obsGravada': obsOk, 'fotoAnexada': false};
    }

    bool fotoOk = false;
    final fotoResolvidaB64 = await _resolverFotoParaBase64(
      fotoBase64: fotoBase64,
      fotoLocalPath: fotoLocalPath,
    );
    if (fotoResolvidaB64 != null && fotoResolvidaB64.isNotEmpty) {
      aoEtapa?.call('os3', 'rodando', 'Enviando e anexando foto na OS #$woNo...');
      fotoOk = await anexarFotoIfs(
        luName: 'WorkOrder',
        keyRef: 'WO_NO=$woNo^',
        dataUrlOuBase64: fotoResolvidaB64,
        nomeArquivo: 'OS_$woNo.jpg',
      );
      aoEtapa?.call(
        'os3',
        fotoOk ? 'ok' : 'erro',
        fotoOk ? 'Foto anexada com sucesso à OS #$woNo' : 'Falha ao anexar foto na OS',
      );
    } else {
      aoEtapa?.call('os3', 'aviso', 'Sem foto selecionada');
    }

    return {'ok': true, 'woNo': woNo, 'obsGravada': obsOk, 'fotoAnexada': fotoOk};
  }

}
