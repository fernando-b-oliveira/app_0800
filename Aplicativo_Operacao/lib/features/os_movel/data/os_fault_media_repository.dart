import 'dart:io';
import '../../../core/logging/app_logger.dart';
import '../../../core/storage/cofre_dispositivo_service.dart';
import '../../../core/storage/media_local_store.dart';
import '../domain/formatar_falha_campo.dart';
import 'os_ifs_transport.dart';

/// Repositório de descrição de falha (`ErrDescrLo`), notas de inspeção (`InspectionNote`
/// para o painel Desktop/Extensao_IFS2) e upload binário validado de mídia em OS (`WorkOrder`)
/// e em Tarefa (`JtTask`).
class OsFaultMediaRepository {
  final OsIfsTransport _t;

  OsFaultMediaRepository(this._t);

  Future<void> gravarDescricaoFalhaNaOS(int woNo, String texto) async {
    await _t.patchActiveSeparateNoIfs(woNo, {'ErrDescrLo': texto});
  }

  /// Salva o rascunho parcial do registro de campo no ErrDescrLo (e datas da tarefa se informadas)
  /// sem disparar transições de estado da atribuição móvel.
  Future<void> salvarRascunhoParcialNoIFS(
    int woNo,
    String texto, {
    int? taskSeq,
    Map<String, dynamic>? patchDatas,
    Future<void> Function(int taskSeq, Map<String, dynamic> patchData)? patchDatasFn,
  }) async {
    await gravarDescricaoFalhaNaOS(woNo, texto);
    if (taskSeq != null && taskSeq > 0 && patchDatas != null && patchDatas.isNotEmpty && patchDatasFn != null) {
      try {
        await patchDatasFn(taskSeq, patchDatas);
      } on Object catch (e) {
        AppLogger.i.debug('OsFaultMediaRepo', 'Falha opcional no patch de datas parciais da tarefa $taskSeq', detalhes: {'erro': '$e'});
      }
    }
  }

  /// Reporta falha com texto limpo em `JtTask.InspectionNote` para aparecer automaticamente
  /// no painel de Triagem (`Extensao_IFS2`).
  Future<String> sinalizarFalhaParaAnalise({
    required int taskSeq,
    required String descricao,
    String notaAtual = '',
    String remarkAtual = '',
    String tecnicoNome = '',
  }) async {
    final textoLimpo = formatarNotaInspecaoPainel(
      [descricao],
      notaExistente: notaAtual,
    );
    if (textoLimpo.isEmpty) {
      throw Exception('Descreva a falha antes de reportar para o painel.');
    }
    return gravarNotaInspecaoNoIfs(taskSeq: taskSeq, nota: textoLimpo);
  }

  /// Verifica no servidor IFS10 se o binário da foto e/ou a miniatura (`MediaThumb`) foram realmente persistidos.
  Future<bool> _verificarMidiaGravadaNoIfs(String svc, int itemId) async {
    try {
      final rThumb = await _t.ifs.httpIfs('GET', '$svc/MediaItemSet(ItemId=$itemId)/MediaThumb');
      if (rThumb['ok'] == true && rThumb['status'] == 200) {
        final val = (rThumb['json']?['value'] ?? '').toString().trim();
        if (val.length > 16) return true;
      }
    } on Object catch (e) {
      AppLogger.i.debug('OsFaultMediaRepo', 'Thumb indisponível em $svc ($itemId)', detalhes: {'erro': '$e'});
    }

    final rObj = await _t.ifs.verificarBinarioIfs('$svc/MediaItemSet(ItemId=$itemId)/MediaObject/\$value');
    return rObj['ok'] == true;
  }

  /// Upload binário validado para anexos de WorkOrder ou de tarefa individual no IFS10.
  Future<FotoMovelAnexada> _uploadFotoBinariaValidada({
    required int woNo,
    required String logicalUnitName,
    required String keyRef,
    required File file,
  }) async {
    final arquivoPronto = await MediaLocalStore().normalizarOrientacaoSeNecessario(file);
    final bytes = await arquivoPronto.readAsBytes();
    if (bytes.isEmpty) {
      throw Exception('Arquivo de imagem vazio.');
    }

    final metaNome = gerarNomeFotoOsIfs(woNo: woNo, caminhoOriginal: arquivoPronto.path);
    final headerDisp = codificarHeaderDispositionIfs(metaNome.nomeArquivo);

    final criadores = <(String ep, Map<String, dynamic> body)>[
      (
        'TechPortalTaskExecution.svc/CreateAndConnectMedia',
        {'LogicalUnitName': logicalUnitName, 'KeyRef': keyRef, 'Name': metaNome.nomeExibicao},
      ),
      (
        'WorkTaskHandling.svc/AssistantCreateAndConnectMedia',
        {'LogicalUnitName': logicalUnitName, 'KeyRef': keyRef, 'Name': metaNome.nomeExibicao},
      ),
      (
        'ReportInWorkOrderHandling.svc/AssistantCreateAndConnectMedia',
        {'LogicalUnitName': logicalUnitName, 'KeyRef': keyRef, 'Name': metaNome.nomeExibicao},
      ),
      (
        'MaintEngApp.svc/CreateAndConnectMedia',
        {'LuName': logicalUnitName, 'KeyRef': keyRef, 'Name': metaNome.nomeExibicao},
      ),
    ];

    final errosCriacao = <String>[];
    var itemId = 0;
    for (final (ep, body) in criadores) {
      try {
        final resItem = await _t.req('POST', ep, corpo: body);
        final id = int.tryParse('${resItem['ItemId'] ?? resItem['value'] ?? 0}') ?? 0;
        if (id > 0) {
          itemId = id;
          break;
        }
        errosCriacao.add('$ep: IFS não retornou ItemId.');
      } catch (e) {
        errosCriacao.add('$ep: ${limparPrefixoException(e.toString())}');
      }
    }
    if (itemId == 0) {
      throw Exception(formatarErroCascataIfs(errosCriacao));
    }

    const projsUpload = [
      'TechPortalTaskExecution.svc',
      'WorkTaskHandling.svc',
      'ReportInWorkOrderHandling.svc',
      'WorkTaskExecutionHandling.svc',
    ];

    final errosUpload = <String>[];
    var uploadOk = false;

    for (final svc in projsUpload) {
      var etag = '*';
      try {
        final itemAtual = await _t.req('GET', '$svc/MediaItemSet(ItemId=$itemId)?\$select=ItemId');
        if (itemAtual['@odata.etag'] != null) {
          etag = itemAtual['@odata.etag'].toString();
        }
      } on Object catch (e) {
        AppLogger.i.debug('OsFaultMediaRepo', 'ETag mídia fallback $svc ($itemId)', detalhes: {'erro': '$e'});
      }

      for (final metodo in const ['PATCH', 'PUT']) {
        final rBin = await _t.ifs.patchBinarioIfs(
          '$svc/MediaItemSet(ItemId=$itemId)/MediaObject',
          bytes,
          metodo: metodo,
          extraHeaders: {
            'If-Match': etag,
            'X-IFS-Content-Disposition': headerDisp,
          },
        );
        if (rBin['ok'] == true) {
          final gravado = await _verificarMidiaGravadaNoIfs(svc, itemId);
          if (gravado) {
            uploadOk = true;
            break;
          }
          errosUpload.add(
            '$svc/MediaObject ($metodo): HTTP ${rBin['status']} mas MediaObject/MediaThumb permaneceu vazio no IFS',
          );
        } else {
          final msgErr = (rBin['erro'] ?? 'HTTP ${rBin['status']}').toString();
          errosUpload.add('$svc/MediaObject ($metodo): ${limparPrefixoException(msgErr)}');
        }
      }
      if (uploadOk) break;
    }

    if (!uploadOk) {
      throw Exception(formatarErroCascataIfs(errosUpload));
    }

    final caminhoPermanente = await CofreDispositivoService().salvarFotoLocalOs(
      caminhoOrigem: arquivoPronto.path,
      woNo: woNo,
      itemId: itemId,
    );
    return FotoMovelAnexada(
      itemId: itemId,
      nome: metaNome.nomeArquivo,
      localPath: caminhoPermanente,
    );
  }

  /// Anexa uma foto exclusivamente na Ordem de Serviço (`WorkOrder` / `WO_NO=<woNo>^`)
  /// via upload binário cru (`Uint8List` + `X-IFS-Content-Disposition` em Base64URL com padding),
  /// validando `MediaThumb`/`MediaObject/$value` no IFS10 e preservando cópia local permanente.
  Future<FotoMovelAnexada> enviarFotoParaOsETarefa({
    required int woNo,
    int? taskSeq,
    required File file,
  }) =>
      _uploadFotoBinariaValidada(
        woNo: woNo,
        logicalUnitName: 'WorkOrder',
        keyRef: 'WO_NO=$woNo^',
        file: file,
      );

  /// Anexa foto diretamente na Tarefa (`LogicalUnitName: 'JtTask'`, `KeyRef: 'TASK_SEQ=<taskSeq>^'`)
  /// para aparecer nos cards de triagem do painel desktop (`Extensao_IFS2`), mantendo o
  /// upload binário validado (`patchBinarioIfs` + `X-IFS-Content-Disposition` com `=`).
  Future<FotoMovelAnexada> enviarFotoParaTarefaRota({
    required int woNo,
    required int taskSeq,
    required File file,
  }) {
    if (taskSeq <= 0) {
      throw Exception('Tarefa (TaskSeq) inválida para anexar foto.');
    }
    return _uploadFotoBinariaValidada(
      woNo: woNo,
      logicalUnitName: 'JtTask',
      keyRef: 'TASK_SEQ=$taskSeq^',
      file: file,
    );
  }

  /// Grava `JtTask.InspectionNote` (máx. 2000 chars) usando cascata liberada em `MSG_TEC_AURENA`.
  Future<String> gravarNotaInspecaoNoIfs({
    required int taskSeq,
    required String nota,
  }) async {
    if (taskSeq <= 0) {
      throw Exception('Tarefa (TaskSeq) inválida.');
    }
    final limpa = nota.replaceAll('\r\n', '\n').trim();
    final finalNota = truncarTextoUtf16Seguro(limpa, 2000);
    final erros = <String>[];

    for (final (ent, sel) in [
      ('WorkTaskHandling.svc/JtTaskSet(TaskSeq=$taskSeq)', '?\$select=TaskSeq,InspectionNote'),
      ('TechPortalTaskExecution.svc/WorkTaskSet(TaskSeq=$taskSeq)', ''),
      ('MaintEngApp.svc/JtTaskSet(TaskSeq=$taskSeq)', '?\$select=TaskSeq,InspectionNote'),
    ]) {
      try {
        var etag = '*';
        try {
          final g = await _t.req('GET', '$ent$sel');
          if (g['@odata.etag'] != null) etag = g['@odata.etag'].toString();
        } on Object catch (e) {
          AppLogger.i.debug('OsFaultMediaRepo', 'ETag nota fallback $ent', detalhes: {'erro': '$e'});
        }
        await _t.req(
          'PATCH',
          ent,
          corpo: {'InspectionNote': finalNota},
          extraHeaders: {'If-Match': etag},
        );
        return finalNota;
      } catch (e) {
        erros.add('$ent: ${limparPrefixoException(e.toString())}');
      }
    }

    try {
      await _t.req(
        'POST',
        'TechPortalTaskExecution.svc/ModifyInspectionNote',
        corpo: montarPayloadModifyInspectionNote(
          taskSeq: taskSeq,
          inspectionNote: finalNota,
        ),
      );
      return finalNota;
    } catch (e) {
      erros.add('TechPortalTaskExecution.svc/ModifyInspectionNote: ${limparPrefixoException(e.toString())}');
    }

    throw Exception(formatarErroCascataIfs(erros));
  }
}
