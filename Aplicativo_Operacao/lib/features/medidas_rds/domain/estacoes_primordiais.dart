// Domínio e catálogo completo (Primordiais + RDS Central/Periférica + Pontos SPC + Dinâmicas IFS10).
import '../../../core/storage/cofre_dispositivo_service.dart';
import '../data/catalogo_estacoes_data.dart';

enum TipoCampoRds { numero, valvula, binario, odor }

class ParametroRds {
  final String codigo;
  final String nome;
  final String unidade;
  final TipoCampoRds tipo;
  final String testPointPadrao;
  final List<String> aliases;
  final int? testPntSeq;
  final String? ultimaLeitura;
  final String? ultimaData;
  final String? meterId;
  final bool meterIdRequired;
  final String? parameterType;

  const ParametroRds({
    required this.codigo,
    required this.nome,
    required this.unidade,
    this.tipo = TipoCampoRds.numero,
    this.testPointPadrao = 'RDS_PRES',
    this.aliases = const [],
    this.testPntSeq,
    this.ultimaLeitura,
    this.ultimaData,
    this.meterId,
    this.meterIdRequired = false,
    this.parameterType,
  });

  String get chaveParametro => testPntSeq != null ? '${testPntSeq}_$codigo' : codigo;

  ParametroRds copyWith({
    String? codigo,
    String? nome,
    String? unidade,
    TipoCampoRds? tipo,
    String? testPointPadrao,
    List<String>? aliases,
    int? testPntSeq,
    String? ultimaLeitura,
    String? ultimaData,
    String? meterId,
    bool? meterIdRequired,
    String? parameterType,
  }) =>
      ParametroRds(
        codigo: codigo ?? this.codigo,
        nome: nome ?? this.nome,
        unidade: unidade ?? this.unidade,
        tipo: tipo ?? this.tipo,
        testPointPadrao: testPointPadrao ?? this.testPointPadrao,
        aliases: aliases ?? this.aliases,
        testPntSeq: testPntSeq ?? this.testPntSeq,
        ultimaLeitura: ultimaLeitura ?? this.ultimaLeitura,
        ultimaData: ultimaData ?? this.ultimaData,
        meterId: meterId ?? this.meterId,
        meterIdRequired: meterIdRequired ?? this.meterIdRequired,
        parameterType: parameterType ?? this.parameterType,
      );

  Map<String, dynamic> toJson() => {
        'codigo': codigo,
        'nome': nome,
        'unidade': unidade,
        'tipo': tipo.name,
        'testPointPadrao': testPointPadrao,
        if (aliases.isNotEmpty) 'aliases': aliases,
        if (testPntSeq != null) 'testPntSeq': testPntSeq,
        if (ultimaLeitura != null) 'ultimaLeitura': ultimaLeitura,
        if (ultimaData != null) 'ultimaData': ultimaData,
        if (meterId != null && meterId!.isNotEmpty) 'meterId': meterId,
        if (meterIdRequired) 'meterIdRequired': true,
        if (parameterType != null && parameterType!.isNotEmpty) 'parameterType': parameterType,
      };

  factory ParametroRds.fromJson(Map<String, dynamic> j) {
    final tipoRaw = (j['tipo'] ?? 'numero').toString();
    final tipoParsed = TipoCampoRds.values.firstWhere(
      (e) => e.name == tipoRaw,
      orElse: () => TipoCampoRds.numero,
    );
    return ParametroRds(
      codigo: (j['codigo'] ?? '').toString(),
      nome: (j['nome'] ?? j['codigo'] ?? '').toString(),
      unidade: (j['unidade'] ?? '*').toString(),
      tipo: tipoParsed,
      testPointPadrao: (j['testPointPadrao'] ?? 'RDS_PRES').toString(),
      aliases: ((j['aliases'] as List?) ?? const []).map((e) => e.toString()).toList(),
      testPntSeq: j['testPntSeq'] == null ? null : int.tryParse('${j['testPntSeq']}'),
      ultimaLeitura: j['ultimaLeitura']?.toString(),
      ultimaData: j['ultimaData']?.toString(),
      meterId: j['meterId']?.toString(),
      meterIdRequired: j['meterIdRequired'] == true,
      parameterType: j['parameterType']?.toString(),
    );
  }
}

class EstacaoPrimordial {
  final String id;
  final String nome;
  final String tagPadrao;
  final String descPadrao;
  final String site;
  final String categoria; // 'primordial' | 'rds_central' | 'rds_periferica' | 'spc' | 'ifs_dinamica'
  final bool sincronizadaIfs;
  final List<ParametroRds> parametros;

  const EstacaoPrimordial({
    required this.id,
    required this.nome,
    required this.tagPadrao,
    required this.descPadrao,
    this.site = 'CGR',
    this.categoria = 'primordial',
    this.sincronizadaIfs = false,
    required this.parametros,
  });

  String get chaveUnica => '${site.trim().toUpperCase()}::${tagPadrao.trim().toUpperCase()}';

  EstacaoPrimordial copyWith({
    String? id,
    String? nome,
    String? tagPadrao,
    String? descPadrao,
    String? site,
    String? categoria,
    bool? sincronizadaIfs,
    List<ParametroRds>? parametros,
  }) =>
      EstacaoPrimordial(
        id: id ?? this.id,
        nome: nome ?? this.nome,
        tagPadrao: tagPadrao ?? this.tagPadrao,
        descPadrao: descPadrao ?? this.descPadrao,
        site: site ?? this.site,
        categoria: categoria ?? this.categoria,
        sincronizadaIfs: sincronizadaIfs ?? this.sincronizadaIfs,
        parametros: parametros ?? this.parametros,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'nome': nome,
        'tagPadrao': tagPadrao,
        'descPadrao': descPadrao,
        'site': site,
        'categoria': categoria,
        'sincronizadaIfs': sincronizadaIfs,
        'parametros': parametros.map((p) => p.toJson()).toList(),
      };

  factory EstacaoPrimordial.fromJson(Map<String, dynamic> j) {
    final paramsRaw = (j['parametros'] as List?) ?? const [];
    return EstacaoPrimordial(
      id: (j['id'] ?? j['tagPadrao'] ?? '').toString(),
      nome: (j['nome'] ?? j['tagPadrao'] ?? '').toString(),
      tagPadrao: (j['tagPadrao'] ?? j['id'] ?? '').toString().toUpperCase(),
      descPadrao: (j['descPadrao'] ?? j['nome'] ?? '').toString(),
      site: (j['site'] ?? 'CGR').toString().toUpperCase(),
      categoria: (j['categoria'] ?? 'ifs_dinamica').toString(),
      sincronizadaIfs: j['sincronizadaIfs'] == true,
      parametros: paramsRaw
          .whereType<Map>()
          .map((e) => ParametroRds.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class ValorParametroRds {
  final String codigo;
  final String valor;
  final bool naoTem;
  final String? meterIdOverride;

  const ValorParametroRds({
    required this.codigo,
    this.valor = '',
    this.naoTem = false,
    this.meterIdOverride,
  });

  ValorParametroRds copyWith({
    String? valor,
    bool? naoTem,
    String? meterIdOverride,
    bool limparMeterId = false,
  }) =>
      ValorParametroRds(
        codigo: codigo,
        valor: valor ?? this.valor,
        naoTem: naoTem ?? this.naoTem,
        meterIdOverride: limparMeterId ? null : (meterIdOverride ?? this.meterIdOverride),
      );

  Map<String, dynamic> toJson() => {
        'codigo': codigo,
        'valor': valor,
        'naoTem': naoTem,
        if (meterIdOverride != null && meterIdOverride!.trim().isNotEmpty)
          'meterIdOverride': meterIdOverride!.trim(),
      };

  factory ValorParametroRds.fromJson(Map<String, dynamic> j) {
    final m = (j['meterIdOverride'] ?? '').toString().trim();
    return ValorParametroRds(
      codigo: (j['codigo'] ?? '').toString(),
      valor: (j['valor'] ?? '').toString(),
      naoTem: j['naoTem'] == true,
      meterIdOverride: m.isNotEmpty ? m : null,
    );
  }
}

class LancamentoRdsOffline {
  final String id;
  final String estacaoId;
  final String estacaoNome;
  final String tagPadrao;
  final String site;
  final String dataHoraIso;
  final String criadoEmIso;
  final String status; // 'pendente' | 'parcial' | 'enviado' | 'cancelado'
  final String ultimoErro;
  final String observacao;
  final Map<String, ValorParametroRds> valores;
  final List<String> enviadosCodigos;
  final List<ParametroRds> parametrosSnapshot;

  /// v3.6.0 (CA-60): `ValuesSeq` do IFS10 de cada parâmetro enviado (chaveParametro → ValuesSeq),
  /// capturado no read-after-write. Permite cancelar a medição exata.
  final Map<String, int> valuesSeqPorChave;

  /// v3.6.0 (CA-60): parâmetros enviados que foram cancelados no IFS10 (marcados `IncorrectReading`).
  final List<String> canceladosCodigos;

  /// Ainda falta mandar algo para o IFS10 (aba Pendentes).
  bool get pendenteEnvio => status != 'enviado' && status != 'cancelado';

  /// Parâmetros já gravados no IFS10 que ainda podem ser cancelados.
  List<String> get chavesCancelaveis {
    final canc = canceladosCodigos.map((e) => e.toUpperCase()).toSet();
    return enviadosCodigos.where((c) => !canc.contains(c.toUpperCase())).toList();
  }

  const LancamentoRdsOffline({
    required this.id,
    required this.estacaoId,
    required this.estacaoNome,
    required this.tagPadrao,
    this.site = 'CGR',
    required this.dataHoraIso,
    required this.criadoEmIso,
    this.status = 'pendente',
    this.ultimoErro = '',
    this.observacao = '',
    required this.valores,
    this.enviadosCodigos = const [],
    this.parametrosSnapshot = const [],
    this.valuesSeqPorChave = const {},
    this.canceladosCodigos = const [],
  });

  LancamentoRdsOffline copyWith({
    String? estacaoId,
    String? estacaoNome,
    String? tagPadrao,
    String? site,
    String? dataHoraIso,
    String? status,
    String? ultimoErro,
    String? observacao,
    Map<String, ValorParametroRds>? valores,
    List<String>? enviadosCodigos,
    List<ParametroRds>? parametrosSnapshot,
    Map<String, int>? valuesSeqPorChave,
    List<String>? canceladosCodigos,
  }) =>
      LancamentoRdsOffline(
        valuesSeqPorChave: valuesSeqPorChave ?? this.valuesSeqPorChave,
        canceladosCodigos: canceladosCodigos ?? this.canceladosCodigos,
        id: id,
        estacaoId: estacaoId ?? this.estacaoId,
        estacaoNome: estacaoNome ?? this.estacaoNome,
        tagPadrao: tagPadrao ?? this.tagPadrao,
        site: site ?? this.site,
        dataHoraIso: dataHoraIso ?? this.dataHoraIso,
        criadoEmIso: criadoEmIso,
        status: status ?? this.status,
        ultimoErro: ultimoErro ?? this.ultimoErro,
        observacao: observacao ?? this.observacao,
        valores: valores ?? this.valores,
        enviadosCodigos: enviadosCodigos ?? this.enviadosCodigos,
        parametrosSnapshot: parametrosSnapshot ?? this.parametrosSnapshot,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'estacaoId': estacaoId,
        'estacaoNome': estacaoNome,
        'tagPadrao': tagPadrao,
        'site': site,
        'dataHoraIso': dataHoraIso,
        'criadoEmIso': criadoEmIso,
        'status': status,
        'ultimoErro': ultimoErro,
        if (observacao.trim().isNotEmpty) 'observacao': observacao.trim(),
        'enviadosCodigos': enviadosCodigos,
        'valores': {for (final e in valores.entries) e.key: e.value.toJson()},
        if (parametrosSnapshot.isNotEmpty)
          'parametrosSnapshot': parametrosSnapshot.map((p) => p.toJson()).toList(),
        if (valuesSeqPorChave.isNotEmpty) 'valuesSeqPorChave': valuesSeqPorChave,
        if (canceladosCodigos.isNotEmpty) 'canceladosCodigos': canceladosCodigos,
      };

  factory LancamentoRdsOffline.fromJson(Map<String, dynamic> j) {
    final rawVals = j['valores'] is Map ? j['valores'] as Map : const {};
    final mapVals = <String, ValorParametroRds>{};
    for (final e in rawVals.entries) {
      if (e.value is Map) {
        mapVals[e.key.toString()] =
            ValorParametroRds.fromJson(Map<String, dynamic>.from(e.value as Map));
      }
    }
    final rawSnap = j['parametrosSnapshot'] is List ? j['parametrosSnapshot'] as List : const [];
    final snap = rawSnap
        .whereType<Map>()
        .map((e) => ParametroRds.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final rawEnv = j['enviadosCodigos'] is List ? j['enviadosCodigos'] as List : const [];
    final rawSeq = j['valuesSeqPorChave'] is Map ? j['valuesSeqPorChave'] as Map : const {};
    final rawCanc = j['canceladosCodigos'] is List ? j['canceladosCodigos'] as List : const [];
    return LancamentoRdsOffline(
      valuesSeqPorChave: {
        for (final e in rawSeq.entries)
          if (int.tryParse('${e.value}') != null) e.key.toString(): int.parse('${e.value}'),
      },
      canceladosCodigos: rawCanc.map((e) => e.toString()).toList(),
      id: (j['id'] ?? '').toString(),
      estacaoId: (j['estacaoId'] ?? '').toString(),
      estacaoNome: (j['estacaoNome'] ?? '').toString(),
      tagPadrao: (j['tagPadrao'] ?? '').toString(),
      site: (j['site'] ?? 'CGR').toString(),
      dataHoraIso: (j['dataHoraIso'] ?? '').toString(),
      criadoEmIso: (j['criadoEmIso'] ?? '').toString(),
      status: (j['status'] ?? 'pendente').toString(),
      ultimoErro: (j['ultimoErro'] ?? '').toString(),
      observacao: (j['observacao'] ?? '').toString(),
      enviadosCodigos: rawEnv.map((e) => e.toString()).toList(),
      valores: mapVals,
      parametrosSnapshot: snap,
    );
  }
}

/// Preserva `enviadosCodigos` dos parâmetros não alterados ao editar um lançamento parcial/enviado,
/// evitando reenvio duplicado para o IFS10.
LancamentoRdsOffline mesclarEdicaoLancamentoRds({
  required LancamentoRdsOffline? anterior,
  required String id,
  required EstacaoPrimordial estacao,
  required String dataHoraIso,
  required Map<String, ValorParametroRds> novosValores,
  String observacao = '',
  Set<String> forcarReenvioChaves = const {},
}) {
  final agoraIso = DateTime.now().toIso8601String();
  final forcarUp = forcarReenvioChaves.map((e) => e.toUpperCase()).toSet();
  final enviadosPreservados = <String>[];

  if (anterior != null && anterior.enviadosCodigos.isNotEmpty) {
    final envAnteriorUp = anterior.enviadosCodigos.map((e) => e.toUpperCase()).toSet();
    for (final p in estacao.parametros) {
      final chave = p.chaveParametro;
      final chaveUp = chave.toUpperCase();
      final codUp = p.codigo.toUpperCase();
      final temDup = estacao.parametros.where((x) => x.codigo.toUpperCase() == codUp).length > 1;
      final estavaEnviado = envAnteriorUp.contains(chaveUp) || (!temDup && envAnteriorUp.contains(codUp));
      if (!estavaEnviado || forcarUp.contains(chaveUp)) continue;

      final vAnt = anterior.valores[chave] ??
          anterior.valores[chaveUp] ??
          (!temDup ? (anterior.valores[p.codigo] ?? anterior.valores[codUp]) : null);
      final vNovo = novosValores[chave];
      if (vAnt == null || vNovo == null) continue;
      if (vAnt.naoTem == vNovo.naoTem &&
          vAnt.valor.trim() == vNovo.valor.trim() &&
          !vNovo.naoTem &&
          vNovo.valor.trim().isNotEmpty) {
        enviadosPreservados.add(chave);
      }
    }
  }

  final rascunho = LancamentoRdsOffline(
    id: id,
    estacaoId: estacao.id,
    estacaoNome: estacao.nome,
    tagPadrao: estacao.tagPadrao,
    site: estacao.site,
    dataHoraIso: dataHoraIso,
    criadoEmIso: anterior?.criadoEmIso ?? agoraIso,
    status: 'pendente',
    ultimoErro: '',
    observacao: observacao.trim(),
    valores: novosValores,
    enviadosCodigos: enviadosPreservados,
    parametrosSnapshot: estacao.parametros,
    valuesSeqPorChave: {
      for (final k in enviadosPreservados)
        if (anterior?.valuesSeqPorChave[k] != null) k: anterior!.valuesSeqPorChave[k]!,
    },
  );

  final faltantes = itensProntosParaEnvio(rascunho, estacao: estacao);
  final statusCalculado = faltantes.isEmpty && enviadosPreservados.isNotEmpty
      ? 'enviado'
      : (enviadosPreservados.isNotEmpty ? 'parcial' : 'pendente');

  return rascunho.copyWith(status: statusCalculado);
}

// ==================== DICIONÁRIO DE PARÂMETROS & INFERÊNCIA ====================

const Map<String, ParametroRds> kDicionarioParametrosRds = {
  'EN_EL': ParametroRds(codigo: 'EN_EL', nome: 'Leitura de Energia (kWh)', unidade: 'kWh', aliases: ['LEL']),
  'P_ENT': ParametroRds(codigo: 'P_ENT', nome: 'Pressão na Entrada', unidade: 'Kgf/cm²', aliases: ['PENT', '21PEN', '22PEN']),
  'T_ENT': ParametroRds(codigo: 'T_ENT', nome: 'Temperatura na Entrada', unidade: '°C', aliases: ['TENT']),
  'P_TA': ParametroRds(codigo: 'P_TA', nome: 'Pressão no Tramo A (TA)', unidade: 'Kgf/cm²', aliases: ['PTA']),
  'P_TB': ParametroRds(codigo: 'P_TB', nome: 'Pressão no Tramo B (TB)', unidade: 'Kgf/cm²', aliases: ['PTB']),
  'XVTA': ParametroRds(codigo: 'XVTA', nome: 'Válvula XV (TA)', unidade: '*', tipo: TipoCampoRds.valvula, aliases: ['XVA', '21XVA']),
  'XVTB': ParametroRds(codigo: 'XVTB', nome: 'Válvula XV (TB)', unidade: '*', tipo: TipoCampoRds.valvula, aliases: ['XVB', '22XVB']),
  'S_A': ParametroRds(codigo: 'S_A', nome: 'Válvula CIOPS / SIOP A', unidade: '*', tipo: TipoCampoRds.valvula, aliases: ['CIOPS', 'SOP']),
  'S_B': ParametroRds(codigo: 'S_B', nome: 'Válvula SIOP B', unidade: '*', tipo: TipoCampoRds.valvula),
  'PSAI': ParametroRds(codigo: 'PSAI', nome: 'Pressão na Saída', unidade: 'Kgf/cm²', aliases: ['P_SAI', '21PS', '22PS']),
  'T_SAI': ParametroRds(codigo: 'T_SAI', nome: 'Temperatura na Saída', unidade: '°C', aliases: ['TSAI', '21TS', '22TS']),
  'MTER': ParametroRds(codigo: 'MTER', nome: 'Medidor Thermal (Flow)', unidade: 'm³/h', aliases: ['LER', 'M_MED']),
  'TELEM': ParametroRds(codigo: 'TELEM', nome: 'Telemetria (1=Sim / 0=Não)', unidade: '*', tipo: TipoCampoRds.binario),
  'P_AÇ': ParametroRds(codigo: 'P_AÇ', nome: 'Pressão no Ramal Aço', unidade: 'Kgf/cm²', aliases: ['P_AC']),
  'ODOR': ParametroRds(codigo: 'ODOR', nome: 'Cheiro / Odor (2=Forte, 1=Mod, 0=Fraco)', unidade: '*', tipo: TipoCampoRds.odor, testPointPadrao: 'I.ODOR', aliases: ['ODR']),
  'C_TBM': ParametroRds(codigo: 'C_TBM', nome: 'TBM COG 3min', unidade: 'mg/m3', testPointPadrao: 'I.ODOR'),
  'C_THT': ParametroRds(codigo: 'C_THT', nome: 'THT COG 3min', unidade: 'mg/m3'),
  'NIVEL': ParametroRds(codigo: 'NIVEL', nome: 'Nível de Odorante', unidade: 'L', aliases: ['ODR']),
  'P_TAN': ParametroRds(codigo: 'P_TAN', nome: 'Pressão Tanque Odorante', unidade: 'Kgf/cm²'),
  'P_NIT': ParametroRds(codigo: 'P_NIT', nome: 'Cilindro / Injeção de Nitrogênio', unidade: 'Kgf/cm²', aliases: ['NITR', 'PNIT']),
  'P_BOM': ParametroRds(codigo: 'P_BOM', nome: 'Pressão na Bomba', unidade: 'Kgf/cm²'),
  'M_MED': ParametroRds(codigo: 'M_MED', nome: 'Índice Medidor (INDEX)', unidade: 'm3', aliases: ['INDEX', 'LER']),
  'M_INS': ParametroRds(codigo: 'M_INS', nome: 'Medição Instantânea', unidade: 'mg/h'),
  'POTY': ParametroRds(codigo: 'POTY', nome: 'Potenciômetro (fixo)', unidade: 'V'),
  'A_EE': ParametroRds(codigo: 'A_EE', nome: 'Al. Energ. Elét. (1=OK / 0=Não OK)', unidade: '*', tipo: TipoCampoRds.binario),
  'PMED': ParametroRds(codigo: 'PMED', nome: 'Pressão de Medição - CV', unidade: 'Kgf/cm²', aliases: ['21PME', '22PME']),
  'T_MED': ParametroRds(codigo: 'T_MED', nome: 'Temperatura de Medição - CV', unidade: '°C', aliases: ['21TCV', '22TCV']),
  'V_COR': ParametroRds(codigo: 'V_COR', nome: 'Leitura Volume Corrigido', unidade: 'm3', aliases: ['21COR', '22COR']),
  'V_NCO': ParametroRds(codigo: 'V_NCO', nome: 'Leitura Volume Não-Corrigido', unidade: 'm3', aliases: ['21NCO', '22NCO']),
  '%NO': ParametroRds(codigo: '%NO', nome: 'Porcentagem do Nível de Óleo', unidade: '%'),
  'TB': ParametroRds(codigo: 'TB', nome: 'Tensão da Bateria', unidade: 'V', aliases: ['21TV', '22TV']),
  'ME_OP': ParametroRds(codigo: 'ME_OP', nome: 'Medidor operando (1=Sim / 0=Não)', unidade: '*', tipo: TipoCampoRds.binario),
  'IOG': ParametroRds(codigo: 'IOG', nome: 'Intensidade Odor Gás (1=Forte / 0=Fraco)', unidade: '*', tipo: TipoCampoRds.binario),
  'SOP': ParametroRds(codigo: 'SOP', nome: 'Válvula SOP / SIOP (1=Ab / 0=Fec)', unidade: '*', tipo: TipoCampoRds.valvula),
  '2-1LM': ParametroRds(codigo: '2-1LM', nome: 'ADM21 - Leitura Index Medidor', unidade: 'm3'),
  '2-2LM': ParametroRds(codigo: '2-2LM', nome: 'ADM22 - Leitura Index Medidor', unidade: 'm3'),
  '21COR': ParametroRds(codigo: '21COR', nome: 'ADM21 - Volume Corrigido CV', unidade: 'm3'),
  '21NCO': ParametroRds(codigo: '21NCO', nome: 'ADM21 - Volume Não-Corrigido CV', unidade: 'm3'),
  '21PEN': ParametroRds(codigo: '21PEN', nome: 'ADM21 - Pressão de Entrada', unidade: 'Kgf/cm²'),
  '21PME': ParametroRds(codigo: '21PME', nome: 'ADM21 - Pressão de Medição CV', unidade: 'Kgf/cm²'),
  '21PS': ParametroRds(codigo: '21PS', nome: 'ADM21 - Pressão de Saída', unidade: 'Kgf/cm²'),
  '21TCV': ParametroRds(codigo: '21TCV', nome: 'ADM21 - Temperatura Medição CV', unidade: '°C'),
  '21TS': ParametroRds(codigo: '21TS', nome: 'ADM21 - Temperatura de Saída', unidade: '°C'),
  '21TV': ParametroRds(codigo: '21TV', nome: 'ADM21 - Tensão Bateria CV', unidade: 'V'),
  '21XVA': ParametroRds(codigo: '21XVA', nome: 'ADM21 - Válvula XV A', unidade: '*', tipo: TipoCampoRds.valvula),
  '22COR': ParametroRds(codigo: '22COR', nome: 'ADM22 - Volume Corrigido CV', unidade: 'm3'),
  '22NCO': ParametroRds(codigo: '22NCO', nome: 'ADM22 - Volume Não-Corrigido CV', unidade: 'm3'),
  '22PEN': ParametroRds(codigo: '22PEN', nome: 'ADM22 - Pressão de Entrada', unidade: 'Kgf/cm²'),
  '22PME': ParametroRds(codigo: '22PME', nome: 'ADM22 - Pressão de Medição CV', unidade: 'Kgf/cm²'),
  '22PS': ParametroRds(codigo: '22PS', nome: 'ADM22 - Pressão de Saída', unidade: 'Kgf/cm²'),
  '22TCV': ParametroRds(codigo: '22TCV', nome: 'ADM22 - Temperatura Medição CV', unidade: '°C'),
  '22TS': ParametroRds(codigo: '22TS', nome: 'ADM22 - Temperatura de Saída', unidade: '°C'),
  '22TV': ParametroRds(codigo: '22TV', nome: 'ADM22 - Tensão Bateria CV', unidade: 'V'),
  '22XVB': ParametroRds(codigo: '22XVB', nome: 'ADM22 - Válvula XV B', unidade: '*', tipo: TipoCampoRds.valvula),
  'PTMAX': ParametroRds(codigo: 'PTMAX', nome: 'Potencial Máximo', unidade: 'V', testPointPadrao: 'PONTO DE TESTE'),
  'PTMIN': ParametroRds(codigo: 'PTMIN', nome: 'Potencial Mínimo', unidade: 'V', testPointPadrao: 'PONTO DE TESTE'),
  'PTPRE': ParametroRds(codigo: 'PTPRE', nome: 'Potencial Regulado', unidade: 'V', testPointPadrao: 'PONTO DE TESTE'),
  'PTCA': ParametroRds(codigo: 'PTCA', nome: 'Potencial Corrente Alternada', unidade: 'V', testPointPadrao: 'PONTO DE TESTE'),
  'FREQ': ParametroRds(codigo: 'FREQ', nome: 'Frequência lida em VCA', unidade: 'Hz', testPointPadrao: 'MPP'),
  '%LEL': ParametroRds(codigo: '%LEL', nome: 'Limite inferior de explosividade', unidade: '%', testPointPadrao: 'LEL'),
  'ST': ParametroRds(codigo: 'ST', nome: 'Aberto (1) ou Fechado (0)', unidade: '*', tipo: TipoCampoRds.valvula, testPointPadrao: 'STATUS'),
  'CADEA': ParametroRds(codigo: 'CADEA', nome: 'Cadeado ok e aplic.de grafite?', unidade: '*', tipo: TipoCampoRds.binario, testPointPadrao: 'INSP'),
  'LIMP': ParametroRds(codigo: 'LIMP', nome: 'Válvula com barro/ inundada?', unidade: '*', tipo: TipoCampoRds.binario, testPointPadrao: 'INSP'),
  'MANOB': ParametroRds(codigo: 'MANOB', nome: 'Executado manobra parcial?', unidade: '*', tipo: TipoCampoRds.binario, testPointPadrao: 'INSP'),
  'PLTAG': ParametroRds(codigo: 'PLTAG', nome: 'Tem plaqueta de TAG?', unidade: '*', tipo: TipoCampoRds.binario, testPointPadrao: 'INSP'),
  'ENCO': ParametroRds(codigo: 'ENCO', nome: 'Válvula encoberta/recapeada?', unidade: '*', tipo: TipoCampoRds.binario, testPointPadrao: 'INSP'),
  'PROB': ParametroRds(codigo: 'PROB', nome: 'Problema de acionamento?', unidade: '*', tipo: TipoCampoRds.binario, testPointPadrao: 'INSP'),
  'VAZG': ParametroRds(codigo: 'VAZG', nome: 'Válvula com vazamento de gás?', unidade: '*', tipo: TipoCampoRds.binario, testPointPadrao: 'INSP'),
  'VAZE': ParametroRds(codigo: 'VAZE', nome: 'Constatado vazamento na estação?', unidade: '*', tipo: TipoCampoRds.binario, testPointPadrao: 'INSP'),
  'COE': ParametroRds(codigo: 'COE', nome: 'Completado óleo do medidor?', unidade: '*', tipo: TipoCampoRds.binario, testPointPadrao: 'INSP'),
  'LIMPE': ParametroRds(codigo: 'LIMPE', nome: 'Estação foi lavada?', unidade: '*', tipo: TipoCampoRds.binario, testPointPadrao: 'INSP'),
  'SIT': ParametroRds(codigo: 'SIT', nome: 'Situação: (1) ok (0) não ok', unidade: '*', tipo: TipoCampoRds.binario, testPointPadrao: 'RDS_TLG'),
  'ENERG': ParametroRds(codigo: 'ENERG', nome: 'Energia: OK(1) - NÃO OK (0)', unidade: '*', tipo: TipoCampoRds.binario, testPointPadrao: 'RDS_TLG'),
  'SI_RA': ParametroRds(codigo: 'SI_RA', nome: 'SIOP red. A: Aberto (1) ou Fechado (0)', unidade: '*', tipo: TipoCampoRds.valvula, testPointPadrao: 'RDS_TLG'),
  'SI_RB': ParametroRds(codigo: 'SI_RB', nome: 'SIOP red. B: Aberto (1) ou Fechado (0)', unidade: '*', tipo: TipoCampoRds.valvula, testPointPadrao: 'RDS_TLG'),
  'S_U': ParametroRds(codigo: 'S_U', nome: 'SIOP Util A: Aberto (1) ou Fechado (0)', unidade: '*', tipo: TipoCampoRds.valvula, testPointPadrao: 'RDS_TLG'),
  'V_BA': ParametroRds(codigo: 'V_BA', nome: 'Válv. de bloq. A: Aberta (1) ou Fechada (0)', unidade: '*', tipo: TipoCampoRds.valvula, testPointPadrao: 'RDS_TLG'),
  'V_BB': ParametroRds(codigo: 'V_BB', nome: 'Válv. de bloq. B: Aberta (1) ou Fechada (0)', unidade: '*', tipo: TipoCampoRds.valvula, testPointPadrao: 'RDS_TLG'),
  'V_BU': ParametroRds(codigo: 'V_BU', nome: 'Válv. bloq. Util: Aberta (1) ou Fechada (0)', unidade: '*', tipo: TipoCampoRds.valvula, testPointPadrao: 'RDS_TLG'),
};

TipoCampoRds _inferirTipoCampoRds(String codUpper, String? nomeIfs) {
  if (codUpper == 'ODOR') return TipoCampoRds.odor;
  if (const {
        'ST',
        'XVTA',
        'XVTB',
        '21XVA',
        '22XVB',
        'S_A',
        'S_B',
        'SOP',
        'SI_RA',
        'SI_RB',
        'S_U',
        'V_BA',
        'V_BB',
        'V_BU',
      }.contains(codUpper) ||
      codUpper.contains('XV')) {
    return TipoCampoRds.valvula;
  }
  final nLow = (nomeIfs ?? '').trim().toLowerCase();
  final ehEstadoAbertoFechado =
      (nLow.contains('abert') || nLow.contains('aber.') || nLow.contains('ab (1)')) &&
          (nLow.contains('fech') || nLow.contains('fec'));
  if (ehEstadoAbertoFechado) {
    return TipoCampoRds.valvula;
  }
  if (const {
        'TELEM',
        'ME_OP',
        'A_EE',
        'IOG',
        'CADEA',
        'LIMP',
        'LIMPE',
        'MANOB',
        'PLTAG',
        'ENCO',
        'PROB',
        'VAZG',
        'VAZE',
        'COE',
        'SIT',
        'ENERG',
      }.contains(codUpper) ||
      nLow.endsWith('?') ||
      nLow.contains('sim (1)') ||
      nLow.contains('sim(1)') ||
      nLow.contains('(1) ok') ||
      nLow.contains('ok(1)')) {
    return TipoCampoRds.binario;
  }
  return TipoCampoRds.numero;
}

ParametroRds inferirParametroRds({
  required String codigo,
  String? nomeIfs,
  String? unidadeIfs,
  String? testPointId,
  int? testPntSeq,
  String? ultimaLeitura,
  String? ultimaData,
  String? meterId,
  bool meterIdRequired = false,
  String? parameterType,
}) {
  final codUpper = codigo.trim().toUpperCase();
  final base = kDicionarioParametrosRds[codUpper];
  final tp = (testPointId != null && testPointId.trim().isNotEmpty)
      ? testPointId.trim()
      : (base?.testPointPadrao ?? 'RDS_PRES');
  final nomeLimpo = (nomeIfs != null && nomeIfs.trim().isNotEmpty)
      ? nomeIfs.trim()
      : (base?.nome ?? codUpper);
  final unLimpa = (unidadeIfs != null && unidadeIfs.trim().isNotEmpty)
      ? unidadeIfs.trim()
      : (base?.unidade ?? '*');
  final tipo = base?.tipo ?? _inferirTipoCampoRds(codUpper, nomeIfs);
  return ParametroRds(
    codigo: codUpper,
    nome: nomeLimpo,
    unidade: unLimpa,
    tipo: tipo,
    testPointPadrao: tp,
    aliases: base?.aliases ?? const [],
    testPntSeq: testPntSeq,
    ultimaLeitura: ultimaLeitura,
    ultimaData: ultimaData,
    meterId: (meterId != null && meterId.trim().isNotEmpty) ? meterId.trim() : null,
    meterIdRequired: meterIdRequired,
    parameterType: (parameterType != null && parameterType.trim().isNotEmpty)
        ? parameterType.trim()
        : null,
  );
}

ParametroRds _p(String cod, {String? unidadeOverride, String? testPointPadrao}) {
  final base = kDicionarioParametrosRds[cod]!;
  return base.copyWith(
    unidade: unidadeOverride ?? base.unidade,
    testPointPadrao: testPointPadrao ?? base.testPointPadrao,
  );
}

// ==================== ESTACOES PRIMORDIAIS (6 OFICIAIS) ====================

final List<ParametroRds> _paramsErp = [
  _p('EN_EL'),
  _p('P_ENT'),
  _p('T_ENT'),
  _p('P_TA'),
  _p('P_TB'),
  _p('XVTA'),
  _p('XVTB'),
  _p('PSAI'),
  _p('T_SAI'),
  _p('MTER'),
  _p('TELEM'),
];

final List<ParametroRds> _paramsErsPadrao = [
  _p('EN_EL'),
  _p('P_ENT'),
  _p('T_ENT'),
  _p('P_TA'),
  _p('P_TB'),
  _p('XVTA'),
  _p('XVTB'),
  _p('PSAI'),
  _p('T_SAI'),
  _p('TELEM'),
];

final List<ParametroRds> _paramsErs4 = [
  _p('EN_EL'),
  _p('P_ENT'),
  _p('T_ENT'),
  _p('P_TA'),
  _p('P_TB'),
  _p('XVTA'),
  _p('XVTB'),
  _p('S_A'),
  _p('S_B'),
  _p('PSAI'),
  _p('T_SAI'),
  _p('TELEM'),
];

final List<ParametroRds> _paramsErs3 = [
  _p('EN_EL'),
  _p('P_ENT'),
  _p('T_ENT'),
  _p('P_AÇ'),
  _p('XVTA'),
  _p('XVTB'),
  _p('S_A'),
  _p('S_B'),
  _p('P_TA'),
  _p('P_TB'),
  _p('PSAI'),
  _p('T_SAI'),
  _p('ODOR', testPointPadrao: 'I.ODOR'),
  _p('C_TBM', testPointPadrao: 'I.ODOR'),
  _p('C_THT'),
  _p('TELEM'),
];

final List<ParametroRds> _paramsUo = [
  _p('A_EE'),
  _p('EN_EL'),
  _p('M_INS'),
  _p('M_MED'),
  _p('NIVEL'),
  _p('PSAI'),
  _p('P_BOM'),
  _p('P_ENT'),
  _p('P_NIT'),
  _p('P_TAN'),
  _p('T_ENT'),
  _p('T_SAI'),
  _p('POTY'),
  _p('TELEM'),
];

/// Parâmetros padrão genéricos de estação cliente/posto para criação dinâmica offline.
final List<ParametroRds> kParamsClienteRdsPadrao = [
  _p('P_ENT'),
  _p('PSAI'),
  _p('T_SAI'),
  _p('M_MED'),
  _p('PMED'),
  _p('T_MED'),
  _p('V_COR'),
  _p('V_NCO'),
  _p('%NO'),
  _p('TB'),
  _p('TELEM'),
];

/// As 6 estações primordiais abertas na planilha / RDS de campo.
final List<EstacaoPrimordial> kEstacoesPrimordiais = [
  EstacaoPrimordial(
    id: 'CGR1-ERP',
    nome: 'ERP (Estação Redutora Primária)',
    tagPadrao: 'CGR1-ERP',
    descPadrao: 'ESTAÇÃO DE REDUÇÃO PRIMÁRIA',
    categoria: 'primordial',
    parametros: _paramsErp,
  ),
  EstacaoPrimordial(
    id: 'CGR2-ERS4',
    nome: 'ERS 4 (Dentro da ERP)',
    tagPadrao: 'CGR2-ERS4',
    descPadrao: 'ESTAÇÃO DE REDUÇÃO SECUNDÁRIA (DENTRO DA ERP)',
    categoria: 'primordial',
    parametros: _paramsErs4,
  ),
  EstacaoPrimordial(
    id: 'CGR2-ERS1',
    nome: 'UFMS (ERS 1)',
    tagPadrao: 'CGR2-ERS1',
    descPadrao: 'ESTAÇÃO DE REDUÇÃO SECUNDÁRIA - UFMS',
    categoria: 'primordial',
    parametros: _paramsErsPadrao,
  ),
  EstacaoPrimordial(
    id: 'CGR2-ERS2',
    nome: 'RITA VIEIRA (ERS 2)',
    tagPadrao: 'CGR2-ERS2',
    descPadrao: 'ESTAÇÃO DE REDUÇÃO SECUNDÁRIA - RITA VIEIRA',
    categoria: 'primordial',
    parametros: _paramsErsPadrao,
  ),
  EstacaoPrimordial(
    id: 'CGR1-UO',
    nome: 'UO / VO (Unidade de Odorização)',
    tagPadrao: 'CGR1-UO',
    descPadrao: 'UNIDADE DE ODORIZAÇÃO',
    categoria: 'primordial',
    parametros: _paramsUo,
  ),
  EstacaoPrimordial(
    id: 'CGR2-ERS3',
    nome: 'ERS 3 (Indubrasil)',
    tagPadrao: 'CGR2-ERS3',
    descPadrao: 'ESTAÇÃO DE REDUÇÃO SECUNDÁRIA - INDUBRASIL',
    categoria: 'primordial',
    parametros: _paramsErs3,
  ),
];

// ==================== CATÁLOGO COMPLEMENTAR EXTERNALIZADO (assets/data/estacoes_base.json) ====================
List<EstacaoPrimordial> get kOutrasEstacoesRds => CatalogoEstacoesData.outrasEstacoesRds;

List<EstacaoPrimordial> get kPontosSpcBase => CatalogoEstacoesData.pontosSpcBase;

/// Catálogo completo offline embutido (6 Primordiais + 21 RDS Central/Periférica + 45 Pontos SPC = 72).
List<EstacaoPrimordial> get kTodasEstacoesRdsBase => [
      ...kEstacoesPrimordiais,
      ...kOutrasEstacoesRds,
      ...kPontosSpcBase,
    ];

// ==================== BUSCA, MERGE E RESOLUÇÃO DINÂMICA ====================

String normalizarTextoBuscaRds(String s) {
  const mapaAcentos = {
    'á': 'a',
    'à': 'a',
    'â': 'a',
    'ã': 'a',
    'ä': 'a',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'í': 'i',
    'ì': 'i',
    'î': 'i',
    'ï': 'i',
    'ó': 'o',
    'ò': 'o',
    'ô': 'o',
    'õ': 'o',
    'ö': 'o',
    'ú': 'u',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ç': 'c',
    'ñ': 'n',
  };
  final lower = s.toLowerCase().trim();
  final sb = StringBuffer();
  for (var i = 0; i < lower.length; i++) {
    final ch = lower[i];
    sb.write(mapaAcentos[ch] ?? ch);
  }
  return sb.toString();
}

EstacaoPrimordial? estacaoPrimordialPorId(String id) {
  final upper = id.trim().toUpperCase();
  if (upper.isEmpty) return null;
  for (final e in kTodasEstacoesRdsBase) {
    if (e.id.toUpperCase() == upper || e.tagPadrao.toUpperCase() == upper) return e;
  }
  return null;
}

List<ParametroRds> _mesclarListaParametros(
  List<ParametroRds> baseParams,
  List<ParametroRds> extrasParams,
) {
  final lista = <ParametroRds>[];

  for (final p in baseParams) {
    final codUp = p.codigo.trim().toUpperCase();
    if (codUp.isEmpty) continue;
    final idxExist = lista.indexWhere((x) {
      if (x.codigo.trim().toUpperCase() != codUp) return false;
      if (p.testPntSeq != null && x.testPntSeq != null) {
        return p.testPntSeq == x.testPntSeq;
      }
      return p.testPntSeq == null && x.testPntSeq == null;
    });
    if (idxExist >= 0) {
      lista[idxExist] = p;
    } else {
      lista.add(p);
    }
  }

  for (final p in extrasParams) {
    final codUp = p.codigo.trim().toUpperCase();
    if (codUp.isEmpty) continue;

    var idx = -1;
    if (p.testPntSeq != null) {
      idx = lista.indexWhere(
        (x) => x.codigo.trim().toUpperCase() == codUp && x.testPntSeq == p.testPntSeq,
      );
      if (idx < 0) {
        idx = lista.indexWhere(
          (x) => x.codigo.trim().toUpperCase() == codUp && x.testPntSeq == null,
        );
      }
    } else {
      idx = lista.indexWhere((x) => x.codigo.trim().toUpperCase() == codUp);
    }

    if (idx < 0) {
      lista.add(p);
    } else {
      final atual = lista[idx];
      lista[idx] = atual.copyWith(
        testPointPadrao: p.testPointPadrao.isNotEmpty ? p.testPointPadrao : atual.testPointPadrao,
        testPntSeq: p.testPntSeq ?? atual.testPntSeq,
        unidade: (atual.unidade == '*' && p.unidade != '*') ? p.unidade : atual.unidade,
        ultimaLeitura: p.ultimaLeitura ?? atual.ultimaLeitura,
        ultimaData: p.ultimaData ?? atual.ultimaData,
      );
    }
  }
  return lista;
}

/// Mescla o catálogo base com estações sincronizadas do IFS10 mantendo nomes amigáveis e prioridades.
List<EstacaoPrimordial> mesclarCatalogoEstacoes(
  List<EstacaoPrimordial> base,
  List<EstacaoPrimordial> extrasIfs,
) {
  final mapa = <String, EstacaoPrimordial>{};
  final ordemBase = <String>[];

  for (final b in base) {
    final k = b.chaveUnica;
    if (!mapa.containsKey(k)) ordemBase.add(k);
    mapa[k] = b;
  }

  final novas = <EstacaoPrimordial>[];
  for (final ex in extrasIfs) {
    final k = ex.chaveUnica;
    final existente = mapa[k];
    if (existente != null) {
      final paramsMerged = _mesclarListaParametros(existente.parametros, ex.parametros);
      final temDescMelhor =
          (existente.descPadrao.trim().isEmpty || existente.descPadrao == existente.tagPadrao) &&
              ex.descPadrao.trim().isNotEmpty;
      mapa[k] = existente.copyWith(
        descPadrao: temDescMelhor ? ex.descPadrao : existente.descPadrao,
        sincronizadaIfs: existente.sincronizadaIfs || ex.sincronizadaIfs,
        parametros: paramsMerged,
      );
    } else {
      novas.add(ex);
    }
  }

  // Deduplica novas caso haja repetição na lista extrasIfs
  final novasDedup = <String, EstacaoPrimordial>{};
  for (final n in novas) {
    final k = n.chaveUnica;
    final prev = novasDedup[k];
    if (prev == null || n.parametros.length > prev.parametros.length) {
      novasDedup[k] = n;
    }
  }

  final novasOrdenadas = novasDedup.values.toList()
    ..sort((a, b) {
      final s = a.site.compareTo(b.site);
      return s != 0 ? s : a.tagPadrao.compareTo(b.tagPadrao);
    });

  return [
    for (final k in ordemBase) mapa[k]!,
    ...novasOrdenadas,
  ];
}

int _scoreMatchEstacao(EstacaoPrimordial e, List<String> tokens) {
  if (tokens.isEmpty) return 1;
  final tag = normalizarTextoBuscaRds(e.tagPadrao);
  final nome = normalizarTextoBuscaRds(e.nome);
  final desc = normalizarTextoBuscaRds(e.descPadrao);
  final site = normalizarTextoBuscaRds(e.site);
  final combinado = '$tag $nome $desc $site';

  for (final tk in tokens) {
    if (!combinado.contains(tk)) return -1;
  }

  final joined = tokens.join(' ');
  if (tag == joined) return 1000;
  if (tag.startsWith(joined)) return 750;
  if (nome.startsWith(joined)) return 550;
  if (tag.contains(joined)) return 350;
  if (nome.contains(joined)) return 250;
  return 100;
}

List<EstacaoPrimordial> filtrarEstacoesRds({
  required List<EstacaoPrimordial> catalogo,
  required String query,
  String filtroCategoria = 'todas', // 'todas' | 'primordial' | 'rds' | 'spc' | 'ifs'
}) {
  Iterable<EstacaoPrimordial> base = catalogo;
  switch (filtroCategoria) {
    case 'primordial':
      base = base.where((e) => e.categoria == 'primordial');
      break;
    case 'rds':
      base = base.where(
        (e) =>
            e.categoria == 'primordial' ||
            e.categoria == 'rds_central' ||
            e.categoria == 'rds_periferica',
      );
      break;
    case 'spc':
      base = base.where((e) => e.categoria == 'spc');
      break;
    case 'ifs':
      base = base.where((e) => e.sincronizadaIfs || e.categoria == 'ifs_dinamica');
      break;
    default:
      break;
  }

  final normQuery = normalizarTextoBuscaRds(query);
  if (normQuery.isEmpty) {
    return base.toList();
  }

  final tokens = normQuery.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
  final ranqueados = <({EstacaoPrimordial est, int score, int ordemOrig})>[];
  var idx = 0;
  for (final e in base) {
    final sc = _scoreMatchEstacao(e, tokens);
    if (sc >= 0) {
      ranqueados.add((est: e, score: sc, ordemOrig: idx));
    }
    idx++;
  }
  ranqueados.sort((a, b) {
    final d = b.score.compareTo(a.score);
    return d != 0 ? d : a.ordemOrig.compareTo(b.ordemOrig);
  });
  return [for (final item in ranqueados) item.est];
}

/// Resolve uma estação em múltiplas fontes (extras sincronizados -> catálogo base -> snapshot/dinâmica).
/// Quando [permitirFallbackRdsPadrao] for `false`, objetos desconhecidos retornam `parametros: []`
/// em vez de receberem o template falso de cliente RDS (`P_ENT`, `M_MED`, `%NO`, ...).
EstacaoPrimordial resolverEstacaoRds(
  String estacaoId, {
  List<EstacaoPrimordial> catalogoExtras = const [],
  String? site,
  String? nomeFallback,
  String? tagFallback,
  List<ParametroRds>? parametrosSnapshot,
  bool permitirFallbackRdsPadrao = true,
}) {
  final idNorm = estacaoId.trim().toUpperCase();
  final tagNorm = (tagFallback != null && tagFallback.trim().isNotEmpty)
      ? tagFallback.trim().toUpperCase()
      : idNorm;
  final siteNorm = (site != null && site.trim().isNotEmpty) ? site.trim().toUpperCase() : 'CGR';

  for (final ex in catalogoExtras) {
    final bateTag = ex.id.toUpperCase() == idNorm || ex.tagPadrao.toUpperCase() == tagNorm;
    if (bateTag && (site == null || site.trim().isEmpty || ex.site.toUpperCase() == siteNorm)) {
      if (parametrosSnapshot != null && parametrosSnapshot.isNotEmpty) {
        return ex.copyWith(parametros: _mesclarListaParametros(ex.parametros, parametrosSnapshot));
      }
      return ex;
    }
  }

  final base = estacaoPrimordialPorId(tagNorm) ?? estacaoPrimordialPorId(idNorm);
  if (base != null && (site == null || site.trim().isEmpty || base.site.toUpperCase() == siteNorm)) {
    if (parametrosSnapshot != null && parametrosSnapshot.isNotEmpty) {
      return base.copyWith(parametros: _mesclarListaParametros(base.parametros, parametrosSnapshot));
    }
    return base;
  }

  final paramsFinais = (parametrosSnapshot != null && parametrosSnapshot.isNotEmpty)
      ? parametrosSnapshot
      : (permitirFallbackRdsPadrao ? kParamsClienteRdsPadrao : const <ParametroRds>[]);
  final nomeFinal = (nomeFallback != null && nomeFallback.trim().isNotEmpty)
      ? nomeFallback.trim()
      : tagNorm;

  return EstacaoPrimordial(
    id: idNorm.isNotEmpty ? idNorm : tagNorm,
    nome: nomeFinal,
    tagPadrao: tagNorm.isNotEmpty ? tagNorm : idNorm,
    descPadrao: nomeFinal,
    site: siteNorm,
    categoria: 'ifs_dinamica',
    sincronizadaIfs: false,
    parametros: paramsFinais,
  );
}

final Set<String> _kCodigosFallbackRdsPadrao =
    kParamsClienteRdsPadrao.map((p) => p.codigo.trim().toUpperCase()).toSet();

/// Saneia parâmetros cacheados de objetos dinâmicos (`ifs_dinamica`):
/// 1) Re-infere `tipo` para corrigir caches antigos onde `LIMP` ficou `valvula` ou `CADEA` ficou `numero`;
/// 2) Remove parâmetros placeholder de fallback (`testPntSeq == null` em `RDS_PRES`) quando já existem
///    parâmetros reais do IFS10 (`testPntSeq != null`) ou quando [removerFallbackRds] é `true` (não-RDS).
EstacaoPrimordial sanitizarParametrosEstacaoDinamica(
  EstacaoPrimordial est, {
  bool removerFallbackRds = false,
}) {
  var filtrados = est.parametros;
  if (est.categoria == 'ifs_dinamica' && filtrados.isNotEmpty) {
    final reais = filtrados.where((p) => p.testPntSeq != null).toList();
    if (reais.isNotEmpty) {
      final tinhaPlaceholder = reais.length != filtrados.length &&
          filtrados.any(
            (p) =>
                p.testPntSeq == null &&
                p.testPointPadrao.toUpperCase() == 'RDS_PRES' &&
                _kCodigosFallbackRdsPadrao.contains(p.codigo.toUpperCase()),
          );
      if (tinhaPlaceholder || removerFallbackRds) {
        filtrados = reais;
      }
    } else if (removerFallbackRds) {
      final apenasFallbackRds = filtrados.every(
        (p) =>
            p.testPointPadrao.toUpperCase() == 'RDS_PRES' &&
            _kCodigosFallbackRdsPadrao.contains(p.codigo.toUpperCase()),
      );
      if (apenasFallbackRds) {
        filtrados = const <ParametroRds>[];
      }
    }
  }

  final reInferidos = [
    for (final p in filtrados)
      p.copyWith(
        tipo: inferirParametroRds(
          codigo: p.codigo,
          nomeIfs: p.nome,
          unidadeIfs: p.unidade,
          testPointId: p.testPointPadrao,
        ).tipo,
      ),
  ];

  return est.copyWith(parametros: reInferidos);
}

/// Converte texto decimal com vírgula ou ponto (e milhar PT-BR/US opcional) para double finito válido.
double? normalizarValorMedida(String raw) {
  var s = raw.trim().replaceFirstMapped(RegExp(r'^([+-])\s+'), (m) => m.group(1)!);
  if (s.isEmpty) return null;
  if (s.contains(',') && s.contains('.')) {
    final idxComma = s.lastIndexOf(',');
    final idxDot = s.lastIndexOf('.');
    if (idxComma > idxDot) {
      if (!RegExp(r'^[+-]?\d{1,3}(\.\d{3})+,\d+$').hasMatch(s)) return null;
      s = s.replaceAll('.', '').replaceAll(',', '.');
    } else {
      if (!RegExp(r'^[+-]?\d{1,3}(,\d{3})+\.\d+$').hasMatch(s)) return null;
      s = s.replaceAll(',', '');
    }
  } else if (s.contains(',')) {
    if (','.allMatches(s).length > 1) return null;
    s = s.replaceAll(',', '.');
  } else if ('.'.allMatches(s).length > 1) {
    return null;
  }
  final v = double.tryParse(s);
  if (v == null || !v.isFinite) return null;
  return v;
}

/// Formata ISO-8601 sem milissegundos mantendo horário civil local do site para OData v4 do IFS10.
/// BUG-027: o IFS10 recusa `NewReadDate` posterior ao relógio do servidor
/// (`ORA-20105 EquipmentObjectMeas.WRONGDATE`). O relógio do tablet costuma estar
/// alguns segundos à frente, então a data (horário local com `Z`) é limitada a
/// `agora - 90 s`. Datas passadas são mantidas intactas.
String ajustarDataMedicaoNaoFutura(String dataSemMs, {DateTime? agora}) {
  final txt = dataSemMs.trim();
  final semZ = txt.endsWith('Z') ? txt.substring(0, txt.length - 1) : txt;
  final dt = DateTime.tryParse(semZ);
  final limite = (agora ?? DateTime.now()).subtract(const Duration(seconds: 90));
  final limiteWall = DateTime(limite.year, limite.month, limite.day, limite.hour, limite.minute, limite.second);
  if (dt == null || dt.isAfter(limiteWall)) {
    return formatarDataODataSemMs(limiteWall.toIso8601String());
  }
  return formatarDataODataSemMs(semZ);
}

String formatarDataODataSemMs(String iso) {
  final m = RegExp(r'^(\d{4}-\d{2}-\d{2})T(\d{2}:\d{2}:\d{2})').firstMatch(iso.trim());
  if (m != null) {
    return '${m.group(1)}T${m.group(2)}Z';
  }
  final dt = DateTime.tryParse(iso) ?? DateTime.now();
  final y = dt.year.toString().padLeft(4, '0');
  final mo = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final h = dt.hour.toString().padLeft(2, '0');
  final min = dt.minute.toString().padLeft(2, '0');
  final s = dt.second.toString().padLeft(2, '0');
  return '$y-$mo-${d}T$h:$min:${s}Z';
}

/// Retorna apenas os parâmetros preenchidos, não marcados como "Não tem", e ainda não enviados.
List<({ParametroRds param, ValorParametroRds valor, double numero})> itensProntosParaEnvio(
  LancamentoRdsOffline lancamento, {
  EstacaoPrimordial? estacao,
}) {
  final est = estacao ??
      resolverEstacaoRds(
        lancamento.estacaoId,
        site: lancamento.site,
        nomeFallback: lancamento.estacaoNome,
        tagFallback: lancamento.tagPadrao,
        parametrosSnapshot: lancamento.parametrosSnapshot,
      );
  final jaEnviados = lancamento.enviadosCodigos.map((e) => e.toUpperCase()).toSet();
  final saida = <({ParametroRds param, ValorParametroRds valor, double numero})>[];
  final chavesProcessadas = <String>{};

  for (final p in est.parametros) {
    final codUp = p.codigo.toUpperCase();
    final chaveUp = p.chaveParametro.toUpperCase();
    final temDuplicataCodigo = est.parametros.where((x) => x.codigo.toUpperCase() == codUp).length > 1;

    final v = lancamento.valores[p.chaveParametro] ??
        lancamento.valores[chaveUp] ??
        (!temDuplicataCodigo
            ? (lancamento.valores[p.codigo] ?? lancamento.valores[codUp])
            : null);

    chavesProcessadas.add(chaveUp);
    if (!temDuplicataCodigo) chavesProcessadas.add(codUp);

    if (v == null || v.naoTem) continue;
    if (jaEnviados.contains(chaveUp) || (!temDuplicataCodigo && jaEnviados.contains(codUp))) {
      continue;
    }
    final numVal = normalizarValorMedida(v.valor);
    if (numVal == null) continue;
    saida.add((param: p, valor: v, numero: numVal));
  }

  // Garante também envio de chaves extras presentes em lancamento.valores fora da lista est.parametros
  for (final entry in lancamento.valores.entries) {
    final keyUp = entry.key.trim().toUpperCase();
    if (chavesProcessadas.contains(keyUp)) continue;
    final v = entry.value;
    if (v.naoTem || jaEnviados.contains(keyUp)) continue;
    final numVal = normalizarValorMedida(v.valor);
    if (numVal == null) continue;

    final mSeq = RegExp(r'^(\d+)_(.+)$').firstMatch(keyUp);
    final seqExtra = mSeq != null ? int.tryParse(mSeq.group(1)!) : null;
    final codExtra = (mSeq != null ? mSeq.group(2)! : keyUp).toUpperCase();
    final snapMatch = lancamento.parametrosSnapshot.where(
      (p) => p.chaveParametro.toUpperCase() == keyUp || (seqExtra == null && p.codigo.toUpperCase() == codExtra),
    );
    final paramInferido = snapMatch.isNotEmpty
        ? snapMatch.first
        : inferirParametroRds(codigo: codExtra, testPntSeq: seqExtra);
    saida.add((param: paramInferido, valor: v, numero: numVal));
  }

  return saida;
}

/// Faz o matching de um ParametroRds com a lista viva de parâmetros do IFS.
Map<String, dynamic>? encontrarCorrespondenciaParamIfs(
  ParametroRds item,
  List<Map<String, dynamic>> listaParamsIfs,
) {
  final codUpper = item.codigo.trim().toUpperCase();
  final tpUpper = item.testPointPadrao.trim().toUpperCase();

  // 0. Prioriza match exato de TestPntSeq + código (crucial em estações com 2 pontos ex: CGR2-ADM02, CGR1-WA)
  if (item.testPntSeq != null) {
    for (final p in listaParamsIfs) {
      final pc = (p['ParameterCode'] ?? '').toString().trim().toUpperCase();
      final seq = int.tryParse('${p['TestPntSeq'] ?? ''}');
      if (pc == codUpper && seq == item.testPntSeq) {
        return p;
      }
    }
  }
  // 1. Prioriza match exato de código + TestPointId
  for (final p in listaParamsIfs) {
    final pc = (p['ParameterCode'] ?? '').toString().trim().toUpperCase();
    final tp = (p['TestPointId'] ?? '').toString().trim().toUpperCase();
    if (pc == codUpper && tpUpper.isNotEmpty && tp == tpUpper) {
      return p;
    }
  }
  // 2. Match por ParameterCode
  for (final p in listaParamsIfs) {
    if ((p['ParameterCode'] ?? '').toString().trim().toUpperCase() == codUpper) {
      return p;
    }
  }
  // 3. Fallback por aliases conhecidos
  for (final alias in item.aliases) {
    final alUpper = alias.trim().toUpperCase();
    for (final p in listaParamsIfs) {
      if ((p['ParameterCode'] ?? '').toString().trim().toUpperCase() == alUpper) {
        return p;
      }
    }
  }
  return null;
}

const Map<String, int> _kOrdemCorretorVazao = {
  // 1. Volume Corrigido
  'V_COR': 1,
  '21COR': 1,
  '22COR': 1,
  'VC-TA': 1,
  'VC-TB': 1,
  // 2. Volume Não Corrigido
  'V_NCO': 2,
  '21NCO': 2,
  '22NCO': 2,
  'V_NCA': 2,
  'V_NCB': 2,
  // 3. Pressão CV
  'PMED': 3,
  '21PME': 3,
  '22PME': 3,
  // 4. Temperatura CV
  'T_MED': 4,
  '21TCV': 4,
  '22TCV': 4,
  // 5. Bateria
  'TB': 5,
  '21TV': 5,
  '22TV': 5,
};

const Map<String, int> _kOrdemFisicaPrincipal = {
  // 1. Energia
  'EN_EL': 10,
  // 2. Entrada
  'P_ENT': 20,
  '21PEN': 21,
  '22PEN': 22,
  'T_ENT': 25,
  // 3. Medidor / Óleo / Operação de cliente
  'M_MED': 30,
  '2-1LM': 31,
  '2-2LM': 32,
  '%NO': 35,
  'ME_OP': 38,
  // 4. Válvulas XV
  'XVTA': 40,
  '21XVA': 41,
  'XVTB': 42,
  '22XVB': 43,
  // 5. SIOP sempre no bloco principal em cima (NUNCA na aba do Corretor de Vazão!)
  'S_A': 45,
  'S_B': 46,
  'SOP': 47,
  // 6. Tramos & Intermediários
  'P_TA': 50,
  'P_TB': 52,
  'P_AÇ': 54,
  'P_AC': 54,
  'WAFE1': 56,
  'WAFE2': 57,
  // 7. Saída & Flow
  'PSAI': 60,
  '21PS': 61,
  '22PS': 62,
  'T_SAI': 63,
  '21TS': 64,
  '22TS': 65,
  'MTER': 68,
  // 8. UO / Odorante / Inspeção / SPC
  'NIVEL': 70,
  'P_TAN': 71,
  'P_NIT': 72,
  'P_BOM': 73,
  'M_INS': 74,
  'POTY': 75,
  'A_EE': 76,
  'C_TBM': 80,
  'C_THT': 81,
  'ODOR': 82,
  'IOG': 83,
  'PTMAX': 85,
  'PTMIN': 86,
  'PTPRE': 87,
  'PTCA': 88,
  'FREQ': 88,
  '%LEL': 89,
  'ST': 89,
  'CADEA': 90,
  'COE': 90,
  'LIMP': 91,
  'LIMPE': 91,
  'MANOB': 92,
  'PLTAG': 93,
  'ENCO': 94,
  'PROB': 95,
  'VAZE': 96,
  'VAZG': 97,
  'SIT': 98,
  'ENERG': 98,
  // 9. Telemetria sempre por último no bloco principal
  'TELEM': 100,
};

/// Retorna true apenas para parâmetros do Corretor de Vazão (CV).
/// SIOP (`S_A`, `S_B`, `SOP`) NÃO pertence ao Corretor de Vazão e sempre retorna false.
bool ehParametroCorretorVazao(ParametroRds p) =>
    _kOrdemCorretorVazao.containsKey(p.codigo.trim().toUpperCase());

/// Ordens físicas específicas por estação conforme caderno de campo (mantendo CV separado).
const Map<String, Map<String, int>> _kOrdemPorEstacao = {
  'CGR1-UO': {
    'A_EE': 10,
    'EN_EL': 15,
    'M_INS': 20,
    'M_MED': 25,
    'NIVEL': 30,
    'PSAI': 35,
    'P_BOM': 40,
    'P_ENT': 45,
    'P_NIT': 50,
    'P_TAN': 55,
    'T_ENT': 60,
    'T_SAI': 62,
    'POTY': 65,
    'TELEM': 100,
  },
  'CGR2-ERS3': {
    'EN_EL': 10,
    'P_ENT': 20,
    'T_ENT': 22,
    'P_AÇ': 25,
    'P_AC': 25,
    'XVTA': 30,
    'XVTB': 32,
    'S_A': 35,
    'S_B': 36,
    'P_TA': 40,
    'P_TB': 42,
    'PSAI': 50,
    'T_SAI': 52,
    'TELEM': 100,
  },
  'CGR2-ADM': {
    '%NO': 10,
    'ME_OP': 15,
    'M_MED': 20,
    'PSAI': 30,
    'P_ENT': 35,
    'TELEM': 40,
    'T_SAI': 45,
    'XVTA': 50,
    'XVTB': 52,
  },
  'CGR2-ADM02': {
    '2-1LM': 10,
    '2-2LM': 12,
    '21PEN': 20,
    '22PEN': 22,
    '21PS': 30,
    '22PS': 32,
    '21TS': 40,
    '22TS': 42,
    '21XVA': 50,
    '22XVB': 52,
    'TELEM': 100,
  },
};

/// Separa e ordena os parâmetros da estação na sequência física de campo:
/// - `principais`: ordem física (`EN_EL -> P_ENT/T_ENT -> M_MED/%NO -> XVTA/XVTB -> SIOP acima -> P_TA/P_TB -> PSAI/T_SAI -> ... -> TELEM`)
///   ou sequência específica da estação (`CGR1-UO`, `CGR2-ERS3`, `CGR2-ADM`, `CGR2-ADM02`).
/// - `corretorVazao`: isolado e ordenado estritamente (`Volume Corrigido -> Volume Não Corrigido -> Pressão CV -> Temperatura CV -> Bateria`), agrupando `ADM21` (`21*`) antes de `ADM22` (`22*`) quando existirem dois medidores.
({List<ParametroRds> principais, List<ParametroRds> corretorVazao}) organizarParametrosEstacaoRds(
  List<ParametroRds> params, {
  bool preservarOrdemRecebida = false,
  String? estacaoId,
}) {
  if (preservarOrdemRecebida) {
    final principais = <ParametroRds>[];
    final corretorVazao = <ParametroRds>[];
    for (final p in params) {
      if (ehParametroCorretorVazao(p)) {
        corretorVazao.add(p);
      } else {
        principais.add(p);
      }
    }
    return (principais: principais, corretorVazao: corretorVazao);
  }
  final estUp = (estacaoId ?? '').trim().toUpperCase();
  final mapaEstacao = _kOrdemPorEstacao[estUp];
  final temMeOp = params.any((p) => p.codigo.trim().toUpperCase() == 'ME_OP');
  final principaisComIdx = <({ParametroRds p, int prio, int idx})>[];
  final cvComIdx = <({ParametroRds p, int grupoMedidor, int ordemCv, int idx})>[];

  for (var i = 0; i < params.length; i++) {
    final p = params[i];
    final codUp = p.codigo.trim().toUpperCase();
    final ordemCv = _kOrdemCorretorVazao[codUp];
    if (ordemCv != null) {
      final grupoMedidor = codUp.startsWith('21')
          ? 0
          : (codUp.startsWith('22') ? 1 : 2);
      cvComIdx.add((p: p, grupoMedidor: grupoMedidor, ordemCv: ordemCv, idx: i));
    } else {
      int prio = mapaEstacao?[codUp] ?? _kOrdemFisicaPrincipal[codUp] ?? 95;
      if (mapaEstacao == null && temMeOp) {
        if (codUp == '%NO') prio = 26;
        if (codUp == 'ME_OP') prio = 28;
        if (codUp == 'TELEM') prio = 61;
      }
      principaisComIdx.add((p: p, prio: prio, idx: i));
    }
  }

  principaisComIdx.sort((a, b) {
    final cP = a.prio.compareTo(b.prio);
    if (cP != 0) return cP;
    final cTp = a.p.testPointPadrao.compareTo(b.p.testPointPadrao);
    if (cTp != 0) return cTp;
    final cSeq = (a.p.testPntSeq ?? 0).compareTo(b.p.testPntSeq ?? 0);
    if (cSeq != 0) return cSeq;
    return a.idx.compareTo(b.idx);
  });

  cvComIdx.sort((a, b) {
    final cG = a.grupoMedidor.compareTo(b.grupoMedidor);
    if (cG != 0) return cG;
    final cO = a.ordemCv.compareTo(b.ordemCv);
    if (cO != 0) return cO;
    final cTp = a.p.testPointPadrao.compareTo(b.p.testPointPadrao);
    if (cTp != 0) return cTp;
    return a.idx.compareTo(b.idx);
  });

  return (
    principais: [for (final x in principaisComIdx) x.p],
    corretorVazao: [for (final x in cvComIdx) x.p],
  );
}

class RdsConfigEstacao {
  final List<String> ordemChaves;
  final List<String> silenciadosChaves;
  final List<ParametroRds> extras;

  const RdsConfigEstacao({
    this.ordemChaves = const [],
    this.silenciadosChaves = const [],
    this.extras = const [],
  });

  bool get vazia => ordemChaves.isEmpty && silenciadosChaves.isEmpty && extras.isEmpty;

  Map<String, dynamic> toJson() => {
        if (ordemChaves.isNotEmpty) 'ordemChaves': ordemChaves,
        if (silenciadosChaves.isNotEmpty) 'silenciadosChaves': silenciadosChaves,
        if (extras.isNotEmpty) 'extras': extras.map((e) => e.toJson()).toList(),
      };

  factory RdsConfigEstacao.fromJson(Map<String, dynamic> j) => RdsConfigEstacao(
        ordemChaves: ((j['ordemChaves'] as List?) ?? const []).map((e) => e.toString()).toList(),
        silenciadosChaves: ((j['silenciadosChaves'] as List?) ?? const []).map((e) => e.toString()).toList(),
        extras: ((j['extras'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => ParametroRds.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );
}

/// Aplica ordem personalizada, extras e silenciamento de parâmetros da estação,
/// mantendo a ordem física oficial sempre que nenhuma personalização estiver salva.
({List<ParametroRds> ativos, List<ParametroRds> silenciados}) aplicarPersonalizacaoParametrosRds(
  List<ParametroRds> originais,
  RdsConfigEstacao? config, {
  String? estacaoId,
}) {
  final orgPadrao = organizarParametrosEstacaoRds(originais, estacaoId: estacaoId);
  final baseOrdenada = <ParametroRds>[...orgPadrao.principais, ...orgPadrao.corretorVazao];
  if (config == null || config.vazia) {
    return (ativos: baseOrdenada, silenciados: const <ParametroRds>[]);
  }

  final combinados = <ParametroRds>[...baseOrdenada];
  final chavesExistentes = combinados.map((e) => e.chaveParametro.toUpperCase()).toSet();
  for (final ex in config.extras) {
    if (chavesExistentes.add(ex.chaveParametro.toUpperCase())) {
      combinados.add(ex);
    }
  }

  final ordenados = <ParametroRds>[];
  if (config.ordemChaves.isNotEmpty) {
    final mapa = {for (final p in combinados) p.chaveParametro.toUpperCase(): p};
    final usados = <String>{};
    for (final k in config.ordemChaves) {
      final kUp = k.trim().toUpperCase();
      final hit = mapa[kUp];
      if (hit != null && usados.add(kUp)) {
        ordenados.add(hit);
      }
    }
    for (final p in combinados) {
      if (usados.add(p.chaveParametro.toUpperCase())) {
        ordenados.add(p);
      }
    }
  } else {
    ordenados.addAll(combinados);
  }

  final silSet = config.silenciadosChaves.map((e) => e.trim().toUpperCase()).toSet();
  final ativos = <ParametroRds>[];
  final silenciados = <ParametroRds>[];
  for (final p in ordenados) {
    if (silSet.contains(p.chaveParametro.toUpperCase())) {
      silenciados.add(p);
    } else {
      ativos.add(p);
    }
  }
  return (ativos: ativos, silenciados: silenciados);
}

/// Camada de extensão tipada para manter `core/storage/CofreDispositivoService` desacoplado de `features/`.
extension CofreRdsTipadoX on CofreDispositivoService {
  List<LancamentoRdsOffline> get rdsLancamentos => rdsLancamentosRaw
      .map((e) => LancamentoRdsOffline.fromJson(Map<String, dynamic>.from(e)))
      .toList();

  List<EstacaoPrimordial> get rdsCatalogoIfs => rdsCatalogoIfsRaw
      .map((e) => EstacaoPrimordial.fromJson(Map<String, dynamic>.from(e)))
      .where((e) => e.tagPadrao.trim().isNotEmpty)
      .toList();

  RdsConfigEstacao? obterRdsConfigEstacao(String chaveUnica) {
    final raw = obterRdsConfigEstacaoRaw(chaveUnica);
    return raw == null ? null : RdsConfigEstacao.fromJson(raw);
  }

  Future<void> salvarRdsLancamentos(List<LancamentoRdsOffline> lista) =>
      salvarRdsLancamentosRaw(lista.map((e) => e.toJson()).toList());

  Future<void> salvarRdsCatalogoIfs(List<EstacaoPrimordial> lista) =>
      salvarRdsCatalogoIfsRaw(lista.map((e) => e.toJson()).toList());

  Future<void> salvarRdsConfigEstacao(String chaveUnica, RdsConfigEstacao? cfg) =>
      salvarRdsConfigEstacaoRaw(chaveUnica, (cfg == null || cfg.vazia) ? null : cfg.toJson());
}
