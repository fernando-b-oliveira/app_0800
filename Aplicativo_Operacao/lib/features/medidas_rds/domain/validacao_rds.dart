import 'estacoes_primordiais.dart';

/// Códigos de parâmetros de Proteção Catódica (SPC) que operam com potenciais negativos.
const Set<String> kCodigosSpcNegativos = {
  'PTMAX',
  'PTMIN',
  'PTPRE',
  'PTCA',
};

/// Códigos acumulativos/totalizadores (energia, volume, medidor).
const Set<String> kCodigosAcumuladoresRds = {
  'V_COR',
  '21COR',
  '22COR',
  'VC-TA',
  'VC-TB',
  'V_NCO',
  '21NCO',
  '22NCO',
  'V_NCA',
  'V_NCB',
  'EN_EL',
  'M_MED',
  '2-1LM',
  '2-2LM',
};

const Set<String> _kCodigosTemperaturaRds = {
  'T_ENT',
  'T_SAI',
  'T_MED',
  '21TS',
  '22TS',
  '21TCV',
  '22TCV',
};

/// Indica se o parâmetro aceita entrada com sinal negativo (ex.: SPC).
bool ehParametroAceitaNegativo(ParametroRds p) {
  final cod = p.codigo.trim().toUpperCase();
  if (kCodigosSpcNegativos.contains(cod)) return true;
  if (p.testPointPadrao.trim().toUpperCase() == 'PONTO DE TESTE') return true;
  if ((p.ultimaLeitura ?? '').trim().startsWith('-')) return true;
  return false;
}

/// Indica se o parâmetro é um acumulador crescente.
bool ehParametroAcumulador(ParametroRds p) {
  final cod = p.codigo.trim().toUpperCase();
  if (kCodigosAcumuladoresRds.contains(cod)) return true;
  final tipoIfs = (p.parameterType ?? '').trim().toUpperCase();
  return tipoIfs.contains('ACCUM');
}

class AlertaSanidadeRds {
  final String tipo; // 'acumulador_menor' | 'negativo_incomum' | 'discrepancia_5x'
  final String mensagem;

  const AlertaSanidadeRds({
    required this.tipo,
    required this.mensagem,
  });
}

/// Avalia sanidade da leitura digitada em comparação com a última leitura do IFS10.
/// Retorna `null` se estiver plausível; nunca bloqueia a digitação ou envio.
AlertaSanidadeRds? avaliarSanidadeMedidaRds(ParametroRds p, String valorTexto) {
  if (p.tipo != TipoCampoRds.numero) return null;
  final novo = normalizarValorMedida(valorTexto);
  if (novo == null) return null;

  final cod = p.codigo.trim().toUpperCase();
  if (novo < 0 && !ehParametroAceitaNegativo(p) && !_kCodigosTemperaturaRds.contains(cod)) {
    return const AlertaSanidadeRds(
      tipo: 'negativo_incomum',
      mensagem: 'Valor negativo incomum para este parâmetro.',
    );
  }

  final ultRaw = (p.ultimaLeitura ?? '').trim();
  final ult = normalizarValorMedida(ultRaw);
  if (ult == null) return null;

  if (ehParametroAcumulador(p) && novo < ult) {
    return AlertaSanidadeRds(
      tipo: 'acumulador_menor',
      mensagem: 'Menor que a última ($ultRaw). Confirme se houve troca/virada.',
    );
  }

  if (!ehParametroAcumulador(p) && ult > 0) {
    final diffAbs = (novo - ult).abs();
    final muitoMaior = novo >= ult * 5;
    final muitoMenor = novo > 0 && novo <= ult / 5;
    if ((muitoMaior || muitoMenor) && diffAbs >= 1) {
      return AlertaSanidadeRds(
        tipo: 'discrepancia_5x',
        mensagem: 'Diferença grande da última ($ultRaw). Verifique a vírgula.',
      );
    }
  }

  return null;
}
