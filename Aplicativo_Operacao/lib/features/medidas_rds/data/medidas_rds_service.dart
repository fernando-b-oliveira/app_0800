import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/network/ifs_client.dart';
import '../../../core/network/ifs_error.dart';
import '../../../core/network/ifs_gateway.dart';
import '../../../core/network/ifs_result.dart';
import '../../../core/storage/cofre_dispositivo_service.dart';
import '../domain/estacoes_primordiais.dart';

part 'medidas_rds_catalogo_part.dart';

class ResultadoEnvioRds {
  final int okCount;
  final int erroCount;
  final List<String> erros;
  final LancamentoRdsOffline lancamentoAtualizado;
  final IfsError? erroInterrupcao;

  const ResultadoEnvioRds({
    required this.okCount,
    required this.erroCount,
    required this.erros,
    required this.lancamentoAtualizado,
    this.erroInterrupcao,
  });
}

class MedidasRdsService {
  static const String _storageKey = 'medidas_rds_pre_salvos';
  final IfsGateway _ifs;

  MedidasRdsService({IfsGateway? ifs}) : _ifs = ifs ?? IfsClient();

  Map<String, ({String desc, String unit})>? _cacheMapaParametrosIfs;

  String _escaparOData(String v) => v.replaceAll("'", "''");

  String _extrairEndpointRelativo(String nextLink, String servico) {
    final clean = nextLink.trim();
    const marcador = '/projection/v1/';
    final idx = clean.indexOf(marcador);
    if (idx >= 0) {
      return clean.substring(idx + marcador.length);
    }
    if (clean.startsWith(servico)) return clean;
    if (clean.contains('?')) {
      final q = clean.substring(clean.indexOf('?'));
      final base = clean.split('?').first.split('/').last;
      return '$servico/$base$q';
    }
    return clean;
  }

  Future<List<LancamentoRdsOffline>> carregarPreSalvos() async {
    final cofre = CofreDispositivoService();
    await cofre.inicializarERestaurar();
    if (cofre.rdsLancamentos.isNotEmpty) {
      return cofre.rdsLancamentos;
    }
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_storageKey) ?? const [];
    final lista = <LancamentoRdsOffline>[];
    for (final item in raw) {
      try {
        final decoded = jsonDecode(item);
        if (decoded is Map<String, dynamic>) {
          lista.add(LancamentoRdsOffline.fromJson(decoded));
        } else if (decoded is Map) {
          lista.add(LancamentoRdsOffline.fromJson(Map<String, dynamic>.from(decoded)));
        }
      } catch (e) {
        AppLogger.i.warn('MedidasRdsService', 'Pré-salvo RDS legado inválido ignorado', erro: e);
      }
    }
    return lista;
  }

  Future<void> _persistir(List<LancamentoRdsOffline> lista) async {
    await CofreDispositivoService().salvarRdsLancamentos(lista);
  }

  Map<String, dynamic> montarDetalhesHistorico(
    LancamentoRdsOffline item, {
    List<String> erros = const [],
  }) {
    final est = resolverEstacaoRds(
      item.estacaoId,
      catalogoExtras: CofreDispositivoService().rdsCatalogoIfs,
      site: item.site,
      nomeFallback: item.estacaoNome,
      tagFallback: item.tagPadrao,
      parametrosSnapshot: item.parametrosSnapshot,
    );
    final meds = <Map<String, dynamic>>[];
    final resumoPartes = <String>[];
    int preenchidas = 0;
    final processados = <String>{};

    for (final p in est.parametros) {
      final codUp = p.codigo.toUpperCase();
      final chaveUp = p.chaveParametro.toUpperCase();
      final temDuplicataCodigo = est.parametros.where((x) => x.codigo.toUpperCase() == codUp).length > 1;
      processados.add(chaveUp);
      if (!temDuplicataCodigo) processados.add(codUp);
      final val = item.valores[p.chaveParametro] ??
          item.valores[chaveUp] ??
          (!temDuplicataCodigo
              ? (item.valores[p.codigo] ?? item.valores[codUp])
              : null);
      if (val == null) continue;
      if (!val.naoTem && val.valor.trim().isEmpty) continue;
      if (!val.naoTem) preenchidas++;
      final enviado = item.enviadosCodigos.any(
        (c) => c.toUpperCase() == chaveUp || (!temDuplicataCodigo && c.toUpperCase() == codUp),
      );
      meds.add({
        'codigo': p.codigo,
        'chaveParametro': p.chaveParametro,
        'testPointId': p.testPointPadrao,
        'nome': p.nome,
        'unidade': p.unidade,
        'valor': val.valor,
        'naoTem': val.naoTem,
        'enviado': enviado,
      });
      final sufixoTp = temDuplicataCodigo ? ' (${p.testPointPadrao})' : '';
      if (val.naoTem) {
        resumoPartes.add('${p.codigo}$sufixoTp: Não tem');
      } else {
        final u = p.unidade == '*' ? '' : ' ${p.unidade}';
        resumoPartes.add('${p.codigo}$sufixoTp: ${val.valor}$u');
      }
    }

    item.valores.forEach((k, val) {
      final codUp = k.trim().toUpperCase();
      if (processados.contains(codUp)) return;
      if (!val.naoTem && val.valor.trim().isEmpty) return;
      if (!val.naoTem) preenchidas++;
      final enviado = item.enviadosCodigos.any((c) => c.toUpperCase() == codUp);
      meds.add({
        'codigo': codUp,
        'nome': codUp,
        'unidade': '*',
        'valor': val.valor,
        'naoTem': val.naoTem,
        'enviado': enviado,
      });
      resumoPartes.add('$codUp: ${val.naoTem ? 'Não tem' : val.valor}');
    });

    return {
      'estacaoId': item.estacaoId,
      'estacaoNome': item.estacaoNome,
      'tagPadrao': item.tagPadrao,
      'site': item.site,
      'dataHoraColetaIso': item.dataHoraIso,
      'qtdPreenchidas': preenchidas,
      'qtdEnviadas': item.enviadosCodigos.length,
      'enviadosCodigos': item.enviadosCodigos,
      'medicoes': meds,
      'medicoesResumo': resumoPartes.join(' | '),
      if (erros.isNotEmpty) 'erros': erros.join(' | '),
      if (erros.isEmpty && item.ultimoErro.isNotEmpty) 'aviso': item.ultimoErro,
    };
  }

  Future<List<LancamentoRdsOffline>> salvarPreSalvo(LancamentoRdsOffline item) async {
    final atual = await carregarPreSalvos();
    final idx = atual.indexWhere((e) => e.id == item.id);
    if (idx >= 0) {
      atual[idx] = item;
    } else {
      atual.insert(0, item);
    }
    await _persistir(atual);
    return atual;
  }

  Future<List<LancamentoRdsOffline>> excluirPreSalvo(String id) async {
    final atual = await carregarPreSalvos();
    atual.removeWhere((e) => e.id == id);
    await _persistir(atual);
    return atual;
  }

  static bool _mesmoHorarioMedicao(String? regRaw, String esperadoSemMs) {
    final txt = (regRaw ?? '').trim();
    if (txt.isEmpty) return false;
    final normEsp = esperadoSemMs.endsWith('Z')
        ? esperadoSemMs.substring(0, esperadoSemMs.length - 1)
        : esperadoSemMs;
    final dtEsp = DateTime.tryParse(normEsp);
    if (dtEsp == null) return txt.startsWith(normEsp);

    final semZ = txt.endsWith('Z') ? txt.substring(0, txt.length - 1) : txt;
    final dtWall = DateTime.tryParse(semZ);
    if (dtWall != null && dtWall.difference(dtEsp).abs() <= const Duration(minutes: 3)) {
      return true;
    }
    final dtUtc = DateTime.tryParse(txt);
    if (dtUtc != null) {
      final dtEspUtc = DateTime.tryParse('${normEsp}Z');
      if (dtEspUtc != null &&
          dtUtc.toUtc().difference(dtEspUtc.toUtc()).abs() <= const Duration(minutes: 3)) {
        return true;
      }
    }
    return false;
  }

  /// Verifica se a medição já foi gravada no IFS10 após falha/crash intermediário (`F28`).
  /// Propaga [IfsError] caso todas as sondas falhem, impedindo duplicidade às cegas.
  /// Devolve a linha do IFS10 (com `ValuesSeq`) que casa valor+horário, ou `null`.
  Future<Map<dynamic, dynamic>?> _localizarMedicaoGravada({
    required String site,
    required String tag,
    required String paramCode,
    required double valor,
    required String regDateSemMs,
  }) async {
    final flt =
        "Contract eq '${_escaparOData(site.trim().toUpperCase())}' and MchCode eq '${_escaparOData(tag.trim().toUpperCase())}' and ParameterCode eq '${_escaparOData(paramCode)}'";
    final q = Uri.encodeComponent(flt);
    // BUG-027: `MeasurementHistorySet.RegDate` vem só com a data (`2026-12-03`), o que nunca casa
    // com o horário esperado. `EquipmentObjectMeasSet` traz data+hora completas e vai primeiro.
    final candidatos = [
      'MaintEngApp.svc/EquipmentObjectMeasSet?\$filter=$q&\$orderby=ValuesSeq desc&\$top=15',
      'MeasurementsHandling.svc/EquipmentObjectMeasSet?\$filter=$q&\$orderby=RegDate desc&\$top=15',
      'TechPortalMeasurementHandling.svc/MeasurementHistorySet?\$filter=$q&\$orderby=RegistrationDate desc&\$top=15',
    ];

    Map<String, dynamic>? payloadOk;
    IfsError? ultimoErro;
    for (final ep in candidatos) {
      final res = await _ifs.requestTipado('GET', ep);
      if (res case Ok<IfsResponse<Map<String, dynamic>>>(value: final r)) {
        payloadOk = r.data;
        break;
      }
      final err = res.errorOrNull!;
      ultimoErro = err;
      if (err.abortaCascata) {
        throw err;
      }
    }

    if (payloadOk == null) {
      throw ultimoErro ??
          const IfsError(
            kind: IfsErrorKind.server5xx,
            status: 500,
            message: 'Não foi possível verificar medições existentes no IFS10.',
          );
    }

    final rows = ((payloadOk['value'] as List?) ?? const []).whereType<Map>();
    for (final m in rows) {
      final valIfs = double.tryParse(
        '${m['RecordedValue'] ?? m['LatestRecordValue'] ?? m['MeasuredValue'] ?? ''}',
      );
      if (valIfs == null || (valIfs - valor).abs() >= 0.0001) continue;
      final dtStr = (m['RegDate'] ?? m['RegistrationDate'] ?? '').toString();
      if (_mesmoHorarioMedicao(dtStr, regDateSemMs)) {
        return m;
      }
    }
    return null;
  }

  /// Grava o parâmetro e devolve o `ValuesSeq` confirmado no IFS10 (quando a sonda o expõe).
  Future<int?> _gravarParametroNoIfs({
    required String site,
    required String tag,
    required ParametroRds param,
    required Map<String, dynamic>? paramIfs,
    required double valor,
    required String regDateSemMs,
    String? observacaoMedida,
    String? meterIdOverride,
    bool verificarDuplicidadeRecente = false,
  }) async {
    final paramCode = (paramIfs?['ParameterCode'] ?? param.codigo).toString().trim();
    var testPointId = (paramIfs?['TestPointId'] ?? param.testPointPadrao).toString().trim();
    final rawSeq = paramIfs?['TestPntSeq'] ?? param.testPntSeq;
    var testPntSeq = rawSeq != null ? int.tryParse('$rawSeq') : null;
    final rawMeterOverride = (meterIdOverride ?? '').trim();
    final rawMeter = rawMeterOverride.isNotEmpty
        ? rawMeterOverride
        : (paramIfs?['MeterId'] ?? param.meterId ?? '').toString().trim();
    var meterIdEfetivo = rawMeter.isNotEmpty ? rawMeter : null;

    if (testPntSeq == null) {
      final flt =
          "Contract eq '${_escaparOData(site)}' and MchCode eq '${_escaparOData(tag.toUpperCase())}' and ParameterCode eq '${_escaparOData(paramCode)}'";
      final qParam = Uri.encodeComponent(flt);
      for (final epBus in [
        'MaintEngApp.svc/EquipmentObjectParamSet?\$filter=$qParam&\$top=2',
        'TechPortalMeasurementHandling.svc/MeasurementHistorySet?\$filter=$qParam&\$orderby=RegistrationDate desc&\$top=5',
      ]) {
        try {
          final rParam = await _ifs.httpIfs('GET', epBus);
          final vals = (rParam['json']?['value'] as List?) ?? const [];
          if (vals.isNotEmpty && vals.first is Map) {
            final m = vals.first as Map;
            if (m['TestPntSeq'] != null) testPntSeq = int.tryParse('${m['TestPntSeq']}');
            if (m['TestPointId'] != null) testPointId = m['TestPointId'].toString().trim();
            final mMeter = (m['MeterId'] ?? '').toString().trim();
            if (meterIdEfetivo == null && mMeter.isNotEmpty) {
              meterIdEfetivo = mMeter;
            }
            if (testPntSeq != null) break;
          }
        } catch (e) {
          AppLogger.i.warn('MedidasRdsService', 'Falha ao consultar TestPntSeq para $tag/$paramCode em $epBus', erro: e);
        }
      }
    }

    // Se parâmetro exigir medidor e ainda não vier do cache, busca via GetNewMeasurementInfo oficial
    if (testPntSeq != null && meterIdEfetivo == null && param.meterIdRequired) {
      try {
        final fInfo =
            "MaintEngApp.svc/GetNewMeasurementInfo(Contract='${_escaparOData(site)}',MchCode='${_escaparOData(tag.toUpperCase())}',TestPntSeq=$testPntSeq,TestPntId='${_escaparOData(testPointId)}',ParameterCode='${_escaparOData(paramCode)}')";
        final rInfo = await _ifs.httpIfs('GET', fInfo);
        final mInfo = (rInfo['json'] is Map) ? (rInfo['json'] as Map)['MeterId']?.toString().trim() : null;
        if (mInfo != null && mInfo.isNotEmpty) {
          meterIdEfetivo = mInfo;
        }
      } catch (e) {
        AppLogger.i.warn('MedidasRdsService', 'GetNewMeasurementInfo indisponível para $tag/$paramCode', erro: e);
      }
    }

    final usuarioSessao = _ifs.usuarioSessao.trim().isNotEmpty
        ? _ifs.usuarioSessao.trim().toUpperCase()
        : CofreDispositivoService().obterUsuarioSessaoAtual();
    final notaUsuario = (usuarioSessao.isNotEmpty && usuarioSessao.toUpperCase() != 'DISPOSITIVO LOCAL')
        ? 'Criado por $usuarioSessao'
        : 'Lançamento Mobile RDS';
    final obsLimpa = (observacaoMedida ?? '').trim();
    final measurementNote = obsLimpa.isNotEmpty ? obsLimpa : null;

    if (verificarDuplicidadeRecente) {
      final jaExiste = await _localizarMedicaoGravada(
        site: site,
        tag: tag,
        paramCode: paramCode,
        valor: valor,
        regDateSemMs: regDateSemMs,
      );
      if (jaExiste != null) {
        AppLogger.i.info(
          'MedidasRdsService',
          'Reconciliação pós-crash: $tag/$paramCode já presente no IFS10 ($regDateSemMs) — envio ignorado.',
        );
        return int.tryParse('${jaExiste['ValuesSeq'] ?? ''}');
      }
    }

    if (testPntSeq == null) {
      throw IfsError(
        kind: IfsErrorKind.server5xx,
        status: 500,
        message: 'Não foi possível obter TestPntSeq de $tag/$paramCode no IFS10. Medição mantida pendente.',
        endpoint: 'EquipmentObjectParamSet',
      );
    }

    IfsError? ultimoErroClassificado;
    final dataEnvio = ajustarDataMedicaoNaoFutura(regDateSemMs);

    // BUG-027 (validado ao vivo em 04/12/2026, perfil MSG_TEC_AURENA):
    // - `MaintEngApp.svc/NewMeasurement` devolve HTTP 204 mesmo quando o IFS10 recusa a medição
    //   (ex.: ORA-20105 WRONGDATE), sem gravar nada → falso positivo silencioso.
    // - `TechPortalMeasurementHandling.svc/NewMeasurement` grava e devolve o erro real.
    // Por isso: TechPortal primeiro, data nunca futura e confirmação de leitura após o 2xx.
    for (final svc in const ['TechPortalMeasurementHandling.svc', 'MaintEngApp.svc']) {
      final rAct = await _ifs.httpIfs(
        'POST',
        '$svc/NewMeasurement',
        corpo: {
          'Contract': site,
          'MchCode': tag.toUpperCase(),
          'TestPointSeq': testPntSeq,
          'TestPointId': testPointId,
          'TestSeqId': '*',
          'ParameterCode': paramCode,
          'NewReadValue': valor,
          'NewReadDate': dataEnvio,
          'MeasurementNote': measurementNote,
          'Remark': notaUsuario,
          'MeterId': meterIdEfetivo,
        },
      );
      if (rAct['ok'] == true) {
        final linha = await _confirmarMedicaoGravada(
          site: site,
          tag: tag,
          paramCode: paramCode,
          valor: valor,
          regDateSemMs: dataEnvio,
        );
        if (linha != null) {
          return int.tryParse('${linha['ValuesSeq'] ?? ''}');
        }
        ultimoErroClassificado = IfsError(
          kind: IfsErrorKind.businessRule400,
          status: 400,
          message: 'IFS10 respondeu sucesso em $svc/NewMeasurement mas a medição $tag/$paramCode '
              'não foi gravada (recusa silenciosa). Medição mantida para reenvio.',
          endpoint: '$svc/NewMeasurement',
        );
        AppLogger.i.warn('MedidasRdsService', 'NewMeasurement 2xx sem persistência em $svc',
            erro: ultimoErroClassificado.message);
        continue;
      }

      final err = classificarErroIfs(
        status: (rAct['status'] as int?) ?? 0,
        erro: (rAct['erro'] ?? '').toString(),
        endpoint: '$svc/NewMeasurement',
      );
      ultimoErroClassificado = err;
      AppLogger.i.warn('MedidasRdsService', 'NewMeasurement recusado em $svc', erro: err.message);
      if (err.abortaCascata) {
        throw err;
      }
    }

    throw ultimoErroClassificado ??
        IfsError(
          kind: IfsErrorKind.server5xx,
          status: 500,
          message: 'Falha ao gravar medição $tag/$paramCode no IFS10 via NewMeasurement.',
          endpoint: 'NewMeasurement',
        );
  }

  /// Confirma (read-after-write) que a medição existe no IFS10, com 1 releitura curta para lag.
  Future<Map<dynamic, dynamic>?> _confirmarMedicaoGravada({
    required String site,
    required String tag,
    required String paramCode,
    required double valor,
    required String regDateSemMs,
  }) async {
    for (var tentativa = 0; tentativa < 2; tentativa++) {
      if (tentativa > 0) {
        await Future<void>.delayed(const Duration(milliseconds: 800));
      }
      final linha = await _localizarMedicaoGravada(
        site: site,
        tag: tag,
        paramCode: paramCode,
        valor: valor,
        regDateSemMs: regDateSemMs,
      );
      if (linha != null) return linha;
    }
    return null;
  }

  /// Sincroniza um lançamento pré-salvo com o IFS10 e persiste o progresso incrementalmente.
  Future<ResultadoEnvioRds> enviarLancamentoParaIfs(
    LancamentoRdsOffline lancamento, {
    bool verificarDuplicidadeRecente = false,
  }) async {
    final est = resolverEstacaoRds(
      lancamento.estacaoId,
      catalogoExtras: CofreDispositivoService().rdsCatalogoIfs,
      site: lancamento.site,
      nomeFallback: lancamento.estacaoNome,
      tagFallback: lancamento.tagPadrao,
      parametrosSnapshot: lancamento.parametrosSnapshot,
    );
    final itens = itensProntosParaEnvio(lancamento, estacao: est);
    if (itens.isEmpty) {
      final atualizado = lancamento.copyWith(status: 'enviado', ultimoErro: '');
      await salvarPreSalvo(atualizado);
      return ResultadoEnvioRds(
        okCount: 0,
        erroCount: 0,
        erros: const [],
        lancamentoAtualizado: atualizado,
      );
    }

    final regDateSemMs = formatarDataODataSemMs(lancamento.dataHoraIso);
    final listaIfs = await consultarParametrosEstacaoIfs(
      site: lancamento.site,
      tag: lancamento.tagPadrao,
    );

    final enviados = List<String>.from(lancamento.enviadosCodigos);
    final erros = <String>[];
    IfsError? erroInterrupcao;
    int okCount = 0;

    var atual = lancamento.parametrosSnapshot.isEmpty
        ? lancamento.copyWith(parametrosSnapshot: est.parametros)
        : lancamento;

    for (final item in itens) {
      final corr = encontrarCorrespondenciaParamIfs(item.param, listaIfs);
      try {
        final valuesSeq = await _gravarParametroNoIfs(
          site: lancamento.site,
          tag: lancamento.tagPadrao,
          param: item.param,
          paramIfs: corr,
          valor: item.numero,
          regDateSemMs: regDateSemMs,
          observacaoMedida: lancamento.observacao,
          meterIdOverride: item.valor.meterIdOverride,
          verificarDuplicidadeRecente: verificarDuplicidadeRecente,
        );
        okCount++;
        final chaveEnv = item.param.chaveParametro;
        if (!enviados.contains(chaveEnv)) {
          enviados.add(chaveEnv);
        }
        atual = atual.copyWith(
          enviadosCodigos: List<String>.from(enviados),
          status: 'parcial',
          valuesSeqPorChave: valuesSeq == null
              ? null
              : {...atual.valuesSeqPorChave, chaveEnv: valuesSeq},
        );
        await salvarPreSalvo(atual);
      } catch (e) {
        if (e is IfsError &&
            (e.kind == IfsErrorKind.offline ||
                e.kind == IfsErrorKind.tls ||
                e.kind == IfsErrorKind.sessionExpired ||
                e.kind == IfsErrorKind.server5xx)) {
          erroInterrupcao = e;
          erros.add(e.mensagemAmigavel);
          break;
        }
        erros.add('${item.param.nome} (${item.param.codigo}): $e');
      }
    }

    final faltantes = itensProntosParaEnvio(atual, estacao: est);
    final novoStatus = faltantes.isEmpty ? 'enviado' : (enviados.isNotEmpty ? 'parcial' : 'pendente');
    atual = atual.copyWith(
      status: novoStatus,
      ultimoErro: erros.isNotEmpty ? erros.first : '',
      enviadosCodigos: enviados,
    );
    await salvarPreSalvo(atual);

    return ResultadoEnvioRds(
      okCount: okCount,
      erroCount: erros.length,
      erros: erros,
      lancamentoAtualizado: atual,
      erroInterrupcao: erroInterrupcao,
    );
  }

  // ==================== v3.6.0 — CANCELAR MEDIÇÃO NO IFS10 (CA-60 / CA-61) ====================
  // Validado ao vivo em 04/12/2026 com perfil técnico (MSG_TEC_AURENA):
  // - `DELETE MaintEngApp.svc/EquipmentObjectMeasSet(ValuesSeq=..)` → 500 ODP_ILLEGAL_STATE (técnico não apaga);
  // - `TechPortalMeasurementHandling.svc/MarkAsIncorrect` → 204 e a linha vira `IncorrectReading` (sai da contagem);
  // - `MaintEngApp.svc/MarkAsIncorrect` → 204 sem efeito (não usar).

  /// Cancela no IFS10 os parâmetros [chaves] já enviados do [lancamento] (todos os canceláveis se vazio).
  /// Nunca apaga: marca `IncorrectReading` e confirma por releitura. Persiste o progresso.
  Future<ResultadoEnvioRds> cancelarMedicoesNoIfs(
    LancamentoRdsOffline lancamento, {
    List<String> chaves = const [],
  }) async {
    final alvo = chaves.isEmpty ? lancamento.chavesCancelaveis : chaves;
    final est = resolverEstacaoRds(
      lancamento.estacaoId,
      catalogoExtras: CofreDispositivoService().rdsCatalogoIfs,
      site: lancamento.site,
      nomeFallback: lancamento.estacaoNome,
      tagFallback: lancamento.tagPadrao,
      parametrosSnapshot: lancamento.parametrosSnapshot,
    );
    final regDate = formatarDataODataSemMs(lancamento.dataHoraIso);
    var atual = lancamento;
    final erros = <String>[];
    IfsError? erroInterrupcao;
    var ok = 0;

    for (final chave in alvo) {
      final p = est.parametros.where((x) => x.chaveParametro.toUpperCase() == chave.toUpperCase()).firstOrNull;
      final codigo = p?.codigo ?? chave;
      try {
        var seq = atual.valuesSeqPorChave[chave];
        if (seq == null) {
          final v = atual.valores[chave] ?? atual.valores[codigo];
          final numero = v == null ? null : normalizarValorMedida(v.valor);
          final linha = numero == null
              ? null
              : await _localizarMedicaoGravada(
                  site: lancamento.site,
                  tag: lancamento.tagPadrao,
                  paramCode: codigo,
                  valor: numero,
                  regDateSemMs: regDate,
                );
          seq = int.tryParse('${linha?['ValuesSeq'] ?? ''}');
        }
        if (seq == null) {
          erros.add('$codigo: medição não localizada no IFS10 para cancelar.');
          continue;
        }
        await _marcarMedicaoIncorreta(seq, lancamento.observacao);
        ok++;
        atual = atual.copyWith(
          canceladosCodigos: {...atual.canceladosCodigos, chave}.toList(),
          valuesSeqPorChave: {...atual.valuesSeqPorChave, chave: seq},
        );
        await salvarPreSalvo(atual);
      } on IfsError catch (e) {
        erros.add('$codigo: ${e.mensagemAmigavel}');
        if (e.abortaCascata || e.kind == IfsErrorKind.offline || e.kind == IfsErrorKind.tls) {
          erroInterrupcao = e;
          break;
        }
      }
    }

    if (atual.chavesCancelaveis.isEmpty && atual.enviadosCodigos.isNotEmpty && !atual.pendenteEnvio) {
      atual = atual.copyWith(status: 'cancelado');
    }
    atual = atual.copyWith(ultimoErro: erros.isNotEmpty ? erros.first : '');
    await salvarPreSalvo(atual);
    return ResultadoEnvioRds(
      okCount: ok,
      erroCount: erros.length,
      erros: erros,
      lancamentoAtualizado: atual,
      erroInterrupcao: erroInterrupcao,
    );
  }

  Future<void> _marcarMedicaoIncorreta(int valuesSeq, String observacao) async {
    final epLinha = 'MaintEngApp.svc/EquipmentObjectMeasSet?\$filter=${Uri.encodeComponent('ValuesSeq eq $valuesSeq')}';
    Future<Map<dynamic, dynamic>?> ler() async {
      final r = await _ifs.requestTipado('GET', epLinha);
      if (r case Ok<IfsResponse<Map<String, dynamic>>>(value: final v)) {
        return ((v.data['value'] as List?) ?? const []).whereType<Map>().firstOrNull;
      }
      throw r.errorOrNull!;
    }

    final linha = await ler();
    if (linha == null) {
      throw IfsError(
        kind: IfsErrorKind.businessRule400,
        status: 404,
        message: 'Medição $valuesSeq não existe mais no IFS10.',
        endpoint: epLinha,
      );
    }
    if ('${linha['MeasurementType']}' == 'IncorrectReading') return;
    final usuario = _ifs.usuarioSessao.trim().toUpperCase();
    final res = await _ifs.requestTipado(
      'POST',
      'TechPortalMeasurementHandling.svc/MarkAsIncorrect',
      corpo: {
        'ValuesSeq': valuesSeq,
        'TestPntSeq': linha['TestPntSeq'],
        'TestSeqId': '*',
        'Contract': linha['Contract'],
        'MchCode': linha['MchCode'],
        'TestPointId': linha['TestPointId'],
        'ParameterCode': linha['ParameterCode'],
        'MeasurementType': 'IncorrectReading',
        'MeasurementNote': 'Cancelado no app${usuario.isNotEmpty ? ' por $usuario' : ''}'
            '${observacao.trim().isNotEmpty ? ' · ${observacao.trim()}' : ''}',
      },
    );
    if (res case Err(error: final e)) throw e;
    final conf = await ler();
    if ('${conf?['MeasurementType']}' != 'IncorrectReading') {
      throw IfsError(
        kind: IfsErrorKind.businessRule400,
        status: 400,
        message: 'IFS10 aceitou o cancelamento da medição $valuesSeq mas ela continua válida.',
        endpoint: 'TechPortalMeasurementHandling.svc/MarkAsIncorrect',
      );
    }
  }
}
