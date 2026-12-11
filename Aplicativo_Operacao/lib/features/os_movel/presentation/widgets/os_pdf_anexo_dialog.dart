import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/focus/modo_foco_controller.dart';
import '../../../../core/logging/app_logger.dart';
import '../../../../core/network/ifs_error.dart';
import '../../../../core/storage/cofre_dispositivo_service.dart';
import '../../../../core/storage/media_local_store.dart';
import '../../../../core/sync/sync_engine.dart';
import '../../../../core/sync/sync_job.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/os_document_repository.dart';
import '../../data/os_movel_service.dart';
import '../../domain/formatar_falha_campo.dart';

const MethodChannel _kCanalPdfNativo = MethodChannel('br.com.msgas.placas/camera');

/// Seleciona um PDF no aparelho via SAF nativo (suprimindo PiP), abre o diálogo de
/// renomeação com recomendação de tamanho (<= 15 MB) e envia para o IFS10 ou fila offline.
Future<void> anexarPdfComRenomeacaoOs(
  BuildContext context, {
  required int woNo,
  int? taskSeq,
  required String tituloOs,
  required String tecnicoId,
  required OsMovelService service,
  SyncEngine? syncEngine,
  required ValueChanged<String> onMsg,
}) async {
  await ModoFocoController.instance.suprimirProximoPip();
  Map<dynamic, dynamic>? escolhido;
  try {
    escolhido = await _kCanalPdfNativo.invokeMapMethod<dynamic, dynamic>('escolherPdfNativo');
  } on MissingPluginException catch (e) {
    AppLogger.i.debug('PdfAnexo', 'Seletor nativo de PDF indisponível', erro: e);
    onMsg('Seletor de PDF disponível apenas no aplicativo Android.');
    return;
  } on Object catch (e) {
    onMsg('❌ Falha ao abrir seletor de PDF: ${limparPrefixoException(e.toString())}');
    return;
  }
  if (escolhido == null || !context.mounted) return;

  final path = (escolhido['path'] ?? '').toString().trim();
  if (path.isEmpty) return;
  final arquivo = File(path);
  if (!await arquivo.exists()) {
    onMsg('❌ Arquivo PDF não encontrado no aparelho.');
    return;
  }
  final tamanhoBytes = int.tryParse('${escolhido['tamanhoBytes'] ?? 0}') ?? await arquivo.length();
  final nomeOriginal = (escolhido['nomeOriginal'] ?? 'documento.pdf').toString().trim();
  final nomeBaseInicial = normalizarNomePdfParaIfs(nomeOriginal).titulo;

  if (!context.mounted) return;
  final tituloEscolhido = await _abrirDialogRenomearPdf(
    context,
    woNo: woNo,
    nomeOriginal: nomeOriginal,
    nomeBaseInicial: nomeBaseInicial,
    tamanhoBytes: tamanhoBytes,
  );
  if (tituloEscolhido == null || !context.mounted) {
    _limparTempPdf(arquivo);
    return;
  }

  try {
    onMsg('📄 Enviando PDF "$tituloEscolhido" para a OS #$woNo...');
    final doc = await service.enviarPdfParaOs(
      woNo: woNo,
      taskSeq: taskSeq,
      file: arquivo,
      tituloPersonalizado: tituloEscolhido,
    );
    await CofreDispositivoService().registrarEvento(
      modulo: 'os_movel',
      tipo: 'OS_PDF_ANEXADO',
      titulo: 'PDF #${doc.docNo} anexado · ${doc.titulo}',
      subtitulo: '$tituloOs · ${formatarTamanhoArquivoLegivel(doc.tamanhoBytes)}',
      status: 'ok',
      referencia: 'OS #$woNo',
      usuarioOverride: tecnicoId,
      detalhes: {
        'woNo': woNo,
        if (taskSeq != null && taskSeq > 0) 'taskSeq': taskSeq,
        'docNo': doc.docNo,
        'docClass': doc.docClass,
        'nomeArquivo': doc.nomeArquivo,
        'tamanhoBytes': doc.tamanhoBytes,
      },
    );
    await HapticFeedback.mediumImpact();
    onMsg('✅ PDF #${doc.docNo} ("${doc.nomeArquivo}") anexado na OS #$woNo!');
  } catch (e) {
    AppLogger.i.warn('PdfAnexo', 'Falha no envio online do PDF OS #$woNo', erro: e);
    if (syncEngine != null && erroRecuperavelOffline(e)) {
      try {
        final salvo = await MediaLocalStore().preservarPdfOffline(
          arquivoOrigem: arquivo,
          chaveReferencia: 'WO$woNo',
        );
        final meta = normalizarNomePdfParaIfs(tituloEscolhido);
        await syncEngine.enfileirar(
          SyncJob(
            id: 'PDF_${woNo}_${DateTime.now().millisecondsSinceEpoch}',
            idempotencyKey: 'PDF_${woNo}_${salvo.hashDeterministico}',
            tipo: SyncJobTipo.pdfOs,
            chaveAlvo: 'WO_$woNo',
            descricaoHumana: 'PDF "${meta.nomeArquivo}" · OS #$woNo',
            payload: {
              'woNo': woNo,
              if (taskSeq != null && taskSeq > 0) 'taskSeq': taskSeq,
              'localPath': salvo.caminhoPermanente,
              'titulo': meta.titulo,
              'nomeArquivo': meta.nomeArquivo,
              'tamanhoBytes': salvo.tamanhoBytes,
            },
            criadoEmIso: DateTime.now().toIso8601String(),
          ),
        );
        onMsg('📥 PDF "${meta.nomeArquivo}" salvo na fila offline e será enviado ao reconectar!');
        return;
      } catch (errOff) {
        AppLogger.i.warn('PdfAnexo', 'Falha ao salvar PDF offline', erro: errOff);
      }
    }
    onMsg('❌ Erro ao anexar PDF: ${limparPrefixoException(e.toString())}');
  } finally {
    _limparTempPdf(arquivo);
  }
}

void _limparTempPdf(File arquivo) {
  if (!arquivo.path.contains('pdf_pick_')) return;
  try {
    if (arquivo.existsSync()) arquivo.deleteSync();
  } on Object catch (e) {
    AppLogger.i.debug('PdfAnexo', 'Falha ao limpar PDF temporário', erro: e);
  }
}

Future<String?> _abrirDialogRenomearPdf(
  BuildContext context, {
  required int woNo,
  required String nomeOriginal,
  required String nomeBaseInicial,
  required int tamanhoBytes,
}) async {
  final c = FieldOpsColors.of(context);
  final ctrl = TextEditingController(text: nomeBaseInicial);
  final acimaRecomendado = tamanhoBytes > kPdfRecomendadoMaxBytes;
  final tamTxt = formatarTamanhoArquivoLegivel(tamanhoBytes);
  String? erroNome;

  final confirmado = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlg) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: acimaRecomendado ? c.warning : c.accent),
        ),
        title: Row(
          children: [
            Icon(Icons.picture_as_pdf_rounded, color: acimaRecomendado ? c.warning : c.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Anexar PDF na OS #$woNo',
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: c.textPrimary),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Arquivo selecionado: $nomeOriginal ($tamTxt)',
                style: TextStyle(fontSize: 12, color: c.textSecondary),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: (acimaRecomendado ? c.warning : c.accent).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: (acimaRecomendado ? c.warning : c.accent).withOpacity(0.5),
                  ),
                ),
                child: Text(
                  acimaRecomendado
                      ? '⚠️ Arquivo com $tamTxt (acima do recomendado de 15 MB). No 4G pode demorar ou falhar — recomendamos comprimir antes, mas você ainda pode enviar.'
                      : '💡 Recomendação: arquivos até 15 MB sobem mais rápido no 4G.',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: acimaRecomendado ? c.warning : c.textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                maxLength: 250,
                style: TextStyle(color: c.textPrimary, fontSize: 13, fontWeight: FontWeight.w600),
                onChanged: (_) {
                  if (erroNome != null) setDlg(() => erroNome = null);
                },
                decoration: InputDecoration(
                  labelText: 'Nome do PDF no IFS10 *',
                  labelStyle: TextStyle(color: c.accentSoft),
                  helperText: 'A extensão .pdf é mantida automaticamente.',
                  helperStyle: TextStyle(color: c.textMuted, fontSize: 11),
                  errorText: erroNome,
                  filled: true,
                  fillColor: c.inputBg,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: acimaRecomendado ? c.warning : c.accent,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.upload_file_rounded, size: 17),
            label: Text(acimaRecomendado ? 'Enviar mesmo assim' : 'Enviar PDF'),
            onPressed: () {
              if (ctrl.text.trim().isEmpty) {
                setDlg(() => erroNome = 'Informe um nome para o PDF.');
                return;
              }
              Navigator.pop(ctx, true);
            },
          ),
        ],
      ),
    ),
  );
  final nome = ctrl.text.trim();
  ctrl.dispose();
  if (confirmado != true || nome.isEmpty) return null;
  return nome;
}
