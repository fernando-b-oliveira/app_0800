part of 'os_movel_service.dart';

extension OsMovelAberturaExt on OsMovelService {
  Future<int> abrirOsDeFalha({
    required int origemWoNo,
    required int origemTaskSeq,
    required String site,
    required String orgCode,
    required String mchCode,
    required String errDescr,
    required String errSymptom,
    required String priorityId,
    required String reportedBy,
    List<int> mediaItemIds = const [],
  }) async {
    final agoraIso = '${DateTime.now().toIso8601String().substring(0, 19)}Z';
    final sSite = site.isNotEmpty ? site : 'CGR';
    final sOrg = orgCode.isNotEmpty ? orgCode : 'OCGR';
    final descCurta = errDescr.length > 60 ? errDescr.substring(0, 60) : errDescr;
    final descLonga = '[OS Origem: $origemWoNo | Tarefa: $origemTaskSeq]\n\n$errDescr';

    final corpoMaintEng = <String, dynamic>{
      'Contract': sSite,
      'OrgCode': sOrg,
      'FaultRepFlag': 1,
      'ErrDescr': descCurta,
      'ErrDescrLo': descLonga,
      'ErrDiscoverCode': '02',
      'ErrSymptom': errSymptom,
      'PriorityId': priorityId,
      'ReportedBy': reportedBy,
      'RegDate': agoraIso,
      if (mchCode.trim().isNotEmpty) ...{
        'MchCode': mchCode.trim().toUpperCase(),
        'MchCodeContract': sSite,
      },
    };
    final corpoPrepare = <String, dynamic>{
      'Company': 'MSGAS',
      'Contract': sSite,
      'ConnectionType': 'Equipment',
      'FaultRepFlag': true,
      if (mchCode.trim().isNotEmpty) ...{
        'MchCode': mchCode.trim().toUpperCase(),
        'MchCodeContract': sSite,
      },
      'OrgCode': sOrg,
      'ErrDescr': descCurta,
      'ErrDescrLo': descLonga,
      'ErrDiscoverCode': '02',
      'ErrSymptom': errSymptom,
      'PriorityId': priorityId,
      'ReportedBy': reportedBy,
      'RegDate': agoraIso,
    };

    final erros = <String>[];
    Map<String, dynamic>? r;

    // 1. TechPortalTaskExecution.svc/NewWorkSet + CreateNewWork (100% liberado em MSG_TEC_AURENA)
    try {
      final tecMinimo = TecnicoMovel(
        site: sSite,
        orgCode: sOrg,
        company: 'MSGAS',
        employeeId: reportedBy,
        resourceId: reportedBy,
        resourceSeq: 0,
      );
      final respTp = await _criarOsViaTechPortal(
        tecnico: tecMinimo,
        site: sSite,
        orgCode: sOrg,
        diretriz: descCurta,
        workTypeId: 'CONP',
        mchCode: mchCode,
        errDescrLo: descLonga,
        priorityId: priorityId,
        modo0800: false,
        assignToMe: false,
      );
      if ((int.tryParse('${respTp['WoNo'] ?? 0}') ?? 0) > 0) {
        r = respTp;
      } else {
        erros.add('TechPortalTaskExecution.svc/NewWorkSet: IFS não retornou WoNo.');
      }
    } catch (e) {
      erros.add('TechPortalTaskExecution.svc/NewWorkSet: ${limparPrefixoException(e.toString())}');
    }

    if (r == null) {
      for (final (ep, payload) in [
        ('MaintEngApp.svc/ActiveSeparateSet', corpoMaintEng),
        ('PrepareWorkOrderHandling.svc/ActiveSeparateSet', corpoPrepare),
      ]) {
        try {
          r = await _req('POST', ep, corpo: payload);
          break;
        } catch (e) {
          erros.add('$ep: ${limparPrefixoException(e.toString())}');
        }
      }
    }
    if (r == null) {
      throw Exception(formatarErroCascataIfs(erros));
    }
    final novoWo = int.tryParse('${r['WoNo'] ?? 0}') ?? 0;
    if (novoWo == 0) throw Exception('OS de falha não retornou WoNo.');
    if (mediaItemIds.isNotEmpty) {
      try {
        final lib = await _reqCascata('POST', const [
          'MaintEngApp.svc/MediaLibrarySet',
          'MediaPanel.svc/MediaLibrarySet',
        ], corpo: {'LuName': 'ActiveSeparate', 'KeyRef': 'WO_NO=$novoWo^'});
        final libId = lib['LibraryId']?.toString();
        if (libId != null) {
          for (final id in mediaItemIds) {
            await _reqCascata('POST', const [
              'MaintEngApp.svc/MediaLibraryItemSet',
              'MediaPanel.svc/MediaLibraryItemSet',
            ], corpo: {'LibraryId': libId, 'ItemId': id}).catchError((_) => <String, dynamic>{});
          }
        }
      } on Object catch (e) { AppLogger.i.debug('OsMovelService', 'Fallback em operação opcional', erro: e); }
    }
    return novoWo;
  }

  /// Fluxo nativo de técnico (`MSG_TEC_AURENA`) via `TechPortalTaskExecution.svc/NewWorkSet`
  /// + action `NewWorkVirtual_CreateNewWork`.
  Future<Map<String, dynamic>> _criarOsViaTechPortal({
    required TecnicoMovel tecnico,
    required String site,
    required String orgCode,
    required String diretriz,
    required String workTypeId,
    required String mchCode,
    required String errDescrLo,
    required String priorityId,
    required bool modo0800,
    bool modoAcompEmergencial = false,
    required bool assignToMe,
  }) async {
    var groupSeq = tecnico.resourceGroupSeq;
    var parentId = tecnico.resourceParentId;
    if ((groupSeq <= 0 || parentId.trim().isEmpty) && tecnico.resourceSeq > 0) {
      final resolved = await _resolverGrupoRecurso(
        tecnico.resourceSeq,
        groupSeqInicial: groupSeq,
      );
      if (resolved.groupSeq > 0) groupSeq = resolved.groupSeq;
      if (resolved.parentId.isNotEmpty) parentId = resolved.parentId;
    }

    final baseDefaults = <String, dynamic>{};
    try {
      final def = await _req(
        'GET',
        'TechPortalTaskExecution.svc/NewWorkSet/IfsApp.TechPortalTaskExecution.NewWorkVirtual_Default()',
      );
      def.forEach((k, v) {
        if (v == null) return;
        if (k.startsWith('@odata') ||
            k == 'Objkey' ||
            k == 'Objgrants' ||
            k == 'luname' ||
            k == 'keyref') {
          return;
        }
        baseDefaults[k] = v;
      });
    } on Object catch (e) { AppLogger.i.debug('OsMovelService', 'Fallback em operação opcional', erro: e); }

    final agora = DateTime.now();
    final inicioIso = '${agora.toIso8601String().substring(0, 19)}Z';
    final fimIso = '${agora.add(const Duration(hours: 1)).toIso8601String().substring(0, 19)}Z';

    Future<Map<String, dynamic>> executar({
      required String option,
      required bool tentarAtribuir,
    }) async {
      final corpo = Map<String, dynamic>.from(baseDefaults);
      corpo.addAll(montarPayloadNovaOsTechPortal(
        site: site,
        orgCode: orgCode,
        diretriz: diretriz,
        workTypeId: workTypeId,
        mchCode: mchCode,
        errDescrLo: errDescrLo,
        priorityId: priorityId,
        modo0800: modo0800,
        modoAcompEmergencial: modoAcompEmergencial,
        assignToMe: tentarAtribuir,
        resourceId: tecnico.resourceId,
        resourceSeq: tecnico.resourceSeq,
        resourceGroupSeq: groupSeq,
        resourceParentId: parentId,
        newWorkOption: option,
        allocatedStartIso: inicioIso,
        allocatedFinishIso: fimIso,
        durationHours: 1,
      ));

      final criadoVirt = await _req('POST', 'TechPortalTaskExecution.svc/NewWorkSet', corpo: corpo);
      final objkey = (criadoVirt['Objkey'] ?? '').toString().trim();
      if (objkey.isEmpty) {
        throw Exception('TechPortalTaskExecution.svc/NewWorkSet não retornou Objkey.');
      }
      final etag = (criadoVirt['@odata.etag'] ?? '*').toString();
      final encKey = Uri.encodeComponent(objkey);
      return await _req(
        'POST',
        "TechPortalTaskExecution.svc/NewWorkSet(Objkey='$encKey')/IfsApp.TechPortalTaskExecution.NewWorkVirtual_CreateNewWork",
        corpo: const <String, dynamic>{},
        extraHeaders: {'If-Match': etag},
      );
    }

    try {
      return await executar(option: 'CreateWork', tentarAtribuir: assignToMe);
    } catch (eCreate) {
      if (eCreate is IfsError && eCreate.abortaCascata) rethrow;
      final errCreate = 'CreateWork: ${limparPrefixoException(eCreate.toString())}';
      try {
        return await executar(option: 'RequestWork', tentarAtribuir: false);
      } catch (eReq) {
        final errReq = 'RequestWork: ${limparPrefixoException(eReq.toString())}';
        throw Exception(formatarErroCascataIfs([errCreate, errReq]));
      }
    }
  }

  /// Cria tarefa em `JtTaskSet` usando o schema exato de `WorkTaskHandling` e fallback `MaintEngApp`.
  Future<Map<String, dynamic>> _criarTarefaComSchemaAdequado({
    required int woNo,
    required int orderNo,
    required String description,
    required String site,
    required String orgCode,
    required String reportedBy,
    String mchCode = '',
    String workTypeId = '',
  }) async {
    final payloadWt = montarPayloadNovaTarefaWorkTask(
      woNo: woNo,
      orderNo: orderNo,
      description: description,
      site: site,
      orgCode: orgCode,
      reportedBy: reportedBy,
      mchCode: mchCode,
      workTypeId: workTypeId,
    );
    final payloadMea = montarPayloadNovaTarefaMaintEngApp(
      woNo: woNo,
      orderNo: orderNo,
      description: description,
      site: site,
      orgCode: orgCode,
      reportedBy: reportedBy,
      mchCode: mchCode,
      workTypeId: workTypeId,
    );

    final erros = <String>[];
    for (final (ep, payload) in [
      ('WorkTaskHandling.svc/JtTaskSet', payloadWt),
      ('MaintEngApp.svc/JtTaskSet', payloadMea),
    ]) {
      try {
        return await _req('POST', ep, corpo: payload);
      } catch (e) {
        erros.add('$ep: ${limparPrefixoException(e.toString())}');
      }
    }
    throw Exception(formatarErroCascataIfs(erros));
  }

  /// Abre uma nova OS (0800 ou genérica), garante a(s) tarefa(s) de trabalho e
  /// transfere automaticamente para o dispositivo móvel do técnico logado.
  Future<Map<String, dynamic>> criarNovaOsComTarefas({
    required TecnicoMovel tecnico,
    required String diretriz,
    String workTypeId = '0800',
    String? orgCode,
    String? site,
    String mchCode = '',
    String errDescrLo = '',
    String priorityId = '',
    required List<String> tarefasDescricao,
    bool enviarParaMeuCelular = true,
    bool modo0800 = true,
    bool modoAcompEmergencial = false,
  }) async {
    final sSite = (site != null && site.trim().isNotEmpty)
        ? site.trim()
        : (tecnico.site.isNotEmpty ? tecnico.site : 'CGR');
    final sOrg = (orgCode != null && orgCode.trim().isNotEmpty)
        ? orgCode.trim()
        : (tecnico.orgCode.isNotEmpty ? tecnico.orgCode : 'OCGR');
    final reportedBy = tecnico.resourceId.isNotEmpty ? tecnico.resourceId : tecnico.employeeId;
    final agoraIso = '${DateTime.now().toIso8601String().substring(0, 19)}Z';

    final corpoMaintEng = montarPayloadNovaOsMaintEngApp(
      site: sSite,
      orgCode: sOrg,
      diretriz: diretriz,
      reportedBy: reportedBy,
      agoraIso: agoraIso,
      workTypeId: workTypeId,
      mchCode: mchCode,
      errDescrLo: errDescrLo,
      priorityId: priorityId,
      modo0800: modo0800,
      modoAcompEmergencial: modoAcompEmergencial,
    );
    final corpoPrepare = montarPayloadNovaOs(
      company: tecnico.company,
      site: sSite,
      orgCode: sOrg,
      diretriz: diretriz,
      reportedBy: reportedBy,
      agoraIso: agoraIso,
      workTypeId: workTypeId,
      mchCode: mchCode,
      errDescrLo: errDescrLo,
      priorityId: priorityId,
      modo0800: modo0800,
      modoAcompEmergencial: modoAcompEmergencial,
    );

    final errosOs = <String>[];
    Map<String, dynamic> rOs = const {};
    int woNo = 0;
    bool criouViaTechPortal = false;

    // 1. TechPortalTaskExecution.svc/NewWorkSet + CreateNewWork (fluxo oficial técnico MSG_TEC_AURENA)
    try {
      final resp = await _criarOsViaTechPortal(
        tecnico: tecnico,
        site: sSite,
        orgCode: sOrg,
        diretriz: diretriz,
        workTypeId: workTypeId,
        mchCode: mchCode,
        errDescrLo: errDescrLo,
        priorityId: priorityId,
        modo0800: modo0800,
        modoAcompEmergencial: modoAcompEmergencial,
        assignToMe: enviarParaMeuCelular,
      );
      final id = int.tryParse('${resp['WoNo'] ?? 0}') ?? 0;
      if (id > 0) {
        rOs = resp;
        woNo = id;
        criouViaTechPortal = true;
      } else {
        errosOs.add('TechPortalTaskExecution.svc/NewWorkSet: IFS não retornou WoNo.');
      }
    } catch (e) {
      if (e is IfsError && e.abortaCascata) rethrow;
      errosOs.add('TechPortalTaskExecution.svc/NewWorkSet: ${limparPrefixoException(e.toString())}');
    }

    // 2. Fallback técnico: MaintEngApp.svc/ActiveSeparateSet (schema limpo)
    if (woNo == 0) {
      try {
        final resp = await _req('POST', 'MaintEngApp.svc/ActiveSeparateSet', corpo: corpoMaintEng);
        final id = int.tryParse('${resp['WoNo'] ?? 0}') ?? 0;
        if (id > 0) {
          rOs = resp;
          woNo = id;
        } else {
          errosOs.add('MaintEngApp.svc/ActiveSeparateSet: IFS não retornou WoNo.');
        }
      } catch (e) {
        if (e is IfsError && e.abortaCascata) rethrow;
        errosOs.add('MaintEngApp.svc/ActiveSeparateSet: ${limparPrefixoException(e.toString())}');
      }
    }

    // 3. Fallback legado supervisor (PrepareWorkOrderHandling.svc, requer MSG_FULL)
    if (woNo == 0) {
      try {
        final resp = await _req('POST', 'PrepareWorkOrderHandling.svc/ActiveSeparateSet', corpo: corpoPrepare);
        final id = int.tryParse('${resp['WoNo'] ?? 0}') ?? 0;
        if (id > 0) {
          rOs = resp;
          woNo = id;
        } else {
          errosOs.add('PrepareWorkOrderHandling.svc/ActiveSeparateSet: IFS não retornou WoNo.');
        }
      } catch (e) {
        errosOs.add('PrepareWorkOrderHandling.svc/ActiveSeparateSet: ${limparPrefixoException(e.toString())}');
      }
    }

    if (woNo == 0) {
      throw Exception(formatarErroCascataIfs(errosOs));
    }

    if (criouViaTechPortal) {
      final diretrizFormatada = formatarDiretrizNovaOs(
        diretriz,
        modo0800: modo0800,
        modoAcompEmergencial: modoAcompEmergencial,
      );
      if (diretrizFormatada.isNotEmpty) {
        try {
          await _patchActiveSeparateNoIfs(woNo, {
            'ErrDescr': diretrizFormatada,
            if (errDescrLo.trim().isNotEmpty) 'ErrDescrLo': errDescrLo.trim(),
          });
        } on Object catch (e) { AppLogger.i.debug('OsMovelService', 'Fallback em operação opcional', erro: e); }
      }
    }

    final taskSeqInicial = int.tryParse('${rOs['TaskSeq'] ?? 0}') ?? 0;
    final execSeqInicial = int.tryParse('${rOs['ExecutionInstanceSeq'] ?? 0}') ?? 0;

    final listaDescs = tarefasDescricao.where((e) => e.trim().isNotEmpty).toList();
    if (listaDescs.isEmpty) {
      final fallbackDir = corpoMaintEng['ErrDescr']?.toString() ??
          formatarDiretrizNovaOs(
            diretriz,
            modo0800: modo0800,
            modoAcompEmergencial: modoAcompEmergencial,
          );
      listaDescs.add(fallbackDir);
    }

    // Verifica se o IFS/TechPortal já criou uma tarefa automática ao abrir a OS para evitar duplicidade
    final existentes = await listarTarefasDaOS(woNo).catchError((_) => <TarefaMovel>[]);
    final taskSeqs = <int>[];

    for (var i = 0; i < listaDescs.length; i++) {
      final desc = listaDescs[i].trim();
      final orderNo = (i + 1) * 10;
      if (i == 0 && (existentes.isNotEmpty || taskSeqInicial > 0)) {
        final primeira = existentes.isNotEmpty ? existentes.first : null;
        final seq0 = primeira != null ? primeira.taskSeq : taskSeqInicial;
        final descAtual0 = primeira != null
            ? primeira.description.trim()
            : formatarDiretrizNovaOs(
                diretriz,
                modo0800: modo0800,
                modoAcompEmergencial: modoAcompEmergencial,
              );
        if (seq0 > 0) {
          taskSeqs.add(seq0);
          if (descAtual0 != desc) {
            try {
              await _reqCascata(
                'PATCH',
                [
                  'WorkTaskHandling.svc/JtTaskSet(TaskSeq=$seq0)',
                  'MaintEngApp.svc/JtTaskSet(TaskSeq=$seq0)',
                ],
                corpo: {
                  'Description': desc,
                  'OrganizationId': sOrg,
                  'OrganizationSite': sSite,
                },
                extraHeaders: {'If-Match': '*'},
              );
            } on Object catch (e) { AppLogger.i.debug('OsMovelService', 'Fallback em operação opcional', erro: e); }
          }
          continue;
        }
      }

      final rt = await _criarTarefaComSchemaAdequado(
        woNo: woNo,
        orderNo: orderNo,
        description: desc,
        site: sSite,
        orgCode: sOrg,
        reportedBy: reportedBy,
        mchCode: mchCode,
        workTypeId: workTypeId,
      );
      final ts = int.tryParse('${rt['TaskSeq'] ?? 0}') ?? 0;
      if (ts > 0) taskSeqs.add(ts);
    }

    if (taskSeqs.isEmpty) {
      final apos = await listarTarefasDaOS(woNo).catchError((_) => <TarefaMovel>[]);
      taskSeqs.addAll(apos.map((e) => e.taskSeq).where((id) => id > 0));
      if (taskSeqs.isEmpty && taskSeqInicial > 0) {
        taskSeqs.add(taskSeqInicial);
      }
    }

    bool atribuidaCelular = false;
    String aviso = '';
    if (enviarParaMeuCelular && taskSeqs.isNotEmpty && tecnico.resourceSeq > 0) {
      // Libera OS e tarefas para permitir TransferToMobile
      final liberouOs = await _invocarListaComEtag(
        'ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=$woNo)',
        'IfsApp.ReportInWorkOrderHandling',
        const ['ActiveSeparate_Release', 'ActiveSeparate_Prepare'],
      );
      if (!liberouOs) {
        await _invocarListaComEtag(
          'MaintEngApp.svc/ActiveSeparateSet(WoNo=$woNo)',
          'IfsApp.MaintEngApp',
          const ['ActiveSeparate_Release', 'ActiveSeparate_Prepare'],
        );
      }

      for (final ts in taskSeqs) {
        final liberouTar = await _invocarListaComEtag(
          'WorkTaskHandling.svc/JtTaskSet(TaskSeq=$ts)',
          'IfsApp.WorkTaskHandling',
          const ['JtTask_Release', 'JtTask_Prepare'],
        );
        if (!liberouTar) {
          await _invocarListaComEtag(
            'MaintEngApp.svc/JtTaskSet(TaskSeq=$ts)',
            'IfsApp.MaintEngApp',
            const ['JtTask_Release', 'JtTask_Prepare'],
          );
        }

        if (ts == taskSeqInicial && execSeqInicial > 0) {
          try {
            await _reqCascata('POST', const [
              'WorkTaskHandling.svc/TransferToMobile',
              'WorkTaskExecutionHandling.svc/TransferToMobile',
            ], corpo: {
              'TaskSeq': ts,
              'ExecutionInstanceSeq': execSeqInicial,
            });
            atribuidaCelular = true;
            continue;
          } on Object catch (e) { AppLogger.i.debug('OsMovelService', 'Fallback em operação opcional', erro: e); }
        }

        try {
          await _reqCascata('POST', const [
            'WorkTaskHandling.svc/TransferToMobileWithTaskSeq',
            'WorkTaskExecutionHandling.svc/TransferToMobileWithTaskSeq',
          ], corpo: {
            'TaskSeq': ts,
            'ResourceSeq': tecnico.resourceSeq,
            'Sign': tecnico.resourceId,
            'Site': sSite,
            'PoolFlag': false,
            'PoolKeepFlag': false,
          });
          atribuidaCelular = true;
          continue;
        } on Object catch (e) { AppLogger.i.debug('OsMovelService', 'Fallback em operação opcional', erro: e); }

        try {
          int execSeq = (ts == taskSeqInicial && execSeqInicial > 0) ? execSeqInicial : 0;
          if (execSeq == 0) {
            final rInst = await _reqCascata('POST', const [
              'MaintEngApp.svc/JtExecutionInstanceSet',
              'WorkTaskHandling.svc/JtExecutionInstanceSet',
            ], corpo: {
              'TaskSeq': ts,
              'ResourceSeq': tecnico.resourceSeq,
              'AllocatedHours': 1,
              'FixedResource': true,
            });
            execSeq = int.tryParse('${rInst['ExecutionInstanceSeq'] ?? 1}') ?? 1;
          }
          await _reqCascata('POST', const [
            'WorkTaskHandling.svc/TransferToMobile',
            'WorkTaskExecutionHandling.svc/TransferToMobile',
          ], corpo: {
            'TaskSeq': ts,
            'ExecutionInstanceSeq': execSeq,
          });
          atribuidaCelular = true;
        } catch (e) {
          aviso = 'OS criada, mas envio ao celular falhou: ${limparPrefixoException(e.toString())}';
        }
      }
    }

    return {
      'ok': true,
      'woNo': woNo,
      'taskSeqs': taskSeqs,
      'executionInstanceSeq': execSeqInicial,
      'atribuidaCelular': atribuidaCelular,
      if (aviso.isNotEmpty) 'aviso': aviso,
    };
  }
}
