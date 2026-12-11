import 'package:flutter/material.dart';

/// Regras de negócio do módulo **Minhas Metas** (paridade integral com
/// `Extensao_IFS2_Distribuicao/modulos/metas/comum/regras.js`).
const List<String> kOrgsMeta = ['MCGR', 'OCGR', 'TLG'];
const List<String> kMesesMeta = [
  'Jan',
  'Fev',
  'Mar',
  'Abr',
  'Mai',
  'Jun',
  'Jul',
  'Ago',
  'Set',
  'Out',
  'Nov',
  'Dez',
];

const List<String> kSemViagemPalavras = [
  'Caf',
  'sobreavi',
  'Patru',
  'Calibrar esta',
  'Sipat',
  'Calibrar torr',
  'Preparar esta',
  'Consolida',
  'Palestra',
  'EQS',
  'recarga de tanque',
  'Treinamento',
  'test',
  'oficina',
];

final RegExp kRegexSemViagemMeta = RegExp(
  kSemViagemPalavras.map(RegExp.escape).join('|'),
  caseSensitive: false,
);

/// Tarefas conhecidas com erro histórico no IFS10 consideradas sempre válidas.
const Set<String> kTarefasExcecaoMeta = {
  '202189', '202245', '202671', '202851', '203086', '203088', '203089',
  '203142', '203150', '203246', '203307', '203360', '203372', '203518',
  '203520', '203527', '203528', '203699', '204336', '204346', '204353',
  '204359', '204360', '204413', '204417', '204428', '204437', '204442',
  '204501', '204683', '204753', '204833', '204834', '204835', '204836',
  '204837', '204838', '204839', '204840', '204841', '204842', '204843',
  '204889', '204900', '204912', '204922', '204953', '204954', '204955',
  '204956', '204957', '204958', '204959', '204960', '204961', '204962',
  '204963', '204997', '204998', '204999', '205000', '205001', '205002',
  '205003', '205004', '205005', '205006', '205007', '205021', '205277',
  '205289', '205290', '205291', '205292', '205293', '205294', '205295',
  '205296', '205297', '205298', '205299', '205300', '205301', '205302',
  '205303', '205304', '205305', '205306', '205307', '205308', '205309',
  '205310', '205311', '205384', '205385', '205386', '205387', '205388',
  '205389', '205390', '205391', '205392', '205460', '205461', '205462',
  '205463', '205464', '205465', '205466', '205467', '205468', '205469',
  '205470', '205471', '205472', '205473', '205474', '205475', '205476',
  '205477', '205478', '205479', '205480', '205481', '205515', '205516',
  '205517', '205518', '205519', '205520', '205521', '205522', '205523',
  '205524', '205525', '205589', '205602', '205674', '205786', '205921',
  '206019', '206020', '206021', '206022', '206023', '206024', '206025',
  '206026', '206027', '206028', '206029', '206030', '206031', '206032',
  '206033', '206034', '206035', '206036', '206037', '206038', '206039',
  '206040', '206050', '206219', '206222', '206223', '206224', '206225',
  '206226', '206227', '206228', '206229', '206230', '206264', '206265',
  '206266', '206267', '206268', '206269', '206270', '206271', '206272',
  '206312', '206318', '206429', '206511', '206512', '206513', '206514',
  '206515', '206516', '206517', '206518', '206519', '206520', '206521',
  '206923', '206924', '206925', '206926', '206927', '206928', '206929',
  '206930', '206931', '206932', '206933', '206970', '206972', '207126',
  '207231', '207895', '207896', '207897', '207898', '207899', '207900',
  '207901', '207902', '207903', '207904', '207905', '208204', '208227',
  '210824',
};

const double kMetaFaixaMinima = 70.0;
const double kMetaFaixaAlcancada = 75.0;
const double kMetaFaixaAcima = 80.0;

class NivelMetaInfo {
  final String chave;
  final String rotulo;
  final Color cor;
  final Color tinta;

  const NivelMetaInfo({
    required this.chave,
    required this.rotulo,
    required this.cor,
    required this.tinta,
  });
}

NivelMetaInfo nivelMeta(double? pct) {
  if (pct == null) {
    return const NivelMetaInfo(
      chave: 'vazio',
      rotulo: 'Sem dados',
      cor: Color(0xFF94A3B8),
      tinta: Colors.white,
    );
  }
  if (pct >= kMetaFaixaAcima) {
    return const NivelMetaInfo(
      chave: 'acima',
      rotulo: 'Acima da meta',
      cor: Color(0xFF16A34A),
      tinta: Colors.white,
    );
  }
  if (pct >= kMetaFaixaAlcancada) {
    return const NivelMetaInfo(
      chave: 'alcancada',
      rotulo: 'Meta alcançada',
      cor: Color(0xFF22C55E),
      tinta: Colors.white,
    );
  }
  if (pct >= kMetaFaixaMinima) {
    return const NivelMetaInfo(
      chave: 'minima',
      rotulo: 'Meta mínima',
      cor: Color(0xFFF59E0B),
      tinta: Color(0xFF0B0B0B),
    );
  }
  return const NivelMetaInfo(
    chave: 'abaixo',
    rotulo: 'Abaixo da mínima',
    cor: Color(0xFFEF4444),
    tinta: Colors.white,
  );
}

class ApontamentoMeta {
  final int clockingSeq;
  final String tarefa;
  final String tom;
  final String categoria; // 'Travel' | 'Work'
  final DateTime inicio;
  final DateTime fim;
  final double? horas;
  final String site;
  final String descricao;
  final String org;
  final String tipoManut;
  final int ano;
  final int mes;
  final bool inLoco;
  final bool foraDoTempo;
  final bool semViagem;
  final bool valido;
  final String motivo;

  const ApontamentoMeta({
    required this.clockingSeq,
    required this.tarefa,
    required this.tom,
    required this.categoria,
    required this.inicio,
    required this.fim,
    required this.horas,
    required this.site,
    required this.descricao,
    required this.org,
    required this.tipoManut,
    required this.ano,
    required this.mes,
    required this.inLoco,
    required this.foraDoTempo,
    required this.semViagem,
    required this.valido,
    required this.motivo,
  });
}

class IndicadoresMeta {
  final int viagensOk;
  final int viagensErro;
  final double? pctViagens;
  final int servicosOk;
  final int servicosErro;
  final double? pctServicos;
  final int metaOk;
  final int metaErro;
  final double? pctMeta;
  final int servicosComViagem;
  final int servicosSemViagem;
  final int dentroDoTempo;
  final int foraDoTempo;
  final int registros;

  const IndicadoresMeta({
    required this.viagensOk,
    required this.viagensErro,
    required this.pctViagens,
    required this.servicosOk,
    required this.servicosErro,
    required this.pctServicos,
    required this.metaOk,
    required this.metaErro,
    required this.pctMeta,
    required this.servicosComViagem,
    required this.servicosSemViagem,
    required this.dentroDoTempo,
    required this.foraDoTempo,
    required this.registros,
  });
}

class ResumoMensalMeta {
  final int mes;
  final String nome;
  final IndicadoresMeta indicadores;

  const ResumoMensalMeta({
    required this.mes,
    required this.nome,
    required this.indicadores,
  });
}

class IntervaloPeriodoMeta {
  final DateTime de;
  final DateTime ate;
  final String rotulo;

  const IntervaloPeriodoMeta({
    required this.de,
    required this.ate,
    required this.rotulo,
  });
}

double? _parseHoras(dynamic raw) {
  if (raw == null) return null;
  if (raw is num) return raw.isFinite ? raw.toDouble() : null;
  final s = raw.toString().trim();
  if (s.isEmpty) return null;
  final v = double.tryParse(s.replaceAll(',', '.'));
  return (v != null && v.isFinite) ? v : null;
}

List<ApontamentoMeta> analisarApontamentosMeta(
  List<Map<String, dynamic>> registros, {
  String? filtroEmployeeId,
  Set<String> excecoes = kTarefasExcecaoMeta,
  List<String> orgs = kOrgsMeta,
}) {
  final empAlvo = (filtroEmployeeId ?? '').trim().toUpperCase();
  final pre = <({
    int clockingSeq,
    String tarefa,
    String tom,
    String categoria,
    DateTime inicio,
    DateTime fim,
    double? horas,
    String site,
    String descricao,
    String org,
    String tipoManut,
    int ano,
    int mes,
    bool inLoco,
  })>[];

  for (final r in registros) {
    final startRaw = r['StartTime']?.toString() ?? '';
    final stopRaw = r['StopTime']?.toString() ?? '';
    if (startRaw.isEmpty || stopRaw.isEmpty) continue;
    final org = (r['OrganizationId'] ?? '').toString().trim();
    if (!orgs.contains(org)) continue;

    final tom = (r['EmployeeId'] ?? '').toString().trim().toUpperCase();
    if (empAlvo.isNotEmpty && tom != empAlvo) continue;

    final inicioUtc = DateTime.tryParse(startRaw);
    final fimUtc = DateTime.tryParse(stopRaw);
    if (inicioUtc == null || fimUtc == null) continue;
    final inicio = inicioUtc.toLocal();
    final fim = fimUtc.toLocal();

    final ref = r['TaskSeqRef'];
    final tipoManut = ref is Map ? (ref['WorkTypeId'] ?? '').toString().trim() : '';
    final desc = (r['TaskDescription'] ?? '').toString();

    pre.add((
      clockingSeq: int.tryParse('${r['ClockingSeq'] ?? 0}') ?? 0,
      tarefa: '${r['TaskSeq'] ?? ''}'.trim(),
      tom: tom,
      categoria: (r['ClockingCategory'] ?? '').toString().trim(),
      inicio: inicio,
      fim: fim,
      horas: _parseHoras(r['WorkHours']),
      site: (r['Site'] ?? '').toString().trim(),
      descricao: desc,
      org: org,
      tipoManut: tipoManut,
      ano: inicio.year,
      mes: inicio.month,
      inLoco: kRegexSemViagemMeta.hasMatch(desc),
    ));
  }

  final tarefasComViagem = <String>{
    for (final r in pre)
      if (r.categoria == 'Travel' && r.tarefa.isNotEmpty) r.tarefa,
  };

  final out = <ApontamentoMeta>[];
  for (final r in pre) {
    final ehViagem = r.categoria == 'Travel';
    final ehServico = r.categoria == 'Work';
    final acima = r.horas == null || !(r.horas! <= 8.0);
    final excecao = excecoes.contains(r.tarefa);

    final foraDoTempo = !excecao && ((ehViagem && acima && !r.inLoco) || (ehServico && acima));
    final semViagem = !excecao && ehServico && !tarefasComViagem.contains(r.tarefa) && !r.inLoco;
    final valido = (ehViagem || ehServico) && !foraDoTempo && !semViagem;

    final motivos = <String>[];
    if (foraDoTempo) motivos.add(ehViagem ? 'Viagem longa' : 'Serviço longo');
    if (semViagem) motivos.add('Serviço sem viagem');

    out.add(ApontamentoMeta(
      clockingSeq: r.clockingSeq,
      tarefa: r.tarefa,
      tom: r.tom,
      categoria: r.categoria,
      inicio: r.inicio,
      fim: r.fim,
      horas: r.horas,
      site: r.site,
      descricao: r.descricao,
      org: r.org,
      tipoManut: r.tipoManut,
      ano: r.ano,
      mes: r.mes,
      inLoco: r.inLoco,
      foraDoTempo: foraDoTempo,
      semViagem: semViagem,
      valido: valido,
      motivo: motivos.join('; '),
    ));
  }
  return out;
}

IndicadoresMeta calcularIndicadoresMeta(List<ApontamentoMeta> linhas) {
  var vOk = 0;
  var vErr = 0;
  var sOk = 0;
  var sErr = 0;
  var semViagem = 0;
  var fora = 0;

  for (final r in linhas) {
    if (r.categoria == 'Travel') {
      if (r.valido) {
        vOk++;
      } else {
        vErr++;
      }
    } else if (r.categoria == 'Work') {
      if (r.valido) {
        sOk++;
      } else {
        sErr++;
      }
    } else {
      continue;
    }
    if (r.semViagem) semViagem++;
    if (r.foraDoTempo) fora++;
  }

  double? pct(int ok, int err) => (ok + err) > 0 ? (100.0 * ok) / (ok + err) : null;
  final registros = vOk + vErr + sOk + sErr;

  return IndicadoresMeta(
    viagensOk: vOk,
    viagensErro: vErr,
    pctViagens: pct(vOk, vErr),
    servicosOk: sOk,
    servicosErro: sErr,
    pctServicos: pct(sOk, sErr),
    metaOk: vOk,
    metaErro: vErr + sErr,
    pctMeta: pct(vOk, vErr + sErr),
    servicosComViagem: sOk + sErr - semViagem,
    servicosSemViagem: semViagem,
    dentroDoTempo: registros - fora,
    foraDoTempo: fora,
    registros: registros,
  );
}

List<ResumoMensalMeta> resumoPorMesMeta(List<ApontamentoMeta> linhas, int ano) {
  final doAno = linhas.where((r) => r.ano == ano).toList();
  return List<ResumoMensalMeta>.generate(12, (i) {
    final mes = i + 1;
    final doMes = doAno.where((r) => r.mes == mes).toList();
    return ResumoMensalMeta(
      mes: mes,
      nome: kMesesMeta[i],
      indicadores: calcularIndicadoresMeta(doMes),
    );
  });
}

IntervaloPeriodoMeta intervaloPeriodoMeta({
  required int ano,
  required String periodo,
  DateTime? de,
  DateTime? ate,
}) {
  if (RegExp(r'^T[1-4]$').hasMatch(periodo)) {
    final t = int.parse(periodo.substring(1));
    return IntervaloPeriodoMeta(
      de: DateTime(ano, 3 * t - 2, 1),
      ate: DateTime(ano, 3 * t + 1, 1),
      rotulo: '$tº trimestre/$ano',
    );
  }
  if (RegExp(r'^M(1[0-2]|[1-9])$').hasMatch(periodo)) {
    final m = int.parse(periodo.substring(1));
    return IntervaloPeriodoMeta(
      de: DateTime(ano, m, 1),
      ate: DateTime(ano, m + 1, 1),
      rotulo: '${kMesesMeta[m - 1]}/$ano',
    );
  }
  if (periodo == 'PERS' && de != null && ate != null) {
    var ini = DateTime(de.year, de.month, de.day);
    var fim = DateTime(ate.year, ate.month, ate.day + 1);
    if (!fim.isAfter(ini)) {
      ini = DateTime(ate.year, ate.month, ate.day);
      fim = DateTime(de.year, de.month, de.day + 1);
    }
    final fimInclusivo = fim.subtract(const Duration(days: 1));
    String fmt(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    return IntervaloPeriodoMeta(
      de: ini,
      ate: fim,
      rotulo: '${fmt(ini)} a ${fmt(fimInclusivo)}',
    );
  }
  return IntervaloPeriodoMeta(
    de: DateTime(ano, 1, 1),
    ate: DateTime(ano + 1, 1, 1),
    rotulo: 'Ano $ano',
  );
}
