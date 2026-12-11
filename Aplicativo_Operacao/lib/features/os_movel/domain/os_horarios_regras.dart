// Regras cronologicas de horarios e lancamento de pontos de campo.

class SequenciaHorariosIfs {
  final String? isoChamada;
  final String? isoSaida;
  final String? isoChegada;
  final String? isoInicioBo;
  final String? isoFim;
  final String? isoViagem;
  final String? isoInicioTrabalho;
  final String? isoFimTrabalho;
  final bool virouMeiaNoite;

  const SequenciaHorariosIfs({
    this.isoChamada,
    this.isoSaida,
    this.isoChegada,
    this.isoInicioBo,
    this.isoFim,
    this.isoViagem,
    this.isoInicioTrabalho,
    this.isoFimTrabalho,
    this.virouMeiaNoite = false,
  });
}

/// Converte `YYYY-MM-DD` + `HH:mm` no formato OData v4 sem milissegundos (`YYYY-MM-DDTHH:mm:00Z`)
/// preservando o horário civil local do site (`MSPRD10` armazena `DATE` em horário local com sufixo `Z`).
String? converterDataHoraLocalParaIsoIfs(
  String? dataYmd,
  String? horaHm, {
  int diasExtras = 0,
}) {
  final dStr = (dataYmd ?? '').trim();
  final hStr = (horaHm ?? '').trim();
  if (!ehDataYmdValida(dStr) || !ehHoraValida(hStr)) return null;

  final dp = dStr.split('-');
  final hp = hStr.split(':');
  final dt = DateTime.utc(
    int.parse(dp[0]),
    int.parse(dp[1]),
    int.parse(dp[2]),
    int.parse(hp[0]),
    int.parse(hp[1]),
  ).add(Duration(days: diasExtras));

  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '$y-$m-${d}T$hh:$mm:00Z';
}

int? _minutosDoDia(String? hm) {
  if (!ehHoraValida(hm)) return null;
  final p = hm!.trim().split(':');
  return int.parse(p[0]) * 60 + int.parse(p[1]);
}

/// Resolve a cadeia cronológica de horários do atendimento, somando +1 dia automaticamente
/// quando o atendimento atravessa a meia-noite (ex.: 23:45 -> 00:20) e garantindo
/// `isoViagem <= isoInicioTrabalho <= isoFimTrabalho` para as ações do IFS10.
SequenciaHorariosIfs resolverSequenciaCronologicaIso({
  required String dataYmd,
  String? horaChamada,
  bool semHoraChamada = false,
  required Map<String, String> pontos,
  Map<String, bool> pontosNaoTem = const {},
}) {
  final dataBase = ehDataYmdValida(dataYmd)
      ? dataYmd.trim()
      : DateTime.now().toIso8601String().substring(0, 10);

  int diasAcumulados = 0;
  int? ultimoMinuto;
  bool virou = false;

  String? proximoIso(String? hm, bool ignorar) {
    if (ignorar || !ehHoraValida(hm)) return null;
    final mins = _minutosDoDia(hm)!;
    if (ultimoMinuto != null && mins < ultimoMinuto!) {
      diasAcumulados += 1;
      virou = true;
    }
    ultimoMinuto = mins;
    return converterDataHoraLocalParaIsoIfs(
      dataBase,
      hm,
      diasExtras: diasAcumulados,
    );
  }

  final isoChamada = proximoIso(horaChamada, semHoraChamada);
  final isoSaida = proximoIso(pontos['saida'], pontosNaoTem['saida'] == true);
  final isoChegada = proximoIso(pontos['chegada'], pontosNaoTem['chegada'] == true);
  final isoInicioBo = proximoIso(pontos['inicioBo'], pontosNaoTem['inicioBo'] == true);
  final isoFim = proximoIso(pontos['fim'], pontosNaoTem['fim'] == true);

  String maxIso(String a, String b) => a.compareTo(b) >= 0 ? a : b;

  final isoViagem = isoSaida ?? isoChegada ?? isoInicioBo ?? isoFim;
  var isoInicioTrab = isoInicioBo ?? isoChegada ?? isoSaida ?? isoFim;
  if (isoViagem != null && isoInicioTrab != null) {
    isoInicioTrab = maxIso(isoViagem, isoInicioTrab);
  }
  var isoFimTrab = isoFim ?? isoInicioBo ?? isoChegada ?? isoSaida;
  if (isoInicioTrab != null && isoFimTrab != null) {
    isoFimTrab = maxIso(isoInicioTrab, isoFimTrab);
  }

  return SequenciaHorariosIfs(
    isoChamada: isoChamada,
    isoSaida: isoSaida,
    isoChegada: isoChegada,
    isoInicioBo: isoInicioBo,
    isoFim: isoFim,
    isoViagem: isoViagem,
    isoInicioTrabalho: isoInicioTrab,
    isoFimTrabalho: isoFimTrab,
    virouMeiaNoite: virou,
  );
}

class EntradaLancamentoPonto {
  final int woNo;
  final int taskSeq;
  final int executionSeq;
  final int ordem;
  final String rotulo;
  final String hora;
  final String dateTimeStampIso;
  final String journalText;
  final String newValue;
  final String transactionNote;

  const EntradaLancamentoPonto({
    required this.woNo,
    required this.taskSeq,
    required this.executionSeq,
    required this.ordem,
    required this.rotulo,
    required this.hora,
    required this.dateTimeStampIso,
    required this.journalText,
    required this.newValue,
    required this.transactionNote,
  });
}

/// Monta a lista cronológica dos 4 pontos confirmados pelo técnico para conferência
/// e auditoria local (nunca enviado para a aba Lançamento do IFS10).
List<EntradaLancamentoPonto> montarEntradasLancamentoPontos({
  required int woNo,
  required int taskSeq,
  required int executionSeq,
  required String dataYmd,
  String? horaChamada,
  bool semHoraChamada = false,
  required Map<String, String> pontos,
  Map<String, bool> pontosNaoTem = const {},
}) {
  final seq = resolverSequenciaCronologicaIso(
    dataYmd: dataYmd,
    horaChamada: horaChamada,
    semHoraChamada: semHoraChamada,
    pontos: pontos,
    pontosNaoTem: pontosNaoTem,
  );

  final defs = <(String chave, int ordem, String rotulo, String? iso)>[
    ('saida', 1, '1. Saída da MSGÁS', seq.isoSaida),
    ('chegada', 2, '2. Chegada no Local', seq.isoChegada),
    ('inicioBo', 3, '3. Início do Diagnóstico', seq.isoInicioBo),
    ('fim', 4, '4. Finalização / Saída do Local', seq.isoFim),
  ];

  final lista = <EntradaLancamentoPonto>[];
  for (final (chave, ordem, rotulo, iso) in defs) {
    if (pontosNaoTem[chave] == true) continue;
    final hora = (pontos[chave] ?? '').trim();
    if (!ehHoraValida(hora) || iso == null || iso.isEmpty) continue;
    lista.add(
      EntradaLancamentoPonto(
        woNo: woNo,
        taskSeq: taskSeq,
        executionSeq: executionSeq,
        ordem: ordem,
        rotulo: rotulo,
        hora: hora,
        dateTimeStampIso: iso,
        journalText: '$rotulo — $hora',
        newValue: hora,
        transactionNote: 'Ponto de Campo (App Móvel)',
      ),
    );
  }
  return lista;
}

/// Monta o payload de atualização de datas e classificação da Tarefa (`JtTaskSet`),
/// espelhando exatamente a regra oficial do painel (`Extensao_IFS2`).
Map<String, dynamic> montarPatchDatasTarefa({
  required bool is0800,
  required bool isAcomp,
  required Map<String, dynamic> dados0800,
  required Map<String, dynamic> dadosAcomp,
  required Map<String, String> pontos,
  Map<String, bool> pontosNaoTem = const {},
}) {
  final dataBase = (is0800
          ? dados0800['data']?.toString()
          : (isAcomp ? dadosAcomp['data']?.toString() : dados0800['data']?.toString())) ??
      DateTime.now().toIso8601String().substring(0, 10);

  final seq = resolverSequenciaCronologicaIso(
    dataYmd: dataBase,
    horaChamada: is0800 ? dados0800['horaChamada']?.toString() : null,
    semHoraChamada: !is0800 || dados0800['semHoraChamada'] == true,
    pontos: pontos,
    pontosNaoTem: pontosNaoTem,
  );

  final patch = <String, dynamic>{};

  if (isAcomp) {
    final tipoManut = (dadosAcomp['tipoManut'] ?? 'ACOMP').toString().trim().toUpperCase();
    final estagio = (dadosAcomp['estagio'] ?? 'S_DANO').toString().trim().toUpperCase();
    if (tipoManut.isNotEmpty) patch['WorkTypeId'] = tipoManut;
    if (estagio.isNotEmpty) patch['WorkStageId'] = estagio;
    patch['PriorityId'] = '2';

    final ini = seq.isoChegada ?? seq.isoInicioTrabalho;
    final fim = seq.isoFimTrabalho;
    if (ini != null) {
      patch['PlannedStart'] = ini;
      patch['ActualStart'] = ini;
    }
    if (fim != null) {
      patch['PlannedFinish'] = fim;
      patch['ActualFinish'] = fim;
    }
    if (is0800 && seq.isoChamada != null) {
      patch['FixedStart'] = seq.isoChamada;
    }
  } else if (is0800) {
    final ini = seq.isoChegada ?? seq.isoInicioTrabalho;
    final fim = seq.isoFimTrabalho;
    if (seq.isoChamada != null) patch['FixedStart'] = seq.isoChamada;
    if (ini != null) patch['ActualStart'] = ini;
    if (fim != null) patch['ActualFinish'] = fim;
  } else {
    final ini = seq.isoInicioTrabalho ?? seq.isoChegada;
    final fim = seq.isoFimTrabalho;
    if (ini != null) patch['ActualStart'] = ini;
    if (fim != null) patch['ActualFinish'] = fim;
  }

  return patch;
}

/// Valida estritamente formato 24h `HH:mm` (00:00 a 23:59).
bool ehHoraValida(String? h) {
  final s = (h ?? '').trim();
  return RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').hasMatch(s);
}

/// Valida data no formato `YYYY-MM-DD`.
bool ehDataYmdValida(String? ymd) {
  final s = (ymd ?? '').trim();
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
  if (m == null) return false;
  final mes = int.parse(m.group(2)!);
  final dia = int.parse(m.group(3)!);
  return mes >= 1 && mes <= 12 && dia >= 1 && dia <= 31;
}

/// Valida obrigatoriedade de pontos, campos 0800/Acompanhamento, horários e relato
/// antes de permitir finalizar a OS como Serviço Concluído (WORKDONE).

/// Calcula horas corridas desde `workStartIso` enquanto em `WORKSTARTED` ou `ONROUTE`.
double calcularHorasEmAtendimento(
  String? workStartIso,
  String objstate, {
  DateTime? agora,
}) {
  final st = objstate.trim().toUpperCase();
  if (st != 'WORKSTARTED' && st != 'ONROUTE') return 0;
  if (workStartIso == null || workStartIso.trim().isEmpty) return 0;

  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2})(?::(\d{2}))?').firstMatch(workStartIso.trim());
  DateTime? inicio;
  if (m != null) {
    inicio = DateTime(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
      int.parse(m.group(4)!),
      int.parse(m.group(5)!),
      int.parse(m.group(6) ?? '0'),
    );
  } else {
    final parsed = DateTime.tryParse(workStartIso.trim());
    if (parsed != null) {
      inicio = DateTime(parsed.year, parsed.month, parsed.day, parsed.hour, parsed.minute, parsed.second);
    }
  }
  if (inicio == null) return 0;

  final refRaw = agora ?? DateTime.now();
  final ref = refRaw.isUtc
      ? DateTime(refRaw.year, refRaw.month, refRaw.day, refRaw.hour, refRaw.minute, refRaw.second)
      : refRaw;
  final diff = ref.difference(inicio);
  if (diff.isNegative) return 0;
  return diff.inMinutes / 60.0;
}

