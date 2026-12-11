import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app_ifs_flutter/core/network/ifs_client.dart';
import 'package:app_ifs_flutter/core/network/ifs_error.dart';
import 'package:app_ifs_flutter/core/storage/media_local_store.dart';
import 'package:app_ifs_flutter/core/sync/sync_job.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_document_repository.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_movel_service.dart';

import 'helpers/fake_ifs_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('CA-79 (v3.10.7) — Upload opcional de PDF com renomeação em qualquer OS', () {
    test('normalizarNomePdfParaIfs preserva acentos/espaços, remove .pdf duplicado e respeita limites', () {
      final n1 = normalizarNomePdfParaIfs('  Laudo Técnico Rua João nº 10.pdf  ');
      expect(n1.titulo, 'Laudo Técnico Rua João nº 10');
      expect(n1.nomeArquivo, 'Laudo Técnico Rua João nº 10.pdf');

      final n2 = normalizarNomePdfParaIfs('A' * 300);
      expect(n2.titulo.length, 250);
      expect(n2.nomeArquivo.length, 254);
      expect(n2.nomeArquivo, endsWith('.pdf'));

      final n3 = normalizarNomePdfParaIfs('   ');
      expect(n3.titulo, 'Documento_OS');
      expect(n3.nomeArquivo, 'Documento_OS.pdf');

      expect(formatarTamanhoArquivoLegivel(512), '512 B');
      expect(formatarTamanhoArquivoLegivel(1024 * 120), '120 KB');
      expect(formatarTamanhoArquivoLegivel(16 * 1024 * 1024), '16,0 MB');
      expect(kPdfRecomendadoMaxBytes, 15 * 1024 * 1024);
    });

    test('enviarPdfParaOs executa CreateAndConnect (DocClass PDF), upload binário FileData e SetUserFileName', () async {
      final chamadas = <({String metodo, String ep, dynamic corpo})>[];
      final fake = FakeIfsGateway(
        onHttp: (metodo, ep, corpo) {
          chamadas.add((metodo: metodo, ep: ep, corpo: corpo));
          if (metodo == 'POST' && ep == 'DocumentHome.svc/CreateAndConnect') {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'ContextDocClass': 'PDF',
                'ContextDocNo': '1009001',
                'ContextDocSheet': '1',
                'ContextDocRev': 'A1',
              },
            };
          }
          if (metodo == 'POST' && ep == 'DocumentHome.svc/SetUserFileName') {
            return {'ok': true, 'status': 204, 'json': <String, dynamic>{}};
          }
          return {'ok': true, 'status': 200, 'json': <String, dynamic>{}};
        },
        onBinario: (ep, bytes, metodo) => {'ok': true, 'status': 204, 'erro': null},
      );

      final dir = await Directory.systemTemp.createTemp('pdf_test_');
      final arq = File('${dir.path}${Platform.pathSeparator}original_scanner.pdf');
      await arq.writeAsBytes(const [0x25, 0x50, 0x44, 0x46, 0x2D, 0x31, 0x2E, 0x34]); // %PDF-1.4

      final doc = await OsMovelService(ifs: fake).enviarPdfParaOs(
        woNo: 38900,
        taskSeq: 215000,
        file: arq,
        tituloPersonalizado: 'Auto de Constatação 0800',
      );

      expect(doc.docNo, '1009001');
      expect(doc.docClass, 'PDF');
      expect(doc.titulo, 'Auto de Constatação 0800');
      expect(doc.nomeArquivo, 'Auto de Constatação 0800.pdf');

      final createCall = chamadas.firstWhere((c) => c.ep == 'DocumentHome.svc/CreateAndConnect');
      final createBody = createCall.corpo as Map;
      expect(createBody['DocClass'], 'PDF');
      expect(createBody['LuName'], 'JtTask');
      expect(createBody['KeyRef'], 'TASK_SEQ=215000^');
      expect(createBody['DocTitle'], 'Auto de Constatação 0800');

      expect(fake.chamadasBinarias.single.endpoint, contains("DocNo='1009001'"));
      expect(fake.chamadasBinarias.single.endpoint, endsWith('/FileData'));

      final setNameCall = chamadas.firstWhere((c) => c.ep == 'DocumentHome.svc/SetUserFileName');
      expect((setNameCall.corpo as Map)['UserFileName'], 'Auto de Constatação 0800.pdf');

      await dir.delete(recursive: true);
    });

    test('enviarPdfParaOs retorna erro 403 claro quando usuário não possui DocumentHome', () async {
      final fake = FakeIfsGateway(
        onHttp: (metodo, ep, corpo) => {'ok': false, 'status': 403, 'erro': 'SE_UNAUTHORIZED'},
      );
      final dir = await Directory.systemTemp.createTemp('pdf_403_');
      final arq = File('${dir.path}${Platform.pathSeparator}laudo.pdf');
      await arq.writeAsBytes(const [0x25, 0x50, 0x44, 0x46]);

      await expectLater(
        OsMovelService(ifs: fake).enviarPdfParaOs(
          woNo: 38900,
          file: arq,
          tituloPersonalizado: 'Laudo Teste',
        ),
        throwsA(isA<IfsError>().having((e) => e.status, 'status', 403)),
      );

      await dir.delete(recursive: true);
    });

    test('SyncJobTipo.pdfOs tem prioridade 42, reconciliação idempotente e MediaLocalStore preserva PDF offline', () async {
      expect(SyncJobTipo.pdfOs.prioridadeDependencia, 42);
      expect(SyncJobTipo.pdfOs.prioridadeDependencia, greaterThan(SyncJobTipo.fotoOs.prioridadeDependencia));
      expect(SyncJobTipo.pdfOs.prioridadeDependencia, lessThan(SyncJobTipo.rotaConcluirEstacao.prioridadeDependencia));
      expect(SyncJobTipo.pdfOs.estrategiaReconciliacao, SyncJobEstrategiaReconciliacao.idempotentePorEtapaOuNota);

      final dir = await Directory.systemTemp.createTemp('pdf_off_');
      final arq = File('${dir.path}${Platform.pathSeparator}termo.pdf');
      await arq.writeAsBytes(const [0x25, 0x50, 0x44, 0x46, 0x2D, 0x31]);
      final salvo = await MediaLocalStore().preservarPdfOffline(arquivoOrigem: arq, chaveReferencia: 'WO38900');
      expect(salvo.tamanhoBytes, 6);
      expect(File(salvo.caminhoPermanente).existsSync(), isTrue);

      await dir.delete(recursive: true);
    });

    test('UI disponibiliza Anexar PDF em qualquer OS, destaca 0800/Acompanhamento e nunca torna obrigatório', () {
      final movelCard = File('lib/features/os_movel/presentation/os_movel_card.dart').readAsStringSync();
      final rotaCard = File('lib/features/os_movel/presentation/os_rota_card.dart').readAsStringSync();
      final rotaCancelPart = File('lib/features/os_movel/presentation/widgets/os_rota_card_cancel_part.dart').readAsStringSync();
      final dialogPdf = File('lib/features/os_movel/presentation/widgets/os_pdf_anexo_dialog.dart').readAsStringSync();
      expect(movelCard.contains('(is0800 || isAcomp) ? \'Anexar PDF ★\' : \'Anexar PDF\''), isTrue);
      expect(movelCard.contains('destaque: is0800 || isAcomp'), isTrue);
      expect(rotaCard.contains('Anexar PDF') || rotaCancelPart.contains('Anexar PDF'), isTrue);
      expect(dialogPdf.contains('15 MB'), isTrue);
      expect(dialogPdf.contains('Nome do PDF no IFS10 *'), isTrue);
    });

    test('IfsClient.calcularTimeoutBinarioSegundos escala timeout proporcional ao arquivo no 4G', () {
      expect(IfsClient.calcularTimeoutBinarioSegundos(500 * 1024), 30);
      expect(IfsClient.calcularTimeoutBinarioSegundos(2 * 1024 * 1024), 30);
      expect(IfsClient.calcularTimeoutBinarioSegundos(5 * 1024 * 1024), 45);
      expect(IfsClient.calcularTimeoutBinarioSegundos(10 * 1024 * 1024), 80);
      expect(IfsClient.calcularTimeoutBinarioSegundos(20 * 1024 * 1024), 120);
    });

    test('enviarPdfParaOs reaproveita DocNo pendente sem CheckedIn em GetOCTResultSet sem duplicar CreateAndConnect', () async {
      final chamadas = <({String metodo, String ep, dynamic corpo})>[];
      final fake = FakeIfsGateway(
        onHttp: (metodo, ep, corpo) {
          chamadas.add((metodo: metodo, ep: ep, corpo: corpo));
          if (metodo == 'GET' && ep.startsWith('DocumentHome.svc/GetOCTResultSet')) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'DocClass': 'PDF',
                    'DocTitle': 'Auto de Constatação 0800',
                    'EdmStatusDb': 'Operation In Progress',
                    'DocNo': '1009099',
                    'DocSheet': '1',
                    'DocRev': 'A1',
                  },
                ],
              },
            };
          }
          if (metodo == 'POST' && ep == 'DocumentHome.svc/SetUserFileName') {
            return {'ok': true, 'status': 204, 'json': <String, dynamic>{}};
          }
          return {'ok': true, 'status': 200, 'json': <String, dynamic>{}};
        },
        onBinario: (ep, bytes, metodo) => {'ok': true, 'status': 204, 'erro': null},
      );

      final dir = await Directory.systemTemp.createTemp('pdf_reuse_');
      final arq = File('${dir.path}${Platform.pathSeparator}laudo_retry.pdf');
      await arq.writeAsBytes(const [0x25, 0x50, 0x44, 0x46, 0x2D, 0x31, 0x2E, 0x34]);

      final doc = await OsMovelService(ifs: fake).enviarPdfParaOs(
        woNo: 38900,
        taskSeq: 215000,
        file: arq,
        tituloPersonalizado: 'Auto de Constatação 0800',
      );

      expect(doc.docNo, '1009099');
      expect(chamadas.any((c) => c.ep == 'DocumentHome.svc/CreateAndConnect'), isFalse);
      expect(fake.chamadasBinarias.single.endpoint, contains("DocNo='1009099'"));

      await dir.delete(recursive: true);
    });
  });
}
