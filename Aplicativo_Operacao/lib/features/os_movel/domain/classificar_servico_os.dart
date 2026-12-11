import '../../medidas_rds/domain/estacoes_primordiais.dart';

/// Família operacional de uma OS / tarefa de rota identificada a partir
/// dos padrões reais do histórico do IFS10 (ou selecionada manualmente pelo técnico).
enum TipoServicoOs {
  valvula,
  rds,
  odo,
  cato,
  leitura,
  patrulha,
  inspecaoGeral,
}

/// Metadados visuais e comportamentais específicos de cada tipo de serviço.
class PerfilServicoOs {
  final TipoServicoOs tipo;
  final String id;
  final String rotulo;
  final String rotuloCurto;
  final String prefixoObjeto;
  final String mensagemTrava;
  final String labelBotaoConcluir;
  final String mensagemSemMedidas;
  final bool permiteFallbackRdsPadrao;
  final bool exibeChipsTestPoint;
  final int corHex;

  const PerfilServicoOs({
    required this.tipo,
    required this.id,
    required this.rotulo,
    required this.rotuloCurto,
    required this.prefixoObjeto,
    required this.mensagemTrava,
    required this.labelBotaoConcluir,
    required this.mensagemSemMedidas,
    required this.permiteFallbackRdsPadrao,
    required this.exibeChipsTestPoint,
    required this.corHex,
  });
}

const Map<TipoServicoOs, PerfilServicoOs> _kPerfisServicoOs = {
  TipoServicoOs.valvula: PerfilServicoOs(
    tipo: TipoServicoOs.valvula,
    id: 'valvula',
    rotulo: 'Caixa de Válvula',
    rotuloCurto: 'Válvula',
    prefixoObjeto: 'CAIXA DE VÁLVULA',
    mensagemTrava:
        'Toque em Serviço Iniciado na tarefa para liberar o checklist da caixa de válvula, falhas e fotos.',
    labelBotaoConcluir: 'Enviar e Concluir Válvula',
    mensagemSemMedidas:
        'Nenhum parâmetro de inspeção retornado para esta válvula. Use Etapas, Falhas ou Fotos abaixo.',
    permiteFallbackRdsPadrao: false,
    exibeChipsTestPoint: false,
    corHex: 0xFF0284C7,
  ),
  TipoServicoOs.rds: PerfilServicoOs(
    tipo: TipoServicoOs.rds,
    id: 'rds',
    rotulo: 'Estação RDS / EMRP',
    rotuloCurto: 'RDS / EMRP',
    prefixoObjeto: 'ESTAÇÃO',
    mensagemTrava:
        'Toque em Serviço Iniciado na tarefa para liberar Medidas RDS (inclusive Telemetria e Corretor de Vazão), Falhas e Fotos.',
    labelBotaoConcluir: 'Enviar e Concluir Estação',
    mensagemSemMedidas:
        'Esta estação ainda não possui parâmetros configurados nesta tela. Use Etapas, Falhas ou Fotos abaixo.',
    permiteFallbackRdsPadrao: true,
    exibeChipsTestPoint: true,
    corHex: 0xFF0EA5E9,
  ),
  TipoServicoOs.odo: PerfilServicoOs(
    tipo: TipoServicoOs.odo,
    id: 'odo',
    rotulo: 'Odorização / COG',
    rotuloCurto: 'Odor / COG',
    prefixoObjeto: 'PONTO DE ODORIZAÇÃO',
    mensagemTrava:
        'Toque em Serviço Iniciado na tarefa para liberar as leituras de Odorização / COG, Falhas e Fotos.',
    labelBotaoConcluir: 'Enviar e Concluir Odorização',
    mensagemSemMedidas:
        'Nenhum parâmetro de odorização configurado no IFS10 para este objeto. Use Etapas, Falhas ou Fotos abaixo.',
    permiteFallbackRdsPadrao: false,
    exibeChipsTestPoint: true,
    corHex: 0xFFD97706,
  ),
  TipoServicoOs.cato: PerfilServicoOs(
    tipo: TipoServicoOs.cato,
    id: 'cato',
    rotulo: 'Proteção Catódica / SPC',
    rotuloCurto: 'SPC / Catódica',
    prefixoObjeto: 'PONTO SPC',
    mensagemTrava:
        'Toque em Serviço Iniciado na tarefa para liberar as leituras de Proteção Catódica (SPC) / Retificador, Falhas e Fotos.',
    labelBotaoConcluir: 'Enviar e Concluir Ponto SPC',
    mensagemSemMedidas:
        'Nenhum parâmetro SPC / Retificador configurado no IFS10 para este objeto. Use Etapas, Falhas ou Fotos abaixo.',
    permiteFallbackRdsPadrao: false,
    exibeChipsTestPoint: true,
    corHex: 0xFF7C3AED,
  ),
  TipoServicoOs.leitura: PerfilServicoOs(
    tipo: TipoServicoOs.leitura,
    id: 'leitura',
    rotulo: 'Leitura Comercial',
    rotuloCurto: 'Leitura',
    prefixoObjeto: 'ROTA DE LEITURA',
    mensagemTrava:
        'Toque em Serviço Iniciado na tarefa para liberar o registro da leitura, observações, falhas e fotos.',
    labelBotaoConcluir: 'Concluir Leitura',
    mensagemSemMedidas:
        'Rota de leitura sem parâmetros no objeto. Registre etapas, observações/falhas e conclua ao finalizar.',
    permiteFallbackRdsPadrao: false,
    exibeChipsTestPoint: false,
    corHex: 0xFF0D9488,
  ),
  TipoServicoOs.patrulha: PerfilServicoOs(
    tipo: TipoServicoOs.patrulha,
    id: 'patrulha',
    rotulo: 'Patrulha de Faixa',
    rotuloCurto: 'Patrulha',
    prefixoObjeto: 'TRECHO / FAIXA',
    mensagemTrava:
        'Toque em Serviço Iniciado na tarefa para liberar os apontamentos de não-conformidade da faixa e fotos.',
    labelBotaoConcluir: 'Concluir Patrulha',
    mensagemSemMedidas:
        'Serviço de patrulha de faixa sem medições numéricas. Use Etapas, Apontar Falha p/ Painel e Fotos.',
    permiteFallbackRdsPadrao: false,
    exibeChipsTestPoint: false,
    corHex: 0xFF65A30D,
  ),
  TipoServicoOs.inspecaoGeral: PerfilServicoOs(
    tipo: TipoServicoOs.inspecaoGeral,
    id: 'geral',
    rotulo: 'Inspeção / Operacional',
    rotuloCurto: 'Geral',
    prefixoObjeto: 'OBJETO',
    mensagemTrava:
        'Toque em Serviço Iniciado na tarefa para liberar os campos da tarefa, etapas, falhas e fotos.',
    labelBotaoConcluir: 'Enviar e Concluir Tarefa',
    mensagemSemMedidas:
        'Nenhum parâmetro de medição configurado no IFS10 para este objeto. Use Etapas, Falhas ou Fotos abaixo.',
    permiteFallbackRdsPadrao: false,
    exibeChipsTestPoint: false,
    corHex: 0xFF64748B,
  ),
};

const List<TipoServicoOs> kOpcoesManualServicoOs = [
  TipoServicoOs.valvula,
  TipoServicoOs.rds,
  TipoServicoOs.odo,
  TipoServicoOs.cato,
  TipoServicoOs.leitura,
  TipoServicoOs.patrulha,
  TipoServicoOs.inspecaoGeral,
];

PerfilServicoOs perfilServicoOs(TipoServicoOs tipo) =>
    _kPerfisServicoOs[tipo] ?? _kPerfisServicoOs[TipoServicoOs.inspecaoGeral]!;

TipoServicoOs? tipoServicoOsPorId(String? id) {
  final limpo = (id ?? '').trim().toLowerCase();
  if (limpo.isEmpty) return null;
  for (final e in _kPerfisServicoOs.entries) {
    if (e.value.id == limpo || e.key.name.toLowerCase() == limpo) {
      return e.key;
    }
  }
  return null;
}

final RegExp _rxRotaCaixaValvula = RegExp(r'^[A-Z]{2,3}-[1-4]T-R\d+');

/// Classifica o tipo real de serviço de uma OS / tarefa segundo os padrões auditados
/// no histórico de produção do IFS10 (`WorkOrderSet`, `JtTaskSet` e `EquipmentObjectParamSet`).
TipoServicoOs classificarServicoOs({
  String rounddefId = '',
  String titulo = '',
  String workTypeId = '',
  String mchCode = '',
  String taskDescription = '',
  List<ParametroRds> parametrosReais = const [],
}) {
  final rd = rounddefId.trim().toUpperCase();
  final wt = workTypeId.trim().toUpperCase();
  final obj = mchCode.trim().toUpperCase();
  final texto = normalizarTextoBuscaRds('$rounddefId $titulo $taskDescription');

  // 1. Leitura comercial
  if (wt == 'LEITURA' ||
      texto.contains('leitura rota') ||
      texto.contains('leitura dos volumes') ||
      texto.contains('medidores mecanicos')) {
    return TipoServicoOs.leitura;
  }

  // 2. Patrulha / Conservação de Faixa
  if (wt == 'PATRULHA' ||
      rd.startsWith('PAT') ||
      texto.contains('patrulh')) {
    return TipoServicoOs.patrulha;
  }

  // 3. Caixa de Válvula (ex.: BA-1T-R1, PR-2T-R2, LA-1T-R4, VALV2..6, VALVUAÇO, VALACELD, -VE-)
  if (rd.startsWith('VALV') ||
      rd.startsWith('VALAC') ||
      _rxRotaCaixaValvula.hasMatch(rd) ||
      texto.contains('caixa de valvula') ||
      texto.contains('caixas de valvula') ||
      texto.contains('inspecionar caixa de valvula') ||
      texto.contains('inspecao de valvulas') ||
      texto.contains('valvulas de pead') ||
      texto.contains('valvulas de aco') ||
      obj.contains('-VE-')) {
    return TipoServicoOs.valvula;
  }

  // 4. Proteção Catódica / Retificador / SPC
  if (rd.startsWith('CATO') ||
      rd.startsWith('SPC') ||
      texto.contains('catodic') ||
      texto.contains('potencial de pte') ||
      texto.contains('retificador') ||
      texto.contains('protecao catod') ||
      obj.contains('-PT-') ||
      obj.contains('-RET')) {
    return TipoServicoOs.cato;
  }

  // 5. Odorização / COG (antes de RDS genérico, exceto rotinas RDS de Sabado/EMRP que citam CGR1-UO)
  final ehRotaRdsExplicita = const {'CENTRAL', 'CENTRAL2', 'PERIF', 'PERIF2', 'RDSSAB'}.contains(rd) ||
      rd.startsWith('RDS') ||
      rd.startsWith('INS-14') ||
      rd.startsWith('INSP-14') ||
      rd.startsWith('INS-ELD') ||
      rd.startsWith('INSP-ELD') ||
      rd.endsWith('_M');

  if (!ehRotaRdsExplicita &&
      (rd.startsWith('ODO') ||
          rd.startsWith('ISPCOG') ||
          rd.startsWith('INSPCOG') ||
          rd.startsWith('REC-ODO') ||
          texto.contains('concentracao de odor') ||
          texto.contains('conc. odor') ||
          texto.contains('tht e tbm') ||
          texto.contains('recarga de odorante') ||
          texto.contains('transferencia de odorante') ||
          texto.contains('odoriz'))) {
    return TipoServicoOs.odo;
  }

  // 6. Estação RDS / EMRP / ERP / ERS / UO
  if (ehRotaRdsExplicita ||
      texto.contains('emrp') ||
      texto.contains('rota central') ||
      texto.contains('rota periferica') ||
      texto.contains('rotina de sabado') ||
      texto.contains('estacoes grandes') ||
      texto.contains('estacoes pequenas') ||
      texto.contains('inspecao das estacoes') ||
      texto.contains('inspecao rotineira da estacao') ||
      texto.contains('manutencao completa') ||
      texto.contains('medidas rds') ||
      obj.startsWith('CGR1-') ||
      obj.startsWith('CGR2-') ||
      obj.startsWith('CGR3-') ||
      obj.startsWith('CGRE-') ||
      obj.startsWith('TLG1-ERS') ||
      obj.startsWith('TLG1-UO') ||
      obj.startsWith('TLG1-VCP') ||
      obj.startsWith('TLG1-M-') ||
      obj.startsWith('TLG2-STL') ||
      obj.startsWith('TLG2-CGL')) {
    return TipoServicoOs.rds;
  }

  // 7. Evidência pelos parâmetros reais cadastrados no IFS (com TestPntSeq real)
  final reais = parametrosReais.where((p) => p.testPntSeq != null).toList();
  if (reais.isNotEmpty) {
    final cods = reais.map((p) => p.codigo.trim().toUpperCase()).toSet();
    final tps = reais.map((p) => p.testPointPadrao.trim().toUpperCase()).toSet();

    if (cods.any((c) => const {'PTMAX', 'PTMIN', 'PTPRE', 'PTCA', 'VCAME', 'VCCRS', 'VCCSH', 'ICCRS'}.contains(c)) ||
        tps.any((t) => t == 'PONTO DE TESTE' || t == 'MPP' || t == 'MPI' || t.startsWith('RET_'))) {
      return TipoServicoOs.cato;
    }
    if (cods.any((c) => const {'P_ENT', 'PSAI', 'V_COR', 'P_TA', 'P_TB', '21PEN', '22PEN'}.contains(c)) ||
        tps.any((t) => t == 'RDS_PRES' || t == 'RDS_TLG')) {
      return TipoServicoOs.rds;
    }
    if ((cods.contains('ST') && tps.contains('STATUS')) ||
        (cods.contains('%LEL') && tps.contains('LEL')) ||
        cods.any((c) => const {'MANOB', 'ENCO', 'PROB', 'PLTAG', 'LIMP'}.contains(c))) {
      return TipoServicoOs.valvula;
    }
    if (tps.any((t) => t == 'COG' || t == 'I.ODOR')) {
      return TipoServicoOs.odo;
    }
  }

  // Fallback legado apenas quando há texto genérico de "rota" com estação desconhecida? Não:
  // evita injetar RDS falso em OS genérica.
  return TipoServicoOs.inspecaoGeral;
}
