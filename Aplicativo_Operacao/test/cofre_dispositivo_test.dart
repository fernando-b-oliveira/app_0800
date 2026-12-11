import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app_ifs_flutter/core/network/ifs_client.dart';
import 'package:app_ifs_flutter/core/storage/cofre_dispositivo_service.dart';
import 'package:app_ifs_flutter/features/medidas_rds/domain/estacoes_primordiais.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await IfsClient().limparSessao();
    CofreDispositivoService().resetarParaTestes();
  });

  test('sanitizarDetalhesCompactos remove Base64 pesado e sinaliza temFoto', () {
    final grande = 'A' * 9000;
    final limpo = sanitizarDetalhesCompactos({
      'woNo': 38240,
      'fotoBase64': 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk',
      'dataUrl': 'data:image/jpeg;base64,/9j/4AAQSkZJRgABAQAAAQABAAD',
      'payloadGigante': grande,
      'fotos': [
        {'nome': 'foto_1.jpg', 'imagemBase64': '/9j/4AAQSkZJRg=='},
        'data:image/png;base64,iVBORw0KGgo=',
      ],
      'relato': 'Vistoria concluida no ponto',
    });

    expect(limpo.containsKey('fotoBase64'), isFalse);
    expect(limpo.containsKey('dataUrl'), isFalse);
    expect(limpo.containsKey('payloadGigante'), isFalse);
    expect(limpo['woNo'], 38240);
    expect(limpo['relato'], 'Vistoria concluida no ponto');
    expect(limpo['temFoto'], isTrue);

    final fotosLista = limpo['fotos'] as List;
    expect(fotosLista.length, 1);
    final fotoMeta = fotosLista.first as Map;
    expect(fotoMeta['nome'], 'foto_1.jpg');
    expect(fotoMeta.containsKey('imagemBase64'), isFalse);
    expect(fotoMeta['temFoto'], isTrue);
  });

  test('mesclarCofres restaura pos-reinstalacao, preserva atualizacao e respeita limite 3000', () {
    final externo = <String, dynamic>{
      'preferencias': {
        'tema': 'claro',
        'escalaFonte': 1.15,
        'iconeApp': 'ifs_roxo',
        'atualizadoEmIso': '2026-11-25T10:00:00.000Z',
      },
      'historico': [
        {
          'id': 'EV_1',
          'modulo': 'os_movel',
          'tipo': 'OS_CONCLUIDA',
          'titulo': 'OS #38240',
          'em': '2026-11-25T09:00:00.000Z',
          'usuario': 'TECNICO_A',
          'dispositivo': 'Galaxy S23',
          'referencia': 'OS #38240',
          'detalhes': {'relato': 'Atendimento inicial'},
        },
        {
          'id': 'EV_2',
          'modulo': 'medidas_rds',
          'tipo': 'RDS_ENVIADO',
          'titulo': 'CGR2-ERS1',
          'em': '2026-11-24T15:00:00.000Z',
          'usuario': 'TECNICO_A',
          'dispositivo': 'Galaxy S23',
          'referencia': 'CGR2-ERS1',
          'detalhes': {'qtdEnviadas': 4},
        },
      ],
      'osCriadasApp': [38240, 38258],
      'osRascunhos': {
        '38240': {
          'atualizadoEmIso': '2026-11-25T09:00:00.000Z',
          'pontos': {'saida': '08:00'},
        },
      },
      'rdsLancamentos': [
        {
          'id': 'RDS_OLD',
          'estacaoId': 'CGR2-ERS1',
          'estacaoNome': 'ERS-01',
          'tagPadrao': 'CGR2-ERS1',
          'dataHoraIso': '2026-11-24T15:00:00Z',
          'criadoEmIso': '2026-11-24T15:00:00Z',
          'status': 'pendente',
          'enviadosCodigos': [],
          'valores': {
            'P_ENT': {'codigo': 'P_ENT', 'valor': '16.5', 'naoTem': false},
          },
        },
      ],
      'rdsRascunhoColeta': {
        'estacaoId': 'CGR1-ERP',
        'atualizadoEmIso': '2026-11-25T08:00:00.000Z',
        'valores': {'EN_EL': {'codigo': 'EN_EL', 'valor': '120'}},
      },
    };

    final local = <String, dynamic>{
      'preferencias': {
        'tema': 'escuro',
        'escalaFonte': 1.0,
        'iconeApp': 'msgas_chama',
        'atualizadoEmIso': '2026-11-25T08:00:00.000Z',
      },
      'historico': [
        {
          'id': 'EV_1',
          'modulo': 'os_movel',
          'tipo': 'OS_CONCLUIDA',
          'titulo': 'OS #38240',
          'em': '2026-11-25T09:00:00.000Z',
          'usuario': 'TECNICO_A',
          'dispositivo': 'Galaxy S23',
          'referencia': 'OS #38240',
          'detalhes': {'relato': 'Atendimento inicial', 'temFoto': true},
        },
        {
          'id': 'EV_3',
          'modulo': 'placas',
          'tipo': 'PLACA_ATUALIZADA',
          'titulo': 'CGR-P-0012',
          'em': '2026-11-25T11:00:00.000Z',
          'usuario': 'TECNICO_B',
          'dispositivo': 'Galaxy S23',
          'referencia': 'CGR-P-0012',
          'detalhes': {'deslocamentoM': '3.5'},
        },
      ],
      'osCriadasApp': [38260],
      'osRascunhos': {
        '38240': {
          'atualizadoEmIso': '2026-11-25T10:30:00.000Z',
          'pontos': {'saida': '08:00', 'chegada': '08:20'},
        },
      },
      'rdsLancamentos': [
        {
          'id': 'RDS_OLD',
          'estacaoId': 'CGR2-ERS1',
          'estacaoNome': 'ERS-01',
          'tagPadrao': 'CGR2-ERS1',
          'dataHoraIso': '2026-11-24T15:00:00Z',
          'criadoEmIso': '2026-11-24T15:00:00Z',
          'status': 'enviado',
          'enviadosCodigos': ['P_ENT'],
          'valores': {
            'P_ENT': {'codigo': 'P_ENT', 'valor': '16.5', 'naoTem': false},
          },
        },
      ],
      'rdsRascunhoColeta': {
        'estacaoId': 'CGR2-ERS4',
        'atualizadoEmIso': '2026-11-25T11:15:00.000Z',
        'valores': {'P_ENT': {'codigo': 'P_ENT', 'valor': '32.0'}},
      },
    };

    final merged = mesclarCofres(local, externo);
    expect(merged['preferencias']['tema'], 'claro');
    expect(merged['preferencias']['iconeApp'], 'ifs_roxo');
    expect(merged['osCriadasApp'], [38240, 38258, 38260]);
    expect((merged['osRascunhos']['38240']['pontos'] as Map).length, 2);
    expect(merged['rdsRascunhoColeta']['estacaoId'], 'CGR2-ERS4');
    expect((merged['rdsLancamentos'] as List).first['status'], 'enviado');

    final hist = (merged['historico'] as List).cast<Map<String, dynamic>>();
    expect(hist.map((e) => e['id']).toList(), ['EV_3', 'EV_1', 'EV_2']);
    expect(hist[1]['detalhes']['temFoto'], isTrue);

    // Garante limite kMaxEventosHistorico (3000) mantendo eventos mais recentes
    final excesso = List.generate(
      3200,
      (i) => {
        'id': 'EX_$i',
        'modulo': 'placas',
        'tipo': 'PLACA_VISTA',
        'titulo': 'P-$i',
        'em': DateTime(2026, 1, 1).add(Duration(minutes: i)).toIso8601String(),
        'usuario': 'TECNICO_A',
        'dispositivo': 'Android',
      },
    );
    final limitado = mesclarCofres({'historico': excesso}, {});
    final histLimitado = limitado['historico'] as List;
    expect(histLimitado.length, kMaxEventosHistorico);
    expect(histLimitado.first['id'], 'EX_3199');
  });

  test('Historico fica vinculado ao dispositivo e registra autoria independente da conta', () async {
    final cofre = CofreDispositivoService();
    await cofre.inicializarERestaurar();

    IfsClient().usuarioSessao = 'TECNICO_A';
    await cofre.registrarEvento(
      modulo: 'os_movel',
      tipo: 'OS_CONCLUIDA',
      titulo: 'OS #38300 concluída',
      referencia: 'OS #38300',
      detalhes: {
        'pontos': {'saida': '08:00', 'chegada': '08:15', 'inicio': '08:20', 'fim': '09:00'},
        'ajusteManual': true,
        'pontosEditados': ['Chegada'],
        'dados0800': {'cliente': 'Cond. Azul', 'ocorrencia': 'Cheiro de gás', 'local': 'CGR'},
      },
    );

    // Troca para outro usuário no mesmo dispositivo
    await IfsClient().limparSessao();
    IfsClient().usuarioSessao = 'TECNICO_B';
    await cofre.registrarEvento(
      modulo: 'medidas_rds',
      tipo: 'RDS_ENVIADO',
      titulo: 'CGR2-ERS1 · TELEM = 16.5',
      referencia: 'CGR2-ERS1',
      detalhes: {
        'estacaoNome': 'ERS-01',
        'tagPadrao': 'CGR2-ERS1',
        'qtdPreenchidas': 1,
        'qtdEnviadas': 1,
        'medicoesResumo': 'TELEM: 16.5 bar',
      },
    );

    // Simula reinicialização / atualização de versão sem perder nenhum autor
    cofre.resetarParaTestes();
    await cofre.inicializarERestaurar();

    final todos = cofre.listarHistorico();
    expect(todos.length, 2);
    expect(todos.any((e) => e.usuario == 'TECNICO_A' && e.modulo == 'os_movel'), isTrue);
    expect(todos.any((e) => e.usuario == 'TECNICO_B' && e.modulo == 'medidas_rds'), isTrue);
    expect(cofre.listarHistorico(modulo: 'os_movel').length, 1);
    expect(cofre.listarHistorico(modulo: 'medidas_rds').length, 1);
  });

  test('Migracao automatica de SharedPreferences legado de versoes anteriores', () async {
    SharedPreferences.setMockInitialValues({
      'ifs_ultimo_usuario': 'elvis.campo',
      'ultimo_modulo_ativo': 'medidas_rds',
      'placas_regiao': 'DOURADOS',
      'placas_raio': 25.0,
      'placas_historico': [
        jsonEncode({
          'id': 'H_LEG_1',
          'tag': 'DOU-P-0045',
          'site': 'DOU',
          'acao': 'OS #38111 (Placa caída)',
          'woNo': 38111,
          'coord': '-22.22,-54.81',
          'em': '2026-11-20T14:00:00.000Z',
        }),
      ],
      'placas_fila_offline': [
        jsonEncode({'id': 'FILA_1', 'tipo': 'OS', 'tag': 'DOU-P-0046', 'em': '2026-11-20T15:00:00Z'}),
      ],
      'placas_lixeira': [
        jsonEncode({'id': 'LIX_1', 'tipo': 'PLACA', 'tag': 'DOU-P-0047', 'excluidoEm': '2026-11-20T16:00:00Z'}),
      ],
      'medidas_rds_pre_salvos': [
        jsonEncode(const LancamentoRdsOffline(
          id: 'RDS_LEG_1',
          estacaoId: 'CGR1-ERP',
          estacaoNome: 'ERP',
          tagPadrao: 'CGR1-ERP',
          dataHoraIso: '2026-11-20T09:00:00Z',
          criadoEmIso: '2026-11-20T09:05:00Z',
          status: 'parcial',
          valores: {'P_ENT': ValorParametroRds(codigo: 'P_ENT', valor: '35.2')},
        ).toJson()),
      ],
      'os_movel_rascunhos_274': jsonEncode({
        '38221': {
          'atualizadoEmIso': '2026-11-20T11:00:00Z',
          'pontos': {'saida': '08:00', 'chegada': '08:15'},
          'relatoCampo': 'Legado preservado',
        },
      }),
      'os_movel_criadas_app_274': ['38221', '38258'],
      'os_movel_ordem_274': ['38221', '38258'],
    });

    final cofre = CofreDispositivoService();
    await cofre.inicializarERestaurar();

    expect(cofre.preferencias.ultimoModulo, 'medidas_rds');
    expect(cofre.preferencias.placasRegiao, 'DOURADOS');
    expect(cofre.preferencias.placasRaio, 25.0);
    expect(cofre.osCriadasApp.containsAll({38221, 38258}), isTrue);
    expect(cofre.osRascunhos['38221']?['relatoCampo'], 'Legado preservado');
    expect(cofre.osOrdem, ['38221', '38258']);
    expect(cofre.rdsLancamentos.single.id, 'RDS_LEG_1');
    expect(cofre.placasFilaOffline.length, 1);
    expect(cofre.placasLixeira.length, 1);
    expect(cofre.listarHistorico(modulo: 'placas').single.referencia, 'OS #38111 · DOU-P-0045');
  });

  test('PreferenciasApp, 6 icones, rascunho continuo RDS e payload Excel de 4 abas', () async {
    expect(kIconesAppDisponiveis.length, 6);
    expect(
      kIconesAppDisponiveis.map((i) => i.id).toSet(),
      {'msgas_chama', 'msgas_branco', 'ifs_roxo', 'ifs_msgas', 'campo_radar', 'rds_manometro'},
    );

    final cofre = CofreDispositivoService();
    await cofre.inicializarERestaurar();

    await cofre.atualizarPreferencias(
      (p) => p.copyWith(tema: 'claro', escalaFonte: 1.85), // deve limitar em 1.40
    );
    await cofre.trocarIconeApp('rds_manometro');
    await cofre.salvarRdsRascunhoColeta({
      'estacaoId': 'CGR2-ERS3',
      'valores': {'ODOR': {'codigo': 'ODOR', 'valor': '10.2'}},
    });
    // Aguarda debounce de 220ms persistir o rascunho contínuo antes de reiniciar
    await Future<void>.delayed(const Duration(milliseconds: 300));

    IfsClient().usuarioSessao = 'FERNANDO.CAMPO';
    await cofre.registrarEvento(
      modulo: 'placas',
      tipo: 'PLACA_CORRIGIDA',
      titulo: 'Placa CGR-P-0100 movida',
      referencia: 'CGR-P-0100',
      detalhes: {'tag': 'CGR-P-0100', 'site': 'CGR', 'coord': '-20.46,-54.62', 'deslocamentoM': '4.2'},
    );

    cofre.resetarParaTestes();
    await cofre.inicializarERestaurar();

    expect(cofre.preferencias.tema, 'claro');
    expect(cofre.preferencias.escalaFonte, 1.40);
    expect(cofre.preferencias.iconeApp, 'rds_manometro');
    expect(cofre.rdsRascunhoColeta?['estacaoId'], 'CGR2-ERS3');

    final excel = cofre.construirPayloadExcel();
    expect(excel.keys, containsAll(['resumoRows', 'osRows', 'rdsRows', 'placasRows']));
    expect((excel['resumoWidths'] as List).length, (excel['resumoRows'] as List).first.length);
    expect((excel['osWidths'] as List).length, (excel['osRows'] as List).first.length);
    expect((excel['rdsWidths'] as List).length, (excel['rdsRows'] as List).first.length);
    expect((excel['placasWidths'] as List).length, (excel['placasRows'] as List).first.length);
    expect((excel['placasRows'] as List).length, 2); // cabeçalho + 1 registro
    expect(excel['placasRows'][1], contains('FERNANDO.CAMPO'));
  });

  test('v2.9 CA07: Persistencia e merge de rdsCatalogoIfs no cofre permanente', () async {
    final cofre = CofreDispositivoService();
    await cofre.inicializarERestaurar();

    await cofre.salvarRdsCatalogoIfs([
      EstacaoPrimordial(
        id: 'TLG-EST-10',
        nome: 'Estacao TLG 10',
        tagPadrao: 'TLG-EST-10',
        descPadrao: 'ESTACAO TLG',
        site: 'TLG',
        categoria: 'ifs_dinamica',
        sincronizadaIfs: true,
        parametros: [
          inferirParametroRds(codigo: 'P_ENT', testPntSeq: 7001),
          inferirParametroRds(codigo: 'PSAI', testPntSeq: 7002),
        ],
      ),
    ]);

    cofre.resetarParaTestes();
    await cofre.inicializarERestaurar();

    expect(cofre.rdsCatalogoIfs.length, 1);
    expect(cofre.rdsCatalogoIfs.first.site, 'TLG');
    expect(cofre.rdsCatalogoIfs.first.parametros.length, 2);
    expect(cofre.rdsCatalogoIfs.first.parametros.first.testPntSeq, 7001);

    // Testa merge de rdsCatalogoIfs mantendo a versao com mais parametros por SITE::TAG
    final merged = mesclarCofres(
      {
        'rdsCatalogoIfs': [
          {
            'id': 'TLG-EST-10',
            'nome': 'Estacao TLG 10',
            'tagPadrao': 'TLG-EST-10',
            'site': 'TLG',
            'parametros': [
              {'codigo': 'P_ENT', 'nome': 'P_ENT', 'unidade': 'Kgf/cm²'}
            ],
          }
        ],
      },
      {
        'rdsCatalogoIfs': [
          {
            'id': 'TLG-EST-10',
            'nome': 'Estacao TLG 10',
            'tagPadrao': 'TLG-EST-10',
            'site': 'TLG',
            'parametros': [
              {'codigo': 'P_ENT', 'nome': 'P_ENT', 'unidade': 'Kgf/cm²'},
              {'codigo': 'PSAI', 'nome': 'PSAI', 'unidade': 'Kgf/cm²'},
            ],
          },
          {
            'id': 'CRB-EST-01',
            'nome': 'Corumba 01',
            'tagPadrao': 'CRB-EST-01',
            'site': 'CRB',
            'parametros': [],
          },
        ],
      },
    );

    final catMerged = (merged['rdsCatalogoIfs'] as List).cast<Map<String, dynamic>>();
    expect(catMerged.length, 2);
    final tlgMerged = catMerged.firstWhere((e) => e['tagPadrao'] == 'TLG-EST-10');
    expect((tlgMerged['parametros'] as List).length, 2);
  });
}
