import '../../../core/network/ifs_client.dart';
import '../../../core/network/ifs_error.dart';
import '../../../core/network/ifs_gateway.dart';
import '../domain/lacre_regras.dart';
import '../domain/troca_lacre.dart';

/// Sem permissão no perfil técnico (403): a etapa fica "Aguardando escritório" (R7).
class _SemPermissao implements Exception {
  final String msg;
  const _SemPermissao(this.msg);
}

/// Erro de regra do IFS (ORA, recusa): a etapa fica em erro com a mensagem.
class _ErroIfs implements Exception {
  final String msg;
  const _ErroIfs(this.msg);
}

/// Leituras e escritas da troca de lacre (E2..E5). Toda etapa relê o IFS antes e depois (R5).
class LacresIfsService {
  final IfsGateway _ifs;
  LacresIfsService({IfsGateway? ifs}) : _ifs = ifs ?? IfsClient();

  String get usuarioSessao => _ifs.usuarioSessao.trim().toUpperCase();

  static String _q(String s) => s.replaceAll("'", "''");
  static String _f(String filtro) => '\$filter=${Uri.encodeComponent(filtro)}';
  static String _s(Map m, List<String> chaves) {
    for (final k in chaves) {
      final v = m[k];
      if (v != null && '$v'.trim().isNotEmpty) return '$v'.trim();
    }
    return '';
  }

  /// GET/POST que traduz falhas: offline → `IfsError` (fila re-tenta); 403 → `_SemPermissao`; resto → `_ErroIfs`.
  Future<Map<String, dynamic>> _req(String metodo, String ep, {dynamic corpo, Map<String, String>? headers}) async {
    final r = await _ifs.httpIfs(metodo, ep, corpo: corpo, extraHeaders: headers);
    final st = int.tryParse('${r['status'] ?? 0}') ?? 0;
    if (r['ok'] == true) {
      return r['json'] is Map ? Map<String, dynamic>.from(r['json'] as Map) : <String, dynamic>{};
    }
    final erro = '${r['erro'] ?? 'HTTP $st'}';
    if (st == 403 || '${r['errorKind']}' == IfsErrorKind.forbidden403.name || erro.contains('SE_UNAUTHORIZED')) throw _SemPermissao(erro);
    // ORA-xxxxx vem como 500, mas é regra do IFS (não adianta re-tentar): vira erro visível da etapa.
    if (RegExp(r'ORA-\d{5}').hasMatch(erro)) throw _ErroIfs(erro);
    if (st == 0 || st >= 500 || st == 401) {
      throw classificarErroIfs(status: st, erro: erro, endpoint: ep);
    }
    throw _ErroIfs(erro);
  }

  Future<List<Map<String, dynamic>>> _lista(String ep) async {
    final j = await _req('GET', ep);
    return ((j['value'] as List?) ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<List<Map<String, dynamic>>> _objetos(String filtro, {int top = 300}) =>
      _lista('MaintEngApp.svc/EquipmentObjectSet?${_f(filtro)}&\$top=$top');

  // ---------------------------------------------------------------- leituras

  /// `MchType` do objeto da tarefa (para saber se é caixa de válvula). Vazio se não achar.
  Future<String> tipoDoObjeto(String mchCode) async {
    if (mchCode.trim().isEmpty) return '';
    final l = await _objetos("MchCode eq '${_q(mchCode.trim())}'", top: 1);
    return l.isEmpty ? '' : _s(l.first, ['MchType']);
  }

  /// Lê `MchType`, `MchName`/`Description` e indicação se há lacre filho ativo (`*LCG`).
  Future<({String mchType, String mchName, bool? possuiLacreAtivo})> infoLacreDoObjeto(
    String mchCode,
  ) async {
    final raiz = mchCode.trim();
    if (raiz.isEmpty) {
      return (mchType: '', mchName: '', possuiLacreAtivo: null);
    }
    final proprio = await _objetos("MchCode eq '${_q(raiz)}'", top: 1);
    final tipo = proprio.isEmpty ? '' : _s(proprio.first, ['MchType']);
    final nome = proprio.isEmpty ? '' : _s(proprio.first, ['MchName', 'Description']);
    bool? possuiLacreAtivo;
    try {
      final filhos = await _objetos("SupMchCode eq '${_q(raiz)}'", top: 100);
      possuiLacreAtivo = filhos.any((o) {
        final mch = _s(o, ['MchCode']);
        final part = _s(o, ['PartNo']);
        if (!ehObjetoLacre(partNo: part, mchCode: mch)) return false;
        return statusOperacionalAtivo(_s(o, ['OperationalStatusDb', 'OperationalStatus']));
      });
    } on Object {
      possuiLacreAtivo = null;
    }
    return (mchType: tipo, mchName: nome, possuiLacreAtivo: possuiLacreAtivo);
  }

  /// Objeto da tarefa + filhos, cada um com os lacres ativos. Ordenado: quem tem lacre primeiro.
  Future<List<EquipamentoLacre>> equipamentosComLacres(String objetoTarefa) async {
    final raiz = objetoTarefa.trim();
    if (raiz.isEmpty) return const [];
    final proprio = await _objetos("MchCode eq '${_q(raiz)}'", top: 1);
    final filhos = await _objetos("SupMchCode eq '${_q(raiz)}'");
    final equips = <Map<String, dynamic>>[
      ...proprio,
      ...filhos.where((o) => !ehObjetoLacre(partNo: _s(o, ['PartNo']), mchCode: _s(o, ['MchCode']))),
    ];
    final lacresPorPai = <String, List<LacreAtivo>>{};
    void addLacre(Map<String, dynamic> o, String pai) {
      final mch = _s(o, ['MchCode']);
      final part = _s(o, ['PartNo']);
      if (!ehObjetoLacre(partNo: part, mchCode: mch)) return;
      if (!statusOperacionalAtivo(_s(o, ['OperationalStatusDb', 'OperationalStatus']))) return;
      final partEf = part.isNotEmpty ? part : mch.split('-').first;
      lacresPorPai.putIfAbsent(pai, () => []).add(LacreAtivo(
            mchCode: mch,
            partNo: partEf,
            serial: _s(o, ['SerialNo', 'MchSerialNo']).isNotEmpty ? _s(o, ['SerialNo', 'MchSerialNo']) : serialDoMchCodeLacre(mch),
            tipo: tipoLacrePorPartNo(partEf),
          ));
    }

    for (final o in filhos) {
      addLacre(o, raiz);
    }
    final codigosFilhos = equips.map((e) => _s(e, ['MchCode'])).where((c) => c.isNotEmpty && c != raiz).toList();
    for (var i = 0; i < codigosFilhos.length; i += 30) {
      final g = codigosFilhos.skip(i).take(30).map((c) => "SupMchCode eq '${_q(c)}'").join(' or ');
      for (final o in await _objetos('($g)', top: 500)) {
        addLacre(o, _s(o, ['SupMchCode']));
      }
    }
    final saida = equips
        .map((e) => EquipamentoLacre(
              mchCode: _s(e, ['MchCode']),
              nome: _s(e, ['MchName', 'Description']),
              mchType: _s(e, ['MchType']),
              lacres: lacresPorPai[_s(e, ['MchCode'])] ?? const [],
            ))
        .where((e) => e.mchCode.isNotEmpty)
        .toList();
    saida.sort((a, b) => (b.lacres.isNotEmpty ? 1 : 0) - (a.lacres.isNotEmpty ? 1 : 0));
    return saida;
  }

  Future<Map<String, dynamic>?> _catalogoSerial(TipoLacre tipo, String serial) async {
    final l = await _lista(
        'ReportInWorkOrderHandling.svc/Reference_PartSerialCatalog?${_f("PartNo eq '${tipo.codigo}' and SerialNo eq '${_q(serial)}'")}');
    return l.isEmpty ? null : l.first;
  }

  Future<Map<String, dynamic>?> _baixaNaOs(TipoLacre tipo, String serial) async {
    final l = await _lista(
        'ReportInWorkOrderHandling.svc/Reference_PartSerialIssueForPlaceSerial?${_f("PartNo eq '${tipo.codigo}' and SerialNo eq '${_q(serial)}'")}&\$top=1');
    return l.isEmpty ? null : l.first;
  }

  // ------------------------------------------------- Notas Livres (WorkOrderReportPage)
  // Projeção liberada ao técnico (validada ao vivo 04/12, OS 38473: 201). A da extensão
  // (PrepareWorkOrderHandling) dá 403 no perfil técnico.
  static String _epNotas(int woNo) => 'WorkOrderNotesHandling.svc/ActiveSeparateSet(WoNo=$woNo)/WorkOrderNotesArray';

  Future<List<Map<String, dynamic>>> notasLivres(int woNo) => _lista(_epNotas(woNo));

  static bool _temNota(List<Map<String, dynamic>> notas, String texto) =>
      notas.any((n) => '${n['Note'] ?? ''}'.trim() == texto.trim());

  /// Grava uma nota livre na próxima página, sem duplicar (mesmo texto = já gravada).
  /// Devolve `true` só se a releitura confirmar.
  Future<bool> gravarNotaLivre({required int woNo, required String titulo, required String texto}) async {
    final antes = await notasLivres(woNo);
    if (_temNota(antes, texto)) return true;
    var pg = 0;
    for (final n in antes) {
      final p = int.tryParse('${n['PageNo'] ?? 0}') ?? 0;
      if (p > pg) pg = p;
    }
    await _req('POST', _epNotas(woNo), corpo: {'WoNo': woNo, 'PageNo': pg + 1, 'Title': tituloNotaLivre(titulo), 'Note': texto});
    return _temNota(await notasLivres(woNo), texto);
  }

  /// Conferência sem troca (gate "Não"): só a nota livre. 403 → `false` sem lançar (fica local).
  Future<void> registrarConferenciaNotaLivre({required int woNo, required String texto}) async {
    try {
      final ok = await gravarNotaLivre(woNo: woNo, titulo: tituloNotaLivreConferido, texto: texto);
      if (!ok) throw const IfsError(kind: IfsErrorKind.businessRule400, status: 400, message: 'Nota livre do lacre não confirmada na releitura.');
    } on _SemPermissao catch (e) {
      throw IfsError(kind: IfsErrorKind.aguardandoDependencia, status: 403, message: 'Nota livre do lacre: aguardando escritório (${e.msg}).');
    } on _ErroIfs catch (e) {
      throw IfsError(kind: IfsErrorKind.businessRule400, status: 400, message: 'Nota livre do lacre: ${e.msg}');
    }
  }

  Future<bool> _instaladoNoEquip(TrocaLacre t) async {
    final cat = await _catalogoSerial(t.tipo, t.novoSerial);
    if (cat != null && _s(cat, ['SuperiorAlternateId']) == t.equipamento) return true;
    final obj = await _objetos("MchCode eq '${_q(t.novoMchCode)}'", top: 1);
    return obj.isNotEmpty && _s(obj.first, ['SupMchCode']) == t.equipamento;
  }

  Future<String> _statusObjeto(String mchCode) async {
    final l = await _objetos("MchCode eq '${_q(mchCode)}'", top: 1);
    return l.isEmpty ? '' : _s(l.first, ['OperationalStatusDb', 'OperationalStatus']);
  }

  /// Pré-checagem do número novo (online): bloqueia lacre já instalado/sucateado ou inexistente.
  Future<String?> conferirLacreNovo(TipoLacre tipo, String serial, {required String equipamento}) async {
    final cat = await _catalogoSerial(tipo, serial);
    if (cat == null) return 'Lacre ${tipo.rotulo} nº $serial não existe no IFS (precisa ser recebido no estoque pelo escritório).';
    final st = _s(cat, ['Objstate']).toUpperCase();
    final pai = _s(cat, ['SuperiorAlternateId']);
    if (st.contains('SCRAP')) return 'Lacre nº $serial já está sucateado.';
    if (st.contains('FACILITY') && pai.isNotEmpty && pai != equipamento) return 'Lacre nº $serial já está instalado em $pai.';
    return null;
  }

  // ---------------------------------------------------------------- pipeline

  /// Executa as etapas pendentes em ordem fixa, parando na 1ª que não fechar. Etapa `ok` nunca é refeita.
  /// Sem rede lança `IfsError` (a fila re-tenta); 403 vira `aguardandoEscritorio`; recusa vira `erro`.
  Future<TrocaLacre> executar(
    TrocaLacre troca, {
    Future<void> Function(TrocaLacre parcial)? aoAvancar,
  }) async {
    var t = troca;
    for (final e in EtapaLacre.values) {
      if (t.status(e) == StatusEtapaLacre.ok) continue;
      try {
        final ok = await _etapa(e, t);
        if (!ok) {
          return t.comEtapa(e, StatusEtapaLacre.erro, erro: '${e.rotulo}: o IFS respondeu OK, mas a releitura não confirmou.');
        }
        t = t.comEtapa(e, StatusEtapaLacre.ok);
        if (aoAvancar != null) await aoAvancar(t); // sem rede na etapa seguinte não perde o que já foi confirmado
      } on _SemPermissao {
        return _marcarAguardando(t, e);
      } on _ErroIfs catch (x) {
        return t.comEtapa(e, StatusEtapaLacre.erro, erro: '${e.rotulo}: ${x.msg}');
      }
    }
    return t;
  }

  /// A etapa bloqueada e as seguintes (dependem dela) ficam aguardando o escritório.
  TrocaLacre _marcarAguardando(TrocaLacre t, EtapaLacre desde) {
    var r = t;
    for (final e in EtapaLacre.values.where((x) => x.index >= desde.index)) {
      if (r.status(e) != StatusEtapaLacre.ok) {
        r = r.comEtapa(e, StatusEtapaLacre.aguardandoEscritorio, erro: 'Aguardando escritório (perfil sem permissão no IFS).');
      }
    }
    return r;
  }

  Future<bool> _etapa(EtapaLacre e, TrocaLacre t) async {
    switch (e) {
      case EtapaLacre.nota:
        return gravarNotaLivre(woNo: t.woNo, titulo: t.tituloNotaLivre, texto: t.textoNotaLivre);

      case EtapaLacre.transferir:
        if (!t.precisaTransferir) return true;
        if (await _baixadoNestaOs(t) || await _instaladoNoEquip(t)) return true; // já passou da transferência
        final de = t.posseAnterior.trim().toUpperCase();
        final para = t.localDestino;
        final origem = await _estoqueLocal(t.tipo, t.contract, de);
        double q(Map m) => (double.tryParse('${m['QtyOnhand'] ?? 0}') ?? 0) - (double.tryParse('${m['QtyReserved'] ?? 0}') ?? 0);
        if (origem.isEmpty || q(origem.first) < 1) throw _ErroIfs('sem saldo de lacre ${t.tipo.rotulo} no local $de para transferir.');
        final antes = await _saldoLocal(t.tipo, t.contract, para);
        final lote = _s(origem.first, ['LotBatchNo']).isEmpty ? '*' : _s(origem.first, ['LotBatchNo']);
        final chave = "Contract='${_q(t.contract)}',PartNo='${t.tipo.codigo}',ConfigurationId='*',LocationNo='${_q(de)}',"
            "LotBatchNo='${_q(lote)}',SerialNo='*',EngChgLevel='1',WaivDevRejNo='*',ActivitySeq=0,HandlingUnitId=0";
        // Mesma chamada da tela "Mover Peça de Inventário" (LACRE_TRANSFERIR da extensão).
        await _req('POST', 'MoveInventoryPart.svc/InventoryPartInStockSet($chave)/NewPartLocArray', corpo: {
          'Contract': t.contract, 'PartNo': t.tipo.codigo, 'ConfigurationId': '*', 'LocationNo': para,
          'LotBatchNo': lote, 'SerialNo': '*', 'EngChgLevel': '1', 'WaivDevRejNo': '*', 'ActivitySeq': 0, 'HandlingUnitId': 0,
          'Destination': 'MoveToInventory', 'QuantityMoved': 1, 'ParentLocationNo': de, 'ParentContract': t.contract,
          'ParentWaivDevRejNo': '*', 'ConsumeStock': 'N',
        });
        return await _saldoLocal(t.tipo, t.contract, para) >= antes + 1;


      case EtapaLacre.baixa:
        if (await _baixadoNestaOs(t)) return true;
        if (await _instaladoNoEquip(t)) return true; // já passou da baixa
        await _baixarNaOs(t);
        return _baixadoNestaOs(t);

      case EtapaLacre.instalar:
        if (await _instaladoNoEquip(t)) return true;
        final disp = await _baixaNaOs(t.tipo, t.novoSerial);
        if (disp == null) throw _ErroIfs('lacre ${t.novoSerial} não aparece baixado em nenhuma OS.');
        await _req('POST', 'ReportInWorkOrderHandling.svc/SetOk', corpo: {
          'Contract': t.contract,
          'MchCode': t.equipamento,
          'ReplacePart': t.tipo.codigo,
          'ReplaceSerial': t.novoSerial,
          'ReplaceMchCode': _s(disp, ['AlternateId']).isNotEmpty ? _s(disp, ['AlternateId']) : t.novoMchCode,
        });
        return _instaladoNoEquip(t);

      case EtapaLacre.descartar:
        if (t.antigoMchCode.trim().isEmpty) return true;
        if (!statusOperacionalAtivo(await _statusObjeto(t.antigoMchCode))) return true;
        await _req('POST', 'EquipmentObjectNavigatorHandling.svc/SetOutofOperationSerial',
            corpo: {'Contract': t.contract, 'MchCode': t.antigoMchCode});
        return !statusOperacionalAtivo(await _statusObjeto(t.antigoMchCode));
    }
  }

  Future<List<Map<String, dynamic>>> _estoqueLocal(TipoLacre tipo, String contract, String local) => _lista(
      "InventoryPartInStockHandling.svc/InventoryPartInStockSet?${_f("PartNo eq '${tipo.codigo}' and Contract eq '${_q(contract)}' and LocationNo eq '${_q(local)}' and QtyOnhand gt 0")}"
      '&\$select=LocationNo,LotBatchNo,QtyOnhand,QtyReserved&\$top=5');

  Future<double> _saldoLocal(TipoLacre tipo, String contract, String local) async {
    var s = 0.0;
    for (final m in await _estoqueLocal(tipo, contract, local)) {
      s += double.tryParse('${m['QtyOnhand'] ?? 0}') ?? 0;
    }
    return s;
  }

  /// Posse do lacre (CA-71): local onde o serial foi recebido; vazio se não estiver em estoque/sem leitura.
  Future<String> posseDoLacreNovo(TipoLacre tipo, String serial) async {
    final j = await _req('GET',
        "PartSerialHandling.svc/PartSerialCatalogSet(PartNo='${tipo.codigo}',SerialNo='${_q(serial.trim())}')?\$select=LatestTransaction,Objstate");
    if (!_s(j, ['Objstate']).toUpperCase().contains('INVENTORY')) return '';
    return posseDoLacre(_s(j, ['LatestTransaction']));
  }

  Future<bool> _baixadoNestaOs(TrocaLacre t) async {
    final d = await _baixaNaOs(t.tipo, t.novoSerial);
    return d != null && _s(d, ['OrderNo']) == '${t.woNo}';
  }

  /// Fluxo "Baixar Manualmente" da extensão (`LACRE_BAIXAR`): requisição → linha → liberar → assistente → série.
  Future<void> _baixarNaOs(TrocaLacre t) async {
    const r = 'MaintenanceMaterialRequisitionHandling.svc/';
    const nsr = 'IfsApp.MaintenanceMaterialRequisitionHandling.';
    const mi = 'ManualIssueAssistantHandling.svc/';
    Map<String, dynamic> semArroba(Map m) =>
        {for (final e in m.entries) if (!'${e.key}'.startsWith('@') && e.value != null) '${e.key}': e.value};
    final local = localEstoqueLacre(t.tipo, t.usuario);

    final reqs = await _lista('${r}MaintMaterialRequisitionSet?${_f('WoNo eq ${t.woNo}')}');
    var cab = reqs.where((x) => RegExp(r'^(Planned|Released)$').hasMatch('${x['Objstate']}')).firstOrNull;
    if (cab == null) {
      final d = await _req('GET', '${r}MaintMaterialRequisitionSet/${nsr}MaintMaterialRequisition_Default()');
      cab = await _req('POST', '${r}MaintMaterialRequisitionSet', corpo: {...semArroba(d), 'WoNo': t.woNo, 'Contract': t.contract});
    }
    final nReq = cab['MaintMaterialOrderNo'];
    final urlCab = '${r}MaintMaterialRequisitionSet(MaintMaterialOrderNo=$nReq)';
    final linhas = await _lista('$urlCab/MainMaterialReqDetailArray');
    double n(dynamic v) => double.tryParse('${v ?? 0}') ?? 0;
    var lin = linhas
        .where((x) => x['PartNo'] == t.tipo.codigo && x['IsClosed'] != true && n(x['PlanQty']) > n(x['Qty']))
        .firstOrNull;
    if (lin == null) {
      final d = semArroba(await _req('GET', '$urlCab/MainMaterialReqDetailArray/${nsr}MaintMaterialReqLine_Default()'));
      lin = await _req('POST', '$urlCab/MainMaterialReqDetailArray', corpo: {
        ...d,
        'MaintMaterialOrderNo': nReq,
        'WoNo': t.woNo,
        'TaskSeq': t.taskSeq, // sem isso o IFS usa a tarefa padrão e responde ORA-20111 JtTask.FND_RECORD_NOT_EXIST
        'PartNo': t.tipo.codigo,
        'SpareId': t.tipo.codigo,
        'SpareContract': t.contract,
        'PlanQty': 1,
        'PartOwnership': d['PartOwnership'] ?? 'CompanyOwned',
        'SupplyCode': d['SupplyCode'] ?? 'InventOrder',
      });
    }
    final cabAgora = await _req('GET', urlCab);
    if (cabAgora['Objstate'] == 'Planned') {
      await _req('POST', '$urlCab/${nsr}MaintMaterialRequisition_Release',
          corpo: <String, dynamic>{}, headers: {'If-Match': '${cabAgora['@odata.etag'] ?? '*'}'});
    }
    final falta = (n(lin['PlanQty']) - n(lin['Qty'])).clamp(1, 999).toInt();
    final vals = await _req('GET', '${r}GetMaintMatSpareDelVals(MaintMaterialOrderNo=$nReq,LineItemNo=${lin['LineItemNo']},VarQtyLeft1=$falta)');
    final assist = await _req('POST', '${mi}ManualIssueVirtualSet', corpo: semArroba(vals));
    final objkey = assist['Objkey'];
    final locs = await _lista("${mi}ManualIssueVirtualSet(Objkey='$objkey')/InventoryPartInStockArray1");
    final row = locs
        .where((x) => x['LocationNo'] == local && (x['SerialNo'] == '*' || x['SerialNo'] == t.novoSerial))
        .firstOrNull;
    if (row == null) {
      throw _ErroIfs('o IFS não oferece o local $local para baixar o lacre (locais: ${locs.map((x) => x['LocationNo']).join(', ')}).');
    }
    final mudanca = <String, dynamic>{'QtyToIssue': 1};
    if (row['ReceiptIssueSerialTrack'] == 'TRUE' && row['SerialNo'] == '*') {
      final base = {
        for (final k in ['ConfigurationId', 'LocationNo', 'LotBatchNo', 'EngChgLevel', 'WaivDevRejNo', 'ActivitySeq', 'HandlingUnitId'])
          k: row[k],
      };
      final ident = await _req('POST', '${mi}IdentifySerialsInLocationSet',
          corpo: {'Contract': row['Site'], 'PartNo': row['PartNo'], ...base, 'QtyIssue': 1});
      final ini = await _req('POST', '${mi}GetInitialInfoForInLocSerials',
          corpo: {'Contract': row['Site'], 'PartNo': row['PartNo'], 'SessionId': null});
      final sessao = ini['SessionId'];
      await _req('POST', "${mi}IdentifySerialsInLocationSet(Objkey='${ident['Objkey']}')/InLocSerialsArray", corpo: {
        'ParentObjkey': ident['Objkey'],
        'SerialNo': t.novoSerial,
        'SessionId': sessao,
        'PartNo': row['PartNo'],
        'Contract': row['Site'],
        ...base,
        'PartOwnershipDb': ident['PartOwnershipDb'] ?? 'COMPANY OWNED',
      });
      mudanca['PartTrackingSessionId'] = sessao;
    }
    await _req('PATCH', "${mi}ManualIssueVirtualSet(Objkey='$objkey')/InventoryPartInStockArray1(Objkey='${row['Objkey']}')",
        corpo: mudanca, headers: {'If-Match': '${row['@odata.etag'] ?? '*'}'});
  }
}
