import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/focus/modo_foco_controller.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/network/ifs_error.dart';
import '../../../core/storage/cofre_dispositivo_service.dart';
import '../../../core/storage/media_local_store.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/sync/sync_job.dart';
import '../../../core/theme/app_theme.dart';
import '../data/os_movel_service.dart';
import '../domain/formatar_falha_campo.dart';

/// Bloco reutilizável para apontar falhas e anexar fotos diretamente em qualquer tarefa (`JtTask`).
/// Envia texto limpo (1 falha por linha) para `JtTask.InspectionNote` e fotos em `LuName: 'JtTask'`
/// (`TASK_SEQ=<TaskSeq>^`), alimentando automaticamente a Triagem de Falhas (`🔍 Triar Falhas`)
/// do painel desktop (`Extensao_IFS2`).
class BlocoFalhaTarefaPainel extends StatefulWidget {
  final int woNo;
  final int taskSeq;
  final String estacaoTag;
  final bool habilitado;
  final List<String> falhas;
  final List<FotoMovelAnexada> fotos;
  final OsMovelService service;
  final String tecnicoNome;
  final SyncEngine? syncEngine;
  final ValueChanged<List<String>> onFalhasAlteradas;
  final ValueChanged<FotoMovelAnexada> onFotoAnexada;
  final ValueChanged<String> onMsg;

  const BlocoFalhaTarefaPainel({
    super.key,
    required this.woNo,
    required this.taskSeq,
    this.estacaoTag = '',
    this.habilitado = true,
    required this.falhas,
    required this.fotos,
    required this.service,
    this.tecnicoNome = '',
    this.syncEngine,
    required this.onFalhasAlteradas,
    required this.onFotoAnexada,
    required this.onMsg,
  });

  @override
  State<BlocoFalhaTarefaPainel> createState() => _BlocoFalhaTarefaPainelState();
}

class _BlocoFalhaTarefaPainelState extends State<BlocoFalhaTarefaPainel> {
  final TextEditingController _ctrl = TextEditingController();
  bool _enviandoFalha = false;
  bool _enviandoFoto = false;

  static const List<String> _atalhosFalha = [
    'Vazamento de gás',
    'Manômetro sem leitura',
    'Transmissor sem sinal',
    'Válvula com falha',
    'Bateria baixa CV',
    'Termômetro avariado',
  ];

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _sincronizarNotaNoIfs(List<String> lista) async {
    final textoNota = formatarNotaInspecaoPainel(lista);
    await widget.service.gravarNotaInspecaoNoIfs(
      taskSeq: widget.taskSeq,
      nota: textoNota,
    );
  }

  Future<void> _enfileirarNotaOffline(
    List<String> lista,
    Object e, {
    bool removida = false,
  }) async {
    AppLogger.i.warn(
      'BlocoFalhaTarefa',
      'Nota da tarefa #${widget.taskSeq} mantida offline',
      erro: e,
    );
    final textoNota = formatarNotaInspecaoPainel(lista);
    if (widget.syncEngine != null &&
        erroRecuperavelOffline(e) &&
        widget.taskSeq > 0) {
      await widget.syncEngine!.enfileirar(
        SyncJob(
          id: 'NOTA_${widget.woNo}_${widget.taskSeq}_${DateTime.now().millisecondsSinceEpoch}',
          idempotencyKey: 'NOTA_${widget.woNo}_${widget.taskSeq}',
          tipo: SyncJobTipo.notaInspecaoTarefa,
          chaveAlvo: 'WO_${widget.woNo}',
          descricaoHumana:
              'Falha p/ Painel · OS #${widget.woNo} · Tar. #${widget.taskSeq}',
          payload: {'taskSeq': widget.taskSeq, 'nota': textoNota},
          criadoEmIso: DateTime.now().toIso8601String(),
        ),
      );
      widget.onMsg(
        removida
            ? '📥 Remoção da falha salva na fila de sincronização.'
            : '📥 Falha salva na fila de sincronização.',
      );
      return;
    }
    widget.onMsg(
      removida
          ? '💾 Remoção salva localmente (${limparPrefixoException(e.toString())}).'
          : '💾 Falha salva no aparelho (${limparPrefixoException(e.toString())}). Será sincronizada ao concluir.',
    );
  }

  Future<void> _adicionarFalha() async {
    if (!widget.habilitado || _enviandoFalha) return;
    final textoRaw = _ctrl.text.trim();
    if (textoRaw.isEmpty) {
      widget.onMsg('Descreva a falha encontrada antes de apontar.');
      return;
    }

    final combinada = formatarNotaInspecaoPainel([...widget.falhas, textoRaw]);
    final novaLista = extrairLinhasFalhaNotaInspecao(combinada);
    widget.onFalhasAlteradas(novaLista);
    _ctrl.clear();

    setState(() => _enviandoFalha = true);
    try {
      await _sincronizarNotaNoIfs(novaLista);
      await CofreDispositivoService().registrarEvento(
        modulo: 'os_movel',
        tipo: 'FALHA_PAINEL_TAREFA',
        titulo: 'Falha p/ Painel · Tar. ${widget.taskSeq}',
        subtitulo: textoRaw,
        status: 'ok',
        referencia: 'OS #${widget.woNo}',
        usuarioOverride: widget.tecnicoNome,
        detalhes: {
          'woNo': widget.woNo,
          'taskSeq': widget.taskSeq,
          if (widget.estacaoTag.isNotEmpty) 'mchCode': widget.estacaoTag,
          'inspectionNote': combinada,
        },
      );
      await HapticFeedback.mediumImpact();
      widget.onMsg(
        '✅ Falha registrada na Tarefa #${widget.taskSeq} para triagem no painel!',
      );
    } catch (e) {
      await _enfileirarNotaOffline(novaLista, e);
    } finally {
      if (mounted) setState(() => _enviandoFalha = false);
    }
  }

  Future<void> _removerFalha(int idx) async {
    if (!widget.habilitado || _enviandoFalha) return;
    final novaLista = List<String>.from(widget.falhas)..removeAt(idx);
    widget.onFalhasAlteradas(novaLista);
    setState(() => _enviandoFalha = true);
    try {
      await _sincronizarNotaNoIfs(novaLista);
      widget.onMsg(
        novaLista.isEmpty
            ? 'Falhas limpas da Tarefa #${widget.taskSeq}.'
            : 'Falha removida da Tarefa #${widget.taskSeq}.',
      );
    } catch (e) {
      await _enfileirarNotaOffline(novaLista, e, removida: true);
    } finally {
      if (mounted) setState(() => _enviandoFalha = false);
    }
  }

  Future<void> _tirarOuEscolherFoto() async {
    if (!widget.habilitado || _enviandoFoto) return;
    final c = FieldOpsColors.of(context);
    final fonte = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: c.border,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              Text(
                'Anexar Foto na Tarefa #${widget.taskSeq}',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: c.textPrimary),
              ),
              const SizedBox(height: 4),
              Text(
                'Vincula direto na JtTask (aparece na Triagem do Painel)',
                style: TextStyle(fontSize: 11, color: c.textMuted),
              ),
              const SizedBox(height: 6),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: c.accent.withOpacity(0.18),
                  child: Icon(Icons.camera_alt_rounded, color: c.accent),
                ),
                title: Text('Tirar foto com a câmera', style: TextStyle(fontWeight: FontWeight.w700, color: c.textPrimary)),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: c.success.withOpacity(0.18),
                  child: Icon(Icons.photo_library_rounded, color: c.success),
                ),
                title: Text('Escolher imagem da galeria', style: TextStyle(fontWeight: FontWeight.w700, color: c.textPrimary)),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );
    if (fonte == null) return;
    await ModoFocoController.instance.suprimirProximoPip();
    final picked = await ImagePicker().pickImage(source: fonte, imageQuality: 82);
    if (picked == null) return;

    setState(() => _enviandoFoto = true);
    try {
      widget.onMsg('📷 Anexando foto na Tarefa #${widget.taskSeq}...');
      final f = await widget.service.enviarFotoParaTarefaRota(
        woNo: widget.woNo,
        taskSeq: widget.taskSeq,
        file: File(picked.path),
      );
      widget.onFotoAnexada(f);
      await CofreDispositivoService().registrarEvento(
        modulo: 'os_movel',
        tipo: 'TAREFA_FOTO_ANEXADA',
        titulo: 'Foto #${f.itemId} · Tarefa #${widget.taskSeq}',
        subtitulo: 'Vinculada na JtTask (OS #${widget.woNo})',
        status: 'ok',
        referencia: 'OS #${widget.woNo}',
        usuarioOverride: widget.tecnicoNome,
        detalhes: {
          'woNo': widget.woNo,
          'taskSeq': widget.taskSeq,
          'fotoItemId': f.itemId,
          'fotoNome': f.nome,
          'temFoto': true,
        },
      );
      await HapticFeedback.mediumImpact();
      widget.onMsg('✅ Foto #${f.itemId} anexada à Tarefa #${widget.taskSeq}!');
    } catch (e) {
      AppLogger.i.warn('BlocoFalhaTarefa', 'Foto da tarefa #${widget.taskSeq} não enviada online', erro: e);
      if (widget.syncEngine != null && erroRecuperavelOffline(e)) {
        try {
          final salva = await MediaLocalStore().preservarFotoOffline(
            arquivoOrigem: File(picked.path),
            chaveReferencia: 'WO${widget.woNo}_T${widget.taskSeq}',
          );
          final localFoto = FotoMovelAnexada(
            itemId: 0,
            nome: salva.nomeArquivo,
            localPath: salva.caminhoPermanente,
          );
          widget.onFotoAnexada(localFoto);
          await widget.syncEngine!.enfileirar(
            SyncJob(
              id: 'FT_${widget.woNo}_${widget.taskSeq}_${DateTime.now().millisecondsSinceEpoch}',
              idempotencyKey: 'FOTOTAR_${widget.woNo}_${widget.taskSeq}_${salva.hashDeterministico}',
              tipo: SyncJobTipo.fotoTarefa,
              chaveAlvo: 'WO_${widget.woNo}',
              descricaoHumana: 'Foto tarefa #${widget.taskSeq} (OS #${widget.woNo})',
              payload: {
                'woNo': widget.woNo,
                'taskSeq': widget.taskSeq,
                'localPath': salva.caminhoPermanente,
                'hash': salva.hashDeterministico,
              },
              criadoEmIso: DateTime.now().toIso8601String(),
            ),
          );
          await HapticFeedback.mediumImpact();
          widget.onMsg('📥 Foto salva offline (${salva.nomeArquivo}). Será enviada ao sincronizar.');
          return;
        } catch (errLocal) {
          AppLogger.i.error('BlocoFalhaTarefa', 'Falha ao preservar foto offline', erro: errLocal);
        }
      }
      widget.onMsg('❌ Erro ao enviar foto da tarefa: ${limparPrefixoException(e.toString())}');
    } finally {
      if (mounted) setState(() => _enviandoFoto = false);
    }
  }

  void _abrirPreviewFoto(FotoMovelAnexada f) {
    final path = f.localPath;
    if (path == null || !File(path).existsSync()) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(14),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            InteractiveViewer(
              child: Image.file(File(path), fit: BoxFit.contain),
            ),
            IconButton(
              onPressed: () => Navigator.pop(ctx),
              icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final hab = widget.habilitado;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: c.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: widget.falhas.isNotEmpty
              ? c.warning.withOpacity(0.7)
              : c.borderSubtle,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.report_problem_outlined, size: 16, color: c.warning),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Apontar Falha p/ Painel & Foto na Tarefa (opcional)',
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: c.warning),
                ),
              ),
              if (widget.falhas.isNotEmpty || widget.fotos.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: c.warning.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '${widget.falhas.length} falha(s) · ${widget.fotos.length} foto(s)',
                    style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: c.warning),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Só preencha se houver problema no local. Cada falha cai pronta na Triagem do painel.',
            style: TextStyle(fontSize: 10.5, color: c.textMuted),
          ),
          if (widget.falhas.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (var i = 0; i < widget.falhas.length; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 5),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: c.warning.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: c.warning.withOpacity(0.45)),
                ),
                child: Row(
                  children: [
                    Text('${i + 1}. ', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: c.warning)),
                    Expanded(
                      child: Text(
                        widget.falhas[i],
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.textPrimary),
                      ),
                    ),
                    if (hab)
                      InkWell(
                        onTap: _enviandoFalha ? null : () => _removerFalha(i),
                        child: Padding(
                          padding: const EdgeInsets.all(2),
                          child: Icon(Icons.close_rounded, size: 16, color: c.danger),
                        ),
                      ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 7),
          AbsorbPointer(
            absorbing: !hab,
            child: Opacity(
              opacity: hab ? 1 : 0.48,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _atalhosFalha.map((s) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 5),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(99),
                            onTap: () {
                              final atual = _ctrl.text.trim();
                              _ctrl.text = atual.isEmpty ? s : '$atual $s';
                              _ctrl.selection = TextSelection.fromPosition(
                                TextPosition(offset: _ctrl.text.length),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: c.chipBg,
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(color: c.borderSubtle),
                              ),
                              child: Text(
                                '+ $s',
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: c.accentSoft),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 7),
                  TextField(
                    controller: _ctrl,
                    maxLines: 2,
                    minLines: 1,
                    style: TextStyle(fontSize: 12.5, color: c.textPrimary),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Ex: Transmissor diferencial do tramo A desligado',
                      hintStyle: TextStyle(fontSize: 11.5, color: c.textMuted),
                      filled: true,
                      fillColor: c.inputBg,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(9)),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(9),
                        borderSide: BorderSide(color: c.borderSubtle),
                      ),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: c.warning,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                          ),
                          onPressed: _enviandoFalha ? null : _adicionarFalha,
                          icon: _enviandoFalha
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.add_alert_rounded, size: 15),
                          label: const Text(
                            'Apontar Falha p/ Painel',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: c.accentSoft,
                            side: BorderSide(color: c.accent.withOpacity(0.75)),
                            padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                          ),
                          onPressed: _enviandoFoto ? null : _tirarOuEscolherFoto,
                          icon: _enviandoFoto
                              ? SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
                                )
                              : const Icon(Icons.add_a_photo_rounded, size: 15),
                          label: Text(
                            widget.fotos.isNotEmpty
                                ? 'Foto Tarefa (${widget.fotos.length})'
                                : 'Foto na Tarefa',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (widget.fotos.isNotEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 54,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: widget.fotos.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (_, idx) {
                  final f = widget.fotos[idx];
                  if (f.localPath != null && File(f.localPath!).existsSync()) {
                    return GestureDetector(
                      onTap: () => _abrirPreviewFoto(f),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Stack(
                          alignment: Alignment.bottomCenter,
                          children: [
                            Image.file(File(f.localPath!), width: 54, height: 54, fit: BoxFit.cover),
                            Container(
                              width: 54,
                              color: Colors.black54,
                              child: Text(
                                '#${f.itemId}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 9, color: Colors.white, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  return Chip(
                    label: Text('Foto #${f.itemId}', style: const TextStyle(fontSize: 10.5)),
                    visualDensity: VisualDensity.compact,
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}
