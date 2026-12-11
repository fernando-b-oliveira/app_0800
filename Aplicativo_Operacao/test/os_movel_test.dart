import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_ifs_flutter/features/medidas_rds/domain/estacoes_primordiais.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/formatar_falha_campo.dart';

String _lerFontesOsMovelService() => [
      File('lib/features/os_movel/data/os_ifs_transport.dart').readAsStringSync(),
      File('lib/features/os_movel/data/os_clock_conclusao_part.dart').readAsStringSync(),
      File('lib/features/os_movel/data/os_clock_repository.dart').readAsStringSync(),
      File('lib/features/os_movel/data/os_fault_media_repository.dart').readAsStringSync(),
      File('lib/features/os_movel/data/os_movel_service.dart').readAsStringSync(),
      File('lib/features/os_movel/data/os_movel_consulta_part.dart').readAsStringSync(),
      File('lib/features/os_movel/data/os_movel_abertura_part.dart').readAsStringSync(),
      File('lib/features/os_movel/data/os_cancel_repository.dart').readAsStringSync(),
    ].join('\n');

String _lerFontesOsMovelCard() => [
      File('lib/features/os_movel/presentation/os_movel_card.dart').readAsStringSync(),
      File('lib/features/os_movel/presentation/widgets/os_movel_card_acoes_part.dart').readAsStringSync(),
      File('lib/features/os_movel/presentation/widgets/os_movel_card_campos_part.dart').readAsStringSync(),
    ].join('\n');

String _lerFontesOsRotaCard() => [
      File('lib/features/os_movel/presentation/os_rota_card.dart').readAsStringSync(),
      File('lib/features/os_movel/presentation/widgets/os_rota_card_cancel_part.dart').readAsStringSync(),
      File('lib/features/os_movel/presentation/widgets/os_rota_card_operacoes_part.dart').readAsStringSync(),
      File('lib/features/os_movel/presentation/widgets/os_rota_card_estacoes_part.dart').readAsStringSync(),
    ].join('\n');

void main() {
  test('Setas ▲▼ e ponto sequencial funcionam na ordem', () {
    final ord = moverOrdemLista(['10', '20', '30'], '30', true);
    expect(ord, ['10', '30', '20']);

    expect(proximoPontoSequencial({}, 'ASSIGNED')?.id, 'saida');
    expect(proximoPontoSequencial({'saida': '08:00'}, 'ONROUTE')?.id, 'chegada');
    expect(proximoPontoSequencial({'saida': '08:00', 'chegada': '08:15'}, 'WAITINGATLOCATION')?.id, 'inicio_bo');
    expect(proximoPontoSequencial({'saida': '08:00', 'chegada': '08:15', 'inicioBo': '08:20'}, 'WORKSTARTED')?.id, 'finalizar');
  });

  test('CA01: Texto padrão usa CRLF, 1 informação por linha e preserva descrição original', () {
    final txt = montarTextoFalhaCampo(
      falhaOriginal: 'Cheiro de gás na rua X\n\n=== REGISTRO DE CAMPO (DISPOSITIVO MÓVEL) ===\nLixo antigo',
      tecnicoNome: 'ELVIS',
      pontos: {'saida': '08:10', 'chegada': '08:25', 'inicioBo': '08:30', 'fim': '09:10'},
      is0800: true,
      isAcomp: false,
      dados0800: {
        'data': '2026-11-24',
        'semHoraChamada': true,
        'cliente': 'Condomínio Solar',
        'semAutor': true,
        'telAutor': '67999990000',
        'local': 'CGR',
        'ocorrencia': 'Cheiro de Gás',
      },
      dadosAcomp: {},
      semRelato: true,
    );

    expect(txt.contains('\r\n'), isTrue);
    expect(txt.contains('Lixo antigo'), isFalse);
    expect(txt.contains('Cheiro de gás na rua X'), isTrue);

    final linhas = txt.split('\r\n');
    expect(linhas.contains('Técnico: ELVIS'), isTrue);
    expect(linhas.contains('Data: 24/11/2026'), isTrue);
    expect(linhas.contains('Tipo de Atendimento: 0800'), isTrue);
    expect(linhas.contains('Saída da MSGÁS: 08:10'), isTrue);
    expect(linhas.contains('Chegada no Local: 08:25'), isTrue);
    expect(linhas.contains('Início do Diagnóstico: 08:30'), isTrue);
    expect(linhas.contains('Hora da Chamada: Não tem'), isTrue);
    expect(linhas.contains('Nome do Cliente: Condomínio Solar'), isTrue);
    expect(linhas.contains('Autor do Chamado: Não tem'), isTrue);
    expect(linhas.contains('Ocorrência: Cheiro de Gás'), isTrue);
    expect(linhas.any((l) => l.startsWith('Local:')), isFalse);
    expect(txt.contains('B.O.'), isFalse);
    expect(linhas.contains('Não tem'), isTrue);

    // Nenhuma linha de campo deve juntar múltiplos campos com '|'
    for (final l in linhas) {
      if (l.startsWith('Técnico:') || l.startsWith('Saída') || l.startsWith('Nome do Cliente:')) {
        expect(l.contains(' | '), isFalse);
      }
    }
  });

  test('CA02 & CA03: Validação bloqueia campos vazios, horas inválidas e aceita Não tem', () {
    expect(ehHoraValida('08:30'), isTrue);
    expect(ehHoraValida('23:59'), isTrue);
    expect(ehHoraValida('24:00'), isFalse);
    expect(ehHoraValida('99:99'), isFalse);
    expect(ehHoraValida('abc'), isFalse);

    final inv = validarFinalizacaoOsCampo(
      tecnicoNome: 'SERGIO',
      pontos: {'saida': '99:99'}, // hora inválida e outros 3 vazios
      is0800: true,
      isAcomp: false,
      dados0800: {'data': '2026-11-24', 'local': 'CGR'},
      dadosAcomp: {},
      relatoCampo: '',
      semRelato: false,
    );
    expect(inv.valido, isFalse);
    expect(inv.chavesFaltantes.contains('ponto_saida'), isTrue);
    expect(inv.chavesFaltantes.contains('ponto_chegada'), isTrue);
    expect(inv.chavesFaltantes.contains('0800_horaChamada'), isTrue);
    expect(inv.chavesFaltantes.contains('0800_ocorrencia'), isTrue);
    expect(inv.chavesFaltantes.contains('relatoCampo'), isTrue);

    final val = validarFinalizacaoOsCampo(
      tecnicoNome: 'SERGIO',
      pontos: {'saida': '08:00', 'chegada': '08:15', 'inicioBo': '08:20', 'fim': '08:50'},
      is0800: true,
      isAcomp: false,
      dados0800: {
        'data': '2026-11-24',
        'horaChamada': '07:55',
        'semCliente': true,
        'semAutor': true,
        'semTelAutor': true,
        'local': 'CGR',
        'ocorrencia': 'Cheiro de Gás',
      },
      dadosAcomp: {},
      relatoCampo: 'Sem vazamento detectado.',
      semRelato: false,
    );
    expect(val.valido, isTrue);
    expect(val.mensagens, isEmpty);
  });

  test('CA04 & CA05: Ocorrência 0800 tem 9 opções oficiais do painel e Outros exige descrição', () {
    expect(kOcorrencias0800, const [
      'Cheiro de Gás',
      'Falta de Gás',
      'Vazamento de Gás',
      'Incêndio',
      'Pressão alterada',
      'Solic. Acompanhamento',
      'Trote',
      'Teste de comunicação',
      'Outros',
    ]);

    final semDesc = validarFinalizacaoOsCampo(
      tecnicoNome: 'SERGIO',
      pontos: {'saida': '08:00', 'chegada': '08:15', 'inicioBo': '08:20', 'fim': '08:50'},
      is0800: true,
      isAcomp: false,
      dados0800: {
        'data': '2026-11-24',
        'horaChamada': '07:55',
        'semCliente': true,
        'semAutor': true,
        'semTelAutor': true,
        'local': 'CGR',
        'ocorrencia': 'Outros',
      },
      dadosAcomp: {},
      relatoCampo: '',
      semRelato: true, // bloqueado quando Outros
    );
    expect(semDesc.valido, isFalse);
    expect(semDesc.chavesFaltantes.contains('relatoCampo'), isTrue);
  });

  test('OS ativa permanece na aba Celular; COMPLETED sem subtarefa vai direto para Serv. Concl.', () {
    final itens = [
      OrdemMovelItem(chave: '1', woNo: 1, taskSeq: 10, executionInstanceSeq: 1, objstate: 'WORKSTARTED', woObjstate: 'RELEASED', enviadaParaCelular: true, titulo: 'A', falhaOriginal: '', mchCode: '', mchDesc: '', site: 'CGR', orgCode: 'CGR'),
      OrdemMovelItem(chave: '2', woNo: 2, taskSeq: 20, executionInstanceSeq: 1, objstate: 'COMPLETED', woObjstate: 'WORKDONE', enviadaParaCelular: true, titulo: 'B', falhaOriginal: '', mchCode: '', mchDesc: '', site: 'CGR', orgCode: 'CGR'),
      OrdemMovelItem(chave: '3', woNo: 3, taskSeq: 30, executionInstanceSeq: 1, objstate: 'COMPLETED', woObjstate: 'RELEASED', enviadaParaCelular: true, titulo: 'C', falhaOriginal: '', mchCode: '', mchDesc: '', site: 'CGR', orgCode: 'CGR'),
    ];
    expect(filtrarAtribuicoesPorAba(itens, 'celular').map((e) => e.woNo).toList(), [1]);
    expect(filtrarAtribuicoesPorAba(itens, 'concluidas').map((e) => e.woNo).toList(), [2, 3]);
  });

  test('IfsLoginWebView usa URL /web/ do app antigo e User-Agent mobile', () {
    final src = File('lib/features/placas/presentation/ifs_login_webview.dart').readAsStringSync();
    expect(src.contains("https://erp.exemplo.com.br:48080/main/ifsapplications/web/'"), isTrue);
    expect(src.contains('Mozilla/5.0 (Linux; Android 13; Mobile)'), isTrue);
    expect(src.contains('verificarSessaoDetalhada()'), isTrue);
    expect(src.contains("desc.contains('ERR_ABORTED')"), isTrue);
  });

  test('IfsClient valida sessão em cascata compatível com técnicos MSG_TEC_AURENA', () {
    final clientSrc = File('lib/core/network/ifs_client.dart').readAsStringSync();
    expect(clientSrc.contains('MaintEngApp.svc/GetUserDefaults()'), isTrue);
    expect(clientSrc.contains('TechPortalTaskExecution.svc/GetUserDefaults()'), isTrue);
    expect(clientSrc.contains('ClientContext.svc/CompanyContexts'), isTrue);
  });

  test('Formatação 0800 e payload de criação de OS/Tarefas respeitam padrão IFS10', () {
    expect(formatarDiretrizNovaOs('Vazamento Rua A', modo0800: true), '0800 - Vazamento Rua A');
    expect(formatarDiretrizNovaOs('0800 - Cheiro de gás', modo0800: true), '0800 - Cheiro de gás');
    expect(formatarDiretrizNovaOs('Manutenção Preventiva', modo0800: false), 'Manutenção Preventiva');
    expect(formatarDiretrizNovaOs('A' * 80, modo0800: true).length, 60);

    final osPayload = montarPayloadNovaOs(
      company: 'MSGAS',
      site: 'CGR',
      orgCode: 'OCGR',
      diretriz: 'Cheiro de gás',
      reportedBy: 'SERGIO',
      agoraIso: '2026-11-24T12:00:00Z',
    );
    expect(osPayload['ErrDescr'], '0800 - Cheiro de gás');
    expect(osPayload['WorkTypeId'], '0800');
    expect(osPayload['OriginatingSystem'], 'MWO');
    expect(osPayload['FaultRepFlag'], isTrue);
    expect(osPayload['ReportedBy'], 'SERGIO');

    final taskPayload = montarPayloadNovaTarefa(
      woNo: 38226,
      orderNo: 20,
      description: 'Testar pressão na entrada',
      site: 'CGR',
      orgCode: 'OCGR',
      reportedBy: 'SERGIO',
    );
    expect(taskPayload['WoNo'], 38226);
    expect(taskPayload['OrderNo'], 20);
    expect(taskPayload['ExcludeFromScheduling'], isFalse);
  });

  test('v2.4 CA02: proximoPontoSequencial opera sobre rascunho local e aceita Não tem / edição livre', () {
    // Mesmo que a atribuição já estivesse WAITINGATLOCATION no IFS, o rascunho local permite bater/editar desde o 1º ponto
    expect(proximoPontoSequencial({}, 'WAITINGATLOCATION')?.id, 'saida');
    expect(
      proximoPontoSequencial({}, 'WAITINGATLOCATION', pontosNaoTem: {'saida': true})?.id,
      'chegada',
    );
    expect(
      proximoPontoSequencial(
        {'chegada': '08:15', 'inicioBo': '08:20', 'fim': '08:50'},
        'ONROUTE',
        pontosNaoTem: {'saida': true},
      ),
      isNull,
    );
    expect(proximoPontoSequencial({}, 'COMPLETED'), isNull);
  });

  test('v2.4 CA03 & CA04: Conversão ISO sem ms e resolução automática de virada de meia-noite', () {
    expect(
      converterDataHoraLocalParaIsoIfs('2026-11-24', '08:15'),
      '2026-11-24T08:15:00Z',
    );
    expect(
      converterDataHoraLocalParaIsoIfs('2026-11-30', '00:25', diasExtras: 1),
      '2026-12-01T00:25:00Z',
    );
    expect(converterDataHoraLocalParaIsoIfs('2026-11-24', '99:99'), isNull);

    final virada = resolverSequenciaCronologicaIso(
      dataYmd: '2026-11-24',
      horaChamada: '23:30',
      pontos: {
        'saida': '23:40',
        'chegada': '23:55',
        'inicioBo': '00:05',
        'fim': '00:35',
      },
    );
    expect(virada.virouMeiaNoite, isTrue);
    expect(virada.isoChamada, '2026-11-24T23:30:00Z');
    expect(virada.isoViagem, '2026-11-24T23:40:00Z');
    expect(virada.isoChegada, '2026-11-24T23:55:00Z');
    expect(virada.isoInicioTrabalho, '2026-11-25T00:05:00Z');
    expect(virada.isoFimTrabalho, '2026-11-25T00:35:00Z');
    expect(virada.isoViagem!.compareTo(virada.isoInicioTrabalho!) <= 0, isTrue);
    expect(virada.isoInicioTrabalho!.compareTo(virada.isoFimTrabalho!) <= 0, isTrue);
  });

  test('v2.4 CA05 & CA06: montarPatchDatasTarefa e ações de horários exatos no serviço/card', () {
    final patch0800 = montarPatchDatasTarefa(
      is0800: true,
      isAcomp: false,
      dados0800: {'data': '2026-11-24', 'horaChamada': '07:50'},
      dadosAcomp: {},
      pontos: {'saida': '08:00', 'chegada': '08:12', 'inicioBo': '08:15', 'fim': '08:45'},
    );
    expect(patch0800['FixedStart'], '2026-11-24T07:50:00Z');
    expect(patch0800['ActualStart'], '2026-11-24T08:12:00Z');
    expect(patch0800['ActualFinish'], '2026-11-24T08:45:00Z');

    final patchAcomp = montarPatchDatasTarefa(
      is0800: false,
      isAcomp: true,
      dados0800: {},
      dadosAcomp: {'data': '2026-11-24', 'tipoManut': 'ACOMP', 'estagio': 'C_DANO'},
      pontos: {'saida': '13:00', 'chegada': '13:20', 'inicioBo': '13:25', 'fim': '14:10'},
    );
    expect(patchAcomp['WorkTypeId'], 'ACOMP');
    expect(patchAcomp['WorkStageId'], 'C_DANO');
    expect(patchAcomp['PriorityId'], '2');
    expect(patchAcomp['PlannedStart'], '2026-11-24T13:20:00Z');
    expect(patchAcomp['ActualStart'], '2026-11-24T13:20:00Z');
    expect(patchAcomp['PlannedFinish'], '2026-11-24T14:10:00Z');
    expect(patchAcomp['ActualFinish'], '2026-11-24T14:10:00Z');

    // Garante batida em tempo real no IFS e sincronização final completa no modal
    final cardSrc = _lerFontesOsMovelCard();
    expect(cardSrc.contains('executarPontoCampo'), isTrue);
    expect(cardSrc.contains('sincronizarHorariosEConcluirNoIFS'), isTrue);

    final svcSrc = _lerFontesOsMovelService();
    expect(svcSrc.contains('JtExecutionInstance_CustomTravel'), isTrue);
    expect(svcSrc.contains('JtExecutionInstance_CustomStartWork'), isTrue);
    expect(svcSrc.contains('JtExecutionInstance_CustomCompleteWork'), isTrue);
  });

  test('v2.5 CA01: Serviço proíbe Finish definitivo e suporta Diretriz/Cancelamento', () {
    final svcSrc = _lerFontesOsMovelService();
    expect(svcSrc.contains('ActiveSeparate_Finish'), isFalse);
    expect(svcSrc.contains('JtTask_Finish'), isFalse);
    expect(svcSrc.contains('AddJournalEntry'), isFalse);
    expect(svcSrc.contains('JtTaskWorkDone'), isTrue);
    expect(svcSrc.contains('ActiveSeparate_WorkDone'), isTrue);
    expect(svcSrc.contains('HistoricalSeparateSet'), isTrue);
    expect(svcSrc.contains('atualizarDiretrizOsNoIFS'), isTrue);
    expect(svcSrc.contains('cancelarOsCriadaNoAppNoIFS'), isTrue);
  });

  test('v2.6: Preservação/extração de campos preenchidos em Serv. Concl. e filtro histórico', () {
    final textoSalvo = montarTextoFalhaCampo(
      tecnicoNome: 'FERNANDOA.ESTAGIO',
      pontos: {'saida': '14:00', 'chegada': '14:15', 'inicioBo': '14:20', 'fim': '15:00'},
      is0800: true,
      isAcomp: false,
      dados0800: {
        'data': '2026-11-24',
        'horaChamada': '13:50',
        'cliente': 'Padaria Central',
        'autor': 'Ana',
        'telAutor': '67999991111',
        'ocorrencia': 'Cheiro de Gás',
      },
      dadosAcomp: {},
      relatoCampo: 'Conexão apertada e sem vazamento.',
      semRelato: false,
    );

    final rec = extrairRascunhoDeFalhaOriginal(textoSalvo);
    expect(rec, isNotNull);
    expect(rec!['tecnicoNome'], 'FERNANDOA.ESTAGIO');
    expect(rec['is0800'], isTrue);
    expect((rec['pontos'] as Map)['saida'], '14:00');
    expect((rec['pontos'] as Map)['chegada'], '14:15');
    expect((rec['pontos'] as Map)['inicioBo'], '14:20');
    expect((rec['pontos'] as Map)['fim'], '15:00');
    expect((rec['dados0800'] as Map)['horaChamada'], '13:50');
    expect((rec['dados0800'] as Map)['cliente'], 'Padaria Central');
    expect((rec['dados0800'] as Map)['ocorrencia'], 'Cheiro de Gás');
    expect(rec['relatoCampo'], 'Conexão apertada e sem vazamento.');

    // OS histórica (woObjstate vazio + objstate COMPLETED) vai para Serv. Concl.
    final itens = [
      OrdemMovelItem(chave: '38221', woNo: 38221, taskSeq: 214242, executionInstanceSeq: 1, objstate: 'COMPLETED', woObjstate: '', enviadaParaCelular: true, titulo: 'Hist', falhaOriginal: '', mchCode: '', mchDesc: '', site: 'CGR', orgCode: 'OCGR'),
    ];
    expect(filtrarAtribuicoesPorAba(itens, 'celular'), isEmpty);
    expect(filtrarAtribuicoesPorAba(itens, 'concluidas').map((e) => e.woNo).toList(), [38221]);

    // Garante que onFinalizada em os_movel_screen.dart NÃO apaga _rascunhos
    final scrSrc = File('lib/features/os_movel/presentation/os_movel_screen.dart').readAsStringSync();
    expect(scrSrc.contains('_rascunhos.remove(filtrados[i].chave);\n                  await _salvarRascunhosAgora();\n                  if (mounted) setState(() => _aberta = \'\');'), isFalse);

    final manifestSrc = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifestSrc.contains('MSGÁS SERVIÇO DE CAMPO'), isTrue);
  });

  test('v2.6 CA06: Cancelamento de OS móvel usa motivo MOB e CancelWorkAssignmentWithoutSignOffReq antes da tarefa/OS', () {
    final svcSrc = _lerFontesOsMovelService();
    expect(svcSrc.contains("const motivoMob = 'MOB'"), isTrue);
    expect(svcSrc.contains('CancelAssignmentVirtual_CancelAssignment'), isTrue);
    expect(svcSrc.contains('CancelWorkAssignmentWithoutSignOffReq'), isTrue);
  });

  test('v2.5 CA02: montarEntradasLancamentoPontos gera 4 pontos em ordem com virada de meia-noite', () {
    final entradas = montarEntradasLancamentoPontos(
      woNo: 38240,
      taskSeq: 214300,
      executionSeq: 1,
      dataYmd: '2026-11-24',
      horaChamada: '23:30',
      pontos: {
        'saida': '23:40',
        'chegada': '23:55',
        'inicioBo': '00:05',
        'fim': '00:30',
      },
    );
    expect(entradas.length, 4);
    expect(entradas[0].rotulo, '1. Saída da MSGÁS');
    expect(entradas[0].dateTimeStampIso, '2026-11-24T23:40:00Z');
    expect(entradas[1].rotulo, '2. Chegada no Local');
    expect(entradas[1].dateTimeStampIso, '2026-11-24T23:55:00Z');
    expect(entradas[2].rotulo, '3. Início do Diagnóstico');
    expect(entradas[2].dateTimeStampIso, '2026-11-25T00:05:00Z');
    expect(entradas[3].rotulo, '4. Finalização / Saída do Local');
    expect(entradas[3].dateTimeStampIso, '2026-11-25T00:30:00Z');

    final parciais = montarEntradasLancamentoPontos(
      woNo: 38240,
      taskSeq: 214300,
      executionSeq: 1,
      dataYmd: '2026-11-24',
      pontos: {'saida': '08:00', 'chegada': '08:15', 'inicioBo': '08:20', 'fim': '08:50'},
      pontosNaoTem: {'saida': true},
    );
    expect(parciais.length, 3);
    expect(parciais.first.ordem, 2);
  });

  test('v2.5 CA03: validarDiretrizOs bloqueia palavra teste e aceita diretrizes reais', () {
    expect(validarDiretrizOs('', modo0800: true), isNotNull);
    expect(validarDiretrizOs('teste', modo0800: true), isNotNull);
    expect(validarDiretrizOs('0800 - Teste', modo0800: true), isNotNull);
    expect(validarDiretrizOs('teste teste app', modo0800: false), isNotNull);
    expect(validarDiretrizOs('Testes de válvula', modo0800: false), isNotNull);
    expect(validarDiretrizOs('0800 - Testando', modo0800: true), isNotNull);
    expect(validarDiretrizOs('Cheiro de gás - Rua 14 de Julho', modo0800: true), isNull);
    expect(validarDiretrizOs('Inspeção ERP Centro', modo0800: false), isNull);
  });

  test('v2.5 CA04: Diagnóstico e remoção de Local/Regional na validação 0800', () {
    final valSemLocal = validarFinalizacaoOsCampo(
      tecnicoNome: 'FERNANDOA.ESTAGIO',
      pontos: {'saida': '08:00', 'chegada': '08:15', 'inicioBo': '08:20', 'fim': '08:50'},
      is0800: true,
      isAcomp: false,
      dados0800: {
        'data': '2026-11-24',
        'horaChamada': '07:50',
        'cliente': 'Padaria Central',
        'autor': 'Marcos',
        'telAutor': '67999998888',
        'ocorrencia': 'Cheiro de Gás',
      },
      dadosAcomp: {},
      relatoCampo: 'Vazamento eliminado em conexão.',
      semRelato: false,
    );
    expect(valSemLocal.valido, isTrue);
    expect(proximoPontoSequencial({'saida': '08:00', 'chegada': '08:15'}, 'ACCEPTED')?.rotulo, contains('Diagnóstico'));
  });

  test('v2.5 CA05 & CA06: Topo limpo em app_shell.dart e governança de OS criada no app em OsMovelCard', () {
    final mainSrc = File('lib/app/app_shell.dart').readAsStringSync();
    expect(mainSrc.contains('_pilulaModuloRapido'), isFalse);
    expect(mainSrc.contains('PopupMenuButton<String>'), isTrue);

    final cardSrc = _lerFontesOsMovelCard();
    expect(cardSrc.contains('Local / Regional'), isFalse);
    expect(cardSrc.contains('B.O.'), isFalse);
    expect(cardSrc.contains('Editar Diretriz'), isTrue);
    expect(cardSrc.contains('Cancelar OS'), isTrue);
    expect(cardSrc.contains('criadaNoApp'), isTrue);
  });

  test('v2.7 CA01 & CA02: Descrição mantém todos os 4 horários e só inclui observação se houver ajuste manual', () {
    final semEdicao = montarTextoFalhaCampo(
      tecnicoNome: 'FERNANDOA.ESTAGIO',
      pontos: {'saida': '08:00', 'chegada': '08:15', 'inicioBo': '08:20', 'fim': '08:55'},
      pontosBatidos: {'saida': '08:00', 'chegada': '08:15', 'inicioBo': '08:20', 'fim': '08:55'},
      is0800: true,
      isAcomp: false,
      dados0800: {
        'data': '2026-11-25',
        'horaChamada': '07:50',
        'cliente': 'Cliente Teste Real',
        'autor': 'Joao',
        'telAutor': '67999990000',
        'ocorrencia': 'Cheiro de Gás',
      },
      dadosAcomp: {},
      relatoCampo: 'Vazamento verificado.',
      semRelato: false,
    );
    expect(semEdicao.contains('Saída da MSGÁS: 08:00'), isTrue);
    expect(semEdicao.contains('Chegada no Local: 08:15'), isTrue);
    expect(semEdicao.contains('Início do Diagnóstico: 08:20'), isTrue);
    expect(semEdicao.contains('Finalização / Saída do Local: 08:55'), isTrue);
    expect(semEdicao.contains('OBSERVAÇÃO DE HORÁRIOS'), isFalse);

    final comEdicao = montarTextoFalhaCampo(
      tecnicoNome: 'FERNANDOA.ESTAGIO',
      pontos: {'saida': '08:00', 'chegada': '08:10', 'inicioBo': '08:20', 'fim': '08:55'},
      pontosBatidos: {'saida': '08:00', 'chegada': '08:15', 'inicioBo': '08:20', 'fim': '08:55'},
      pontosEditadosManual: {'chegada': true},
      is0800: true,
      isAcomp: false,
      dados0800: {
        'data': '2026-11-25',
        'horaChamada': '07:50',
        'cliente': 'Cliente Teste Real',
        'autor': 'Joao',
        'telAutor': '67999990000',
        'ocorrencia': 'Cheiro de Gás',
      },
      dadosAcomp: {},
      relatoCampo: 'Vazamento verificado.',
      semRelato: false,
    );
    expect(comEdicao.contains('Saída da MSGÁS: 08:00'), isTrue);
    expect(comEdicao.contains('Chegada no Local: 08:10'), isTrue);
    expect(comEdicao.contains('Início do Diagnóstico: 08:20'), isTrue);
    expect(comEdicao.contains('Finalização / Saída do Local: 08:55'), isTrue);
    expect(comEdicao.contains('OBSERVAÇÃO DE HORÁRIOS'), isTrue);
    expect(comEdicao.contains('Considerar os horários informados nesta descrição (inclusive chegada) e não os da aba Lançamento'), isTrue);

    final paraTeams = removerObservacaoHorariosParaTeams(comEdicao);
    expect(paraTeams.contains('OBSERVAÇÃO DE HORÁRIOS'), isFalse);
    expect(paraTeams.contains('aba Lançamento'), isFalse);
    expect(paraTeams.contains('\r\n'), isTrue);
    expect(paraTeams.contains('Saída da MSGÁS: 08:00'), isTrue);
    expect(paraTeams.contains('Chegada no Local: 08:10'), isTrue);
    expect(paraTeams.contains('DESCRIÇÃO / RELATO DO ATENDIMENTO'), isTrue);
    expect(paraTeams.contains('Vazamento verificado.'), isTrue);
    expect(paraTeams.contains('Ocorrência: Cheiro de Gás'), isTrue);
    expect(removerObservacaoHorariosParaTeams(semEdicao), semEdicao);

    final movelCardSrc = _lerFontesOsMovelCard();
    final offlineCardSrc = File('lib/features/os_movel/presentation/os_offline_card.dart').readAsStringSync();
    expect(movelCardSrc, contains('removerObservacaoHorariosParaTeams'));
    expect(offlineCardSrc, contains('removerObservacaoHorariosParaTeams'));
  });

  test('v2.7 CA03 & CA04: CancelAssignment com MOB em TransferredTasks e correções Placas (hora local + CreateAndConnectMedia)', () {
    final svcSrc = _lerFontesOsMovelService();
    expect(svcSrc.contains('TransferredTasksWorkAssignmentsHandling.svc/CancelAssignment'), isTrue);
    expect(svcSrc.contains("'CancelletionCmnt'"), isTrue);

    final ifsSrc = File('lib/core/network/ifs_client.dart').readAsStringSync() +
        File('lib/features/placas/data/placas_service.dart').readAsStringSync() +
        File('lib/features/placas/data/placas_os_part.dart').readAsStringSync() +
        File('lib/features/placas/data/placas_lixeira_midia_part.dart').readAsStringSync();
    expect(ifsSrc.contains('MaintEngApp.svc'), isTrue);
    expect(ifsSrc.contains('CreateAndConnectMedia'), isTrue);
    expect(ifsSrc.contains("'RegDate': '\${DateTime.now().toIso8601String().split('.').first}Z'"), isTrue);
  });

  test('v2.9.1 CA08: Payloads MSG_TEC_AURENA (MaintEngApp/TechPortal/WorkTask) e erros em cascata sem mascarar falhas', () {
    final meaOs = montarPayloadNovaOsMaintEngApp(
      site: 'CGR',
      orgCode: 'OCGR',
      diretriz: 'Cheiro de gás na Rua 14',
      reportedBy: 'FERNANDO',
      agoraIso: '2026-11-26T13:00:00Z',
    );
    expect(meaOs.containsKey('Company'), isFalse);
    expect(meaOs.containsKey('ConnectionType'), isFalse);
    expect(meaOs['FaultRepFlag'], 1);
    expect(meaOs['ErrDescr'], '0800 - Cheiro de gás na Rua 14');
    expect(meaOs['OriginatingSystem'], 'MWO');
    expect(meaOs['AuthorizeCode'], 'ANDREL');

    final tpOs = montarPayloadNovaOsTechPortal(
      site: 'CGR',
      orgCode: 'OCGR',
      diretriz: 'Cheiro de gás na Rua 14',
      resourceId: 'FERNANDO',
      resourceSeq: 300,
      resourceGroupSeq: 212,
      resourceParentId: 'TEC',
    );
    expect(tpOs['NewWorkOption'], 'CreateWork');
    expect(tpOs['NewState'], 'NEW');
    expect(tpOs['AssignToMe'], isTrue);
    expect(tpOs['Site'], 'CGR');
    expect(tpOs['MaintOrg'], 'OCGR');
    expect(tpOs['WorkType'], '0800');
    expect(tpOs['Description'], '0800 - Cheiro de gás na Rua 14');

    final wtTask = montarPayloadNovaTarefaWorkTask(
      woNo: 38260,
      orderNo: 10,
      description: 'Atender 0800',
      site: 'CGR',
      orgCode: 'OCGR',
      reportedBy: 'FERNANDO',
      mchCode: 'CGR2-ERS1',
    );
    expect(wtTask['ActualConnectionType'], 'Equipment');
    expect(wtTask['ReportedConnectionType'], 'Equipment');
    expect(wtTask['AllowMultipleVisitsDb'], isFalse);
    expect(wtTask['Handover'], isFalse);
    expect(wtTask['ExcludeFromScheduling'], isFalse);
    expect(wtTask['ActualObjectId'], 'CGR2-ERS1');
    expect(wtTask['ActualObjectSite'], 'CGR');

    final meaTask = montarPayloadNovaTarefaMaintEngApp(
      woNo: 38260,
      orderNo: 10,
      description: 'Atender 0800',
      site: 'CGR',
      orgCode: 'OCGR',
      reportedBy: 'FERNANDO',
      mchCode: 'CGR2-ERS1',
    );
    expect(meaTask['GenerateNoteMobile'], isFalse);
    expect(meaTask['ObjectId'], 'CGR2-ERS1');
    expect(meaTask['ObjectSite'], 'CGR');
    expect(meaTask.containsKey('ActualObjectId'), isFalse);
    expect(meaTask.containsKey('ActualObjectSite'), isFalse);

    expect(limparPrefixoException('Exception: Exception: Insufficient privileges.'), 'Insufficient privileges.');
    final casc = formatarErroCascataIfs([
      'MaintEngApp.svc/ActiveSeparateSet: Exception: Invalid property Company',
      'PrepareWorkOrderHandling.svc/ActiveSeparateSet: Exception: Exception: Insufficient privileges.',
    ]);
    expect(casc.contains('MaintEngApp.svc/ActiveSeparateSet'), isTrue);
    expect(casc.contains('PrepareWorkOrderHandling.svc/ActiveSeparateSet'), isTrue);
    expect(casc.contains('Exception:'), isFalse);

    final svcSrc = _lerFontesOsMovelService();
    expect(svcSrc.contains('montarPayloadNovaOsMaintEngApp'), isTrue);
    expect(svcSrc.contains('TechPortalTaskExecution.svc/NewWorkSet'), isTrue);
    expect(svcSrc.contains('NewWorkVirtual_CreateNewWork'), isTrue);
    expect(svcSrc.contains('montarPayloadNovaTarefaWorkTask'), isTrue);
    expect(svcSrc.contains('montarPayloadNovaTarefaMaintEngApp'), isTrue);
    expect(svcSrc.contains('ActiveSeparate_Work'), isTrue);
    expect(svcSrc.contains('ActiveSeparate_Finish'), isFalse);
    expect(svcSrc.contains('JtTask_Finish'), isFalse);
  });

  test('v2.9.2 CA09: Tipos de Serviço e Organizações usam apenas códigos reais do IFS10 (sem CORR/TESTE)', () {
    final ids = kTiposServicoIfsPadrao.map((e) => e.id).toSet();
    expect(ids.contains('CORR'), isFalse);
    expect(ids.contains('TESTE'), isFalse);
    expect(ids.containsAll(['0800', 'ACOMP', 'CONP', 'COPR', 'INSP', 'PREV']), isTrue);
    expect(kOrgsManutIfsPadrao.any((o) => o.site == 'CGR' && o.orgCode == 'OCGR'), isTrue);
    expect(kOrgsManutIfsPadrao.any((o) => o.site == 'TLG' && o.orgCode == 'TLG-OP'), isTrue);

    final formSrc = File('lib/features/os_movel/presentation/abrir_os_form.dart').readAsStringSync();
    expect(formSrc.contains("'CORR'"), isFalse);
    expect(formSrc.contains("'CONP'"), isTrue);
    expect(formSrc.contains('listarTiposServicoOficiaisIfs'), isTrue);
    expect(formSrc.contains('listarOrgsManutencaoIfs'), isTrue);
  });

  test('v2.9.3 CA10: TechPortal exige ResourceGroupSeq com ResourceId e previne RESOURCEGRPNULL', () {
    final comGrupo = montarPayloadNovaOsTechPortal(
      site: 'CGR',
      orgCode: 'OCGR',
      diretriz: 'Vazamento de Gás',
      assignToMe: true,
      resourceId: 'ADEMIR',
      resourceSeq: 241,
      resourceGroupSeq: 212,
      resourceParentId: 'TEC',
    );
    expect(comGrupo['AssignToMe'], isTrue);
    expect(comGrupo['ResourceId'], 'ADEMIR');
    expect(comGrupo['ResourceGroupSeq'], 212);
    expect(comGrupo['UserResourceGroup'], 212);
    expect(comGrupo['ResourceParentId'], 'TEC');

    final semGrupo = montarPayloadNovaOsTechPortal(
      site: 'CGR',
      orgCode: 'OCGR',
      diretriz: 'Vazamento de Gás',
      assignToMe: true,
      resourceId: 'ADEMIR',
      resourceSeq: 241,
      resourceGroupSeq: 0,
    );
    expect(semGrupo['AssignToMe'], isFalse);
    expect(semGrupo.containsKey('ResourceId'), isFalse);

    final semAtribuir = montarPayloadNovaOsTechPortal(
      site: 'CGR',
      orgCode: 'OCGR',
      diretriz: 'Vazamento de Gás',
      assignToMe: false,
      resourceId: 'ADEMIR',
      resourceSeq: 241,
      resourceGroupSeq: 212,
      resourceParentId: 'TEC',
    );
    expect(semAtribuir['AssignToMe'], isFalse);
    expect(semAtribuir.containsKey('ResourceId'), isFalse);

    final svcSrc = _lerFontesOsMovelService();
    final domSrc = File('lib/features/os_movel/domain/formatar_falha_campo.dart').readAsStringSync();
    expect(svcSrc.contains('_resolverGrupoRecurso'), isTrue);
    expect(svcSrc.contains('ResourceConnectionSet'), isTrue);
    expect(svcSrc.contains('ResourceGroupSeq'), isTrue);
    expect(svcSrc.contains('resourceParentId'), isTrue);
    expect(domSrc.contains("'ResourceParentId'"), isTrue);
    expect(svcSrc.contains('ActiveSeparate_Finish'), isFalse);
    expect(svcSrc.contains('JtTask_Finish'), isFalse);
  });

  test('v2.9.4 CA11: TechPortal envia START_TIME (AllocatedStart/Finish/EarliestStart/Duration) e suporta RequestWork fallback', () {
    final createWork = montarPayloadNovaOsTechPortal(
      site: 'CGR',
      orgCode: 'OCGR',
      diretriz: 'Cheiro de gás - Rua A',
      assignToMe: true,
      resourceId: 'ADEMIR',
      resourceSeq: 241,
      resourceGroupSeq: 212,
      resourceParentId: 'TEC',
      newWorkOption: 'CreateWork',
      allocatedStartIso: '2026-11-26T14:00:00Z',
      allocatedFinishIso: '2026-11-26T15:00:00Z',
      durationHours: 1,
    );
    expect(createWork['NewWorkOption'], 'CreateWork');
    expect(createWork['EarliestStart'], '2026-11-26T14:00:00Z');
    expect(createWork['AllocatedStart'], '2026-11-26T14:00:00Z');
    expect(createWork['AllocatedFinish'], '2026-11-26T15:00:00Z');
    expect(createWork['Duration'], 1);
    expect(createWork['AssignToMe'], isTrue);
    expect(createWork['ResourceId'], 'ADEMIR');
    expect(createWork['ResourceGroupSeq'], 212);

    final reqWork = montarPayloadNovaOsTechPortal(
      site: 'CGR',
      orgCode: 'OCGR',
      diretriz: 'Cheiro de gás - Rua A',
      assignToMe: true,
      resourceId: 'ADEMIR',
      resourceSeq: 241,
      resourceGroupSeq: 212,
      resourceParentId: 'TEC',
      newWorkOption: 'RequestWork',
      allocatedStartIso: '2026-11-26T14:00:00Z',
      allocatedFinishIso: '2026-11-26T15:00:00Z',
      durationHours: 1,
    );
    expect(reqWork['NewWorkOption'], 'RequestWork');
    expect(reqWork['AssignToMe'], isFalse);
    expect(reqWork.containsKey('ResourceId'), isFalse);
    expect(reqWork.containsKey('ResourceGroupSeq'), isFalse);
    expect(reqWork.containsKey('UserResourceGroup'), isFalse);
    expect(reqWork.containsKey('ResourceParentId'), isFalse);

    final svcSrc = _lerFontesOsMovelService();
    expect(svcSrc.contains('allocatedStartIso'), isTrue);
    expect(svcSrc.contains('allocatedFinishIso'), isTrue);
    expect(svcSrc.contains("'RequestWork'"), isTrue);
    expect(svcSrc.contains('ActiveSeparate_Finish'), isFalse);
    expect(svcSrc.contains('JtTask_Finish'), isFalse);
  });

  test('v2.9.5 CA12: ReportInWorkOrderHandling no cabeçalho da OS (GET sem select) e governança criadaNoApp preservada', () {
    final svcSrc = _lerFontesOsMovelService();
    expect(svcSrc.contains('ReportInWorkOrderHandling.svc/ActiveSeparateSet'), isTrue);
    expect(svcSrc.contains('IfsApp.ReportInWorkOrderHandling'), isTrue);
    expect(svcSrc.contains('_patchActiveSeparateNoIfs'), isTrue);
    expect(svcSrc.contains('ActiveSeparate_Cancel'), isTrue);
    expect(svcSrc.contains('TechPortalTaskExecution.svc/CancelAssignment'), isTrue);
    // Crítico: nunca enviar $select na rota ReportInWorkOrderHandling/ActiveSeparateSet(WoNo=...)
    expect(
      RegExp(r'ReportInWorkOrderHandling\.svc/ActiveSeparateSet[^\n]*\?\\?\$select').hasMatch(svcSrc),
      isFalse,
    );
    expect(svcSrc.contains('ActiveSeparate_Finish'), isFalse);
    expect(svcSrc.contains('JtTask_Finish'), isFalse);

    final cardSrc = _lerFontesOsMovelCard();
    expect(cardSrc.contains('if (!criadaNoApp)'), isTrue);
    expect(cardSrc.contains('if (criadaNoApp && osAtiva)'), isTrue);
    expect(cardSrc.contains('limparPrefixoException'), isTrue);
  });

  test('v2.9.6 CA13: Conclusão de atribuição usa TechPortal/WorkTask sem WorkAssignmentsHandling (403) e preserva pré-conclusão', () {
    final svcSrc = _lerFontesOsMovelService();
    expect(svcSrc.contains('_concluirExecucaoNoIfs'), isTrue);
    expect(svcSrc.contains('MyAssignmentEntity_CompleteAssignment'), isTrue);
    expect(svcSrc.contains('MyAssignmentEntity_Complete'), isTrue);
    expect(svcSrc.contains('CompleteAssignmentWithoutSignOffReq'), isTrue);
    expect(svcSrc.contains('WorkTaskEntity_EndWork'), isTrue);
    expect(svcSrc.contains('patchPreConclusao'), isTrue);

    String trechoMetodo(String assinaturaInicio, String assinaturaFim) {
      final i = svcSrc.indexOf(assinaturaInicio);
      expect(i, greaterThan(-1), reason: 'Assinatura não encontrada: $assinaturaInicio');
      final j = svcSrc.indexOf(assinaturaFim, i + assinaturaInicio.length);
      expect(j, greaterThan(i), reason: 'Fim do trecho não encontrado após: $assinaturaInicio');
      return svcSrc.substring(i, j);
    }

    final corpoInvocar = trechoMetodo(
      'Future<void> _invocarAcaoExecucaoComCorpo(',
      'Future<void> _concluirExecucaoNoIfs(',
    );
    expect(corpoInvocar.contains('formatarErroCascataIfs'), isTrue);
    expect(corpoInvocar.contains('WorkAssignmentsHandling.svc'), isFalse);

    final corpoLerExec = trechoMetodo(
      'Future<String> lerEstadoAtualExecucao(',
      'Future<String> lerEstadoAtualTarefa(',
    );
    expect(corpoLerExec.contains('WorkAssignmentsHandling.svc'), isFalse);

    final corpoPonto = trechoMetodo(
      'Future<String> executarPontoCampo(',
      'Future<void> gravarDescricaoFalhaNaOS(',
    );
    expect(corpoPonto.contains('WorkAssignmentsHandling.svc'), isFalse);

    final corpoSinc = trechoMetodo(
      'Future<void> garantirTarefaWorkDone(',
      'Future<String> executarPontoCampo(',
    );
    expect(corpoSinc.contains('WorkAssignmentsHandling.svc'), isFalse);

    expect(
      RegExp(r'ReportInWorkOrderHandling\.svc/ActiveSeparateSet[^\n]*\?\\?\$select').hasMatch(svcSrc),
      isFalse,
    );
    expect(svcSrc.contains('ActiveSeparate_Finish'), isFalse);
    expect(svcSrc.contains('JtTask_Finish'), isFalse);
    expect(svcSrc.contains('AddJournalEntry'), isFalse);
  });

  test('v2.10.0 CA01-CA07: Acomp. Emergencial (sem TAG), fotos exclusivas na OS e envio para Teams', () {
    // CA03: Diretriz e validação no modo Acomp. Emergencial
    expect(
      formatarDiretrizNovaOs('Rua Bahia', modo0800: false, modoAcompEmergencial: true),
      'Acomp. Emergencial - Rua Bahia',
    );
    expect(
      formatarDiretrizNovaOs('Acomp. Emergencial - Obra X', modo0800: false, modoAcompEmergencial: true),
      'Acomp. Emergencial - Obra X',
    );
    expect(
      formatarDiretrizNovaOs('A' * 80, modo0800: false, modoAcompEmergencial: true).length,
      60,
    );
    expect(
      validarDiretrizOs('teste', modo0800: false, modoAcompEmergencial: true),
      isNotNull,
    );
    expect(
      validarDiretrizOs('Reparo de rede de água - Centro', modo0800: false, modoAcompEmergencial: true),
      isNull,
    );

    // CA04: Detecção inicial evita falso positivo de "Emergencial" como 0800 em Acompanhamento
    final dAcomp = detectarTipoAtendimentoInicial('Acomp. Emergencial - Rua Bahia', '');
    expect(dAcomp.isAcomp, isTrue);
    expect(dAcomp.is0800, isFalse);

    final d0800 = detectarTipoAtendimentoInicial('0800 - Cheiro de gás', '');
    expect(d0800.is0800, isTrue);
    expect(d0800.isAcomp, isFalse);

    final dMisto = detectarTipoAtendimentoInicial('0800 - Solic. Acompanhamento', '');
    expect(dMisto.is0800, isTrue);
    expect(dMisto.isAcomp, isTrue);

    // CA01: Foto anexada exclusivamente na WorkOrder (sem JtTask) via endpoints MSG_TEC_AURENA
    final svcSrc = _lerFontesOsMovelService();
    final iFoto = svcSrc.indexOf('Future<FotoMovelAnexada> _uploadFotoBinariaValidada(');
    final jFoto = svcSrc.indexOf('/// Anexa foto diretamente na Tarefa', iFoto);
    expect(iFoto, greaterThan(-1));
    expect(jFoto, greaterThan(iFoto));
    final corpoFoto = svcSrc.substring(iFoto, jFoto);
    expect(corpoFoto.contains('TechPortalTaskExecution.svc/CreateAndConnectMedia'), isTrue);
    expect(corpoFoto.contains('AssistantCreateAndConnectMedia'), isTrue);
    expect(corpoFoto.contains("'WorkOrder'"), isTrue);
    expect(corpoFoto.contains('WO_NO='), isTrue);
    expect(corpoFoto.contains('salvarFotoLocalOs'), isTrue);
    expect(corpoFoto.contains('JtTask'), isFalse);
    expect(corpoFoto.contains('TASK_SEQ='), isFalse);
    expect(corpoFoto.contains('MaintEngApp.svc/MediaItemSet'), isFalse);
    expect(corpoFoto.contains('MediaPanel.svc/MediaItemSet'), isFalse);

    expect(
      RegExp(r'ReportInWorkOrderHandling\.svc/ActiveSeparateSet[^\n]*\?\\?\$select').hasMatch(svcSrc),
      isFalse,
    );
    expect(svcSrc.contains('ActiveSeparate_Finish'), isFalse);
    expect(svcSrc.contains('JtTask_Finish'), isFalse);
    expect(svcSrc.contains('AddJournalEntry'), isFalse);

    // CA02 & CA03: Formulário Abrir OS sem campo TAG e com modo superior Acomp. Emergencial
    final formSrc = File('lib/features/os_movel/presentation/abrir_os_form.dart').readAsStringSync();
    expect(formSrc.contains('ID do Objeto / TAG'), isFalse);
    expect(formSrc.contains('ModoAberturaOs.acompEmergencial'), isTrue);
    expect(formSrc.contains("'ACOMP'"), isTrue);
    expect(formSrc.contains("'CONP'"), isTrue);

    // CA05 & CA06: Envio ao Microsoft Teams pós-conclusão e na aba Serv. Concl. + governança
    final cardSrc = _lerFontesOsMovelCard();
    expect(cardSrc.contains('compartilharParaTeams'), isTrue);
    expect(cardSrc.contains('Enviar para o Teams'), isTrue);
    expect(cardSrc.contains('Enviar Teams'), isTrue);
    expect(cardSrc.contains('if (!criadaNoApp)'), isTrue);
    expect(cardSrc.contains('if (criadaNoApp && osAtiva)'), isTrue);

    final ktSrc = File('android/app/src/main/kotlin/br/com/msgas/app_ifs_flutter/MainActivity.kt').readAsStringSync();
    expect(ktSrc.contains('salvarFotoLocalOs'), isTrue);
    expect(ktSrc.contains('compartilharParaTeams'), isTrue);
    expect(ktSrc.contains('com.microsoft.teams'), isTrue);

    final manSrc = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manSrc.contains('com.microsoft.teams'), isTrue);
  });

  test('v2.10.1 CA08: upload binário real de foto (X-IFS-Content-Disposition com padding =, Uint8List e verificação pós-upload)', () {
    // Base64URL mantendo padding '=' e alfabeto '-' / '_' (idêntico ao l.urlEncode do Aurena)
    expect(codificarHeaderDispositionIfs('foto.jpg'), 'filename=Zm90by5qcGc=');
    expect(codificarHeaderDispositionIfs('a.jpg'), 'filename=YS5qcGc=');
    final dispEspecial = codificarHeaderDispositionIfs('???>??.jpg');
    expect(dispEspecial.startsWith('filename='), isTrue);
    expect(dispEspecial.contains('+'), isFalse);
    expect(dispEspecial.contains('/'), isFalse);

    // Geração de nome limpo evitando prefixos temporários longos do picker (scaled_*)
    final dtTeste = DateTime(2026, 11, 27, 8, 8, 40);
    final nomeTemp = gerarNomeFotoOsIfs(
      woNo: 38307,
      caminhoOriginal: '/data/user/0/cache/scaled_3aabdd27-7f23-49ca-ace9-cb67d07a43e55109295137191113698.jpg',
      agora: dtTeste,
    );
    expect(nomeTemp.nomeArquivo, 'OS_38307_20261127_080840.jpg');
    expect(nomeTemp.nomeExibicao, 'OS_38307_08h08m40');

    final nomePng = gerarNomeFotoOsIfs(
      woNo: 38307,
      caminhoOriginal: '/sdcard/DCIM/Camera/scaled_foto_poste.png',
      agora: dtTeste,
    );
    expect(nomePng.nomeArquivo, 'OS_38307_20261127_080840.png');

    final nomeCurto = gerarNomeFotoOsIfs(
      woNo: 38307,
      caminhoOriginal: '/sdcard/DCIM/Valvula_Rua_Bahia.bmp',
      agora: dtTeste,
    );
    expect(nomeCurto.nomeArquivo, 'Valvula_Rua_Bahia.bmp');
    expect(nomeCurto.nomeExibicao, 'Valvula_Rua_Bahia');

    final nomeExtInv = gerarNomeFotoOsIfs(
      woNo: 38307,
      caminhoOriginal: '/sdcard/DCIM/arquivo.heic',
      agora: dtTeste,
    );
    expect(nomeExtInv.nomeArquivo, 'arquivo.jpg');

    // Blindagem em os_fault_media_repository.dart / os_movel_service.dart (enviarFotoParaOsETarefa)
    final svcSrc = _lerFontesOsMovelService();
    final iFoto = svcSrc.indexOf('Future<FotoMovelAnexada> _uploadFotoBinariaValidada(');
    final jFoto = svcSrc.indexOf('/// Anexa foto diretamente na Tarefa', iFoto);
    expect(iFoto, greaterThan(-1));
    expect(jFoto, greaterThan(iFoto));
    final corpoFoto = svcSrc.substring(iFoto, jFoto);

    expect(corpoFoto.contains('X-IFS-Content-Disposition'), isTrue);
    expect(corpoFoto.contains('patchBinarioIfs'), isTrue);
    expect(corpoFoto.contains('codificarHeaderDispositionIfs'), isTrue);
    expect(corpoFoto.contains('gerarNomeFotoOsIfs'), isTrue);
    expect(corpoFoto.contains('_verificarMidiaGravadaNoIfs'), isTrue);

    expect(corpoFoto.contains('_ifs.dio.patch'), isFalse);
    expect(corpoFoto.contains(".replaceAll('=', '')"), isFalse);
    expect(corpoFoto.contains("'MediaObject': base64Url"), isFalse);
    expect(corpoFoto.contains('JtTask'), isFalse);
    expect(corpoFoto.contains('TASK_SEQ='), isFalse);
    expect(corpoFoto.contains('MaintEngApp.svc/MediaItemSet'), isFalse);
    expect(corpoFoto.contains('MediaPanel.svc/MediaItemSet'), isFalse);

    // Blindagem em ifs_client.dart + placas_service.dart
    final clientSrc = File('lib/core/network/ifs_client.dart').readAsStringSync();
    expect(clientSrc.contains('patchBinarioIfs'), isTrue);
    expect(clientSrc.contains('verificarBinarioIfs'), isTrue);
    expect(clientSrc.contains('application/octet-stream'), isTrue);
    expect(clientSrc.contains('Headers.contentLengthHeader'), isTrue);
    expect(clientSrc.contains('X-IFS-Content-Disposition'), isTrue);

    final placasSrc = File('lib/features/placas/data/placas_service.dart').readAsStringSync();
    final iAnexar = placasSrc.indexOf('Future<bool> anexarFotoIfs(');
    final jAnexar = placasSrc.indexOf('Future<bool> renovarLocalizacaoIfs(', iAnexar);
    expect(iAnexar, greaterThan(-1));
    expect(jAnexar, greaterThan(iAnexar));
    final corpoAnexar = placasSrc.substring(iAnexar, jAnexar);
    expect(corpoAnexar.contains(".replaceAll('=', '')"), isFalse);
  });

  test('CA01: ehOsDeRota detecta OS por RounddefId ou 2+ atribuições/tarefas com ActualObjectId', () {
    OrdemMovelItem base({
      String rounddefId = '',
      List<ExecucaoTarefaMovel> atribuicoes = const [],
      List<TarefaMovel>? tarefas,
    }) =>
        OrdemMovelItem(
          chave: 'WO_100',
          woNo: 100,
          taskSeq: 1,
          executionInstanceSeq: 1,
          objstate: 'ASSIGNED',
          woObjstate: 'RELEASED',
          enviadaParaCelular: true,
          titulo: 'Rota Teste',
          falhaOriginal: '',
          mchCode: '',
          mchDesc: '',
          site: 'CGR',
          orgCode: 'OCGR',
          rounddefId: rounddefId,
          atribuicoes: atribuicoes,
          tarefas: tarefas,
        );

    expect(ehOsDeRota(base()), isFalse);
    expect(ehOsDeRota(base(rounddefId: 'RDS_IMB1')), isTrue);
    expect(
      ehOsDeRota(base(atribuicoes: const [
        ExecucaoTarefaMovel(taskSeq: 10, executionInstanceSeq: 1, objstate: 'ASSIGNED', description: 'T1', actualObjectId: 'CGR2-ERS1'),
        ExecucaoTarefaMovel(taskSeq: 20, executionInstanceSeq: 1, objstate: 'ASSIGNED', description: 'T2', actualObjectId: 'CGR2-ERS2'),
      ])),
      isTrue,
    );
    expect(
      ehOsDeRota(base(tarefas: const [
        TarefaMovel(taskSeq: 10, orderNo: 0, description: 'T1', objstate: 'RELEASED', actualObjectId: 'CGR2-ERS1', actualObjectDescription: '', organizationId: 'OCGR', organizationSite: 'CGR', remark: ''),
        TarefaMovel(taskSeq: 20, orderNo: 0, description: 'T2', objstate: 'RELEASED', actualObjectId: 'CGR2-ERS2', actualObjectDescription: '', organizationId: 'OCGR', organizationSite: 'CGR', remark: ''),
      ])),
      isTrue,
    );
  });

  test('CA02 & CA04: ordenarAtribuicoesRotaLivre aplica ordem livre do técnico e mantém novas ao final mesmo com orderNo 0', () {
    const lista = [
      ExecucaoTarefaMovel(taskSeq: 30, executionInstanceSeq: 1, orderNo: 0, objstate: 'ASSIGNED', description: 'Est 3'),
      ExecucaoTarefaMovel(taskSeq: 10, executionInstanceSeq: 1, orderNo: 0, objstate: 'ASSIGNED', description: 'Est 1'),
      ExecucaoTarefaMovel(taskSeq: 20, executionInstanceSeq: 1, orderNo: 20, objstate: 'WORKSTARTED', description: 'Est 2'),
    ];
    final ordenada = ordenarAtribuicoesRotaLivre(lista, ['20', '30']);
    expect(ordenada.map((e) => e.taskSeq).toList(), [20, 30, 10]);
  });

  test('CA03 & CA09: permitirPreenchimentoEstacaoRota e calcularHorasEmAtendimento (>12h)', () {
    expect(permitirPreenchimentoEstacaoRota('ASSIGNED'), isFalse);
    expect(permitirPreenchimentoEstacaoRota('ONROUTE'), isFalse);
    expect(permitirPreenchimentoEstacaoRota('WAITINGATLOCATION'), isFalse);
    expect(permitirPreenchimentoEstacaoRota('ONHOLD'), isFalse);
    expect(permitirPreenchimentoEstacaoRota('INCOMPLETE'), isFalse);
    expect(permitirPreenchimentoEstacaoRota('WORKSTARTED'), isTrue);
    expect(permitirPreenchimentoEstacaoRota('COMPLETED'), isTrue);

    final agoraRef = DateTime(2026, 11, 27, 19, 30);
    expect(
      calcularHorasEmAtendimento('2026-11-27T06:00:00', 'WORKSTARTED', agora: agoraRef),
      closeTo(13.5, 0.01),
    );
    expect(calcularHorasEmAtendimento('2026-11-27T06:00:00', 'COMPLETED', agora: agoraRef), 0);
  });

  test('CA07: classificarFamiliaRota e filtrarParametrosPorFamiliaRota filtram RDS, ODO e SPC com override', () {
    expect(classificarFamiliaRota('RDS_IMB1', 'Rota Imbirussu'), 'rds');
    expect(classificarFamiliaRota('ODO_CGR', 'Rota Odorização'), 'odo');
    expect(classificarFamiliaRota('CATO_CGR', 'Proteção Catódica'), 'cato');

    const mistura = [
      ParametroRds(codigo: 'P_ENT', nome: 'Pressão Entrada', unidade: 'kgf/cm²', testPointPadrao: 'RDS_PRES_A'),
      ParametroRds(codigo: 'C_TBM', nome: 'Conc. TBM', unidade: 'mg/m³', testPointPadrao: 'COG'),
      ParametroRds(codigo: 'PTMAX', nome: 'Potencial Máx', unidade: 'mV', testPointPadrao: 'PONTO DE TESTE'),
    ];
    expect(filtrarParametrosPorFamiliaRota(mistura, 'rds').map((p) => p.codigo).toList(), ['P_ENT']);
    expect(filtrarParametrosPorFamiliaRota(mistura, 'odo').map((p) => p.codigo).toList(), ['C_TBM']);
    expect(filtrarParametrosPorFamiliaRota(mistura, 'cato').map((p) => p.codigo).toList(), ['PTMAX']);
    expect(
      filtrarParametrosPorFamiliaRota(mistura, 'rds', filtroTestPointOverride: 'TODOS').length,
      3,
    );
  });

  test('CA08: formatarNotaInspecaoPainel e montarPayloadModifyInspectionNote compatíveis com Extensao_IFS2', () {
    final nota = formatarNotaInspecaoPainel(
      ['Vazamento flange', 'Manômetro vencido', 'Vazamento flange', 'Pintura\ndescascada'],
      notaExistente: 'Sinalização\nfaltante',
    );
    expect(
      nota,
      'Sinalização\nfaltante\nVazamento flange\nManômetro vencido\nPintura descascada',
    );
    expect(nota.contains('[FALHA SINALIZADA]'), isFalse);
    expect(
      extrairLinhasFalhaNotaInspecao(nota),
      ['Sinalização', 'faltante', 'Vazamento flange', 'Manômetro vencido', 'Pintura descascada'],
    );
    final truncada = formatarNotaInspecaoPainel(['A' * 2500], maxChars: 2000);
    expect(truncada.length, 2000);

    final semStep = montarPayloadModifyInspectionNote(taskSeq: 3001, inspectionNote: 'Falha X');
    expect(semStep, {'GenerateNote': false, 'InspectionNote': 'Falha X', 'TaskSeq': 3001});
    expect(semStep.containsKey('TaskStepSeq'), isFalse);

    final stepZero = montarPayloadModifyInspectionNote(taskSeq: 3001, inspectionNote: 'Falha X', taskStepSeq: 0);
    expect(stepZero.containsKey('TaskStepSeq'), isFalse);

    final comStep = montarPayloadModifyInspectionNote(taskSeq: 3001, inspectionNote: 'Falha X', taskStepSeq: 10);
    expect(comStep['TaskStepSeq'], 10);
  });

  test('CA05 & Fluxo Completo: motivos oficiais, WorkflowConfigId=2, foto em JtTask e BlocoFalhaTarefaPainel', () {
    expect(kMotivosIncompletoOficiais.length, 11);
    expect(kMotivosIncompletoOficiais.map((m) => m.causeId).toSet(), containsAll(['REM', 'NFI', 'CNF', 'OUT']));

    final rotaCardSrc = _lerFontesOsRotaCard();
    final movelCardSrc = _lerFontesOsMovelCard();
    final blocoPainelSrc = File('lib/features/os_movel/presentation/bloco_falha_tarefa_painel.dart').readAsStringSync();
    final serviceSrc = _lerFontesOsMovelService();
    final cofreSrc = File('lib/core/storage/cofre_dispositivo_service.dart').readAsStringSync();

    expect(rotaCardSrc, contains('BlocoFalhaTarefaPainel'));
    expect(rotaCardSrc, contains('permitirPreenchimentoEstacaoRota'));
    expect(movelCardSrc, contains('BlocoFalhaTarefaPainel'));
    expect(blocoPainelSrc, contains('gravarNotaInspecaoNoIfs'));
    expect(blocoPainelSrc, contains('enviarFotoParaTarefaRota'));
    expect(serviceSrc, contains('enviarFotoParaTarefaRota'));
    expect(serviceSrc, contains("'TASK_SEQ="));
    expect(serviceSrc, anyOf(contains("'WorkflowConfigId': 2"), contains('WorkflowConfigId')));
    expect(cofreSrc, contains('ordemTarefasRota'));
    expect(cofreSrc, contains('obterOrdemTarefasRota'));
    expect(cofreSrc, contains('salvarOrdemTarefasRota'));
  });

  test('filtrarAtribuicoesPorAba move COMPLETED (woObjstate STARTED) e WORKDONE para concluidas, mantendo rota parcial 1/2 aberta', () {
    final osCompletedStarted = OrdemMovelItem(
      chave: '38401',
      woNo: 38401,
      taskSeq: 215001,
      executionInstanceSeq: 1,
      objstate: 'COMPLETED',
      woObjstate: 'STARTED',
      enviadaParaCelular: true,
      titulo: 'Atendimento 0800',
      falhaOriginal: '',
      mchCode: '',
      mchDesc: '',
      site: 'CGR',
      orgCode: 'OCGR',
    );
    final rotaParcial = OrdemMovelItem(
      chave: '38402',
      woNo: 38402,
      taskSeq: 215003,
      executionInstanceSeq: 1,
      objstate: 'ASSIGNED',
      woObjstate: 'STARTED',
      enviadaParaCelular: true,
      titulo: 'Rota parcial 1/2',
      falhaOriginal: '',
      mchCode: '',
      mchDesc: '',
      site: 'CGR',
      orgCode: 'OCGR',
      atribuicoes: const [
        ExecucaoTarefaMovel(taskSeq: 215002, executionInstanceSeq: 1, objstate: 'COMPLETED', description: 'Estação 1', actualObjectId: 'CGR2-ERS1'),
        ExecucaoTarefaMovel(taskSeq: 215003, executionInstanceSeq: 1, objstate: 'ASSIGNED', description: 'Estação 2', actualObjectId: 'CGR2-ERS2'),
      ],
    );
    final osWorkdone = OrdemMovelItem(
      chave: '38403',
      woNo: 38403,
      taskSeq: 215004,
      executionInstanceSeq: 1,
      objstate: 'WORKSTARTED',
      woObjstate: 'WORKDONE',
      enviadaParaCelular: true,
      titulo: 'OS WORKDONE no pai',
      falhaOriginal: '',
      mchCode: '',
      mchDesc: '',
      site: 'CGR',
      orgCode: 'OCGR',
    );

    final itens = [osCompletedStarted, rotaParcial, osWorkdone];
    expect(filtrarAtribuicoesPorAba(itens, 'celular').map((e) => e.woNo).toList(), [38402]);
    expect(filtrarAtribuicoesPorAba(itens, 'concluidas').map((e) => e.woNo).toList(), [38401, 38403]);
    expect(filtrarAtribuicoesPorAba(itens, 'todas').map((e) => e.woNo).toList(), [38402]);
  });
}
