/// Regras puras da troca de lacre em campo (`v3.8.0`, CA-65..69).
/// Códigos idênticos à extensão (`Extensao_IFS2/modulos/os/comum/lacres.js`).
enum TipoLacre { meia, tresQuartos, ancora }

extension TipoLacreX on TipoLacre {
  String get codigo {
    switch (this) {
      case TipoLacre.meia:
        return '0413759264059LCG';
      case TipoLacre.tresQuartos:
        return '0413759264311LCG';
      case TipoLacre.ancora:
        return '0400860265000LCG';
    }
  }

  String get rotulo {
    switch (this) {
      case TipoLacre.meia:
        return '1/2';
      case TipoLacre.tresQuartos:
        return '3/4';
      case TipoLacre.ancora:
        return 'Âncora';
    }
  }
}

/// Local de estoque da baixa (igual à extensão): 1/2 e 3/4 ficam no local fixo RAFAEL; âncora no local do técnico.
String localEstoqueLacre(TipoLacre tipo, String usuarioTecnico) =>
    tipo == TipoLacre.ancora ? usuarioTecnico.trim().toUpperCase() : 'RAFAEL';

/// Posse do lacre a partir do `LatestTransaction` do serial ("Recebido no local GILMAR" → GILMAR).
/// Vazio quando o texto não indica um local (ex.: "Posicionado em objeto ...").
String posseDoLacre(String latestTransaction) {
  final m = RegExp(r'local\s+([^\s.]+)', caseSensitive: false).firstMatch(latestTransaction);
  return m == null ? '' : m.group(1)!.trim().toUpperCase();
}

/// Transfere só quando a posse é conhecida e é de outro local (CA-71).
bool precisaTransferirPosse(String posse, String localDestino) {
  final p = posse.trim().toUpperCase();
  return p.isNotEmpty && p != localDestino.trim().toUpperCase();
}

TipoLacre? tipoLacrePorPartNo(String partNo) {
  final p = partNo.trim().toUpperCase();
  for (final t in TipoLacre.values) {
    if (t.codigo == p) return t;
  }
  return null;
}

/// Lacre no IFS é um objeto `<código>-<série>` filho do equipamento.
String mchCodeDoLacre(TipoLacre tipo, String serial) => '${tipo.codigo}-${serial.trim()}';

bool ehObjetoLacre({String partNo = '', String mchCode = ''}) =>
    partNo.trim().toUpperCase().endsWith('LCG') || RegExp(r'LCG-\d+$', caseSensitive: false).hasMatch(mchCode.trim());

/// Status operacional ativo (MaintEngApp devolve `InOperation`/`Em Operação`; navegador devolve `IN_OPERATION`).
bool statusOperacionalAtivo(String status) {
  final s = status.trim().toUpperCase().replaceAll(' ', '_');
  if (s.isEmpty) return true;
  return !(s.contains('OUT') || s.contains('FORA') || s.contains('SCRAP') || s.contains('SUCAT'));
}

/// Número do lacre novo: só dígitos, 1 a 8. Retorna a mensagem de erro ou `null` se válido.
String? validarNumeroLacre(String numero) {
  final n = numero.trim();
  if (n.isEmpty) return 'Informe o número do lacre novo.';
  if (!RegExp(r'^\d{1,8}$').hasMatch(n)) return 'Número do lacre: só dígitos (até 8).';
  if (int.parse(n) == 0) return 'Número do lacre inválido.';
  return null;
}

/// Caixa de válvula: `MchType VAL-*`; sem tipo, cai no texto da tarefa/objeto.
bool ehCaixaValvula({String mchType = '', String descricao = ''}) {
  final t = mchType.trim().toUpperCase();
  if (t.isNotEmpty) return t.startsWith('VAL');
  final d = descricao.toLowerCase();
  return d.contains('caixa') && (d.contains('válvula') || d.contains('valvula'));
}

/// Caixas de válvula com tampa de 60 cm (ou indicação explícita de ausência de lacre)
/// não utilizam lacre físico e dispensam a troca/foto obrigatória.
bool ehCaixaValvulaSemLacre({String descricao = ''}) {
  final d = descricao
      .toLowerCase()
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (d.contains('sem lacre') ||
      d.contains('não possui lacre') ||
      d.contains('nao possui lacre')) {
    return true;
  }
  return RegExp(
    r'(tampa\s*(?:de\s*)?60\s*cm|ø\s*60\s*cm|\b60\s*cm\b|\btampa\s*60\b)',
  ).hasMatch(d);
}

/// Caixas pequenas (tampa 15/20/30 cm ou indicação explícita de caixa pequena) exigem o gate de lacre.
bool ehCaixaValvulaPequena({String descricao = ''}) {
  final d = descricao.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
  if (d.contains('caixa pequena')) return true;
  return RegExp(
    r'(tampa\s*(?:de\s*)?(?:15|20|30)\b|ø\s*(?:15|20|30)\s*cm|\b(?:15|20|30)\s*cm\b)',
  ).hasMatch(d);
}

/// Decide se a tarefa exige conferência/troca de lacre.
/// Somente caixas pequenas exigem o gate obrigatório; demais caixas mantêm o botão opcional sem bloquear conclusão.
bool caixaValvulaExigeLacre({
  String mchType = '',
  String descricao = '',
  bool? possuiLacreAtivo,
}) {
  if (!ehCaixaValvula(mchType: mchType, descricao: descricao)) return false;
  if (ehCaixaValvulaSemLacre(descricao: descricao)) return false;
  return ehCaixaValvulaPequena(descricao: descricao);
}

/// Tipo sugerido: o do lacre atual; senão âncora para reguladora/PSV e 1/2 para medidor.
TipoLacre sugerirTipoLacre({TipoLacre? atual, String mchType = '', String nomeEquip = ''}) {
  if (atual != null) return atual;
  final txt = '${mchType.toUpperCase()} ${nomeEquip.toUpperCase()}';
  if (txt.contains('REG') || txt.contains('PSV') || txt.contains('ALIV') || txt.contains('VAL-')) return TipoLacre.ancora;
  return TipoLacre.meia;
}

/// Linha padrão gravada na nota da tarefa (lida pelo escritório/extensão).
String linhaNotaTrocaLacre({
  required String equipamento,
  required String antigoSerial,
  required String novoSerial,
  required TipoLacre tipo,
}) =>
    'LACRE TROCA $equipamento RET ${antigoSerial.trim().isEmpty ? 'SEM' : antigoSerial.trim()} INST ${novoSerial.trim()} (${tipo.rotulo})';

String linhaNotaLacreConferido(String objeto) => 'LACRE CONFERIDO SEM TROCA $objeto (foto anexada)';

String linhaNotaSemLacre(String objeto) => 'CAIXA SEM LACRE $objeto (não aplicável)';

String linhaNotaNaoConformidadeLacre(String objeto, String motivo) =>
    'LACRE NÃO TROCADO $objeto — MOTIVO: ${motivo.trim()} (foto anexada)';

// ------------------------------------------------- Notas Livres da OS (v3.8.4, CA-70)
// O lacre vai para `WorkOrderReportPage` (aba Notas Livres), no padrão do módulo Manutenção
// da extensão; a nota da tarefa (`InspectionNote`) fica só para falhas (Triagem).

/// Título da nota livre: o IFS aceita no máximo 20 caracteres.
String tituloNotaLivre(String t) {
  final s = t.trim();
  return s.length <= 20 ? s : s.substring(0, 20);
}

String tituloNotaLivreLacre(String novoSerial) => tituloNotaLivre('Lacre ${novoSerial.trim()}');
const tituloNotaLivreConferido = 'Lacre conferido';

String _dataBr(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(d.day)}/${p(d.month)}/${d.year} ${p(d.hour)}:${p(d.minute)}';
}

/// Texto da troca: onde o lacre estava (válvula/equipamento) e qual entrou.
String textoNotaLivreTroca({
  required String equipamento,
  String equipamentoNome = '',
  required String antigoMchCode,
  required TipoLacre tipo,
  required String novoSerial,
  required int taskSeq,
  required String usuario,
  required String criadoEmIso,
  String posseAnterior = '',
  String posseNova = '',
}) {
  final posse = posseAnterior.trim().isEmpty
      ? ''
      : ' O lacre estava na posse de ${posseAnterior.trim().toUpperCase()} e foi transferido para ${posseNova.trim().toUpperCase()}.';
  final onde = equipamentoNome.trim().isEmpty ? equipamento : '${equipamentoNome.trim()} ($equipamento)';
  final novo = mchCodeDoLacre(tipo, novoSerial.trim());
  final antes = antigoMchCode.trim().isEmpty
      ? 'Sem lacre anterior em $onde; instalado o $novo (${tipo.rotulo}).'
      : 'O lacre ${antigoMchCode.trim()} constava em $onde e foi trocado pelo $novo (${tipo.rotulo}).';
  return '$antes$posse Tarefa $taskSeq. Técnico ${usuario.trim().toUpperCase()} em ${_dataBr(criadoEmIso)} (App de Campo).';
}

String textoNotaLivreConferido({
  required String objeto,
  required int taskSeq,
  required String usuario,
  required String criadoEmIso,
}) =>
    'Lacre de $objeto conferido sem troca (foto anexada à OS). Tarefa $taskSeq. '
    'Técnico ${usuario.trim().toUpperCase()} em ${_dataBr(criadoEmIso)} (App de Campo).';

String textoNotaLivreSemLacre({
  required String objeto,
  required int taskSeq,
  required String usuario,
  required String criadoEmIso,
}) =>
    'Caixa $objeto não possui lacre físico instalado (dispensada troca/foto de lacre). Tarefa $taskSeq. '
    'Técnico ${usuario.trim().toUpperCase()} em ${_dataBr(criadoEmIso)} (App de Campo).';

String textoNotaLivreNaoConformidadeLacre({
  required String objeto,
  required int taskSeq,
  required String motivo,
  required String usuario,
  required String criadoEmIso,
}) =>
    'Não houve troca de lacre em $objeto por conta de não conformidade: ${motivo.trim()} '
    '(foto da não conformidade anexada na tarefa $taskSeq). '
    'Técnico ${usuario.trim().toUpperCase()} em ${_dataBr(criadoEmIso)} (App de Campo).';

/// Série a partir do objeto do lacre (`<código>-<série>`).
String serialDoMchCodeLacre(String mchCode) {
  final i = mchCode.lastIndexOf('-');
  return i >= 0 ? mchCode.substring(i + 1) : mchCode;
}

/// Junta linhas de lacre na nota sem duplicar (a conclusão regrava a nota inteira).
String mesclarLinhasLacreNaNota(String nota, Iterable<String> linhas) {
  final base = nota.replaceAll('\r\n', '\n').trim();
  final extras = linhas.map((l) => l.trim()).where((l) => l.isNotEmpty && !base.contains(l)).toSet().toList();
  return [if (base.isNotEmpty) base, ...extras].join('\n');
}
