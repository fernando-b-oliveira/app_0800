import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_ifs_flutter/features/medidas_rds/domain/estacoes_primordiais.dart';
import 'package:app_ifs_flutter/features/medidas_rds/domain/validacao_rds.dart';

void main() {
  test('Catálogo possui exatamente as 6 estações primordiais esperadas', () {
    final tags = kEstacoesPrimordiais.map((e) => e.tagPadrao).toList();
    expect(tags, [
      'CGR1-ERP',
      'CGR2-ERS4',
      'CGR2-ERS1',
      'CGR2-ERS2',
      'CGR1-UO',
      'CGR2-ERS3',
    ]);

    final ers3 = estacaoPrimordialPorId('CGR2-ERS3')!;
    final cTbm = ers3.parametros.firstWhere((p) => p.codigo == 'C_TBM');
    final odor = ers3.parametros.firstWhere((p) => p.codigo == 'ODOR');
    expect(cTbm.testPointPadrao, 'I.ODOR');
    expect(odor.testPointPadrao, 'I.ODOR');
  });

  test('Normaliza decimais com vírgula ou ponto e formata ISO sem ms', () {
    expect(normalizarValorMedida('16,55'), 16.55);
    expect(normalizarValorMedida('7.0'), 7.0);
    expect(normalizarValorMedida(''), isNull);
    expect(normalizarValorMedida('abc'), isNull);

    final iso = formatarDataODataSemMs('2026-11-24T12:30:45.987Z');
    expect(iso, '2026-11-24T12:30:45Z');
  });

  test('itensProntosParaEnvio ignora Não tem, vazios e códigos já enviados', () {
    const lanc = LancamentoRdsOffline(
      id: 'RDS_1',
      estacaoId: 'CGR1-ERP',
      estacaoNome: 'ERP',
      tagPadrao: 'CGR1-ERP',
      dataHoraIso: '2026-11-24T12:00:00Z',
      criadoEmIso: '2026-11-24T12:00:00Z',
      enviadosCodigos: ['EN_EL'],
      valores: {
        'EN_EL': ValorParametroRds(codigo: 'EN_EL', valor: '64065'),
        'P_ENT': ValorParametroRds(codigo: 'P_ENT', valor: '36,63'),
        'MTER': ValorParametroRds(codigo: 'MTER', valor: '', naoTem: true),
        'T_ENT': ValorParametroRds(codigo: 'T_ENT', valor: ''),
      },
    );

    final prontos = itensProntosParaEnvio(lanc);
    expect(prontos.map((e) => e.param.codigo).toList(), ['P_ENT']);
    expect(prontos.first.numero, 36.63);
  });

  test('Serialização offline preserva campos, Não tem e retomada parcial', () {
    const orig = LancamentoRdsOffline(
      id: 'RDS_99',
      estacaoId: 'CGR1-UO',
      estacaoNome: 'UO / VO',
      tagPadrao: 'CGR1-UO',
      dataHoraIso: '2026-11-21T10:15:00Z',
      criadoEmIso: '2026-11-21T10:16:00Z',
      status: 'parcial',
      ultimoErro: 'Sem internet',
      enviadosCodigos: ['EN_EL'],
      valores: {
        'EN_EL': ValorParametroRds(codigo: 'EN_EL', valor: '29565'),
        'NIVEL': ValorParametroRds(codigo: 'NIVEL', valor: '37,5'),
        'A_EE': ValorParametroRds(codigo: 'A_EE', valor: '', naoTem: true),
      },
    );

    final decoded = LancamentoRdsOffline.fromJson(orig.toJson());
    expect(decoded.id, 'RDS_99');
    expect(decoded.tagPadrao, 'CGR1-UO');
    expect(decoded.status, 'parcial');
    expect(decoded.enviadosCodigos, ['EN_EL']);
    expect(decoded.valores['NIVEL']?.valor, '37,5');
    expect(decoded.valores['A_EE']?.naoTem, isTrue);
  });

  test('v2.7: formatarDataODataSemMs preserva horário civil local e serviço usa schema OpenAPI IFS10', () {
    expect(
      formatarDataODataSemMs('2026-11-25T08:30:15.000'),
      '2026-11-25T08:30:15Z',
    );
    expect(
      formatarDataODataSemMs('2026-11-25T08:30:15.123-04:00'),
      '2026-11-25T08:30:15Z',
    );

    final rdsSvc = File('lib/features/medidas_rds/data/medidas_rds_service.dart').readAsStringSync();
    expect(rdsSvc.contains("'NewReadValue'"), isTrue);
    expect(rdsSvc.contains("'NewReadDate'"), isTrue);
    expect(rdsSvc.contains("'TestPointSeq'"), isTrue);
    expect(rdsSvc.contains('RegistrationDate desc'), isTrue);
    expect(rdsSvc.contains('EquipmentObjMeasDlgSet'), isFalse);
    expect(rdsSvc.contains('MeasurementsForObjectHandling.svc/EquipmentObjectMeasSet'), isFalse);
  });

  test('v2.9 CA01 & CA02: Catalogo completo possui 72 estacoes/pontos e busca sem acento funciona', () {
    expect(kEstacoesPrimordiais.length, 6);
    expect(kOutrasEstacoesRds.length, 21);
    expect(kPontosSpcBase.length, 45);
    expect(kTodasEstacoesRdsBase.length, 72);

    final buscaAlianca = filtrarEstacoesRds(
      catalogo: kTodasEstacoesRdsBase,
      query: 'alianca',
    );
    expect(buscaAlianca.isNotEmpty, isTrue);
    expect(buscaAlianca.first.tagPadrao, 'CGRE-EAL-001');

    final buscaSpc = filtrarEstacoesRds(
      catalogo: kTodasEstacoesRdsBase,
      query: 'dpji erp',
      filtroCategoria: 'spc',
    );
    expect(buscaSpc.isNotEmpty, isTrue);
    expect(buscaSpc.every((e) => e.categoria == 'spc'), isTrue);

    final somenteRds = filtrarEstacoesRds(
      catalogo: kTodasEstacoesRdsBase,
      query: '',
      filtroCategoria: 'rds',
    );
    expect(somenteRds.length, 27);
  });

  test('v2.9 CA04 & CA05: mesclarCatalogoEstacoes e inferirParametroRds preservam prioridades e tipos', () {
    final extrasIfs = [
      EstacaoPrimordial(
        id: 'CGR2-ERS1',
        nome: 'NOME BRUTO IFS',
        tagPadrao: 'CGR2-ERS1',
        descPadrao: 'ESTAÇÃO UFMS IFS10',
        site: 'CGR',
        categoria: 'ifs_dinamica',
        sincronizadaIfs: true,
        parametros: [
          inferirParametroRds(codigo: 'P_ENT', testPntSeq: 9001),
          inferirParametroRds(codigo: 'NOVO_SENSOR', unidadeIfs: 'bar', testPntSeq: 9002),
        ],
      ),
      EstacaoPrimordial(
        id: 'TLG-EST-01',
        nome: 'Estacao Tres Lagoas 01',
        tagPadrao: 'TLG-EST-01',
        descPadrao: 'ERS TRES LAGOAS',
        site: 'TLG',
        categoria: 'ifs_dinamica',
        sincronizadaIfs: true,
        parametros: [
          inferirParametroRds(codigo: 'PSAI', testPntSeq: 9100),
        ],
      ),
    ];

    final merged = mesclarCatalogoEstacoes(kTodasEstacoesRdsBase, extrasIfs);
    expect(merged.length, 73);
    final ufms = merged.firstWhere((e) => e.tagPadrao == 'CGR2-ERS1');
    expect(ufms.nome, 'UFMS (ERS 1)');
    expect(ufms.sincronizadaIfs, isTrue);
    expect(ufms.parametros.any((p) => p.codigo == 'NOVO_SENSOR'), isTrue);
    expect(ufms.parametros.firstWhere((p) => p.codigo == 'P_ENT').testPntSeq, 9001);

    final tlg = merged.firstWhere((e) => e.tagPadrao == 'TLG-EST-01');
    expect(tlg.site, 'TLG');

    expect(inferirParametroRds(codigo: 'XVTA').tipo, TipoCampoRds.valvula);
    expect(inferirParametroRds(codigo: 'TELEM').tipo, TipoCampoRds.binario);
    expect(inferirParametroRds(codigo: 'ODOR').tipo, TipoCampoRds.odor);
    final ptmax = inferirParametroRds(codigo: 'PTMAX');
    expect(ptmax.tipo, TipoCampoRds.numero);
    expect(ptmax.unidade, 'V');
    expect(ptmax.testPointPadrao, 'PONTO DE TESTE');
  });

  test('v2.9 CA06: itensProntosParaEnvio funciona para estacao dinamica fora do catalogo fixo', () {
    final lanc = LancamentoRdsOffline(
      id: 'RDS_DYN_1',
      estacaoId: 'TLG-EST-99',
      estacaoNome: 'Estacao Nova TLG',
      tagPadrao: 'TLG-EST-99',
      site: 'TLG',
      dataHoraIso: '2026-11-25T14:00:00Z',
      criadoEmIso: '2026-11-25T14:01:00Z',
      valores: const {
        'P_ENT': ValorParametroRds(codigo: 'P_ENT', valor: '18,4'),
        'PTMAX': ValorParametroRds(codigo: 'PTMAX', valor: '-1,25'),
        'EXTRA_X': ValorParametroRds(codigo: 'EXTRA_X', valor: '42'),
      },
      parametrosSnapshot: [
        inferirParametroRds(codigo: 'P_ENT', testPntSeq: 551),
        inferirParametroRds(codigo: 'PTMAX', testPntSeq: 552),
      ],
    );

    final prontos = itensProntosParaEnvio(lanc);
    expect(prontos.length, 3);
    expect(prontos.map((e) => e.param.codigo).toSet(), {'P_ENT', 'PTMAX', 'EXTRA_X'});
    expect(prontos.firstWhere((e) => e.param.codigo == 'P_ENT').param.testPntSeq, 551);
    expect(prontos.firstWhere((e) => e.param.codigo == 'EXTRA_X').numero, 42.0);
  });

  test('organizarParametrosEstacaoRds segue ordem física, mantém SIOP no topo e isola Corretor de Vazão (CV)', () {
    const shuffled = [
      ParametroRds(codigo: 'TELEM', nome: 'Telemetria', unidade: '', tipo: TipoCampoRds.binario),
      ParametroRds(codigo: 'S_B', nome: 'SIOP B', unidade: '', tipo: TipoCampoRds.binario),
      ParametroRds(codigo: 'P_ENT', nome: 'Pressão Entrada', unidade: 'kgf/cm²'),
      ParametroRds(codigo: 'V_COR', nome: 'Volume Corrigido', unidade: 'Nm³'),
      ParametroRds(codigo: 'P_TA', nome: 'Pressão Tramo A', unidade: 'kgf/cm²'),
      ParametroRds(codigo: 'PSAI', nome: 'Pressão Saída', unidade: 'kgf/cm²'),
      ParametroRds(codigo: 'V_NCO', nome: 'Volume Não Corrigido', unidade: 'm³'),
      ParametroRds(codigo: 'EN_EL', nome: 'Energia Elétrica', unidade: '', tipo: TipoCampoRds.binario),
      ParametroRds(codigo: 'S_A', nome: 'SIOP A', unidade: '', tipo: TipoCampoRds.binario),
      ParametroRds(codigo: 'TB', nome: 'Bateria CV', unidade: '%'),
      ParametroRds(codigo: 'PMED', nome: 'Pressão CV', unidade: 'kgf/cm²'),
      ParametroRds(codigo: 'T_MED', nome: 'Temperatura CV', unidade: '°C'),
      ParametroRds(codigo: 'XVTA', nome: 'XV Tramo A', unidade: '', tipo: TipoCampoRds.valvula),
    ];

    expect(ehParametroCorretorVazao(const ParametroRds(codigo: 'S_A', nome: 'SIOP A', unidade: '')), isFalse);
    expect(ehParametroCorretorVazao(const ParametroRds(codigo: 'SOP', nome: 'SIOP', unidade: '')), isFalse);
    expect(ehParametroCorretorVazao(const ParametroRds(codigo: 'V_COR', nome: 'Vol Corr', unidade: 'Nm³')), isTrue);

    final org = organizarParametrosEstacaoRds(shuffled);
    expect(
      org.principais.map((p) => p.codigo).toList(),
      ['EN_EL', 'P_ENT', 'XVTA', 'S_A', 'S_B', 'P_TA', 'PSAI', 'TELEM'],
    );
    expect(
      org.corretorVazao.map((p) => p.codigo).toList(),
      ['V_COR', 'V_NCO', 'PMED', 'T_MED', 'TB'],
    );
  });

  test('organizarParametrosEstacaoRds agrupa ADM21 antes de ADM22 no CV em ordem estrita', () {
    const paramsCliente = [
      ParametroRds(codigo: '22TV', nome: 'Bateria 22', unidade: '%'),
      ParametroRds(codigo: '21NCO', nome: 'Vol Não Corr 21', unidade: 'm³'),
      ParametroRds(codigo: '22PEN', nome: 'P Ent 22', unidade: 'kgf/cm²'),
      ParametroRds(codigo: '21COR', nome: 'Vol Corr 21', unidade: 'Nm³'),
      ParametroRds(codigo: '21PME', nome: 'Pressão CV 21', unidade: 'kgf/cm²'),
      ParametroRds(codigo: '22COR', nome: 'Vol Corr 22', unidade: 'Nm³'),
      ParametroRds(codigo: '21TV', nome: 'Bateria 21', unidade: '%'),
      ParametroRds(codigo: '21PEN', nome: 'P Ent 21', unidade: 'kgf/cm²'),
      ParametroRds(codigo: '22TCV', nome: 'Temp CV 22', unidade: '°C'),
      ParametroRds(codigo: '21TCV', nome: 'Temp CV 21', unidade: '°C'),
      ParametroRds(codigo: '22NCO', nome: 'Vol Não Corr 22', unidade: 'm³'),
      ParametroRds(codigo: '22PME', nome: 'Pressão CV 22', unidade: 'kgf/cm²'),
    ];

    final org = organizarParametrosEstacaoRds(paramsCliente);
    expect(org.principais.map((p) => p.codigo).toList(), ['21PEN', '22PEN']);
    expect(org.corretorVazao.map((p) => p.codigo).toList(), [
      '21COR',
      '21NCO',
      '21PME',
      '21TCV',
      '21TV',
      '22COR',
      '22NCO',
      '22PME',
      '22TCV',
      '22TV',
    ]);
  });

  test('chaveParametro evita colisão entre pontos distintos (testPntSeq) e preserva última leitura', () {
    const p1 = ParametroRds(codigo: 'VAZE', nome: 'Vazamento Ponto 1', unidade: '', testPntSeq: 901, ultimaLeitura: '0');
    const p2 = ParametroRds(codigo: 'VAZE', nome: 'Vazamento Ponto 2', unidade: '', testPntSeq: 902, ultimaLeitura: '12');

    expect(p1.chaveParametro, '901_VAZE');
    expect(p2.chaveParametro, '902_VAZE');
    expect(p1.ultimaLeitura, '0');
    expect(p2.ultimaLeitura, '12');

    const est = EstacaoPrimordial(
      id: 'TESTE-DUP',
      nome: 'Estação Teste Duplicado',
      tagPadrao: 'TESTE-DUP',
      descPadrao: 'Estação Teste Duplicado',
      categoria: 'rds_periferica',
      parametros: [p1, p2],
    );
    const lanc = LancamentoRdsOffline(
      id: 'L_DUP',
      estacaoId: 'TESTE-DUP',
      estacaoNome: 'Estação Teste Duplicado',
      tagPadrao: 'TESTE-DUP',
      dataHoraIso: '2026-11-27T14:00:00',
      criadoEmIso: '2026-11-27T14:00:00',
      valores: {
        '901_VAZE': ValorParametroRds(codigo: 'VAZE', valor: '0'),
        '902_VAZE': ValorParametroRds(codigo: 'VAZE', valor: '12.5'),
      },
      parametrosSnapshot: [p1, p2],
    );
    final prontos = itensProntosParaEnvio(lanc, estacao: est);
    expect(prontos.length, 2);
    expect(prontos.firstWhere((e) => e.param.testPntSeq == 901).numero, 0.0);
    expect(prontos.firstWhere((e) => e.param.testPntSeq == 902).numero, 12.5);
  });

  test('medidas_rds_service.dart prioriza projeções MSG_TEC_AURENA e grava Remark Criado por', () {
    final src = [
      File('lib/features/medidas_rds/data/medidas_rds_service.dart').readAsStringSync(),
      File('lib/features/medidas_rds/data/medidas_rds_catalogo_part.dart').readAsStringSync(),
    ].join('\n');
    expect(src, contains('MaintEngApp.svc'));
    expect(src, contains('TechPortalMeasurementHandling.svc'));
    expect(src, contains('LatestRecordValue'));
    expect(src, contains('Criado por '));
    expect(src.contains('EquipmentObjMeasDlgSet'), isFalse);
    expect(src, contains('RegistrationDate desc'));
  });

  group('v3.2 — Validação SPC, Sanidade, Idempotência e MeterId', () {
    test('CA01: SPC aceita sinal negativo e normalizarValorMedida converte corretamente', () {
      const pSpc = ParametroRds(codigo: 'PTMAX', nome: 'Potencial Máximo', unidade: 'mV', testPointPadrao: 'PONTO DE TESTE');
      const pPress = ParametroRds(codigo: 'P_ENT', nome: 'Pressão Entrada', unidade: 'Kgf/cm²');
      expect(ehParametroAceitaNegativo(pSpc), isTrue);
      expect(ehParametroAceitaNegativo(pPress), isFalse);
      expect(normalizarValorMedida('-1250,5'), -1250.5);
    });

    test('CA05: avaliarSanidadeMedidaRds alerta acumulador menor, negativo incomum e discrepância 5x', () {
      const vCor = ParametroRds(codigo: 'V_COR', nome: 'Volume Corrigido', unidade: 'm3', ultimaLeitura: '1250');
      const pEnt = ParametroRds(codigo: 'P_ENT', nome: 'Pressão Entrada', unidade: 'Kgf/cm²', ultimaLeitura: '18.5');

      final alAcum = avaliarSanidadeMedidaRds(vCor, '900');
      expect(alAcum, isNotNull);
      expect(alAcum!.tipo, 'acumulador_menor');

      final alNeg = avaliarSanidadeMedidaRds(pEnt, '-5');
      expect(alNeg, isNotNull);
      expect(alNeg!.tipo, 'negativo_incomum');

      final al5x = avaliarSanidadeMedidaRds(pEnt, '180');
      expect(al5x, isNotNull);
      expect(al5x!.tipo, 'discrepancia_5x');

      expect(avaliarSanidadeMedidaRds(pEnt, '19.1'), isNull);
    });

    test('CA02: mesclarEdicaoLancamentoRds preserva enviadosCodigos sem duplicar medidas já gravadas', () {
      const pEnt = ParametroRds(codigo: 'P_ENT', nome: 'Pressão Entrada', unidade: 'Kgf/cm²', testPntSeq: 10);
      const pSai = ParametroRds(codigo: 'PSAI', nome: 'Pressão Saída', unidade: 'Kgf/cm²', testPntSeq: 11);
      const est = EstacaoPrimordial(
        id: 'CGR2-ERS1',
        nome: 'UFMS',
        tagPadrao: 'CGR2-ERS1',
        descPadrao: 'UFMS',
        parametros: [pEnt, pSai],
      );
      const anterior = LancamentoRdsOffline(
        id: 'RDS_1',
        estacaoId: 'CGR2-ERS1',
        estacaoNome: 'UFMS',
        tagPadrao: 'CGR2-ERS1',
        dataHoraIso: '2026-12-01T09:00:00',
        criadoEmIso: '2026-12-01T09:00:00',
        status: 'parcial',
        enviadosCodigos: ['10_P_ENT'],
        valores: {
          '10_P_ENT': ValorParametroRds(codigo: 'P_ENT', valor: '18.5'),
          '11_PSAI': ValorParametroRds(codigo: 'PSAI', valor: '3.0'),
        },
        parametrosSnapshot: [pEnt, pSai],
      );
      final mesclado = mesclarEdicaoLancamentoRds(
        anterior: anterior,
        id: 'RDS_1',
        estacao: est,
        dataHoraIso: '2026-12-01T09:05:00',
        observacao: 'Troca de regulador',
        novosValores: {
          '10_P_ENT': const ValorParametroRds(codigo: 'P_ENT', valor: '18.5'),
          '11_PSAI': const ValorParametroRds(codigo: 'PSAI', valor: '3.2'),
        },
      );

      expect(mesclado.status, 'parcial');
      expect(mesclado.enviadosCodigos, ['10_P_ENT']);
      expect(mesclado.observacao, 'Troca de regulador');
      final faltantes = itensProntosParaEnvio(mesclado, estacao: est);
      expect(faltantes.length, 1);
      expect(faltantes.first.param.codigo, 'PSAI');
      expect(faltantes.first.numero, 3.2);
    });

    test('RN-A7: aplicarPersonalizacaoParametrosRds mantém ordem oficial por padrão e separa silenciados', () {
      const pTele = ParametroRds(codigo: 'TELEM', nome: 'Telemetria', unidade: '*');
      const pEnt = ParametroRds(codigo: 'P_ENT', nome: 'Pressão Entrada', unidade: 'Kgf/cm²');
      const pSai = ParametroRds(codigo: 'PSAI', nome: 'Pressão Saída', unidade: 'Kgf/cm²');

      final padrao = aplicarPersonalizacaoParametrosRds([pTele, pSai, pEnt], null);
      expect(padrao.silenciados, isEmpty);
      expect(padrao.ativos.map((e) => e.codigo).toList(), ['P_ENT', 'PSAI', 'TELEM']);

      const cfg = RdsConfigEstacao(
        ordemChaves: ['PSAI', 'P_ENT', 'TELEM'],
        silenciadosChaves: ['TELEM'],
      );
      final pers = aplicarPersonalizacaoParametrosRds([pTele, pSai, pEnt], cfg);
      expect(pers.ativos.map((e) => e.codigo).toList(), ['PSAI', 'P_ENT']);
      expect(pers.silenciados.map((e) => e.codigo).toList(), ['TELEM']);
    });
  });

  group('CA-88..CA-92 — Ordem oficial do caderno de campo (UO, ERS3, ADM, ADM02) e personalização', () {
    ParametroRds p(String cod) => ParametroRds(codigo: cod, nome: cod, unidade: '*');

    test('CA-88: CGR1-UO segue ordem física exata AL -> KWH -> MDI -> INDX -> NO -> PS -> PB -> PE -> PCN -> PT -> TL', () {
      final entrada = [
        p('TELEM'), p('P_TAN'), p('P_NIT'), p('P_ENT'), p('P_BOM'),
        p('PSAI'), p('NIVEL'), p('M_MED'), p('M_INS'), p('EN_EL'), p('A_EE'),
      ];
      final org = organizarParametrosEstacaoRds(entrada, estacaoId: 'CGR1-UO');
      expect(
        org.principais.map((e) => e.codigo).toList(),
        ['A_EE', 'EN_EL', 'M_INS', 'M_MED', 'NIVEL', 'PSAI', 'P_BOM', 'P_ENT', 'P_NIT', 'P_TAN', 'TELEM'],
      );
      expect(org.corretorVazao, isEmpty);
    });

    test('CA-89: CGR2-ERS3 coloca PRA (P_AÇ) logo ao lado de PE (P_ENT), antes de XVAB/SA/SB/TA/TB/PS/TL', () {
      final entrada = [
        p('TELEM'), p('PSAI'), p('P_AÇ'), p('P_TB'), p('P_TA'),
        p('S_B'), p('S_A'), p('XVTB'), p('XVTA'), p('P_ENT'), p('EN_EL'),
      ];
      final org = organizarParametrosEstacaoRds(entrada, estacaoId: 'CGR2-ERS3');
      expect(
        org.principais.map((e) => e.codigo).toList(),
        ['EN_EL', 'P_ENT', 'P_AÇ', 'XVTA', 'XVTB', 'S_A', 'S_B', 'P_TA', 'P_TB', 'PSAI', 'TELEM'],
      );
    });

    test('CA-90: CGR2-ADM e CGR2-ADM02 seguem ordem do caderno mantendo CV separado', () {
      final adm = organizarParametrosEstacaoRds(
        [p('XVTA'), p('T_SAI'), p('TELEM'), p('P_ENT'), p('PSAI'), p('M_MED'), p('%NO'), p('PMED'), p('V_COR')],
        estacaoId: 'CGR2-ADM',
      );
      expect(
        adm.principais.map((e) => e.codigo).toList(),
        ['%NO', 'M_MED', 'PSAI', 'P_ENT', 'TELEM', 'T_SAI', 'XVTA'],
      );
      expect(adm.corretorVazao.map((e) => e.codigo).toList(), ['V_COR', 'PMED']);

      final adm02 = organizarParametrosEstacaoRds(
        [p('TELEM'), p('22XVB'), p('21XVA'), p('22TS'), p('21TS'), p('22PS'), p('21PS'), p('22PEN'), p('21PEN'), p('2-2LM'), p('2-1LM'), p('21PME'), p('22PME')],
        estacaoId: 'CGR2-ADM02',
      );
      expect(
        adm02.principais.map((e) => e.codigo).toList(),
        ['2-1LM', '2-2LM', '21PEN', '22PEN', '21PS', '22PS', '21TS', '22TS', '21XVA', '22XVB', 'TELEM'],
      );
      expect(adm02.corretorVazao.map((e) => e.codigo).toList(), ['21PME', '22PME']);
    });

    test('CA-91 / CA-92: personalização salva sobrescreve ordem padrão e oculta parâmetros sem afetar padrão sem config', () {
      final entrada = [p('A_EE'), p('EN_EL'), p('PSAI'), p('TELEM')];
      final semCfg = aplicarPersonalizacaoParametrosRds(entrada, null, estacaoId: 'CGR1-UO');
      expect(semCfg.ativos.map((e) => e.codigo).toList(), ['A_EE', 'EN_EL', 'PSAI', 'TELEM']);

      const cfg = RdsConfigEstacao(
        ordemChaves: ['PSAI', 'EN_EL', 'A_EE', 'TELEM'],
        silenciadosChaves: ['TELEM'],
      );
      final comCfg = aplicarPersonalizacaoParametrosRds(entrada, cfg, estacaoId: 'CGR1-UO');
      expect(comCfg.ativos.map((e) => e.codigo).toList(), ['PSAI', 'EN_EL', 'A_EE']);
      expect(comCfg.silenciados.map((e) => e.codigo).toList(), ['TELEM']);
    });
  });
}
