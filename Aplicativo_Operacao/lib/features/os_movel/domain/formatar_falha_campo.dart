// Formatação padrão de campo (0800 / Acompanhamento), validação estrita e regras puras de os_movel.
import 'dart:convert';
import '../../medidas_rds/domain/estacoes_primordiais.dart';
import 'classificar_servico_os.dart';
import 'os_horarios_regras.dart';
import 'os_movel_models.dart';
export 'os_horarios_regras.dart';
export 'os_movel_models.dart';

ResultadoValidacaoCampo validarFinalizacaoOsCampo({
  required String tecnicoNome,
  required Map<String, String> pontos,
  Map<String, bool> pontosNaoTem = const {},
  required bool is0800,
  required bool isAcomp,
  required Map<String, dynamic> dados0800,
  required Map<String, dynamic> dadosAcomp,
  required String relatoCampo,
  required bool semRelato,
}) {
  final faltantes = <String>{};
  final msgs = <String>[];

  void addErro(String chave, String msg) {
    faltantes.add(chave);
    msgs.add(msg);
  }

  if (tecnicoNome.trim().isEmpty) {
    addErro('tecnicoNome', 'Nome do Técnico');
  }

  const defsPontos = [
    ('saida', '1. Saída da MSGÁS'),
    ('chegada', '2. Chegada no Local'),
    ('inicioBo', '3. Início do Diagnóstico'),
    ('fim', '4. Saída do Local (Fim)'),
  ];
  for (final (key, label) in defsPontos) {
    if (pontosNaoTem[key] == true) continue;
    final val = (pontos[key] ?? '').trim();
    if (val.isEmpty) {
      addErro('ponto_$key', 'Horário $label (preencha ou marque "Não tem")');
    } else if (!ehHoraValida(val)) {
      addErro('ponto_$key', 'Horário $label inválido (use HH:mm)');
    }
  }

  if (is0800) {
    if (!ehDataYmdValida(dados0800['data']?.toString())) {
      addErro('0800_data', '0800: Data');
    }
    if (dados0800['semHoraChamada'] != true) {
      final hc = (dados0800['horaChamada'] ?? '').toString().trim();
      if (hc.isEmpty) {
        addErro('0800_horaChamada', '0800: Hora da Chamada (preencha ou marque "Não tem")');
      } else if (!ehHoraValida(hc)) {
        addErro('0800_horaChamada', '0800: Hora da Chamada inválida (use HH:mm)');
      }
    }
    if (dados0800['semCliente'] != true && (dados0800['cliente'] ?? '').toString().trim().isEmpty) {
      addErro('0800_cliente', '0800: Nome do Cliente (preencha ou marque "Não tem")');
    }
    if (dados0800['semAutor'] != true && (dados0800['autor'] ?? '').toString().trim().isEmpty) {
      addErro('0800_autor', '0800: Autor do Chamado (preencha ou marque "Não tem")');
    }
    if (dados0800['semTelAutor'] != true && (dados0800['telAutor'] ?? '').toString().trim().isEmpty) {
      addErro('0800_telAutor', '0800: Telefone do Autor (preencha ou marque "Não tem")');
    }
    if (dados0800['semOcorrencia'] != true && (dados0800['ocorrencia'] ?? '').toString().trim().isEmpty) {
      addErro('0800_ocorrencia', '0800: Ocorrência');
    }
  }

  if (isAcomp) {
    if (!ehDataYmdValida(dadosAcomp['data']?.toString())) {
      addErro('acomp_data', 'Acompanhamento: Data');
    }
    if (dadosAcomp['semEmpresa'] != true && (dadosAcomp['empresa'] ?? '').toString().trim().isEmpty) {
      addErro('acomp_empresa', 'Acompanhamento: Empresa (preencha ou marque "Não tem")');
    }
    if (dadosAcomp['semEndereco'] != true && (dadosAcomp['endereco'] ?? '').toString().trim().isEmpty) {
      addErro('acomp_endereco', 'Acompanhamento: Endereço (preencha ou marque "Não tem")');
    }
    if ((dadosAcomp['situacao'] ?? '').toString().trim().isEmpty) {
      addErro('acomp_situacao', 'Acompanhamento: Situação');
    }
    if ((dadosAcomp['estagio'] ?? '').toString().trim().isEmpty) {
      addErro('acomp_estagio', 'Acompanhamento: Estágio do Serviço');
    }
  }

  final ocor0800 = (is0800 && dados0800['semOcorrencia'] != true)
      ? (dados0800['ocorrencia'] ?? '').toString().trim().toLowerCase()
      : '';
  if (ocor0800 == 'outros') {
    if (semRelato || relatoCampo.trim().isEmpty) {
      addErro(
        'relatoCampo',
        'Descrição / Relato do Atendimento (obrigatório descrever quando Ocorrência = Outros)',
      );
    }
  } else if (!semRelato && relatoCampo.trim().isEmpty) {
    addErro('relatoCampo', 'Descrição / Relato do Atendimento (preencha ou marque "Não tem")');
  }

  return ResultadoValidacaoCampo(
    valido: faltantes.isEmpty,
    chavesFaltantes: faltantes,
    mensagens: msgs,
  );
}

String _valOuNaoTem(String? v, [bool naoTem = false]) {
  if (naoTem) return 'Não tem';
  final s = (v ?? '').trim();
  return s.isEmpty ? 'Não tem' : s;
}

String _dataBr(String? ymd) {
  final s = (ymd ?? '').trim();
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
  if (m != null) return '${m.group(3)}/${m.group(2)}/${m.group(1)}';
  return s.isEmpty ? 'Não tem' : s;
}

String _removerBlocoAnterior(String falhaOriginal) {
  var texto = falhaOriginal;
  for (final marcador in const [
    '=== REGISTRO DE CAMPO (DISPOSITIVO MÓVEL) ===',
    'REGISTRO DE CAMPO (DISPOSITIVO MÓVEL)',
  ]) {
    if (texto.contains(marcador)) {
      texto = texto.split(marcador)[0];
    }
  }
  return texto.trim();
}

/// Identifica quais pontos de horário sofreram ajuste manual pelo técnico
/// em relação ao horário originalmente batido no apontamento do IFS10.
List<String> listarPontosEditadosManualmente({
  required Map<String, String> pontos,
  Map<String, String> pontosBatidos = const {},
  Map<String, bool> pontosEditadosManual = const {},
  Map<String, bool> pontosNaoTem = const {},
}) {
  const defs = [
    ('saida', 'Saída da MSGÁS'),
    ('chegada', 'Chegada no Local'),
    ('inicioBo', 'Início do Diagnóstico'),
    ('fim', 'Finalização / Saída do Local'),
  ];
  final ajustados = <String>[];
  for (final (chave, nome) in defs) {
    final marcadoManual = pontosEditadosManual[chave] == true;
    final valAtual = (pontos[chave] ?? '').trim();
    final valBatido = (pontosBatidos[chave] ?? '').trim();
    final naoTem = pontosNaoTem[chave] == true;
    final divergiuDaBatida = !naoTem && valAtual.isNotEmpty && valBatido.isNotEmpty && valAtual != valBatido;
    if (marcadoManual || divergiuDaBatida) {
      ajustados.add(nome);
    }
  }
  return ajustados;
}

String montarTextoFalhaCampo({
  String falhaOriginal = '',
  required String tecnicoNome,
  required Map<String, String> pontos,
  Map<String, bool> pontosNaoTem = const {},
  Map<String, String> pontosBatidos = const {},
  Map<String, bool> pontosEditadosManual = const {},
  required bool is0800,
  required bool isAcomp,
  required Map<String, dynamic> dados0800,
  required Map<String, dynamic> dadosAcomp,
  String relatoCampo = '',
  bool semRelato = false,
}) {
  final linhas = <String>[];
  final origLimpo = _removerBlocoAnterior(falhaOriginal);
  if (origLimpo.isNotEmpty) {
    linhas.add(origLimpo.replaceAll('\r\n', '\n').replaceAll('\n', '\r\n'));
    linhas.add('');
  }

  final tipos = <String>[];
  if (is0800) tipos.add('0800');
  if (isAcomp) tipos.add('Acompanhamento');
  if (tipos.isEmpty) tipos.add('Serviço Normal');

  final dataRef = _dataBr((dados0800['data'] ?? dadosAcomp['data'])?.toString());
  linhas.add('REGISTRO DE CAMPO (DISPOSITIVO MÓVEL)');
  linhas.add('----------------------------------------');
  linhas.add('Técnico: ${_valOuNaoTem(tecnicoNome)}');
  linhas.add('Data: $dataRef');
  linhas.add('Tipo de Atendimento: ${tipos.join(' + ')}');
  linhas.add('');

  linhas.add('HORÁRIOS DE CAMPO');
  linhas.add('Saída da MSGÁS: ${_valOuNaoTem(pontos['saida'], pontosNaoTem['saida'] == true)}');
  linhas.add('Chegada no Local: ${_valOuNaoTem(pontos['chegada'], pontosNaoTem['chegada'] == true)}');
  linhas.add('Início do Diagnóstico: ${_valOuNaoTem(pontos['inicioBo'], pontosNaoTem['inicioBo'] == true)}');
  linhas.add('Finalização / Saída do Local: ${_valOuNaoTem(pontos['fim'], pontosNaoTem['fim'] == true)}');

  if (is0800) {
    linhas.add('');
    linhas.add('DADOS DO 0800');
    linhas.add('Hora da Chamada: ${_valOuNaoTem(dados0800['horaChamada']?.toString(), dados0800['semHoraChamada'] == true)}');
    linhas.add('Nome do Cliente: ${_valOuNaoTem(dados0800['cliente']?.toString(), dados0800['semCliente'] == true)}');
    linhas.add('Autor do Chamado: ${_valOuNaoTem(dados0800['autor']?.toString(), dados0800['semAutor'] == true)}');
    linhas.add('Telefone do Autor: ${_valOuNaoTem(dados0800['telAutor']?.toString(), dados0800['semTelAutor'] == true)}');
    linhas.add('Ocorrência: ${_valOuNaoTem(dados0800['ocorrencia']?.toString(), dados0800['semOcorrencia'] == true)}');
  }

  if (isAcomp) {
    linhas.add('');
    linhas.add('DADOS DO ACOMPANHAMENTO');
    linhas.add('Empresa: ${_valOuNaoTem(dadosAcomp['empresa']?.toString(), dadosAcomp['semEmpresa'] == true)}');
    linhas.add('Endereço: ${_valOuNaoTem(dadosAcomp['endereco']?.toString(), dadosAcomp['semEndereco'] == true)}');
    linhas.add('Situação: ${_valOuNaoTem(dadosAcomp['situacao']?.toString() ?? 'Acompanhamento')}');
    linhas.add('Tipo de Manutenção: ${_valOuNaoTem(dadosAcomp['tipoManut']?.toString() ?? 'ACOMP')}');
    linhas.add('Estágio do Serviço: ${_valOuNaoTem(dadosAcomp['estagio']?.toString() ?? 'S_DANO')}');
    linhas.add('Prioridade: 2');
  }

  linhas.add('');
  linhas.add('DESCRIÇÃO / RELATO DO ATENDIMENTO');
  linhas.add(_valOuNaoTem(relatoCampo, semRelato));

  final editados = listarPontosEditadosManualmente(
    pontos: pontos,
    pontosBatidos: pontosBatidos,
    pontosEditadosManual: pontosEditadosManual,
    pontosNaoTem: pontosNaoTem,
  );
  if (editados.isNotEmpty) {
    linhas.add('');
    linhas.add('OBSERVAÇÃO DE HORÁRIOS');
    linhas.add(
      'Considerar os horários informados nesta descrição (inclusive chegada) e não os da aba Lançamento, pois houve ajuste manual pelo técnico (${editados.join(', ')}).',
    );
  }
  return linhas.join('\r\n');
}

/// Remove o bloco `OBSERVAÇÃO DE HORÁRIOS` (exclusivo do `ErrDescrLo` no IFS10)
/// antes de copiar ou compartilhar o resumo do atendimento no Microsoft Teams.
String removerObservacaoHorariosParaTeams(String texto) {
  if (texto.isEmpty) return texto;
  final sep = texto.contains('\r\n') ? '\r\n' : '\n';
  final linhas = texto.replaceAll('\r\n', '\n').split('\n');
  final saida = <String>[];
  var pulandoObs = false;
  for (final linha in linhas) {
    final norm = linha.trim().toUpperCase();
    if (norm == 'OBSERVAÇÃO DE HORÁRIOS' || norm == 'OBSERVACAO DE HORARIOS') {
      pulandoObs = true;
      while (saida.isNotEmpty && saida.last.trim().isEmpty) {
        saida.removeLast();
      }
      continue;
    }
    if (pulandoObs) {
      if (linha.trim().isEmpty) {
        pulandoObs = false;
      }
      continue;
    }
    saida.add(linha);
  }
  while (saida.isNotEmpty && saida.last.trim().isEmpty) {
    saida.removeLast();
  }
  return saida.join(sep);
}

/// Reconstrói os campos preenchidos pelo técnico a partir do texto padronizado
/// salvo em `ErrDescrLo` (`REGISTRO DE CAMPO (DISPOSITIVO MÓVEL)`), garantindo que
/// OS na aba `Serv. Concl.` exibam tudo que foi preenchido mesmo sem rascunho local.
Map<String, dynamic>? extrairRascunhoDeFalhaOriginal(
  String falhaOriginal, {
  String fallbackTecnico = '',
  String fallbackEndereco = '',
}) {
  const marcadorNovo = 'REGISTRO DE CAMPO (DISPOSITIVO MÓVEL)';
  const marcadorAntigo = '=== REGISTRO DE CAMPO (DISPOSITIVO MÓVEL) ===';
  var idx = falhaOriginal.indexOf(marcadorNovo);
  if (idx < 0) idx = falhaOriginal.indexOf(marcadorAntigo);
  if (idx < 0) return null;

  final bloco = falhaOriginal.substring(idx).replaceAll('\r\n', '\n');
  final linhas = bloco.split('\n');

  final pontos = <String, String>{};
  final pontosNaoTem = <String, bool>{};
  final dados0800 = <String, dynamic>{};
  final dadosAcomp = <String, dynamic>{};
  var is0800 = false;
  var isAcomp = false;
  var tecnicoNome = fallbackTecnico;
  var dataYmd = DateTime.now().toIso8601String().substring(0, 10);
  var relatoCampo = '';
  var semRelato = false;
  var emRelato = false;
  final relatoLinhas = <String>[];

  String? brParaYmd(String s) {
    final m = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(s.trim());
    if (m != null) return '${m.group(3)}-${m.group(2)}-${m.group(1)}';
    return null;
  }

  void aplicarPonto(String key, String val) {
    if (val.toLowerCase() == 'não tem') {
      pontosNaoTem[key] = true;
    } else if (ehHoraValida(val)) {
      pontos[key] = val;
      pontosNaoTem[key] = false;
    }
  }

  void aplicarCampoComSem(Map<String, dynamic> map, String kVal, String kSem, String val) {
    if (val.toLowerCase() == 'não tem') {
      map[kSem] = true;
      map[kVal] = '';
    } else {
      map[kSem] = false;
      map[kVal] = val;
    }
  }

  for (final raw in linhas) {
    final l = raw.trim();
    if (emRelato) {
      relatoLinhas.add(raw);
      continue;
    }
    if (l == 'DESCRIÇÃO / RELATO DO ATENDIMENTO') {
      emRelato = true;
      continue;
    }
    if (l == 'DADOS DO 0800') {
      is0800 = true;
      continue;
    }
    if (l == 'DADOS DO ACOMPANHAMENTO') {
      isAcomp = true;
      continue;
    }
    final sep = l.indexOf(':');
    if (sep <= 0) continue;
    final chave = l.substring(0, sep).trim();
    final val = l.substring(sep + 1).trim();

    switch (chave) {
      case 'Técnico':
        if (val.isNotEmpty && val.toLowerCase() != 'não tem') tecnicoNome = val;
        break;
      case 'Data':
        final conv = brParaYmd(val);
        if (conv != null) dataYmd = conv;
        break;
      case 'Tipo de Atendimento':
        if (val.contains('0800')) is0800 = true;
        if (val.contains('Acompanhamento')) isAcomp = true;
        break;
      case 'Saída da MSGÁS':
        aplicarPonto('saida', val);
        break;
      case 'Chegada no Local':
        aplicarPonto('chegada', val);
        break;
      case 'Início do Diagnóstico':
      case 'Início do Atendimento (B.O.)':
        aplicarPonto('inicioBo', val);
        break;
      case 'Finalização / Saída do Local':
        aplicarPonto('fim', val);
        break;
      case 'Hora da Chamada':
        aplicarCampoComSem(dados0800, 'horaChamada', 'semHoraChamada', val);
        break;
      case 'Nome do Cliente':
        aplicarCampoComSem(dados0800, 'cliente', 'semCliente', val);
        break;
      case 'Autor do Chamado':
        aplicarCampoComSem(dados0800, 'autor', 'semAutor', val);
        break;
      case 'Telefone do Autor':
        aplicarCampoComSem(dados0800, 'telAutor', 'semTelAutor', val);
        break;
      case 'Ocorrência':
        aplicarCampoComSem(dados0800, 'ocorrencia', 'semOcorrencia', val);
        break;
      case 'Empresa':
        aplicarCampoComSem(dadosAcomp, 'empresa', 'semEmpresa', val);
        break;
      case 'Endereço':
        aplicarCampoComSem(dadosAcomp, 'endereco', 'semEndereco', val);
        break;
      case 'Situação':
        if (val.toLowerCase() != 'não tem') dadosAcomp['situacao'] = val;
        break;
      case 'Tipo de Manutenção':
        if (val.toLowerCase() != 'não tem') dadosAcomp['tipoManut'] = val;
        break;
      case 'Estágio do Serviço':
        if (val.toLowerCase() != 'não tem') dadosAcomp['estagio'] = val;
        break;
    }
  }

  final relJoined = relatoLinhas.join('\n').trim();
  if (relJoined.toLowerCase() == 'não tem') {
    semRelato = true;
    relatoCampo = '';
  } else {
    relatoCampo = relJoined;
  }

  dados0800['data'] = dataYmd;
  dadosAcomp['data'] = dataYmd;
  dadosAcomp.putIfAbsent('endereco', () => fallbackEndereco);
  dadosAcomp.putIfAbsent('situacao', () => 'Acompanhamento');
  dadosAcomp.putIfAbsent('tipoManut', () => 'ACOMP');
  dadosAcomp.putIfAbsent('estagio', () => 'S_DANO');

  return {
    'tecnicoNome': tecnicoNome,
    'pontos': pontos,
    'pontosNaoTem': pontosNaoTem,
    'fotos': <FotoMovelAnexada>[],
    'is0800': is0800,
    'isAcomp': isAcomp,
    'dados0800': dados0800,
    'dadosAcomp': dadosAcomp,
    'relatoCampo': relatoCampo,
    'semRelato': semRelato,
    'faltantes': <String>{},
  };
}

/// Detecta o tipo inicial de atendimento a partir do título/descrição da OS,
/// evitando falso positivo de "Emergencial" como 0800 quando a OS é de Acompanhamento.
({bool is0800, bool isAcomp}) detectarTipoAtendimentoInicial(String titulo, String falhaOriginal) {
  final texto = '$titulo $falhaOriginal'.toLowerCase();
  final temAcomp = texto.contains('acomp');
  final tem0800Explicito = texto.contains('0800');
  if (temAcomp && !tem0800Explicito) {
    return (is0800: false, isAcomp: true);
  }
  return (
    is0800: RegExp(r'0800|vazamento|cheiro|emerg').hasMatch(texto),
    isAcomp: temAcomp,
  );
}

bool contemPalavraTeste(String texto) =>
    RegExp(r'\btest(?:e|es|ando|ar)\b', caseSensitive: false).hasMatch(texto.trim());

String? validarDiretrizOs(
  String raw, {
  required bool modo0800,
  bool modoAcompEmergencial = false,
  bool exigiuOutro0800 = false,
}) {
  final formatada = formatarDiretrizNovaOs(
    raw,
    modo0800: modo0800,
    modoAcompEmergencial: modoAcompEmergencial,
  );
  if (formatada.isEmpty) {
    return 'Informe a diretriz / descrição curta da OS.';
  }
  if (modo0800) {
    final semPrefixo = raw
        .trim()
        .replaceFirst(RegExp(r'^0800\s*[-–:]?\s*', caseSensitive: false), '')
        .trim();
    if (semPrefixo.isEmpty ||
        (exigiuOutro0800 &&
            (semPrefixo.toLowerCase() == 'outro' || semPrefixo.toLowerCase() == 'outros'))) {
      return 'Descreva o motivo/ocorrência do 0800 após "0800 - ".';
    }
    if (exigiuOutro0800 && semPrefixo.length < 3) {
      return 'Escreva a descrição do 0800 na diretriz (mínimo 3 caracteres).';
    }
  }
  if (contemPalavraTeste(raw) || contemPalavraTeste(formatada)) {
    return 'Não é permitido usar a palavra "teste" na diretriz da OS em produção.';
  }
  return null;
}

/// Formata a diretriz (ErrDescr, max 60 chars) seguindo o padrão 0800,
/// Acompanhamento Emergencial ou genérico.
String formatarDiretrizNovaOs(
  String raw, {
  required bool modo0800,
  bool modoAcompEmergencial = false,
}) {
  final limpa = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (limpa.isEmpty) return '';
  final up = limpa.toUpperCase();
  final base = (modo0800 && !up.startsWith('0800'))
      ? '0800 - $limpa'
      : (modoAcompEmergencial && !up.startsWith('ACOMP'))
          ? 'Acomp. Emergencial - $limpa'
          : limpa;
  return base.length > 60 ? base.substring(0, 60).trimRight() : base;
}

/// Monta o payload JSON padrão IFS10 para criação de OS (ActiveSeparateSet).
Map<String, dynamic> montarPayloadNovaOs({
  required String company,
  required String site,
  required String orgCode,
  required String diretriz,
  required String reportedBy,
  required String agoraIso,
  String workTypeId = '0800',
  String mchCode = '',
  String errDescrLo = '',
  String priorityId = '',
  bool modo0800 = true,
  bool modoAcompEmergencial = false,
}) {
  final errDescr = formatarDiretrizNovaOs(
    diretriz,
    modo0800: modo0800,
    modoAcompEmergencial: modoAcompEmergencial,
  );
  final sSite = site.trim().isNotEmpty ? site.trim() : 'CGR';
  final sOrg = orgCode.trim().isNotEmpty ? orgCode.trim() : 'OCGR';
  final sCompany = company.trim().isNotEmpty ? company.trim() : 'MSGAS';
  final payload = <String, dynamic>{
    'Company': sCompany,
    'Contract': sSite,
    'OrgCode': sOrg,
    'ConnectionType': 'Equipment',
    'FaultRepFlag': true,
    'ErrDescr': errDescr,
    'ReportedBy': reportedBy.trim(),
    'AuthorizeCode': 'ANDREL',
    'OriginatingSystem': 'MWO',
    'RegDate': agoraIso,
  };
  if (workTypeId.trim().isNotEmpty) {
    payload['WorkTypeId'] = workTypeId.trim();
  }
  if (mchCode.trim().isNotEmpty) {
    payload['MchCode'] = mchCode.trim().toUpperCase();
    payload['MchCodeContract'] = sSite;
  }
  if (errDescrLo.trim().isNotEmpty) {
    payload['ErrDescrLo'] = errDescrLo.trim();
  }
  if (priorityId.trim().isNotEmpty) {
    payload['PriorityId'] = priorityId.trim();
  }
  return payload;
}

/// Monta o payload JSON para criação de uma tarefa de trabalho (JtTaskSet).
Map<String, dynamic> montarPayloadNovaTarefa({
  required int woNo,
  required int orderNo,
  required String description,
  required String site,
  required String orgCode,
  required String reportedBy,
  String mchCode = '',
}) {
  final sSite = site.trim().isNotEmpty ? site.trim() : 'CGR';
  final sOrg = orgCode.trim().isNotEmpty ? orgCode.trim() : 'OCGR';
  final payload = <String, dynamic>{
    'WoNo': woNo,
    'OrderNo': orderNo,
    'Description': description.trim(),
    'Site': sSite,
    'OrganizationSite': sSite,
    'OrganizationId': sOrg,
    'ReportedBy': reportedBy.trim(),
    'ExcludeFromScheduling': false,
  };
  if (mchCode.trim().isNotEmpty) {
    payload['ActualObjectId'] = mchCode.trim().toUpperCase();
    payload['ActualObjectSite'] = sSite;
  }
  return payload;
}

/// Remove prefixos redundantes `Exception:` repetidos em mensagens de erro.
String limparPrefixoException(String raw) {
  var limpo = raw.trim();
  while (limpo.toLowerCase().startsWith('exception:')) {
    limpo = limpo.substring('exception:'.length).trim();
  }
  return limpo;
}

/// Concatena erros distintos retornados pelas tentativas em cascata sem ocultar a 1ª falha.
String formatarErroCascataIfs(List<String> errosPorEndpoint) {
  final vistos = <String>{};
  final saida = <String>[];
  final rePrefixoEp = RegExp(r'^([^:\s]+:\s*)(?:exception:\s*)+', caseSensitive: false);
  for (final item in errosPorEndpoint) {
    final limpo = limparPrefixoException(item)
        .replaceAllMapped(rePrefixoEp, (m) => m.group(1)!)
        .trim();
    if (limpo.isEmpty) continue;
    if (vistos.add(limpo)) {
      saida.add(limpo);
    }
  }
  if (saida.isEmpty) {
    return 'Nenhum endpoint IFS respondeu.';
  }
  return saida.join(' | ');
}

/// Monta o payload JSON aderente ao `$openapi` de `POST MaintEngApp.svc/ActiveSeparateSet`
/// (liberado em `MSG_TEC_AURENA`): omite `Company` e `ConnectionType` e usa `FaultRepFlag: 1`.
Map<String, dynamic> montarPayloadNovaOsMaintEngApp({
  required String site,
  required String orgCode,
  required String diretriz,
  required String reportedBy,
  required String agoraIso,
  String workTypeId = '0800',
  String mchCode = '',
  String errDescrLo = '',
  String priorityId = '',
  bool modo0800 = true,
  bool modoAcompEmergencial = false,
}) {
  final errDescr = formatarDiretrizNovaOs(
    diretriz,
    modo0800: modo0800,
    modoAcompEmergencial: modoAcompEmergencial,
  );
  final sSite = site.trim().isNotEmpty ? site.trim() : 'CGR';
  final sOrg = orgCode.trim().isNotEmpty ? orgCode.trim() : 'OCGR';
  final payload = <String, dynamic>{
    'Contract': sSite,
    'OrgCode': sOrg,
    'FaultRepFlag': 1,
    'ErrDescr': errDescr,
    'ReportedBy': reportedBy.trim(),
    'AuthorizeCode': 'ANDREL',
    'OriginatingSystem': 'MWO',
    'RegDate': agoraIso,
  };
  if (workTypeId.trim().isNotEmpty) {
    payload['WorkTypeId'] = workTypeId.trim();
  }
  if (mchCode.trim().isNotEmpty) {
    payload['MchCode'] = mchCode.trim().toUpperCase();
    payload['MchCodeContract'] = sSite;
  }
  if (errDescrLo.trim().isNotEmpty) {
    payload['ErrDescrLo'] = errDescrLo.trim();
  }
  if (priorityId.trim().isNotEmpty) {
    payload['PriorityId'] = priorityId.trim();
  }
  return payload;
}

/// Monta o payload JSON aderente ao `$openapi` de `POST TechPortalTaskExecution.svc/NewWorkSet`
/// (fluxo oficial de técnico `MSG_TEC_AURENA` para abertura de OS).
/// Nunca envia `ResourceId` sem `ResourceGroupSeq` para evitar `RESOURCEGRPNULL`.
Map<String, dynamic> montarPayloadNovaOsTechPortal({
  required String site,
  required String orgCode,
  required String diretriz,
  String workTypeId = '0800',
  String mchCode = '',
  String errDescrLo = '',
  String priorityId = '',
  bool modo0800 = true,
  bool modoAcompEmergencial = false,
  bool assignToMe = true,
  String resourceId = '',
  int resourceSeq = 0,
  int resourceGroupSeq = 0,
  String resourceParentId = '',
  String newWorkOption = 'CreateWork',
  String allocatedStartIso = '',
  String allocatedFinishIso = '',
  double durationHours = 1,
}) {
  final desc = formatarDiretrizNovaOs(
    diretriz,
    modo0800: modo0800,
    modoAcompEmergencial: modoAcompEmergencial,
  );
  final sSite = site.trim().isNotEmpty ? site.trim() : 'CGR';
  final sOrg = orgCode.trim().isNotEmpty ? orgCode.trim() : 'OCGR';
  final ehRequestOnly = newWorkOption == 'RequestWork';
  final podeAtribuirNoAssistente =
      !ehRequestOnly && assignToMe && resourceGroupSeq > 0 && resourceId.trim().isNotEmpty;
  final payload = <String, dynamic>{
    'NewWorkOption': newWorkOption,
    'NewState': 'NEW',
    'Site': sSite,
    'MaintOrg': sOrg,
    'UserMaintOrg': sOrg,
    'Description': desc,
    'AssignToMe': podeAtribuirNoAssistente,
    'StartNow': false,
  };
  if (workTypeId.trim().isNotEmpty) {
    payload['WorkType'] = workTypeId.trim();
  }
  if (mchCode.trim().isNotEmpty) {
    payload['ObjectId'] = mchCode.trim().toUpperCase();
    payload['ObjectSite'] = sSite;
  }
  if (errDescrLo.trim().isNotEmpty) {
    final obs = errDescrLo.trim();
    payload['FaultDescription'] = obs;
    payload['LongDescription'] = obs.length > 2000 ? obs.substring(0, 2000) : obs;
  }
  if (priorityId.trim().isNotEmpty) {
    payload['PrioCode'] = priorityId.trim();
  }
  if (allocatedStartIso.trim().isNotEmpty) {
    final inicio = allocatedStartIso.trim();
    payload['EarliestStart'] = inicio;
    payload['AllocatedStart'] = inicio;
  }
  if (allocatedFinishIso.trim().isNotEmpty) {
    payload['AllocatedFinish'] = allocatedFinishIso.trim();
  }
  if (durationHours > 0) {
    payload['Duration'] = durationHours;
  }
  if (!ehRequestOnly && resourceGroupSeq > 0) {
    payload['ResourceGroupSeq'] = resourceGroupSeq;
    payload['UserResourceGroup'] = resourceGroupSeq;
    if (resourceParentId.trim().isNotEmpty) {
      payload['ResourceParentId'] = resourceParentId.trim();
    }
  }
  if (podeAtribuirNoAssistente) {
    payload['ResourceId'] = resourceId.trim();
  }
  if (resourceSeq > 0) {
    payload['UserResourceSeq'] = resourceSeq;
  }
  return payload;
}

/// Monta o payload JSON aderente ao `$openapi` de `POST WorkTaskHandling.svc/JtTaskSet`
/// com os 10 campos obrigatórios (liberado em `MSG_TEC_AURENA`).
Map<String, dynamic> montarPayloadNovaTarefaWorkTask({
  required int woNo,
  required int orderNo,
  required String description,
  required String site,
  required String orgCode,
  required String reportedBy,
  String mchCode = '',
  String workTypeId = '',
}) {
  final sSite = site.trim().isNotEmpty ? site.trim() : 'CGR';
  final sOrg = orgCode.trim().isNotEmpty ? orgCode.trim() : 'OCGR';
  final payload = <String, dynamic>{
    'WoNo': woNo,
    'OrderNo': orderNo,
    'Description': description.trim(),
    'Site': sSite,
    'OrganizationSite': sSite,
    'OrganizationId': sOrg,
    'ReportedBy': reportedBy.trim(),
    'ExcludeFromScheduling': false,
    'ActualConnectionType': 'Equipment',
    'ReportedConnectionType': 'Equipment',
    'AllowMultipleVisitsDb': false,
    'Handover': false,
  };
  if (workTypeId.trim().isNotEmpty) {
    payload['WorkTypeId'] = workTypeId.trim();
  }
  if (mchCode.trim().isNotEmpty) {
    payload['ActualObjectId'] = mchCode.trim().toUpperCase();
    payload['ActualObjectSite'] = sSite;
  }
  return payload;
}

/// Monta o payload JSON aderente ao `$openapi` de `POST MaintEngApp.svc/JtTaskSet`
/// com os 7 obrigatórios (`GenerateNoteMobile` + `ObjectId`/`ObjectSite`).
Map<String, dynamic> montarPayloadNovaTarefaMaintEngApp({
  required int woNo,
  required int orderNo,
  required String description,
  required String site,
  required String orgCode,
  required String reportedBy,
  String mchCode = '',
  String workTypeId = '',
}) {
  final sSite = site.trim().isNotEmpty ? site.trim() : 'CGR';
  final sOrg = orgCode.trim().isNotEmpty ? orgCode.trim() : 'OCGR';
  final payload = <String, dynamic>{
    'WoNo': woNo,
    'OrderNo': orderNo,
    'Description': description.trim(),
    'Site': sSite,
    'OrganizationSite': sSite,
    'OrganizationId': sOrg,
    'ReportedBy': reportedBy.trim(),
    'ExcludeFromScheduling': false,
    'GenerateNoteMobile': false,
  };
  if (workTypeId.trim().isNotEmpty) {
    payload['WorkTypeId'] = workTypeId.trim();
  }
  if (mchCode.trim().isNotEmpty) {
    final tag = mchCode.trim().toUpperCase();
    payload['ObjectId'] = tag;
    payload['ObjectSite'] = sSite;
    payload['MchCode'] = tag;
    payload['Contract'] = sSite;
  }
  return payload;
}

/// Catálogo oficial de Tipos de Serviço (`WorkTypeId`) cadastrados no IFS10 da MSGÁS,
/// ordenado com os códigos operacionais de campo mais usados no topo (sem `CORR` nem `TESTE`).
const List<({String id, String label})> kTiposServicoIfsPadrao = [
  (id: '0800', label: '0800 · Chamado 0800'),
  (id: 'ACOMP', label: 'ACOMP · Acompanhamento Técnico'),
  (id: 'CONP', label: 'CONP · Corretiva Não Programada'),
  (id: 'COPR', label: 'COPR · Corretiva Programada'),
  (id: 'INSP', label: 'INSP · Inspeção'),
  (id: 'PREV', label: 'PREV · Preventiva'),
  (id: 'OPE', label: 'OPE · Operacional'),
  (id: 'PATRULHA', label: 'PATRULHA · Patrulha de Faixa'),
  (id: 'CONS', label: 'CONS · Conservação de Faixa'),
  (id: 'MED', label: 'MED · Troca de Medidor'),
  (id: 'LEITURA', label: 'LEITURA · Leitura'),
  (id: 'CAL', label: 'CAL · Calibração'),
  (id: 'DETE', label: 'DETE · Detectiva'),
  (id: 'PRED', label: 'PRED · Preditiva'),
  (id: 'TRC0800', label: 'TRC0800 · Troca de Plantão 0800'),
  (id: 'ACO-PAR', label: 'ACO-PAR · Acomp. de Parceiro'),
  (id: 'COGET', label: 'COGET · Corretiva GETEC'),
  (id: 'COMISS', label: 'COMISS · Comissionamento de Rede'),
  (id: 'LIGC', label: 'LIGC · Ligação de Clientes'),
  (id: 'LIGNV', label: 'LIGNV · Ligação Nova de Cliente'),
  (id: 'DST', label: 'DST · Desativação'),
  (id: 'ENC', label: 'ENC · Encerramento de Clientes'),
  (id: 'MATERIAL', label: 'MATERIAL · Coleta/Transp. Materiais'),
  (id: 'MELH', label: 'MELH · Melhoria'),
  (id: 'ENGE', label: 'ENGE · Engenharia de Manutenção'),
  (id: 'CONV', label: 'CONV · Conservação de Viatura'),
  (id: 'TFC', label: 'TFC · Entrega Cadeado/Chave Cliente'),
  (id: 'TREIN', label: 'TREIN · Treinamento'),
  (id: 'SOLGECOM', label: 'SOLGECOM · Solicitação GECOM'),
  (id: 'SOLGEFIN', label: 'SOLGEFIN · Solicitação GEFIN'),
  (id: '', label: 'Sem tipo padrão'),
];

/// Organizações de Manutenção (`OrgCode`) oficiais cadastradas no IFS10 da MSGÁS por site.
const List<({String site, String orgCode, String label})> kOrgsManutIfsPadrao = [
  (site: 'CGR', orgCode: 'OCGR', label: 'OCGR · Operação Campo Grande'),
  (site: 'CGR', orgCode: 'MCGR', label: 'MCGR · Manutenção Campo Grande'),
  (site: 'CGR', orgCode: 'CGR', label: 'CGR · Manutenção Campo Grande'),
  (site: 'CGR', orgCode: 'NAVE', label: 'NAVE · Conservação de Faixa'),
  (site: 'CGR', orgCode: 'SOL', label: 'SOL · Conservação de Faixa'),
  (site: 'CGR', orgCode: 'SYSPRO', label: 'SYSPRO · Syspro Telemetria'),
  (site: 'CGR', orgCode: 'ECQ', label: 'ECQ · Calibração de Equipamentos'),
  (site: 'CGR', orgCode: 'AEPIO', label: 'AEPIO · Calibração de Equipamentos'),
  (site: 'CGR', orgCode: 'NAV', label: 'NAV · Nave Drill'),
  (site: 'CGR', orgCode: 'PAR', label: 'PAR · Parceiro/Terceirizado'),
  (site: 'CGR', orgCode: 'SONAR', label: 'SONAR · Sonar Soluções'),
  (site: 'CGR', orgCode: 'TSCM', label: 'TSCM · Conservação de Faixa'),
  (site: 'CGR', orgCode: 'GETI', label: 'GETI · Tecnologia da Informação'),
  (site: 'TLG', orgCode: 'TLG-OP', label: 'TLG-OP · Operação Três Lagoas'),
  (site: 'TLG', orgCode: 'OTLG', label: 'OTLG · Operação Três Lagoas'),
  (site: 'TLG', orgCode: 'TLG', label: 'TLG · Manutenção Três Lagoas'),
  (site: 'TLG', orgCode: 'MTLG', label: 'MTLG · Manutenção Três Lagoas'),
  (site: 'TLG', orgCode: 'CTFAIXA', label: 'CTFAIXA · Conservação de Faixa'),
  (site: 'CRB', orgCode: 'CRB', label: 'CRB · Manutenção Corumbá'),
  (site: 'CRB', orgCode: 'SOL', label: 'SOL · Conservação de Faixa'),
];

const Set<String> _kExtensoesFotoIfsValidas = {'.jpg', '.jpeg', '.png', '.gif', '.bmp', '.tif'};

/// Codifica o cabeçalho `X-IFS-Content-Disposition` no padrão exato do cliente Aurena
/// (`filename=<base64url RFC 4648 com padding '='>`), obrigatório para o IFS10 persistir o BLOB de `MediaObject`.
String codificarHeaderDispositionIfs(String nomeArquivo) {
  final codificado = base64Url.encode(utf8.encode(nomeArquivo));
  return 'filename=$codificado';
}

/// Gera nomes curtos e compatíveis com o IFS10 para fotos de OS, evitando prefixos temporários longos (`scaled_*`).
({String nomeArquivo, String nomeExibicao}) gerarNomeFotoOsIfs({
  required int woNo,
  required String caminhoOriginal,
  DateTime? agora,
}) {
  final ultimoSeg = caminhoOriginal.split(RegExp(r'[/\\]')).last;
  final nomeLimpo = ultimoSeg.replaceAll(RegExp(r'[^\w.\-]+'), '_');
  final matchExt = RegExp(r'(\.[^.]+)$').firstMatch(nomeLimpo);
  final extRaw = (matchExt?.group(1) ?? '').toLowerCase();
  final ext = _kExtensoesFotoIfsValidas.contains(extRaw) ? extRaw : '.jpg';
  final base = matchExt != null ? nomeLimpo.substring(0, matchExt.start) : nomeLimpo;

  final ehTemporario = base.isEmpty ||
      base.startsWith('scaled_') ||
      base.startsWith('image_picker') ||
      base.startsWith('CAP') ||
      base.length > 40;

  if (ehTemporario) {
    final dt = agora ?? DateTime.now();
    final yyyy = dt.year.toString().padLeft(4, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final dd = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');
    final nomeExibicao = 'OS_${woNo}_${hh}h${min}m$ss';
    final nomeArquivo = 'OS_${woNo}_$yyyy$mm${dd}_$hh$min$ss$ext';
    return (nomeArquivo: nomeArquivo, nomeExibicao: nomeExibicao);
  }

  final nomeExibicao = base.length > 60 ? base.substring(0, 60) : base;
  final nomeArquivo = '$nomeExibicao$ext';
  return (nomeArquivo: nomeArquivo, nomeExibicao: nomeExibicao);
}

// ==================== REGRAS PURAS DE OS DE ROTA & FALHAS PARA PAINEL ====================

/// Detecta automaticamente se a OS deve abrir no modo Rota + Medidas por Tarefa:
/// possui `RounddefId` preenchido OU 2+ tarefas com `ActualObjectId`.
bool ehOsDeRota(OrdemMovelItem item) {
  if (item.rounddefId.trim().isNotEmpty) return true;
  final objsAtrib = item.atribuicoes.where((a) => a.actualObjectId.trim().isNotEmpty).length;
  if (objsAtrib >= 2) return true;
  final objsTar = (item.tarefas ?? const []).where((t) => t.actualObjectId.trim().isNotEmpty).length;
  return objsTar >= 2;
}

/// Ordena as tarefas da rota pela ordem livre salva pelo técnico (`'$taskSeq'`),
/// colocando novas tarefas ao final em ordem (`orderNo > 0 ? orderNo : taskSeq`).
List<ExecucaoTarefaMovel> ordenarAtribuicoesRotaLivre(
  List<ExecucaoTarefaMovel> lista,
  List<String> ordemSalva,
) {
  final out = List<ExecucaoTarefaMovel>.from(lista);
  final pos = <int, int>{};
  for (var i = 0; i < ordemSalva.length; i++) {
    final ts = int.tryParse(ordemSalva[i].trim());
    if (ts != null && !pos.containsKey(ts)) {
      pos[ts] = i;
    }
  }
  out.sort((a, b) {
    final pa = pos[a.taskSeq];
    final pb = pos[b.taskSeq];
    if (pa != null && pb != null) return pa.compareTo(pb);
    if (pa != null) return -1;
    if (pb != null) return 1;
    final oa = a.orderNo > 0 ? a.orderNo : a.taskSeq;
    final ob = b.orderNo > 0 ? b.orderNo : b.taskSeq;
    final cO = oa.compareTo(ob);
    return cO != 0 ? cO : a.taskSeq.compareTo(b.taskSeq);
  });
  return out;
}

/// Classifica a família de parâmetros esperada pela rota (`'valvula'`, `'rds'`, `'odo'`,
/// `'cato'`, `'leitura'`, `'patrulha'` ou `'geral'`).
String classificarFamiliaRota(
  String rounddefId,
  String titulo, {
  String workTypeId = '',
  String mchCode = '',
  String taskDescription = '',
  List<ParametroRds> parametrosReais = const [],
}) {
  final tipo = classificarServicoOs(
    rounddefId: rounddefId,
    titulo: titulo,
    workTypeId: workTypeId,
    mchCode: mchCode,
    taskDescription: taskDescription,
    parametrosReais: parametrosReais,
  );
  return perfilServicoOs(tipo).id;
}

/// Filtra parâmetros pelo tipo de serviço (`valvula`, `rds`, `odo`, `cato`/`SPC`, `leitura`, `patrulha`, `geral`),
/// aceitando override manual (`'RDS'`, `'ODO'`, `'SPC'`, `'VALVULA'`, `'TODOS'` ou nome exato de `TestPointId`).
List<ParametroRds> filtrarParametrosPorFamiliaRota(
  List<ParametroRds> params,
  String familia, {
  String? filtroTestPointOverride,
}) {
  if (params.isEmpty) return params;
  final ov = (filtroTestPointOverride ?? '').trim().toUpperCase();
  if (ov == 'TODOS') return List<ParametroRds>.from(params);

  bool bateFiltro(ParametroRds p, String chave) {
    final tp = p.testPointPadrao.trim().toUpperCase();
    final cod = p.codigo.trim().toUpperCase();
    switch (chave) {
      case 'valvula':
      case 'VALVULA':
        return tp == 'LEL' ||
            tp == 'STATUS' ||
            tp == 'INSP' ||
            (tp.startsWith('RDS') && cod == 'SIT');
      case 'rds':
      case 'RDS':
        return tp.startsWith('RDS');
      case 'odo':
      case 'ODO':
        return tp == 'COG' || tp == 'I.ODOR' || tp.contains('ODOR');
      case 'cato':
      case 'SPC':
      case 'CATO':
        return tp == 'PONTO DE TESTE' ||
            tp == 'MPMSG' ||
            tp == 'MPP' ||
            tp == 'MPI' ||
            tp.startsWith('RET_') ||
            tp == 'TE' ||
            tp.startsWith('TS') ||
            tp == 'HO' ||
            cod.startsWith('PT') ||
            const {
              'FREQ',
              'VCAME',
              'VCCRS',
              'VCCSH',
              'VCCMS',
              'ICCRS',
              'VCAMS',
              'VCC',
              'ICC',
              'VCA',
              'HO',
            }.contains(cod);
      case 'geral':
      case 'GERAL':
      case 'leitura':
      case 'LEITURA':
      case 'patrulha':
      case 'PATRULHA':
        return true;
      default:
        return tp == chave;
    }
  }

  if (ov.isNotEmpty) {
    final filtrados = params.where((p) => bateFiltro(p, ov)).toList();
    return filtrados;
  }

  final famLow = familia.trim().toLowerCase();
  final filtrados = params.where((p) => bateFiltro(p, famLow)).toList();
  if (famLow == 'valvula') {
    return filtrados;
  }
  return filtrados.isNotEmpty ? filtrados : List<ParametroRds>.from(params);
}

/// Regra estrita: preenchimento da estação na Rota (inclusive Telemetria e CV)
/// só é liberado após o técnico iniciar o serviço (`WORKSTARTED`) ou já ter concluído (`COMPLETED`).
bool permitirPreenchimentoEstacaoRota(String execObjstate) {
  final st = execObjstate.trim().toUpperCase();
  return st == 'WORKSTARTED' || st == 'COMPLETED';
}

/// Extrai falhas individuais de uma `InspectionNote` separadas por quebra de linha.
List<String> extrairLinhasFalhaNotaInspecao(String? inspectionNote) {
  if (inspectionNote == null || inspectionNote.trim().isEmpty) return const [];
  return inspectionNote
      .split(RegExp(r'\r?\n+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
}

/// Trunca `texto` respeitando o limite em unidades UTF-16 sem partir pares substitutos (emojis).
String truncarTextoUtf16Seguro(String texto, int maxCodeUnits) {
  if (maxCodeUnits <= 0 || texto.isEmpty) return '';
  if (texto.length <= maxCodeUnits) return texto;
  var end = maxCodeUnits;
  final cu = texto.codeUnitAt(end - 1);
  if (cu >= 0xD800 && cu <= 0xDBFF) {
    end--;
  }
  return texto.substring(0, end).trimRight();
}

/// Formata falhas como texto limpo (1 por linha `\n`, sem colchetes nem carimbos)
/// para `JtTask.InspectionNote`, diretamente consumido pelo parser `fragmentarNotaEmFalhas`
/// da triagem desktop (`Extensao_IFS2`). Limite oficial Oracle = 2000 chars.
String formatarNotaInspecaoPainel(
  List<String> falhas, {
  String notaExistente = '',
  int maxChars = 2000,
}) {
  final seen = <String>{};
  final linhas = <String>[];

  void addLinha(String raw) {
    final limpa = raw.replaceAll(RegExp(r'[\r\n]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (limpa.isEmpty) return;
    if (seen.add(limpa.toLowerCase())) {
      linhas.add(limpa);
    }
  }

  for (final e in extrairLinhasFalhaNotaInspecao(notaExistente)) {
    addLinha(e);
  }
  for (final f in falhas) {
    addLinha(f);
  }

  if (linhas.isEmpty) return '';
  return truncarTextoUtf16Seguro(linhas.join('\n'), maxChars);
}

/// Monta payload oficial para `POST TechPortalTaskExecution.svc/ModifyInspectionNote`.
/// Não envia `TaskStepSeq: 0` para notas da tarefa (`JtTask`), incluindo apenas quando `taskStepSeq > 0`.
Map<String, dynamic> montarPayloadModifyInspectionNote({
  required int taskSeq,
  required String inspectionNote,
  int? taskStepSeq,
  bool generateNote = false,
}) {
  return {
    'GenerateNote': generateNote,
    'InspectionNote': inspectionNote,
    'TaskSeq': taskSeq,
    if (taskStepSeq != null && taskStepSeq > 0) 'TaskStepSeq': taskStepSeq,
  };
}
