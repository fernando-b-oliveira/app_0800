import 'dart:io';
import '../../../core/logging/app_logger.dart';
import '../../../core/network/ifs_error.dart';
import '../domain/formatar_falha_campo.dart';
import 'os_ifs_transport.dart';

/// Recomendação de tamanho máximo para upload rápido de PDF no 4G (15 MB).
const int kPdfRecomendadoMaxBytes = 15 * 1024 * 1024;

class DocumentoPdfAnexado {
  final String docClass;
  final String docNo;
  final String docSheet;
  final String docRev;
  final String titulo;
  final String nomeArquivo;
  final int tamanhoBytes;
  final String? localPath;

  const DocumentoPdfAnexado({
    required this.docClass,
    required this.docNo,
    this.docSheet = '1',
    this.docRev = 'A1',
    required this.titulo,
    required this.nomeArquivo,
    required this.tamanhoBytes,
    this.localPath,
  });
}

/// Normaliza o nome digitado pelo técnico para `Title` (<= 250 chars, sem `.pdf`)
/// e `UserFileName` (<= 260 chars, terminando com `.pdf`).
({String titulo, String nomeArquivo}) normalizarNomePdfParaIfs(String nomeDigitado) {
  var limpo = nomeDigitado
      .replaceAll(RegExp(r'[\r\n\t]+'), ' ')
      .replaceAll(RegExp(r'[\\/:*?"<>|]+'), '-')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (limpo.toLowerCase().endsWith('.pdf')) {
    limpo = limpo.substring(0, limpo.length - 4).trim();
  }
  if (limpo.isEmpty) {
    limpo = 'Documento_OS';
  }
  final titulo = limpo.length > 250 ? limpo.substring(0, 250).trim() : limpo;
  final baseArq = titulo.length > 255 ? titulo.substring(0, 255).trim() : titulo;
  return (titulo: titulo, nomeArquivo: '$baseArq.pdf');
}

String formatarTamanhoArquivoLegivel(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',')} MB';
}

/// Repositório de upload de documentos PDF no Docman do IFS10 (`DocumentHome.svc`).
class OsDocumentRepository {
  final OsIfsTransport _t;

  OsDocumentRepository(this._t);

  Future<DocumentoPdfAnexado> enviarPdfParaOs({
    required int woNo,
    int? taskSeq,
    required File file,
    required String tituloPersonalizado,
  }) async {
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) {
      throw const IfsError(
        kind: IfsErrorKind.businessRule400,
        status: 400,
        message: 'O arquivo PDF selecionado está vazio (0 bytes).',
      );
    }

    final meta = normalizarNomePdfParaIfs(tituloPersonalizado);
    final ehTarefa = taskSeq != null && taskSeq > 0;
    final luName = ehTarefa ? 'JtTask' : 'ActiveSeparate';
    final keyRef = ehTarefa ? 'TASK_SEQ=$taskSeq^' : 'WO_NO=$woNo^';
    final encKeyRef = Uri.encodeComponent(keyRef);

    var docClass = 'PDF';
    var docNo = '';
    var docSheet = '1';
    var docRev = 'A1';

    // Reaproveita DocNo pendente sem CheckIn para evitar órfãos em retries no 4G.
    try {
      final exist = await _t.req(
        'GET',
        "DocumentHome.svc/GetOCTResultSet(LuName='$luName',KeyRef='$encKeyRef')",
      );
      final vals = ((exist['value'] as List?) ?? const []).whereType<Map>();
      for (final v in vals) {
        final cls = (v['DocClass'] ?? '').toString().trim().toUpperCase();
        final tit = (v['DocTitle'] ?? '').toString().trim();
        final edm = (v['EdmStatusDb'] ?? '').toString().trim().toLowerCase();
        final no = (v['DocNo'] ?? '').toString().trim();
        if (cls == 'PDF' && tit == meta.titulo && no.isNotEmpty && edm != 'checked in') {
          docNo = no;
          docSheet = (v['DocSheet'] ?? '1').toString().trim();
          docRev = (v['DocRev'] ?? 'A1').toString().trim();
          break;
        }
      }
    } on Object catch (e) {
      final msgUp = e.toString().toUpperCase();
      if ((e is IfsError && (e.status == 403 || e.kind == IfsErrorKind.aguardandoDependencia)) ||
          msgUp.contains('403') ||
          msgUp.contains('UNAUTHORIZED') ||
          msgUp.contains('FORBIDDEN')) {
        throw const IfsError(
          kind: IfsErrorKind.aguardandoDependencia,
          status: 403,
          endpoint: 'DocumentHome.svc/GetOCTResultSet',
          message: 'Seu usuário não possui permissão DocumentHome no IFS10 para anexar PDF.',
        );
      }
      AppLogger.i.debug('OsDocumentRepo', 'Pré-checagem DocNo pendente ignorada', detalhes: {'erro': '$e'});
    }

    if (docNo.isEmpty) {
      Map<String, dynamic> criado;
      try {
        criado = await _t.req('POST', 'DocumentHome.svc/CreateAndConnect', corpo: {
          'DocClass': 'PDF',
          'LuName': luName,
          'KeyRef': keyRef,
          'DocTitle': meta.titulo,
          'CreateFileRef': 'TRUE',
          'LanguageCode': 'bp',
          'DocSheet': '1',
          'DocRev': 'A1',
          'AgentEnabled': 'FALSE',
          'IsFromTemplate': 'FALSE',
        });
      } on Object catch (e) {
        final msgUp = e.toString().toUpperCase();
        if ((e is IfsError && (e.status == 403 || e.kind == IfsErrorKind.aguardandoDependencia)) ||
            msgUp.contains('403') ||
            msgUp.contains('UNAUTHORIZED') ||
            msgUp.contains('FORBIDDEN')) {
          throw const IfsError(
            kind: IfsErrorKind.aguardandoDependencia,
            status: 403,
            endpoint: 'DocumentHome.svc/CreateAndConnect',
            message: 'Seu usuário não possui permissão DocumentHome no IFS10 para anexar PDF.',
          );
        }
        rethrow;
      }

      docClass = (criado['ContextDocClass'] ?? criado['DocClass'] ?? 'PDF').toString().trim();
      docNo = (criado['ContextDocNo'] ?? criado['DocNo'] ?? '').toString().trim();
      docSheet = (criado['ContextDocSheet'] ?? criado['DocSheet'] ?? '1').toString().trim();
      docRev = (criado['ContextDocRev'] ?? criado['DocRev'] ?? 'A1').toString().trim();
    }

    if (docNo.isEmpty) {
      throw Exception('IFS10 não retornou o número do documento (DocNo) ao criar PDF.');
    }

    final headerDisp = codificarHeaderDispositionIfs(meta.nomeArquivo);
    final destinos = [
      "DocumentHome.svc/DocIssueSet(DocClass='$docClass',DocNo='$docNo',DocSheet='$docSheet',DocRev='$docRev')/EdmFileReferenceArray(DocClass='$docClass',DocNo='$docNo',DocSheet='$docSheet',DocRev='$docRev',DocType='ORIGINAL',FileNo=1)/FileData",
      "DocumentHome.svc/DocReferenceObjectSet(DocClass='$docClass',DocNo='$docNo',DocSheet='$docSheet',DocRev='$docRev',LuName='$luName',KeyRef='$encKeyRef')/EdmFileReferenceArray(DocClass='$docClass',DocNo='$docNo',DocSheet='$docSheet',DocRev='$docRev',DocType='ORIGINAL',FileNo=1)/FileData",
    ];

    final errosUpload = <String>[];
    var uploadOk = false;
    for (final epUpload in destinos) {
      for (final metodo in const ['PATCH', 'PUT']) {
        final rBin = await _t.ifs.patchBinarioIfs(
          epUpload,
          bytes,
          metodo: metodo,
          extraHeaders: {
            'If-Match': '*',
            'X-IFS-Content-Disposition': headerDisp,
          },
        );
        if (rBin['ok'] == true) {
          uploadOk = true;
          break;
        }
        errosUpload.add('$epUpload ($metodo): ${limparPrefixoException('${rBin['erro'] ?? 'HTTP ${rBin['status']}'}')}');
      }
      if (uploadOk) break;
    }

    if (!uploadOk) {
      throw Exception(formatarErroCascataIfs(errosUpload));
    }

    try {
      await _t.req('POST', 'DocumentHome.svc/SetUserFileName', corpo: {
        'DocClass': docClass,
        'DocNo': docNo,
        'DocSheet': docSheet,
        'DocRev': docRev,
        'DocType': 'ORIGINAL',
        'UserFileName': meta.nomeArquivo,
      });
    } on Object catch (e) {
      AppLogger.i.warn('OsDocumentRepo', 'Falha opcional em SetUserFileName ($docNo)', erro: e);
    }

    return DocumentoPdfAnexado(
      docClass: docClass,
      docNo: docNo,
      docSheet: docSheet,
      docRev: docRev,
      titulo: meta.titulo,
      nomeArquivo: meta.nomeArquivo,
      tamanhoBytes: bytes.length,
      localPath: file.path,
    );
  }
}
