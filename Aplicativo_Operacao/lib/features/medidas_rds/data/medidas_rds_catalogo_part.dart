part of 'medidas_rds_service.dart';

/// Extensão de catálogo vivo e consulta de estações/parâmetros no IFS10.
extension MedidasRdsCatalogoExt on MedidasRdsService {
  /// Cache por sessão das descrições/unidades oficiais de ParameterCode no IFS10.
  Future<Map<String, ({String desc, String unit})>> _obterMapaParametrosIfs() async {
    if (_cacheMapaParametrosIfs != null && _cacheMapaParametrosIfs!.isNotEmpty) {
      return _cacheMapaParametrosIfs!;
    }
    final mapa = <String, ({String desc, String unit})>{};
    for (final ep in const [
      // BUG-027: `UnitCode` não existe em MeasurementParameter (HTTP 500) — sem $select.
      'MeasurementParametersHandling.svc/MeasurementParameterSet?\$top=500',
      'MaintEngApp.svc/MeasurementParameterSet?\$top=500',
      'MeasurementsHandling.svc/Reference_MeasurementParameter?\$top=500',
    ]) {
      try {
        final r = await _ifs.httpIfs('GET', ep);
        if (r['ok'] == true && r['json'] is Map) {
          final vals = (r['json']['value'] as List?) ?? const [];
          for (final raw in vals) {
            if (raw is! Map) continue;
            final pc = (raw['ParameterCode'] ?? '').toString().trim().toUpperCase();
            if (pc.isEmpty) continue;
            final desc = (raw['Description'] ?? raw['ParameterDescription'] ?? '').toString().trim();
            final un = (raw['UnitCode'] ?? raw['UnitOfMeasure'] ?? raw['Unit'] ?? '').toString().trim();
            mapa[pc] = (desc: desc, unit: un);
          }
          if (mapa.isNotEmpty) break;
        }
      } catch (e) {
        AppLogger.i.warn('MedidasRdsService', 'Falha ao consultar mapa de parâmetros em $ep', erro: e);
      }
    }
    if (mapa.isNotEmpty) {
      _cacheMapaParametrosIfs = mapa;
    }
    return mapa;
  }

  /// Busca parâmetros vivos da estação no IFS10 priorizando projeções de MSG_TEC_AURENA.
  Future<List<Map<String, dynamic>>> consultarParametrosEstacaoIfs({
    required String site,
    required String tag,
  }) async {
    final siteEsc = _escaparOData(site.trim().toUpperCase());
    final tagEsc = _escaparOData(tag.trim().toUpperCase());
    final flt = "Contract eq '$siteEsc' and MchCode eq '$tagEsc'";
    final q = Uri.encodeComponent(flt);
    final candidatos = [
      'MaintEngApp.svc/EquipmentObjectParamSet?\$filter=$q&\$top=100',
      'MeasurementsForObjectHandling.svc/EquipmentObjectParamSet?\$filter=$q&\$top=100',
      'TechPortalMeasurementHandling.svc/Reference_EquipmentObjectParam?\$filter=$q&\$top=100',
      'MeasurementsHandling.svc/EquipmentObjectParamSet?\$filter=$q&\$top=100',
      'FunctionalObjectHandling.svc/EquipmentObjectParamSet?\$filter=$q&\$top=100',
      'EquipmentObjectNavigatorHandling.svc/EquipmentObjectParamSet?\$filter=$q&\$top=100',
    ];
    for (final ep in candidatos) {
      final r = await _ifs.httpIfs('GET', ep);
      if (r['ok'] == true && r['json'] is Map) {
        final vals = ((r['json']['value'] as List?) ?? [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .where((m) => m['BlockedForUse'] != true && m['BlockedForUseDb'] != true)
            .toList();
        if (vals.isNotEmpty) {
          for (final v in vals) {
            v['_projOrigem'] = ep.split('/').first;
          }
          return vals;
        }
      }
    }

    // Fallback via histórico de medições da estação (TechPortal 179 ms primeiro -> MaintEngApp)
    for (final epHist in [
      'TechPortalMeasurementHandling.svc/MeasurementHistorySet?\$filter=$q&\$orderby=RegistrationDate desc&\$top=60',
      'MaintEngApp.svc/EquipmentObjectMeasSet?\$filter=$q&\$orderby=RegDate desc&\$top=60',
      'MeasurementsHandling.svc/EquipmentObjectMeasSet?\$filter=$q&\$orderby=RegDate desc&\$top=60',
    ]) {
      final r = await _ifs.httpIfs('GET', epHist);
      if (r['ok'] == true && r['json'] is Map) {
        final svc = epHist.split('/').first;
        final hist = ((r['json']['value'] as List?) ?? []).whereType<Map>();
        final porCodigo = <String, Map<String, dynamic>>{};
        for (final h in hist) {
          final pc = (h['ParameterCode'] ?? '').toString().trim().toUpperCase();
          if (pc.isNotEmpty && !porCodigo.containsKey(pc)) {
            porCodigo[pc] = {
              'Contract': site.trim().toUpperCase(),
              'MchCode': tag.trim().toUpperCase(),
              'TestPointId': h['TestPointId'] ?? 'RDS_PRES',
              'TestPntSeq': h['TestPntSeq'],
              'ParameterCode': pc,
              '_projOrigem': svc,
            };
          }
        }
        if (porCodigo.isNotEmpty) return porCodigo.values.toList();
      }
    }
    return const [];
  }

  /// Pagina todas as estações/objetos com parâmetros de medição cadastrados no IFS10 e salva no cofre.
  Future<({List<EstacaoPrimordial> estacoes, int totalParametros, String origem, String? erro})>
      sincronizarTodasEstacoesIfs({String? siteFiltro}) async {
    final mapaMeta = await _obterMapaParametrosIfs();

    final fltSite = (siteFiltro != null && siteFiltro.trim().isNotEmpty)
        ? "Contract eq '${_escaparOData(siteFiltro.trim().toUpperCase())}'"
        : null;
    final filtroQuery = fltSite != null ? '&\$filter=${Uri.encodeComponent(fltSite)}' : '';

    const candidatos = [
      (svc: 'MaintEngApp.svc', set: 'EquipmentObjectParamSet'),
      (svc: 'MeasurementsForObjectHandling.svc', set: 'EquipmentObjectParamSet'),
      (svc: 'TechPortalMeasurementHandling.svc', set: 'Reference_EquipmentObjectParam'),
      (svc: 'MeasurementsHandling.svc', set: 'Reference_EquipmentObjectParam'),
      (svc: 'FunctionalObjectHandling.svc', set: 'EquipmentObjectParamSet'),
      (svc: 'EquipmentObjectNavigatorHandling.svc', set: 'EquipmentObjectParamSet'),
    ];

    List<Map<String, dynamic>> linhasBrutas = [];
    String origemVencedora = '';
    String? ultimoErro;

    for (final c in candidatos) {
      final coletados = <Map<String, dynamic>>[];
      var epAtual = '${c.svc}/${c.set}?\$top=1000$filtroQuery';
      var paginas = 0;
      var okAlgum = false;

      while (epAtual.isNotEmpty && paginas < 12) {
        paginas++;
        final r = await _ifs.httpIfs('GET', epAtual);
        if (r['ok'] == true && r['json'] is Map) {
          okAlgum = true;
          final j = r['json'] as Map;
          final vals = ((j['value'] as List?) ?? const [])
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .where((m) => m['BlockedForUse'] != true && m['BlockedForUseDb'] != true)
              .toList();
          coletados.addAll(vals);

          final nextRaw = (j['@odata.nextLink'] ?? '').toString().trim();
          if (nextRaw.isNotEmpty && vals.isNotEmpty) {
            epAtual = _extrairEndpointRelativo(nextRaw, c.svc);
          } else {
            epAtual = '';
          }
        } else {
          final err = (r['erro'] ?? '').toString();
          if (err.isNotEmpty) ultimoErro = err;
          epAtual = '';
        }
      }

      if (okAlgum && coletados.isNotEmpty) {
        linhasBrutas = coletados;
        origemVencedora = '${c.svc}/${c.set}';
        break;
      }
    }

    if (linhasBrutas.isEmpty) {
      return (
        estacoes: const <EstacaoPrimordial>[],
        totalParametros: 0,
        origem: origemVencedora,
        erro: ultimoErro ?? 'Nenhum objeto com parâmetros retornado pelo IFS10.',
      );
    }

    // Verifica se precisa consultar MchName em EquipmentFunctionalSet / EquipmentObjectListSet
    var precisaNomes = true;
    for (final m in linhasBrutas.take(10)) {
      if ((m['MchName'] ?? m['ObjectDescription'] ?? m['MchCodeDescription'] ?? '')
          .toString()
          .trim()
          .isNotEmpty) {
        precisaNomes = false;
        break;
      }
    }

    final nomesObjetos = <String, String>{};
    if (precisaNomes) {
      const fontesObj = [
        (svc: 'FunctionalObjectHandling.svc', set: 'EquipmentFunctionalSet'),
        (svc: 'EquipmentObjectNavigatorHandling.svc', set: 'EquipmentObjectListSet'),
      ];
      for (final fObj in fontesObj) {
        var epObj = '${fObj.svc}/${fObj.set}?\$select=Contract,MchCode,MchName&\$top=1000$filtroQuery';
        var pgObj = 0;
        while (epObj.isNotEmpty && pgObj < 5) {
          pgObj++;
          final rObj = await _ifs.httpIfs('GET', epObj);
          if (rObj['ok'] == true && rObj['json'] is Map) {
            final j = rObj['json'] as Map;
            final vals = (j['value'] as List?) ?? const [];
            for (final raw in vals) {
              if (raw is! Map) continue;
              final site = (raw['Contract'] ?? 'CGR').toString().trim().toUpperCase();
              final tag = (raw['MchCode'] ?? '').toString().trim().toUpperCase();
              final nome = (raw['MchName'] ?? '').toString().trim();
              if (tag.isNotEmpty && nome.isNotEmpty) {
                nomesObjetos['$site::$tag'] = nome;
              }
            }
            final nextRaw = (j['@odata.nextLink'] ?? '').toString().trim();
            epObj = (nextRaw.isNotEmpty && vals.isNotEmpty)
                ? _extrairEndpointRelativo(nextRaw, fObj.svc)
                : '';
          } else {
            epObj = '';
          }
        }
        if (nomesObjetos.isNotEmpty) break;
      }
    }

    // Agrupa linhas por (Contract, MchCode)
    final grupos = <String, ({String site, String tag, String nomeObj, Map<String, ParametroRds> params})>{};

    for (final raw in linhasBrutas) {
      final site = (raw['Contract'] ?? 'CGR').toString().trim().toUpperCase();
      final tag = (raw['MchCode'] ?? '').toString().trim().toUpperCase();
      final cod = (raw['ParameterCode'] ?? '').toString().trim().toUpperCase();
      if (tag.isEmpty || cod.isEmpty) continue;

      final k = '$site::$tag';
      final nomeInline =
          (raw['MchName'] ?? raw['ObjectDescription'] ?? raw['MchCodeDescription'] ?? '').toString().trim();
      final nomeBuscado = nomeInline.isNotEmpty ? nomeInline : (nomesObjetos[k] ?? '');

      final tp = (raw['TestPointId'] ?? 'RDS_PRES').toString().trim();
      final seq = raw['TestPntSeq'] == null ? null : int.tryParse('${raw['TestPntSeq']}');
      final meta = mapaMeta[cod];
      final nomeParamIfs =
          (raw['ParameterDescription'] ?? raw['Description'] ?? meta?.desc ?? '').toString().trim();
      final unParamIfs =
          (raw['UnitCode'] ?? raw['UnitOfMeasure'] ?? raw['Unit'] ?? meta?.unit ?? '').toString().trim();
      final ultLeitRaw = raw['LatestRecordValue'] ?? raw['RecordedValue'];
      final ultLeit = ultLeitRaw != null && '$ultLeitRaw'.trim().isNotEmpty ? '$ultLeitRaw'.trim() : null;
      final ultDtRaw = raw['LastRegistrationDate'] ?? raw['RegDate'] ?? raw['RegistrationDate'];
      final ultDt = ultDtRaw != null && '$ultDtRaw'.trim().isNotEmpty ? '$ultDtRaw'.trim() : null;
      final meterRaw = (raw['MeterId'] ?? '').toString().trim();
      final reqMeterStr = (raw['MeterIdRequired'] ?? '').toString().trim().toLowerCase();
      final reqMeter = raw['MeterIdRequired'] == true || reqMeterStr == 'mandatory' || reqMeterStr == 'true';
      final pTypeRaw = (raw['MeasurementParamType'] ?? raw['MeasurementParamTypeDb'] ?? raw['ParameterType'] ?? '').toString().trim();

      final paramObj = inferirParametroRds(
        codigo: cod,
        nomeIfs: nomeParamIfs,
        unidadeIfs: unParamIfs,
        testPointId: tp,
        testPntSeq: seq,
        ultimaLeitura: ultLeit,
        ultimaData: ultDt,
        meterId: meterRaw.isNotEmpty ? meterRaw : null,
        meterIdRequired: reqMeter,
        parameterType: pTypeRaw.isNotEmpty ? pTypeRaw : null,
      );
      final chaveParam = paramObj.chaveParametro;

      final atual = grupos[k];
      if (atual == null) {
        grupos[k] = (
          site: site,
          tag: tag,
          nomeObj: nomeBuscado,
          params: {chaveParam: paramObj},
        );
      } else {
        final prevP = atual.params[chaveParam];
        if (prevP == null ||
            (prevP.testPntSeq == null && paramObj.testPntSeq != null) ||
            (prevP.ultimaLeitura == null && paramObj.ultimaLeitura != null)) {
          atual.params[chaveParam] = paramObj;
        }
        if (atual.nomeObj.isEmpty && nomeBuscado.isNotEmpty) {
          grupos[k] = (site: atual.site, tag: atual.tag, nomeObj: nomeBuscado, params: atual.params);
        }
      }
    }

    final estacoesGeradas = <EstacaoPrimordial>[];
    var totalParams = 0;

    grupos.forEach((chave, g) {
      final baseExistente = estacaoPrimordialPorId(g.tag);
      final paramsList = g.params.values.toList();
      totalParams += paramsList.length;

      final ehSpc = paramsList.any(
        (p) =>
            p.testPointPadrao.toUpperCase() == 'PONTO DE TESTE' ||
            p.codigo == 'PTMAX' ||
            p.codigo == 'PTMIN',
      );

      final cat = (baseExistente != null && baseExistente.site.toUpperCase() == g.site)
          ? baseExistente.categoria
          : (ehSpc ? 'spc' : 'ifs_dinamica');

      final nomeFinal = (baseExistente != null && baseExistente.site.toUpperCase() == g.site)
          ? baseExistente.nome
          : (g.nomeObj.isNotEmpty ? g.nomeObj : g.tag);
      final descFinal = g.nomeObj.isNotEmpty
          ? g.nomeObj
          : (baseExistente?.descPadrao ?? nomeFinal);

      estacoesGeradas.add(EstacaoPrimordial(
        id: g.tag,
        nome: nomeFinal,
        tagPadrao: g.tag,
        descPadrao: descFinal,
        site: g.site,
        categoria: cat,
        sincronizadaIfs: true,
        parametros: paramsList,
      ));
    });

    estacoesGeradas.sort((a, b) {
      final s = a.site.compareTo(b.site);
      return s != 0 ? s : a.tagPadrao.compareTo(b.tagPadrao);
    });

    await CofreDispositivoService().salvarRdsCatalogoIfs(estacoesGeradas);

    return (
      estacoes: estacoesGeradas,
      totalParametros: totalParams,
      origem: origemVencedora,
      erro: null,
    );
  }

  /// Pesquisa ao vivo objetos funcionais/equipamentos por TAG ou Nome no IFS10.
  Future<List<EstacaoPrimordial>> buscarEstacoesNoIfs(
    String termo, {
    String? siteFiltro,
  }) async {
    final tLimpo = termo.trim().toUpperCase();
    if (tLimpo.length < 2) return const [];
    final tEsc = _escaparOData(tLimpo);
    var flt = "(contains(toupper(MchCode),'$tEsc') or contains(toupper(MchName),'$tEsc'))";
    if (siteFiltro != null && siteFiltro.trim().isNotEmpty) {
      flt += " and Contract eq '${_escaparOData(siteFiltro.trim().toUpperCase())}'";
    }
    final q = Uri.encodeComponent(flt);

    final catalogoCofre = CofreDispositivoService().rdsCatalogoIfs;
    final achados = <String, EstacaoPrimordial>{};

    for (final ep in [
      'MaintEngApp.svc/EquipmentObjectSet?\$filter=$q&\$select=Contract,MchCode,MchName,SupMchCode&\$top=50',
      'FunctionalObjectHandling.svc/EquipmentFunctionalSet?\$filter=$q&\$select=Contract,MchCode,MchName,SupMchCode&\$top=50',
      'EquipmentObjectNavigatorHandling.svc/EquipmentObjectListSet?\$filter=$q&\$select=Contract,MchCode,MchName,SupMchCode&\$top=50',
    ]) {
      final r = await _ifs.httpIfs('GET', ep);
      if (r['ok'] == true && r['json'] is Map) {
        final vals = (r['json']['value'] as List?) ?? const [];
        for (final raw in vals) {
          if (raw is! Map) continue;
          final site = (raw['Contract'] ?? 'CGR').toString().trim().toUpperCase();
          final tag = (raw['MchCode'] ?? '').toString().trim().toUpperCase();
          if (tag.isEmpty) continue;
          final nome = (raw['MchName'] ?? '').toString().trim();
          final sup = (raw['SupMchCode'] ?? '').toString().trim();
          final chave = '$site::$tag';
          if (achados.containsKey(chave)) continue;

          final base = estacaoPrimordialPorId(tag);
          final noCofre = catalogoCofre.where((e) => e.chaveUnica == chave);

          if (noCofre.isNotEmpty) {
            achados[chave] = noCofre.first;
          } else if (base != null && base.site.toUpperCase() == site) {
            achados[chave] = base.copyWith(
              sincronizadaIfs: true,
              descPadrao: nome.isNotEmpty ? nome : base.descPadrao,
            );
          } else {
            final descCompleta = [
              if (nome.isNotEmpty) nome,
              if (sup.isNotEmpty) 'Pai: $sup',
            ].join(' · ');
            achados[chave] = EstacaoPrimordial(
              id: tag,
              nome: nome.isNotEmpty ? nome : tag,
              tagPadrao: tag,
              descPadrao: descCompleta.isNotEmpty ? descCompleta : tag,
              site: site,
              categoria: 'ifs_dinamica',
              sincronizadaIfs: true,
              parametros: const [],
            );
          }
        }
        if (achados.isNotEmpty) break;
      }
    }

    // Fallback compatível com MSG_TEC_AURENA (ADEMIR) caso FunctionalObjectHandling dê 403
    if (achados.isEmpty) {
      var fltMch = "contains(toupper(MchCode),'$tEsc')";
      if (siteFiltro != null && siteFiltro.trim().isNotEmpty) {
        fltMch += " and Contract eq '${_escaparOData(siteFiltro.trim().toUpperCase())}'";
      }
      final qMch = Uri.encodeComponent(fltMch);
      for (final epParam in [
        'MaintEngApp.svc/EquipmentObjectParamSet?\$filter=$qMch&\$top=120',
        'MeasurementsForObjectHandling.svc/EquipmentObjectParamSet?\$filter=$qMch&\$top=120',
      ]) {
        final r = await _ifs.httpIfs('GET', epParam);
        if (r['ok'] == true && r['json'] is Map) {
          final vals = ((r['json']['value'] as List?) ?? const []).whereType<Map>();
          final porChave = <String, Map<String, ParametroRds>>{};
          final metaSiteTag = <String, ({String site, String tag, String desc})>{};

          for (final raw in vals) {
            if (raw['BlockedForUse'] == true || raw['BlockedForUseDb'] == true) continue;
            final site = (raw['Contract'] ?? 'CGR').toString().trim().toUpperCase();
            final tag = (raw['MchCode'] ?? '').toString().trim().toUpperCase();
            final cod = (raw['ParameterCode'] ?? '').toString().trim().toUpperCase();
            if (tag.isEmpty || cod.isEmpty) continue;
            final chave = '$site::$tag';
            final desc = (raw['MchName'] ?? raw['ObjectDescription'] ?? raw['MchCodeDescription'] ?? '').toString().trim();
            metaSiteTag.putIfAbsent(chave, () => (site: site, tag: tag, desc: desc));
            final tp = (raw['TestPointId'] ?? 'RDS_PRES').toString().trim();
            final seq = raw['TestPntSeq'] == null ? null : int.tryParse('${raw['TestPntSeq']}');
            final ultLeitRaw = raw['LatestRecordValue'] ?? raw['RecordedValue'];
            final ultLeit = ultLeitRaw != null && '$ultLeitRaw'.trim().isNotEmpty ? '$ultLeitRaw'.trim() : null;
            final ultDtRaw = raw['LastRegistrationDate'] ?? raw['RegDate'];
            final ultDt = ultDtRaw != null && '$ultDtRaw'.trim().isNotEmpty ? '$ultDtRaw'.trim() : null;
            final meterRaw = (raw['MeterId'] ?? '').toString().trim();
            final reqMeterStr = (raw['MeterIdRequired'] ?? '').toString().trim().toLowerCase();
            final reqMeter = raw['MeterIdRequired'] == true || reqMeterStr == 'mandatory' || reqMeterStr == 'true';
            final pTypeRaw = (raw['MeasurementParamType'] ?? raw['MeasurementParamTypeDb'] ?? raw['ParameterType'] ?? '').toString().trim();
            final pObj = inferirParametroRds(
              codigo: cod,
              nomeIfs: (raw['ParameterDescription'] ?? raw['Description'] ?? '').toString().trim(),
              unidadeIfs: (raw['UnitCode'] ?? '').toString().trim(),
              testPointId: tp,
              testPntSeq: seq,
              ultimaLeitura: ultLeit,
              ultimaData: ultDt,
              meterId: meterRaw.isNotEmpty ? meterRaw : null,
              meterIdRequired: reqMeter,
              parameterType: pTypeRaw.isNotEmpty ? pTypeRaw : null,
            );
            porChave.putIfAbsent(chave, () => <String, ParametroRds>{})[pObj.chaveParametro] = pObj;
          }

          metaSiteTag.forEach((chave, meta) {
            if (achados.containsKey(chave)) return;
            final base = estacaoPrimordialPorId(meta.tag);
            final params = porChave[chave]?.values.toList() ?? const <ParametroRds>[];
            achados[chave] = EstacaoPrimordial(
              id: meta.tag,
              nome: (base != null && base.site.toUpperCase() == meta.site)
                  ? base.nome
                  : (meta.desc.isNotEmpty ? meta.desc : meta.tag),
              tagPadrao: meta.tag,
              descPadrao: meta.desc.isNotEmpty ? meta.desc : (base?.descPadrao ?? meta.tag),
              site: meta.site,
              categoria: (base != null && base.site.toUpperCase() == meta.site)
                  ? base.categoria
                  : 'ifs_dinamica',
              sincronizadaIfs: true,
              parametros: params,
            );
          });
          if (achados.isNotEmpty) break;
        }
      }
    }

    return achados.values.toList();
  }

  /// Carrega os parâmetros reais (TestPntSeq, TestPointId, Unidade e Última Leitura) do IFS10 para uma estação específica.
  Future<EstacaoPrimordial> carregarEstacaoComParametrosVivos(EstacaoPrimordial estacao) async {
    final mapaMeta = await _obterMapaParametrosIfs();
    final rawParams = await consultarParametrosEstacaoIfs(
      site: estacao.site,
      tag: estacao.tagPadrao,
    );
    if (rawParams.isEmpty) return estacao;

    final vivosPorChave = <String, ParametroRds>{};
    for (final m in rawParams) {
      final cod = (m['ParameterCode'] ?? '').toString().trim().toUpperCase();
      if (cod.isEmpty) continue;
      final tp = (m['TestPointId'] ?? 'RDS_PRES').toString().trim();
      final seq = m['TestPntSeq'] == null ? null : int.tryParse('${m['TestPntSeq']}');
      final meta = mapaMeta[cod];
      final nomeIfs =
          (m['ParameterDescription'] ?? m['Description'] ?? meta?.desc ?? '').toString().trim();
      final unIfs =
          (m['UnitCode'] ?? m['UnitOfMeasure'] ?? m['Unit'] ?? meta?.unit ?? '').toString().trim();
      final ultLeitRaw = m['LatestRecordValue'] ?? m['RecordedValue'];
      final ultLeit = ultLeitRaw != null && '$ultLeitRaw'.trim().isNotEmpty ? '$ultLeitRaw'.trim() : null;
      final ultDtRaw = m['LastRegistrationDate'] ?? m['RegDate'] ?? m['RegistrationDate'];
      final ultDt = ultDtRaw != null && '$ultDtRaw'.trim().isNotEmpty ? '$ultDtRaw'.trim() : null;
      final meterRaw = (m['MeterId'] ?? '').toString().trim();
      final reqMeterStr = (m['MeterIdRequired'] ?? '').toString().trim().toLowerCase();
      final reqMeter = m['MeterIdRequired'] == true || reqMeterStr == 'mandatory' || reqMeterStr == 'true';
      final pTypeRaw = (m['MeasurementParamType'] ?? m['MeasurementParamTypeDb'] ?? m['ParameterType'] ?? '').toString().trim();

      final pObj = inferirParametroRds(
        codigo: cod,
        nomeIfs: nomeIfs,
        unidadeIfs: unIfs,
        testPointId: tp,
        testPntSeq: seq,
        ultimaLeitura: ultLeit,
        ultimaData: ultDt,
        meterId: meterRaw.isNotEmpty ? meterRaw : null,
        meterIdRequired: reqMeter,
        parameterType: pTypeRaw.isNotEmpty ? pTypeRaw : null,
      );
      final k = pObj.chaveParametro.toUpperCase();
      final prev = vivosPorChave[k];
      if (prev == null ||
          (prev.testPntSeq == null && pObj.testPntSeq != null) ||
          (prev.ultimaLeitura == null && pObj.ultimaLeitura != null)) {
        vivosPorChave[k] = pObj;
      }
    }

    if (vivosPorChave.isEmpty) return estacao;

    final vivosLista = vivosPorChave.values.toList();
    final List<ParametroRds> parametrosFinais;

    if (estacao.categoria == 'ifs_dinamica') {
      // Objetos dinâmicos vindos de Rota/OS (ex.: Caixas de Válvula, Retificadores, Clientes novos)
      // usam EXCLUSIVAMENTE os parâmetros reais do IFS10, descartando qualquer fallback RDS anterior.
      parametrosFinais = vivosLista;
    } else {
      // Preserva parâmetros curados da estação enriquecidos com TestPntSeq e adiciona extras vivos do IFS10.
      final usadosVivos = <int>{};
      final mesclados = <ParametroRds>[];

      for (final p in estacao.parametros) {
        final codUp = p.codigo.toUpperCase();
        var idxVivo = -1;
        if (p.testPntSeq != null) {
          idxVivo = vivosLista.indexWhere(
            (v) => v.codigo.toUpperCase() == codUp && v.testPntSeq == p.testPntSeq,
          );
        }
        if (idxVivo < 0) {
          for (var i = 0; i < vivosLista.length; i++) {
            if (usadosVivos.contains(i)) continue;
            if (vivosLista[i].codigo.toUpperCase() == codUp) {
              idxVivo = i;
              break;
            }
          }
        }
        if (idxVivo >= 0) {
          usadosVivos.add(idxVivo);
          final vivo = vivosLista[idxVivo];
          mesclados.add(p.copyWith(
            testPointPadrao: vivo.testPointPadrao,
            testPntSeq: vivo.testPntSeq ?? p.testPntSeq,
            unidade: (p.unidade == '*' && vivo.unidade != '*') ? vivo.unidade : p.unidade,
            ultimaLeitura: vivo.ultimaLeitura ?? p.ultimaLeitura,
            ultimaData: vivo.ultimaData ?? p.ultimaData,
            meterId: vivo.meterId ?? p.meterId,
            meterIdRequired: vivo.meterIdRequired || p.meterIdRequired,
            parameterType: vivo.parameterType ?? p.parameterType,
          ));
        } else {
          mesclados.add(p);
        }
      }
      for (var i = 0; i < vivosLista.length; i++) {
        if (!usadosVivos.contains(i)) {
          mesclados.add(vivosLista[i]);
        }
      }
      parametrosFinais = mesclados;
    }

    final atualizada = estacao.copyWith(
      sincronizadaIfs: true,
      parametros: parametrosFinais,
    );

    // Atualiza no cofre para uso offline futuro
    final cofre = CofreDispositivoService();
    final catAtual = cofre.rdsCatalogoIfs;
    final idx = catAtual.indexWhere((x) => x.chaveUnica == atualizada.chaveUnica);
    if (idx >= 0) {
      catAtual[idx] = atualizada;
    } else {
      catAtual.add(atualizada);
    }
    await cofre.salvarRdsCatalogoIfs(catAtual);

    return atualizada;
  }

}
