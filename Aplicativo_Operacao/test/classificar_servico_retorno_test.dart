import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app_ifs_flutter/core/logging/app_logger.dart';
import 'package:app_ifs_flutter/core/storage/cofre_dispositivo_service.dart';
import 'package:app_ifs_flutter/core/theme/app_theme.dart';
import 'package:app_ifs_flutter/features/medidas_rds/data/medidas_rds_service.dart';
import 'package:app_ifs_flutter/features/medidas_rds/domain/estacoes_primordiais.dart';
import 'package:app_ifs_flutter/features/medidas_rds/presentation/widgets/station_measurement_form.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_movel_service.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/classificar_servico_os.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/formatar_falha_campo.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/os_draft_models.dart';

import 'helpers/fake_ifs_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    CofreDispositivoService().resetarParaTestes();
    AppLogger.i.limpar();
  });

  group('BUG-013 — Classificação IFS10 e Separação Caixa de Válvula × RDS', () {
    test('Classifica corretamente todos os padrões reais da varredura histórica do IFS10', () {
      // Caixas de Válvula (OS #36930, VALV*, VALACELD, -VE-)
      expect(
        classificarServicoOs(
          rounddefId: 'BA-1T-R1',
          titulo: 'Inspeção Caixas de Válvula-Bandeira 1',
          mchCode: 'RGCL-030-001',
        ),
        TipoServicoOs.valvula,
      );
      expect(
        classificarServicoOs(
          rounddefId: 'PR-2T-R2',
          titulo: 'Inspeção Caixas de Válvula-Prosa 2',
          mchCode: 'RLA-11A-01',
        ),
        TipoServicoOs.valvula,
      );
      expect(
        classificarServicoOs(
          rounddefId: 'VALV6',
          titulo: 'Inspeção de Válvulas de PEAD -Válvulas de 44 a 52',
          mchCode: 'TLG2-VE-44',
        ),
        TipoServicoOs.valvula,
      );
      expect(
        classificarServicoOs(rounddefId: 'VALVUAÇO', titulo: 'Operação - Inspeção de Válvulas de Aço Ramal 14"'),
        TipoServicoOs.valvula,
      );

      // RDS / EMRP (CGR + TLG + RDSSAB com CGR1-UO)
      expect(
        classificarServicoOs(rounddefId: 'CENTRAL', titulo: 'Inspeção das estações - Rota Central 1'),
        TipoServicoOs.rds,
      );
      expect(
        classificarServicoOs(rounddefId: 'PERIF2', titulo: 'Inspeção das Estações - Rota Periférica 2'),
        TipoServicoOs.rds,
      );
      expect(
        classificarServicoOs(
          rounddefId: 'RDSSAB',
          titulo: 'Inspeção das Estações - Rotina de Sábado',
          mchCode: 'CGR1-UO',
          taskDescription: 'Inspeção rotineira da EMRP - CGR1-UO',
        ),
        TipoServicoOs.rds,
      );
      expect(
        classificarServicoOs(
          rounddefId: '',
          titulo: 'Inspeção Completa das Estações Grandes',
          mchCode: 'CGR1-UO2',
          workTypeId: 'INSP',
        ),
        TipoServicoOs.rds,
      );
      expect(
        classificarServicoOs(rounddefId: 'INS-ELD3', titulo: 'Inspeção das estações TLG - Ramal Eldorado - 3'),
        TipoServicoOs.rds,
      );

      // Odorização / COG
      expect(
        classificarServicoOs(rounddefId: 'ODOCENT', titulo: 'Inspeção de Concentração de Odorante - Central'),
        TipoServicoOs.odo,
      );
      expect(
        classificarServicoOs(rounddefId: 'ISPCOG_R', titulo: 'Ativo - Operação - Inspeção de Conc. Odorante Reduzida'),
        TipoServicoOs.odo,
      );
      expect(
        classificarServicoOs(rounddefId: 'REC-ODO', titulo: 'Recarga de odorante TLG1-UO', mchCode: 'TLG1-UO'),
        TipoServicoOs.odo,
      );

      // Proteção Catódica / SPC / Retificadores
      expect(
        classificarServicoOs(rounddefId: 'CATOCGR1', titulo: 'Operação - Inspeção Catódica (ROTA BR - RODOVIA)'),
        TipoServicoOs.cato,
      );
      expect(
        classificarServicoOs(rounddefId: 'CATO_14', titulo: 'Ativo - Inspeção Catódica do Ramal 14"', mchCode: 'TLG1-PT-27'),
        TipoServicoOs.cato,
      );
      expect(
        classificarServicoOs(rounddefId: '', titulo: 'Inspeção do retificador', mchCode: 'CGR2-RET-02'),
        TipoServicoOs.cato,
      );

      // Leitura, Patrulha e Geral
      expect(
        classificarServicoOs(
          titulo: 'Leitura Rota C7 Centro São Bento (Telemetria)',
          workTypeId: 'LEITURA',
        ),
        TipoServicoOs.leitura,
      );
      expect(
        classificarServicoOs(rounddefId: 'PATCEN', titulo: 'Patrulhamento Rota Central'),
        TipoServicoOs.patrulha,
      );
      expect(
        classificarServicoOs(
          titulo: 'Recolher carretinha - Missão Rua Dona Ambrosina',
          workTypeId: 'OPE',
        ),
        TipoServicoOs.inspecaoGeral,
      );
    });

    test('RGCL-030-001 (Caixa de Válvula) nunca recebe P_ENT/M_MED/%NO e cache antigo é autocura', () async {
      // 1. resolverEstacaoRds com permitirFallbackRdsPadrao=false retorna lista vazia para caixa sem cache
      final estSemCache = resolverEstacaoRds(
        'RGCL-030-001',
        site: 'CGR',
        permitirFallbackRdsPadrao: false,
      );
      expect(estSemCache.parametros, isEmpty);

      // 2. Cache envenenado de versão anterior (misturando P_ENT sem seq + LIMP como valvula) é saneado
      final cacheEnvenenado = EstacaoPrimordial(
        id: 'RGCL-030-001',
        nome: 'RGCL-030-001',
        tagPadrao: 'RGCL-030-001',
        descPadrao: 'Getúlio Costa Lima esq. Mq Pombal',
        site: 'CGR',
        categoria: 'ifs_dinamica',
        sincronizadaIfs: true,
        parametros: [
          ...kParamsClienteRdsPadrao, // placeholders falsos testPntSeq == null
          const ParametroRds(
            codigo: 'LIMP',
            nome: 'Válvula com barro/ inundada?',
            unidade: '*',
            tipo: TipoCampoRds.valvula, // tipo antigo bugado
            testPointPadrao: 'INSP',
            testPntSeq: 3791,
          ),
          const ParametroRds(
            codigo: 'CADEA',
            nome: 'Cadeado ok e aplic.de grafite?',
            unidade: '*',
            tipo: TipoCampoRds.numero, // tipo antigo bugado
            testPointPadrao: 'INSP',
            testPntSeq: 3791,
          ),
        ],
      );
      final saneada = sanitizarParametrosEstacaoDinamica(cacheEnvenenado, removerFallbackRds: true);
      expect(saneada.parametros.any((p) => p.codigo == 'P_ENT'), isFalse);
      expect(saneada.parametros.any((p) => p.codigo == 'M_MED'), isFalse);
      expect(saneada.parametros.any((p) => p.codigo == '%NO'), isFalse);
      expect(saneada.parametros.firstWhere((p) => p.codigo == 'LIMP').tipo, TipoCampoRds.binario);
      expect(saneada.parametros.firstWhere((p) => p.codigo == 'CADEA').tipo, TipoCampoRds.binario);

      // 3. carregarEstacaoComParametrosVivos em ifs_dinamica substitui qualquer fallback pelos reais do IFS
      final fake = FakeIfsGateway(
        onHttp: (metodo, ep, corpo) {
          if (metodo == 'GET' && ep.contains('MeasurementParameterSet')) {
            return {'ok': true, 'status': 200, 'json': {'value': []}};
          }
          if (metodo == 'GET' && ep.contains('MaintEngApp.svc/EquipmentObjectParamSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'Contract': 'CGR',
                    'MchCode': 'RGCL-030-001',
                    'TestPointId': 'LEL',
                    'TestPntSeq': 2764,
                    'ParameterCode': '%LEL',
                    'ParameterDescription': 'Limite inferior de explosivida',
                    'UnitCode': '%',
                  },
                  {
                    'Contract': 'CGR',
                    'MchCode': 'RGCL-030-001',
                    'TestPointId': 'STATUS',
                    'TestPntSeq': 2765,
                    'ParameterCode': 'ST',
                    'ParameterDescription': 'Aberto (1) ou Fechado (0)',
                    'UnitCode': '*',
                  },
                  {
                    'Contract': 'CGR',
                    'MchCode': 'RGCL-030-001',
                    'TestPointId': 'INSP',
                    'TestPntSeq': 3791,
                    'ParameterCode': 'LIMP',
                    'ParameterDescription': 'Válvula com barro/ inundada?',
                    'UnitCode': '*',
                  },
                ],
              },
            };
          }
          return {'ok': true, 'status': 200, 'json': {'value': []}};
        },
      );
      final svcRds = MedidasRdsService(ifs: fake);
      final viva = await svcRds.carregarEstacaoComParametrosVivos(
        resolverEstacaoRds('RGCL-030-001', site: 'CGR', permitirFallbackRdsPadrao: true),
      );
      expect(viva.parametros.any((p) => p.codigo == 'P_ENT'), isFalse);
      expect(viva.parametros.map((p) => p.codigo).toSet(), {'%LEL', 'ST', 'LIMP'});
      expect(filtrarParametrosPorFamiliaRota(viva.parametros, 'valvula').length, 3);
      expect(filtrarParametrosPorFamiliaRota(kParamsClienteRdsPadrao, 'valvula'), isEmpty);
    });
  });

  group('BUG-014 — TipoCampoRds Binário Sim/Não vs Posição de Válvula Aberta/Fechada', () {
    test('Perguntas de caixa de válvula viram binario (Sim/Não) e apenas ST/XV/SIOP viram valvula', () {
      for (final item in const [
        (cod: 'LIMP', desc: 'Válvula com barro/ inundada?'),
        (cod: 'ENCO', desc: 'Válvula encoberta/recapeada?'),
        (cod: 'VAZG', desc: 'Válvula com vazamento de gás?'),
        (cod: 'CADEA', desc: 'Cadeado ok e aplic.de grafite?'),
        (cod: 'MANOB', desc: 'Executado manobra parcial?'),
        (cod: 'PLTAG', desc: 'Tem plaqueta de TAG?'),
        (cod: 'PROB', desc: 'Problema de acionamento?'),
        (cod: 'NOVO_CHK', desc: 'Alguma nova pergunta com válvula?'),
      ]) {
        final p = inferirParametroRds(codigo: item.cod, nomeIfs: item.desc, testPointId: 'INSP');
        expect(p.tipo, TipoCampoRds.binario, reason: '${item.cod} (${item.desc}) deve ser binario');
      }

      expect(inferirParametroRds(codigo: 'ST', nomeIfs: 'Aberto (1) ou Fechado (0)', testPointId: 'STATUS').tipo, TipoCampoRds.valvula);
      expect(inferirParametroRds(codigo: 'XVTA', testPointId: 'RDS_PRES').tipo, TipoCampoRds.valvula);
      expect(inferirParametroRds(codigo: 'V_BA', nomeIfs: 'Valv. de bloq. A - (1) ou (0)', testPointId: 'RDS_TLG').tipo, TipoCampoRds.valvula);
      expect(inferirParametroRds(codigo: '%LEL', nomeIfs: 'Limite inferior de explosivida', unidadeIfs: '%', testPointId: 'LEL').tipo, TipoCampoRds.numero);
    });

    testWidgets('StationMeasurementForm renderiza Sim/Não para LIMP/CADEA e Aberta/Fechada apenas para ST', (tester) async {
      final params = [
        inferirParametroRds(codigo: 'ST', nomeIfs: 'Aberto (1) ou Fechado (0)', testPointId: 'STATUS', testPntSeq: 1233),
        inferirParametroRds(codigo: 'LIMP', nomeIfs: 'Válvula com barro/ inundada?', testPointId: 'INSP', testPntSeq: 3796),
        inferirParametroRds(codigo: 'CADEA', nomeIfs: 'Cadeado ok e aplic.de grafite?', testPointId: 'INSP', testPntSeq: 3796),
      ];
      final ctrls = <String, TextEditingController>{};

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: StationMeasurementForm(
                parametros: params,
                valores: const {},
                controllerBuilder: (p, v) => ctrls.putIfAbsent(p.chaveParametro, () => TextEditingController(text: v)),
                onAlterarValor: (_, __, ___) {},
              ),
            ),
          ),
        ),
      );

      expect(find.text('Aberta (1)'), findsOneWidget); // apenas ST
      expect(find.text('Fechada (0)'), findsOneWidget); // apenas ST
      expect(find.text('Sim (1)'), findsNWidgets(2)); // LIMP + CADEA
      expect(find.text('Não (0)'), findsNWidgets(2)); // LIMP + CADEA
      for (final c in ctrls.values) {
        c.dispose();
      }
    });
  });

  group('Ponto Opcional de Retorno à Base & Seletor Discreto', () {
    test('executarPontoTarefaRota envia StartReturnTravel e StopReturnTravel no padrão IFS10 e OsDraft persiste', () async {
      final chamadas = <({String metodo, String ep, dynamic corpo})>[];
      final fake = FakeIfsGateway(
        onHttp: (metodo, ep, corpo) {
          chamadas.add((metodo: metodo, ep: ep, corpo: corpo));
          if (metodo == 'POST' && ep.contains('TechPortalTaskExecution.svc/')) {
            return {'ok': true, 'status': 200, 'json': {}};
          }
          return {'ok': true, 'status': 200, 'json': {'value': []}};
        },
      );
      final svc = OsMovelService(ifs: fake);

      final stIni = await svc.executarPontoTarefaRota(
        taskSeq: 210988,
        execSeq: 1,
        acao: 'retorno_iniciar',
        currentState: 'COMPLETED',
        timestampIso: '2026-12-01T15:10:25.900',
      );
      expect(stIni, 'RETURN_TRAVEL');

      final stFim = await svc.executarPontoTarefaRota(
        taskSeq: 210988,
        execSeq: 1,
        acao: 'retorno_parar',
        currentState: 'COMPLETED',
        timestampIso: '2026-12-01T15:35:00.123',
      );
      expect(stFim, 'RETURN_DONE');

      expect(chamadas[0].ep, 'TechPortalTaskExecution.svc/StartReturnTravel');
      expect(chamadas[0].corpo, {
        'TaskSeq': 210988,
        'ExecutionInstanceSeq': 1,
        'StartTime': '2026-12-01T15:10:25Z',
      });
      expect(chamadas[1].ep, 'TechPortalTaskExecution.svc/StopReturnTravel');
      expect(chamadas[1].corpo, {
        'TaskSeq': 210988,
        'ExecutionInstanceSeq': 1,
        'StopTime': '2026-12-01T15:35:00Z',
        'TimeType': null,
        'Comment': 'Retorno à base MSGÁS',
      });

      // Fallback para MaintEngApp caso TechPortal falhe
      final chamadasFb = <String>[];
      final fakeFb = FakeIfsGateway(
        onHttp: (metodo, ep, corpo) {
          chamadasFb.add('$metodo $ep');
          if (ep.contains('TechPortalTaskExecution')) {
            return {'ok': false, 'status': 500, 'erro': 'Erro simulado'};
          }
          return {'ok': true, 'status': 200, 'json': {}};
        },
      );
      await OsMovelService(ifs: fakeFb).executarPontoTarefaRota(
        taskSeq: 210988,
        execSeq: 1,
        acao: 'retorno_iniciar',
        currentState: 'COMPLETED',
        timestampIso: '2026-12-01T15:10:25Z',
      );
      expect(chamadasFb, contains('POST MaintEngApp.svc/StartReturnTravel'));

      // Round-trip OsDraft
      final draft = OsDraft.fromMap({
        'tipoServicoOverride': 'valvula',
        'retornoBase': {
          'ativo': true,
          'taskSeq': 210988,
          'inicioHora': '15:10',
        },
      });
      expect(draft.temAndamento, isTrue);
      final restored = OsDraft.fromMap(draft.toStorageJson());
      expect(restored.tipoServicoOverride, 'valvula');
      expect(restored.retornoBase['ativo'], isTrue);
      expect(restored.retornoBase['taskSeq'], 210988);

      // Guardrail estrutural na UI de Rota
      final cardSrc = [
        File('lib/features/os_movel/presentation/os_rota_card.dart').readAsStringSync(),
        File('lib/features/os_movel/presentation/widgets/os_rota_card_operacoes_part.dart').readAsStringSync(),
        File('lib/features/os_movel/presentation/widgets/os_rota_card_estacoes_part.dart').readAsStringSync(),
      ].join('\n');
      final telaFocadaSrc = File('lib/features/os_movel/presentation/os_rota_estacao_screen.dart').readAsStringSync();
      expect(cardSrc, contains('SeletorTipoServicoDiscreto'));
      expect(cardSrc, contains('BarraRetornoBaseOpcional'));
      expect(cardSrc, contains('perfil.mensagemTrava'));
      expect(telaFocadaSrc, contains('SeletorTipoServicoDiscreto'));
      expect(telaFocadaSrc, contains('BarraRetornoBaseOpcional'));
    });

    test('CA-72: OS em retorno para MSGÁS permanece na aba ativa até bater chegada na base', () {
      final os = OrdemMovelItem(
        chave: '38500_214999_1',
        woNo: 38500,
        taskSeq: 214999,
        executionInstanceSeq: 1,
        objstate: 'COMPLETED',
        woObjstate: 'STARTED',
        enviadaParaCelular: true,
        titulo: 'Rota Norte',
        falhaOriginal: '',
        mchCode: 'CGR-EST-01',
        mchDesc: '',
        site: 'CGR',
        orgCode: 'CGR',
        rounddefId: 'ROTA-01',
        atribuicoes: const [
          ExecucaoTarefaMovel(
            taskSeq: 214999,
            executionInstanceSeq: 1,
            orderNo: 10,
            description: 'Estação 1',
            actualObjectId: 'CGR-EST-01',
            objstate: 'COMPLETED',
            taskObjstate: 'WORKDONE',
            enviadaParaCelular: true,
          ),
        ],
      );

      // Sem retorno ativo, todas as tarefas concluídas colocam a OS em concluídas
      expect(filtrarAtribuicoesPorAba([os], 'celular'), isEmpty);
      expect(filtrarAtribuicoesPorAba([os], 'concluidas'), hasLength(1));

      // Com retorno ativo (wosEmRetorno), a OS permanece visível em celular e todas
      expect(filtrarAtribuicoesPorAba([os], 'celular', wosEmRetorno: {38500}), hasLength(1));
      expect(filtrarAtribuicoesPorAba([os], 'todas', wosEmRetorno: {38500}), hasLength(1));
      expect(filtrarAtribuicoesPorAba([os], 'concluidas', wosEmRetorno: {38500}), isEmpty);

      final opSrc = File('lib/features/os_movel/presentation/widgets/os_rota_card_operacoes_part.dart').readAsStringSync();
      expect(opSrc, contains('tentarConcluirOsSeTodasFinais: !manterAbertaPorRetorno'));
      expect(opSrc, contains('concluirOsRotaParaWorkdoneNoIfs'));
    });

    test('CA-74: Pausar em ONROUTE e retomar preserva ONROUTE (online, offline e OsDraft)', () async {
      final chamadas = <({String metodo, String ep, dynamic corpo})>[];
      final fake = FakeIfsGateway(
        onHttp: (metodo, ep, corpo) {
          chamadas.add((metodo: metodo, ep: ep, corpo: corpo));
          if (metodo == 'GET' && ep.contains('JtExecutionInstanceSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {'TaskSeq': 210990, 'ExecutionInstanceSeq': 1, 'Objstate': 'ONHOLD'},
                ],
              },
            };
          }
          return {'ok': true, 'status': 200, 'json': {}};
        },
      );
      final svc = OsMovelService(ifs: fake);

      final stRetOnRoute = await svc.executarPontoTarefaRota(
        taskSeq: 210990,
        execSeq: 1,
        acao: 'retomar',
        currentState: 'ONHOLD',
        estadoAntesPausa: 'ONROUTE',
      );
      // Como o mock GET retornou ONHOLD antes do refresh real, validamos que só chamou ContinueTravelAssignment
      expect(chamadas.any((c) => c.ep == 'TechPortalTaskExecution.svc/ContinueTravelAssignment'), isTrue);
      expect(chamadas.any((c) => c.ep == 'TechPortalTaskExecution.svc/ContinuePausedAssignment'), isFalse);
      expect(chamadas.any((c) => c.ep.contains('StartWork') || c.ep.contains('StartAssignment')), isFalse);
      expect(stRetOnRoute, isNot('WORKSTARTED'));

      // Quando retomado de WORKSTARTED, chama ContinuePausedAssignment
      chamadas.clear();
      await svc.executarPontoTarefaRota(
        taskSeq: 210990,
        execSeq: 1,
        acao: 'retomar',
        currentState: 'ONHOLD',
        estadoAntesPausa: 'WORKSTARTED',
      );
      expect(chamadas.any((c) => c.ep == 'TechPortalTaskExecution.svc/ContinuePausedAssignment'), isTrue);
      expect(chamadas.any((c) => c.ep == 'TechPortalTaskExecution.svc/ContinueTravelAssignment'), isFalse);

      // OsDraft persiste rotaEstadosAntesPausa
      final draft = OsDraft.fromMap({
        'rotaEstados': {'210990': 'ONHOLD'},
        'rotaEstadosAntesPausa': {'210990': 'ONROUTE'},
      });
      final restored = OsDraft.fromMap(draft.toStorageJson());
      expect(restored.rotaEstadosAntesPausa['210990'], 'ONROUTE');
      expect(restored.toRuntimeMap()['rotaEstadosAntesPausa'], {'210990': 'ONROUTE'});
    });
  });
}
