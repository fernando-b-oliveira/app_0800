import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_ifs_flutter/core/network/ifs_error.dart';
import 'package:app_ifs_flutter/core/sync/sync_job.dart';
import 'package:app_ifs_flutter/features/lacres/data/lacres_ifs_service.dart';
import 'package:app_ifs_flutter/features/lacres/data/trocas_lacre_store.dart';
import 'package:app_ifs_flutter/features/lacres/domain/lacre_regras.dart';
import 'package:app_ifs_flutter/features/lacres/domain/troca_lacre.dart';
import 'package:app_ifs_flutter/features/lacres/presentation/lacre_gate.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_clock_repository.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_ifs_transport.dart';

import 'helpers/fake_ifs_gateway.dart';

/// IFS simulado da troca: estado muda só quando a chamada "grava de verdade" (modela releitura, R5).
class _IfsLacre {
  String nota = 'FALHA X';
  final notasLivres = <Map<String, dynamic>>[{'WoNo': 38472, 'PageNo': 1, 'Title': 'Outra', 'Note': 'nota do escritório'}];
  bool notas403 = false;
  // CA-71: estoque por local (quantidade) e posse pelo LatestTransaction do serial.
  final estoque = <String, int>{'GILMAR': 407, 'FERNANDO': 196, 'RAFAEL': 272};
  String latestTx = 'Recebido no local GILMAR';
  String serialObjstate = 'InInventory';
  bool move403 = false;
  bool moveFalso = false;
  Map? corpoMove;
  String? baixadoNaOs;
  String? instaladoEm;
  String statusAntigo = 'InOperation';
  String mchTypeObjeto = 'VAL-ENT';
  bool baixa403 = false;
  bool assistente403 = false; // perfil real do técnico: cria requisição/linha, mas Baixar Manualmente dá 403
  bool offlineAposNota = false;
  Map? corpoLinha;
  bool descarte403 = false;
  bool setOkFalso = false;
  bool offline = false;
  final chamadas = <String>[];

  FakeIfsGateway gw() => FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (m, ep, corpo) {
          final e = Uri.decodeComponent(ep);
          chamadas.add('$m $e');
          if (offline || (offlineAposNota && notasLivres.length > 1 && !e.contains('WorkOrderNotesHandling'))) {
            return {'ok': false, 'status': 0, 'erro': 'SocketException: Failed host lookup'};
          }
          if (assistente403 && e.contains('ManualIssueAssistantHandling')) return {'ok': false, 'status': 403, 'erro': 'SE_UNAUTHORIZED'};
          Map<String, dynamic> ok([Object? json]) => {'ok': true, 'status': json == null ? 204 : 200, 'json': json ?? <String, dynamic>{}};
          Map<String, dynamic> lista(List l) => ok({'value': l});
          if (e.contains('MaintEngApp.svc/JtTaskSet')) return ok({'InspectionNote': nota});
          if (e.contains('PartSerialHandling.svc/PartSerialCatalogSet')) return ok({'Objstate': serialObjstate, 'LatestTransaction': latestTx});
          if (e.contains('InventoryPartInStockHandling.svc/InventoryPartInStockSet')) {
            final loc = RegExp(r"LocationNo eq '([^']+)'").firstMatch(e)?.group(1) ?? '';
            final q = estoque[loc] ?? 0;
            return lista([if (q > 0) {'LocationNo': loc, 'LotBatchNo': '1', 'QtyOnhand': q, 'QtyReserved': 0}]);
          }
          if (e.contains('MoveInventoryPart.svc/')) {
            if (move403) return {'ok': false, 'status': 403, 'erro': 'SE_UNAUTHORIZED'};
            corpoMove = corpo as Map;
            final de = RegExp(r"LocationNo='([^']+)'").firstMatch(e)!.group(1)!;
            if (!moveFalso) {
              estoque[de] = (estoque[de] ?? 0) - 1;
              estoque['${corpoMove!['LocationNo']}'] = (estoque['${corpoMove!['LocationNo']}'] ?? 0) + 1;
            }
            return ok(corpo);
          }
          if (e.contains('WorkOrderNotesHandling.svc/ActiveSeparateSet(WoNo=38472)/WorkOrderNotesArray')) {
            if (notas403) return {'ok': false, 'status': 403, 'erro': 'SE_UNAUTHORIZED'};
            if (m == 'GET') return lista(List.of(notasLivres));
            notasLivres.add(Map<String, dynamic>.from(corpo as Map));
            return ok(corpo);
          }
          if (e.contains('Reference_PartSerialIssueForPlaceSerial')) {
            return lista([if (baixadoNaOs != null) {'OrderNo': baixadoNaOs, 'AlternateId': '0413759264059LCG-99990004'}]);
          }
          if (e.contains('Reference_PartSerialCatalog')) {
            return lista([
              {'Objstate': instaladoEm != null ? 'InFacility' : 'InInventory', 'SuperiorAlternateId': instaladoEm ?? ''}
            ]);
          }
          if (e.contains('MaintEngApp.svc/EquipmentObjectSet')) {
            if (e.contains("MchCode eq '0413759264059LCG-11111'")) {
              return lista([{'MchCode': '0413759264059LCG-11111', 'OperationalStatus': statusAntigo, 'SupMchCode': 'RQJ-002'}]);
            }
            if (e.contains("MchCode eq '0413759264059LCG-99990004'")) {
              return lista([if (instaladoEm != null) {'MchCode': '0413759264059LCG-99990004', 'SupMchCode': instaladoEm}]);
            }
            if (e.contains("SupMchCode eq 'RQJ-002'") && !e.contains(' or ')) {
              return lista([
                {'MchCode': '0413759264059LCG-11111', 'PartNo': '0413759264059LCG', 'SerialNo': '11111', 'OperationalStatus': 'InOperation'},
                {'MchCode': 'RQJ-002-MED', 'MchName': 'MEDIDOR', 'MchType': 'MED'},
              ]);
            }
            if (e.contains("MchCode eq 'RQJ-002'")) return lista([{'MchCode': 'RQJ-002', 'MchName': 'CAIXA RQJ', 'MchType': mchTypeObjeto}]);
            if (e.contains("MchCode eq 'EMRP-1'")) return lista([{'MchCode': 'EMRP-1', 'MchType': 'EMRP'}]);
            return lista([]);
          }
          if (e.contains('MaintenanceMaterialRequisitionHandling') || e.contains('ManualIssueAssistantHandling')) {
            if (baixa403) return {'ok': false, 'status': 403, 'erro': 'Forbidden'};
            // 204/200 "falso": responde, mas nada muda (lição BUG-027).
            if (e.contains('MaintMaterialRequisitionSet?')) return lista([{'Objstate': 'Released', 'MaintMaterialOrderNo': 4066}]);
            if (e.endsWith('MainMaterialReqDetailArray')) {
              if (m == 'GET') return lista([]);
              corpoLinha = corpo as Map;
              if (corpoLinha!['TaskSeq'] == null) {
                return {'ok': false, 'status': 500, 'erro': 'ORA-20111: JtTask.FND_RECORD_NOT_EXIST: The Work Task does not exist.'};
              }
              return ok({'LineItemNo': 3, 'PlanQty': 1, 'Qty': 0});
            }
            if (e.contains('InventoryPartInStockArray1') && m == 'GET') {
              return lista([{'LocationNo': 'RAFAEL', 'SerialNo': '*', 'Objkey': 'R1', 'ReceiptIssueSerialTrack': 'FALSE'}]);
            }
            if (e.contains('ManualIssueVirtualSet') && m == 'POST') return ok({'Objkey': 'K1'});
            if (e.contains('MaintMaterialRequisitionSet(MaintMaterialOrderNo=4066)') && m == 'GET') return ok({'Objstate': 'Released'});
            return ok({});
          }
          if (e.endsWith('ReportInWorkOrderHandling.svc/SetOk')) {
            if (!setOkFalso) instaladoEm = '${(corpo as Map)['MchCode']}';
            return ok();
          }
          if (e.endsWith('SetOutofOperationSerial')) {
            if (descarte403) return {'ok': false, 'status': 403, 'erro': 'Forbidden'};
            statusAntigo = 'OutOfOperation';
            return ok();
          }
          return {'ok': false, 'status': 404, 'erro': 'inesperado $e'};
        },
      );
}

TrocaLacre _troca({Map<EtapaLacre, StatusEtapaLacre> etapas = const {}}) => TrocaLacre(
      id: 'LACRE_38472_214913_meia_99990004',
      woNo: 38472,
      taskSeq: 214913,
      contract: 'CGR',
      equipamento: 'RQJ-002',
      antigoMchCode: '0413759264059LCG-11111',
      tipo: TipoLacre.meia,
      novoSerial: '99990004',
      usuario: 'FERNANDO',
      criadoEmIso: '2026-12-04T10:00:00',
      etapas: etapas,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Regras (CA-65, R2..R4)', () {
    test('R2: códigos idênticos à extensão', () {
      final ext = File('../../Extensao_IFS2/modulos/os/comum/lacres.js');
      if (ext.existsSync()) {
        final js = ext.readAsStringSync();
        for (final t in TipoLacre.values) {
          expect(js.contains(t.codigo), isTrue, reason: '${t.rotulo} diverge da extensão');
        }
      }
      expect(TipoLacre.meia.codigo, '0413759264059LCG');
      expect(TipoLacre.tresQuartos.codigo, '0413759264311LCG');
      expect(TipoLacre.ancora.codigo, '0400860265000LCG');
      expect(tipoLacrePorPartNo('0400860265000lcg'), TipoLacre.ancora);
      expect(localEstoqueLacre(TipoLacre.meia, 'fernando'), 'RAFAEL');
      expect(localEstoqueLacre(TipoLacre.ancora, 'fernando'), 'FERNANDO');
    });

    test('R3: número só dígitos, 1 a 8', () {
      expect(validarNumeroLacre('12747'), isNull);
      expect(validarNumeroLacre(''), isNotNull);
      expect(validarNumeroLacre('12A4'), isNotNull);
      expect(validarNumeroLacre('123456789'), isNotNull);
      expect(validarNumeroLacre('0'), isNotNull);
    });

    test('R1/R4: caixa de válvula por MchType ou descrição; tipo sugerido', () {
      expect(ehCaixaValvula(mchType: 'VAL-REG'), isTrue);
      expect(ehCaixaValvula(mchType: 'EMRP', descricao: 'Inspeção Caixas de Válvula'), isFalse, reason: 'MchType manda');
      expect(ehCaixaValvula(descricao: 'RJGC-030-01 - Inspeção Caixas de Válvula'), isTrue);
      expect(ehCaixaValvula(descricao: 'INSP ESTAÇÃO'), isFalse);
      expect(sugerirTipoLacre(atual: TipoLacre.tresQuartos, mchType: 'VAL-REG'), TipoLacre.tresQuartos);
      expect(sugerirTipoLacre(mchType: 'VAL-REG'), TipoLacre.ancora);
      expect(sugerirTipoLacre(nomeEquip: 'MEDIDOR G16'), TipoLacre.meia);
    });

    test('Nota padrão e mescla sem duplicar', () {
      final t = _troca();
      expect(t.linhaNota, 'LACRE TROCA RQJ-002 RET 11111 INST 99990004 (1/2)');
      final n = mesclarLinhasLacreNaNota('FALHA X', [t.linhaNota]);
      expect(n, 'FALHA X\n${t.linhaNota}');
      expect(mesclarLinhasLacreNaNota(n, [t.linhaNota]), n);
    });
  });

  group('Pipeline E2..E5 com releitura (CA-66, CA-67)', () {
    test('feliz: nota, baixa (já feita), instala e antigo fora de operação', () async {
      final ifs = _IfsLacre()..baixadoNaOs = '38472';
      final r = await LacresIfsService(ifs: ifs.gw()).executar(_troca());
      expect(r.concluida, isTrue);
      expect(ifs.nota, 'FALHA X', reason: 'CA-70: nota da tarefa (falhas) não é tocada');
      expect(ifs.chamadas.any((c) => c.contains('JtTaskSet')), isFalse);
      final nova = ifs.notasLivres.last;
      expect(ifs.notasLivres.length, 2, reason: 'nota do escritório preservada');
      expect(nova['PageNo'], 2, reason: 'próxima página');
      expect(nova['Title'], 'Lacre 99990004');
      expect(nova['Note'], contains('0413759264059LCG-11111 constava em RQJ-002 e foi trocado pelo 0413759264059LCG-99990004 (1/2)'));
      expect(nova['Note'], contains('Tarefa 214913. Técnico FERNANDO em 04/12/2026 10:00'));
      expect(ifs.instaladoEm, 'RQJ-002');
      expect(ifs.statusAntigo, 'OutOfOperation');
      expect(ifs.chamadas.any((c) => c.startsWith('DELETE')), isFalse, reason: 'R6: nada é apagado');
    });

    test('R7: 403 na baixa → aguardando escritório (baixa, instalar, descartar); nota fica ok', () async {
      final ifs = _IfsLacre()..baixa403 = true;
      final r = await LacresIfsService(ifs: ifs.gw()).executar(_troca());
      expect(r.status(EtapaLacre.nota), StatusEtapaLacre.ok);
      expect(r.status(EtapaLacre.baixa), StatusEtapaLacre.aguardandoEscritorio);
      expect(r.status(EtapaLacre.instalar), StatusEtapaLacre.aguardandoEscritorio);
      expect(r.status(EtapaLacre.descartar), StatusEtapaLacre.aguardandoEscritorio);
      expect(r.aguardandoEscritorio, isTrue);
      expect(r.comErro, isFalse);
    });

    test('R7: 403 só no descarte → instalado ok, descarte aguardando', () async {
      final ifs = _IfsLacre()
        ..baixadoNaOs = '38472'
        ..descarte403 = true;
      final r = await LacresIfsService(ifs: ifs.gw()).executar(_troca());
      expect(r.status(EtapaLacre.instalar), StatusEtapaLacre.ok);
      expect(r.status(EtapaLacre.descartar), StatusEtapaLacre.aguardandoEscritorio);
    });

    test('R5: baixa com 204 falso → erro, nunca ✅', () async {
      final ifs = _IfsLacre();
      final r = await LacresIfsService(ifs: ifs.gw()).executar(_troca());
      expect(r.status(EtapaLacre.baixa), StatusEtapaLacre.erro);
      expect(r.status(EtapaLacre.instalar), StatusEtapaLacre.pendente);
      expect(r.ultimoErro, contains('releitura'));
    });

    test('R5: SetOk com 204 falso → instalar em erro', () async {
      final ifs = _IfsLacre()
        ..baixadoNaOs = '38472'
        ..setOkFalso = true;
      final r = await LacresIfsService(ifs: ifs.gw()).executar(_troca());
      expect(r.status(EtapaLacre.instalar), StatusEtapaLacre.erro);
      expect(ifs.statusAntigo, 'InOperation', reason: 'não descarta o antigo sem o novo instalado');
    });

    test('Retomada: etapas ok não são refeitas; nota já gravada não é regravada', () async {
      final ifs = _IfsLacre()
        ..baixadoNaOs = '38472'
        ..notasLivres.add({'PageNo': 2, 'Note': _troca().textoNotaLivre});
      final r = await LacresIfsService(ifs: ifs.gw()).executar(_troca());
      expect(r.concluida, isTrue);
      expect(ifs.notasLivres.length, 2, reason: 'mesmo texto já gravado não duplica');
      expect(ifs.chamadas.any((c) => c.startsWith('POST') && c.contains('WorkOrderNotes')), isFalse);
      final r2 = await LacresIfsService(ifs: ifs.gw()).executar(_troca(etapas: {EtapaLacre.nota: StatusEtapaLacre.ok}));
      expect(r2.concluida, isTrue);
    });

    test('CA-68: sem rede lança IfsError (fila re-tenta), não marca erro', () async {
      final ifs = _IfsLacre()..offline = true;
      await expectLater(
        LacresIfsService(ifs: ifs.gw()).executar(_troca()),
        throwsA(isA<IfsError>().having((e) => e.kind, 'kind', IfsErrorKind.offline)),
      );
    });
  });

  group('Leituras e gate (CA-65, CA-69)', () {
    test('equipamentos: objeto da tarefa com o lacre atual no topo', () async {
      final l = await LacresIfsService(ifs: _IfsLacre().gw()).equipamentosComLacres('RQJ-002');
      expect(l.first.mchCode, 'RQJ-002');
      expect(l.first.lacres.single.serial, '11111');
      expect(l.first.lacres.single.tipo, TipoLacre.meia);
      expect(l.any((e) => e.mchCode.contains('LCG')), isFalse, reason: 'lacre não é equipamento');
    });

    test('gate: caixa pequena (VAL-*) exige; demais caixas e estação não; sem rede cai na descrição', () async {
      final ifs = _IfsLacre();
      final gate = LacreGate(service: LacresIfsService(ifs: ifs.gw()));
      expect(await gate.tarefaExigeLacre(objeto: 'RQJ-002', descricao: 'Tampa 30 cm'), isTrue);
      expect(await gate.tarefaExigeLacre(objeto: 'RQJ-002', descricao: ''), isFalse);
      expect(await gate.tarefaExigeLacre(objeto: 'EMRP-1', descricao: ''), isFalse);
      ifs.offline = true;
      expect(await gate.tarefaExigeLacre(objeto: 'X', descricao: 'Inspeção Caixas de Válvula (Tampa 30 cm)'), isTrue);
      expect(await gate.tarefaExigeLacre(objeto: 'X', descricao: 'Inspeção Caixas de Válvula'), isFalse);
      expect(await gate.tarefaExigeLacre(objeto: 'X', descricao: '0800 vazamento'), isFalse);
    });

    test('lacre novo já instalado em outro equipamento é bloqueado', () async {
      final ifs = _IfsLacre()..instaladoEm = 'OUTRA-CX';
      final msg = await LacresIfsService(ifs: ifs.gw()).conferirLacreNovo(TipoLacre.meia, '99990004', equipamento: 'RQJ-002');
      expect(msg, contains('OUTRA-CX'));
    });
  });

  group('Fila e persistência (CA-68)', () {
    test('job trocaLacre: prioridade 35 (depois da nota, antes das fotos/conclusão) e idempotente', () {
      expect(SyncJobTipo.trocaLacre.prioridadeDependencia, 35);
      expect(SyncJobTipo.trocaLacre.prioridadeDependencia, greaterThan(SyncJobTipo.notaInspecaoTarefa.prioridadeDependencia));
      expect(SyncJobTipo.trocaLacre.prioridadeDependencia, lessThan(SyncJobTipo.rotaConcluirEstacao.prioridadeDependencia));
      expect(SyncJobTipo.trocaLacre.estrategiaReconciliacao, SyncJobEstrategiaReconciliacao.idempotentePorEtapaOuNota);
      expect(SyncJobTipo.trocaLacre.ehJobCriacao, isFalse);
    });

    test('JSON ida e volta + legado sem etapas', () {
      final t = _troca(etapas: {EtapaLacre.nota: StatusEtapaLacre.ok, EtapaLacre.baixa: StatusEtapaLacre.aguardandoEscritorio});
      final v = TrocaLacre.fromJson(t.toJson());
      expect(v.status(EtapaLacre.baixa), StatusEtapaLacre.aguardandoEscritorio);
      expect(v.novoMchCode, '0413759264059LCG-99990004');
      final leg = TrocaLacre.fromJson({'id': 'x', 'novoSerial': '1'});
      expect(leg.status(EtapaLacre.nota), StatusEtapaLacre.pendente);
      expect(leg.tipo, TipoLacre.meia);
    });

    test('v3.8.4: nota da tarefa = falhas primeiro, lacre por último', () {
      final n = mesclarLinhasLacreNaNota('VAZAMENTO NA VALVULA\nCADEADO QUEBRADO', [_troca().linhaNota]);
      final l = n.split('\n');
      expect(l.first, 'VAZAMENTO NA VALVULA');
      expect(l.last, startsWith('LACRE TROCA RQJ-002'));
    });

    test('v3.8.4: fotos do lacre ficam guardadas até a conclusão, sem duplicar, e limpam', () async {
      final s = TrocasLacreStore();
      await s.guardarFoto(38472, 214913, {'localPath': '/a.jpg', 'hash': 'h1', 'rotulo': 'Foto lacre ANTIGO'});
      await s.guardarFoto(38472, 214913, {'localPath': '/a.jpg', 'hash': 'h1', 'rotulo': 'Foto lacre ANTIGO'});
      await s.guardarFoto(38472, 214913, {'localPath': '/b.jpg', 'hash': 'h2', 'rotulo': 'Foto lacre NOVO'});
      expect((await s.fotosPendentes(38472, 214913)).map((f) => f['hash']), ['h1', 'h2']);
      expect(await s.fotosPendentes(38472, 1), isEmpty);
      await s.limparFotos(38472, 214913);
      expect(await s.fotosPendentes(38472, 214913), isEmpty);
    });

    test('store: troca + conferência viram linhas da nota da conclusão', () async {
      final s = TrocasLacreStore();
      await s.salvar(_troca());
      await s.salvar(_troca(etapas: {EtapaLacre.nota: StatusEtapaLacre.ok}));
      expect((await s.listar()).length, 1, reason: 'upsert por id');
      await s.registrarConferencia(38472, 999, linhaNotaLacreConferido('RQJ-003'));
      expect(await s.linhasNotaDaTarefa(38472, 214913), [_troca().linhaNota]);
      expect(await s.linhasNotaDaTarefa(38472, 999), ['LACRE CONFERIDO SEM TROCA RQJ-003 (foto anexada)']);
      expect(await s.linhasNotaDaTarefa(1, 1), isEmpty);
    });
  });

  group('Regressão do teste ao vivo 04/12 (OS 38473)', () {
    test('CA-70: 403 em Notas Livres → aguardando escritório (não erro)', () async {
      final ifs = _IfsLacre()..notas403 = true;
      final r = await LacresIfsService(ifs: ifs.gw()).executar(_troca());
      expect(r.status(EtapaLacre.nota), StatusEtapaLacre.aguardandoEscritorio);
      expect(r.comErro, isFalse);
    });

    test('CA-70: texto com nome da válvula, sem lacre anterior e título ≤ 20', () {
      final t = TrocaLacre.fromJson({
        ..._troca().toJson(),
        'equipamentoNome': 'VÁLVULA ENTRADA',
        'antigoMchCode': '',
        'novoSerial': '12345678',
      });
      expect(t.textoNotaLivre, startsWith('Sem lacre anterior em VÁLVULA ENTRADA (RQJ-002); instalado o 0413759264059LCG-12345678 (1/2).'));
      expect(t.tituloNotaLivre, 'Lacre 12345678');
      expect(tituloNotaLivre('x' * 30).length, 20);
      expect(TrocaLacre.fromJson(t.toJson()).equipamentoNome, 'VÁLVULA ENTRADA');
    });

    test('CA-70: conferência sem troca grava só nota livre', () async {
      final ifs = _IfsLacre();
      await LacresIfsService(ifs: ifs.gw()).registrarConferenciaNotaLivre(
        woNo: 38472,
        texto: textoNotaLivreConferido(objeto: 'RQJ-002', taskSeq: 214913, usuario: 'fernando', criadoEmIso: '2026-12-04T10:00:00'),
      );
      expect(ifs.notasLivres.last['Title'], 'Lacre conferido');
      expect(ifs.notasLivres.last['Note'], contains('Lacre de RQJ-002 conferido sem troca'));
      expect(ifs.nota, 'FALHA X');
    });

    test('BUG: linha da requisição vai com o TaskSeq da tarefa (senão ORA-20111)', () async {
      final ifs = _IfsLacre()..assistente403 = true;
      await LacresIfsService(ifs: ifs.gw()).executar(_troca());
      expect(ifs.corpoLinha?['TaskSeq'], 214913);
    });

    test('perfil técnico real: cria linha, assistente 403 → aguardando escritório (não erro, não DLQ)', () async {
      final ifs = _IfsLacre()..assistente403 = true;
      final r = await LacresIfsService(ifs: ifs.gw()).executar(_troca());
      expect(r.status(EtapaLacre.nota), StatusEtapaLacre.ok);
      expect(r.status(EtapaLacre.baixa), StatusEtapaLacre.aguardandoEscritorio);
      expect(r.comErro, isFalse);
    });

    test('ORA-xxxxx em HTTP 500 vira erro da etapa (não fica re-tentando como servidor fora)', () async {
      final ifs = _IfsLacre()..setOkFalso = true;
      final g = ifs.gw();
      final svc = LacresIfsService(ifs: FakeIfsGatewayOra(g));
      final r = await svc.executar(_troca());
      expect(r.status(EtapaLacre.baixa), StatusEtapaLacre.erro);
      expect(r.ultimoErro, contains('ORA-20111'));
    });

    test('sem rede depois da nota: progresso salvo, retomada não regrava a nota', () async {
      final ifs = _IfsLacre()..offlineAposNota = true;
      final salvos = <TrocaLacre>[];
      await expectLater(
        LacresIfsService(ifs: ifs.gw()).executar(_troca(), aoAvancar: (t) async => salvos.add(t)),
        throwsA(isA<IfsError>()),
      );
      expect(salvos.last.status(EtapaLacre.nota), StatusEtapaLacre.ok);
    });
  });

  group('CA-71: lacre na posse de outro técnico', () {
    TrocaLacre ancora({String posse = 'GILMAR'}) => TrocaLacre.fromJson({
          ..._troca().toJson(),
          'tipo': 'ancora',
          'posseAnterior': posse,
          'antigoMchCode': '',
        });

    test('posse lida do LatestTransaction; só transfere se for de outro local', () async {
      expect(posseDoLacre('Recebido no local GILMARB'), 'GILMARB');
      expect(posseDoLacre('Posicionado em objeto RQJ-002 no site CGR.'), '');
      expect(precisaTransferirPosse('FERNANDO', 'fernando'), isFalse);
      expect(precisaTransferirPosse('', 'FERNANDO'), isFalse);
      expect(precisaTransferirPosse('GILMAR', 'FERNANDO'), isTrue);
      final ifs = _IfsLacre();
      final svc = LacresIfsService(ifs: ifs.gw());
      expect(await svc.posseDoLacreNovo(TipoLacre.ancora, '99990005'), 'GILMAR');
      ifs.serialObjstate = 'InFacility';
      expect(await svc.posseDoLacreNovo(TipoLacre.ancora, '99990005'), '', reason: 'instalado não tem posse');
    });

    test('transfere 1 un. GILMAR → FERNANDO antes da baixa, relê saldo e registra na nota livre', () async {
      final ifs = _IfsLacre()..assistente403 = true;
      final r = await LacresIfsService(ifs: ifs.gw()).executar(ancora());
      expect(r.status(EtapaLacre.transferir), StatusEtapaLacre.ok);
      expect(ifs.estoque['GILMAR'], 406);
      expect(ifs.estoque['FERNANDO'], 197);
      expect(ifs.corpoMove?['QuantityMoved'], 1);
      expect(ifs.corpoMove?['ParentLocationNo'], 'GILMAR');
      expect(ifs.chamadas.indexWhere((c) => c.contains('MoveInventoryPart')),
          lessThan(ifs.chamadas.indexWhere((c) => c.contains('MainMaterialReqDetailArray'))), reason: 'transfere antes da baixa');
      expect(ifs.notasLivres.last['Note'], contains('O lacre estava na posse de GILMAR e foi transferido para FERNANDO.'));
      expect(r.linhaNota, endsWith('POSSE GILMAR->FERNANDO'));
    });

    test('posse própria (ou sem posse) não chama MoveInventoryPart', () async {
      final ifs = _IfsLacre()..assistente403 = true;
      final r = await LacresIfsService(ifs: ifs.gw()).executar(ancora(posse: 'FERNANDO'));
      expect(r.status(EtapaLacre.transferir), StatusEtapaLacre.ok);
      expect(ifs.chamadas.any((c) => c.contains('MoveInventoryPart')), isFalse);
      expect(ifs.notasLivres.last['Note'], isNot(contains('posse')));
      expect(_troca().status(EtapaLacre.transferir), StatusEtapaLacre.ok, reason: 'troca antiga (sem posse) segue concluível');
    });

    test('R5: transferência com 204 falso → erro e não baixa', () async {
      final ifs = _IfsLacre()..moveFalso = true;
      final r = await LacresIfsService(ifs: ifs.gw()).executar(ancora());
      expect(r.status(EtapaLacre.transferir), StatusEtapaLacre.erro);
      expect(r.status(EtapaLacre.baixa), StatusEtapaLacre.pendente);
      expect(ifs.corpoLinha, isNull);
    });

    test('sem saldo na origem → erro claro', () async {
      final ifs = _IfsLacre()..estoque['GILMAR'] = 0;
      final r = await LacresIfsService(ifs: ifs.gw()).executar(ancora());
      expect(r.ultimoErro, contains('sem saldo'));
    });

    test('403 no MoveInventoryPart → aguardando escritório (transferir e seguintes)', () async {
      final ifs = _IfsLacre()..move403 = true;
      final r = await LacresIfsService(ifs: ifs.gw()).executar(ancora());
      expect(r.status(EtapaLacre.nota), StatusEtapaLacre.ok);
      expect(r.status(EtapaLacre.transferir), StatusEtapaLacre.aguardandoEscritorio);
      expect(r.status(EtapaLacre.baixa), StatusEtapaLacre.aguardandoEscritorio);
      expect(r.comErro, isFalse);
    });

    test('JSON guarda a posse', () {
      expect(TrocaLacre.fromJson(ancora().toJson()).posseAnterior, 'GILMAR');
    });
  });

  group('Ponto em atribuição baixada p/ móvel (ORA-20110, OS 38473)', () {
    FakeIfsGateway gw({required bool customOk}) => FakeIfsGateway(
          usuarioSessao: 'FERNANDO',
          onHttp: (m, ep, c) {
            if (m == 'GET' && ep.contains('JtExecutionInstanceSet')) return {'ok': true, 'status': 200, 'json': {'Objstate': 'ACCEPTED', '@odata.etag': 'W/"1"'}};
            if (m == 'POST' && ep.contains('_Custom')) {
              return customOk ? {'ok': true, 'status': 204, 'json': <String, dynamic>{}} : {'ok': false, 'status': 404, 'erro': 'ODP_RESOURCE_NOTFOUND'};
            }
            if (m == 'POST' && ep.contains('WorkTaskHandling') && (ep.contains('_StartWork') || ep.contains('_Travel'))) {
              return {'ok': false, 'status': 500, 'erro': 'ORA-20110: JtExecutionInstance.NOSTATUSCHGALLOWSTATUSLOCKED'};
            }
            return {'ok': true, 'status': 204, 'json': <String, dynamic>{}};
          },
        );

    test('Iniciar usa CustomStartWork primeiro (com WorkStart) e não bate no caminho travado', () async {
      final g = gw(customOk: true);
      await OsClockRepository(OsIfsTransport(ifs: g)).executarPontoCampo(214914, 1, 'inicio_bo', 'ACCEPTED');
      final posts = g.chamadas.where((c) => c.metodo == 'POST').map((c) => c.endpoint).toList();
      final iCustom = posts.indexWhere((e) => e.endsWith('JtExecutionInstance_CustomStartWork'));
      expect(iCustom, greaterThanOrEqualTo(0));
      expect(posts.any((e) => e.startsWith('WorkTaskHandling') && e.endsWith('_StartWork')), isFalse);
      final corpo = g.chamadas.firstWhere((c) => c.endpoint.endsWith('CustomStartWork')).corpo as Map;
      expect(corpo['WorkStart'], isNotNull);
    });

    test('Custom indisponível → cai no StartWork antigo (fallback mantido)', () async {
      final g = gw(customOk: false);
      try {
        await OsClockRepository(OsIfsTransport(ifs: g)).executarPontoCampo(214914, 1, 'inicio_bo', 'ACCEPTED');
      } on Object {
        // o fake trava o caminho antigo; aqui só importa a ordem das tentativas
      }
      final posts = g.chamadas.where((c) => c.metodo == 'POST').map((c) => c.endpoint).toList();
      final iCustom = posts.indexWhere((e) => e.endsWith('CustomStartWork'));
      final iAntigo = posts.indexWhere((e) => e.endsWith('JtExecutionInstance_StartWork'));
      expect(iCustom, greaterThanOrEqualTo(0));
      expect(iAntigo, greaterThan(iCustom));
    });
  });
}

/// Simula a linha da requisição sem TaskSeq (como o IFS real respondia antes do conserto).
class FakeIfsGatewayOra extends FakeIfsGateway {
  final FakeIfsGateway base;
  FakeIfsGatewayOra(this.base)
      : super(
          usuarioSessao: 'FERNANDO',
          onHttp: (m, ep, corpo) {
            final e = Uri.decodeComponent(ep);
            if (e.contains('MaintMaterialRequisitionSet?')) {
              return {'ok': false, 'status': 500, 'erro': 'ORA-20111: JtTask.FND_RECORD_NOT_EXIST: The Work Task does not exist.'};
            }
            return base.onHttp!(m, ep, corpo);
          },
        );
}