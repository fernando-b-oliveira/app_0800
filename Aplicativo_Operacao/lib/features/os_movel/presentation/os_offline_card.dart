import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/focus/modo_foco_controller.dart';
import '../../../core/storage/cofre_dispositivo_service.dart';
import '../../../core/storage/media_local_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/field_components.dart';
import '../domain/formatar_falha_campo.dart';
import '../domain/os_offline_models.dart';

class OsOfflineCard extends StatefulWidget {
  final OsOfflineRegistro registro;
  final bool aberta;
  final bool sincronizando;
  final VoidCallback onToggle;
  final ValueChanged<OsOfflineRegistro> onAtualizar;
  final VoidCallback onSincronizarAgora;
  final VoidCallback? onVincularOsReal;
  final VoidCallback onExcluir;
  final ValueChanged<String> onMsg;

  const OsOfflineCard({
    super.key,
    required this.registro,
    required this.aberta,
    this.sincronizando = false,
    required this.onToggle,
    required this.onAtualizar,
    required this.onSincronizarAgora,
    this.onVincularOsReal,
    required this.onExcluir,
    required this.onMsg,
  });

  @override
  State<OsOfflineCard> createState() => _OsOfflineCardState();
}

class _OsOfflineCardState extends State<OsOfflineCard> {
  final MediaLocalStore _mediaStore = MediaLocalStore();
  late final TextEditingController _dirCtrl;
  late final TextEditingController _relatoCtrl;
  final TextEditingController _falhaCtrl = TextEditingController();
  final TextEditingController _novaTarCtrl = TextEditingController();
  int _tarefaSelIdx = 0;

  @override
  void initState() {
    super.initState();
    _dirCtrl = TextEditingController(text: widget.registro.diretriz);
    _relatoCtrl = TextEditingController(text: widget.registro.relatoCampo);
  }

  @override
  void didUpdateWidget(covariant OsOfflineCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.registro.localId != widget.registro.localId) {
      _dirCtrl.text = widget.registro.diretriz;
      _relatoCtrl.text = widget.registro.relatoCampo;
    }
  }

  @override
  void dispose() {
    _dirCtrl.dispose();
    _relatoCtrl.dispose();
    _falhaCtrl.dispose();
    _novaTarCtrl.dispose();
    super.dispose();
  }

  OsOfflineRegistro get r => widget.registro;

  String _agoraHhMm() {
    final dt = DateTime.now();
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _capturarFotoOffline({required String destino, String tarefaLocalId = 'TAR_1'}) async {
    final c = FieldOpsColors.of(context);
    final fonte = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                destino == 'os' ? 'Foto Offline na OS (${r.localId})' : 'Foto Offline na Tarefa',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: c.textPrimary),
              ),
              const SizedBox(height: 6),
              ListTile(
                leading: Icon(Icons.camera_alt_rounded, color: c.accent),
                title: Text('Tirar foto com a câmera', style: TextStyle(color: c.textPrimary)),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              ListTile(
                leading: Icon(Icons.photo_library_rounded, color: c.success),
                title: Text('Escolher imagem da galeria', style: TextStyle(color: c.textPrimary)),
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

    try {
      final salva = await _mediaStore.preservarFotoOffline(
        arquivoOrigem: File(picked.path),
        chaveReferencia: '${r.localId}_$destino',
      );
      final novaFoto = FotoLocalPendente(
        idLocal: 'FOT_${DateTime.now().millisecondsSinceEpoch}',
        destino: destino,
        tarefaLocalId: tarefaLocalId,
        localPath: salva.caminhoPermanente,
        nomeArquivo: salva.nomeArquivo,
        shaHash: salva.hashDeterministico,
        tamanhoBytes: salva.tamanhoBytes,
        criadoEmIso: DateTime.now().toIso8601String(),
      );
      final lista = List<FotoLocalPendente>.from(r.fotos)..add(novaFoto);
      widget.onAtualizar(r.copyWith(fotos: lista));
      await HapticFeedback.lightImpact();
      widget.onMsg('📷 Foto salva no aparelho (${lista.length} anexada(s)). Subirá na sincronização.');
    } catch (e) {
      widget.onMsg('❌ Erro ao salvar foto offline: ${limparPrefixoException(e.toString())}');
    }
  }

  Future<void> _editarHorarioManual(String chave, String titulo) async {
    final c = FieldOpsColors.of(context);
    final ctrl = TextEditingController(text: r.pontos[chave] ?? _agoraHhMm());
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        title: Text('Horário: $titulo', style: TextStyle(color: c.textPrimary, fontSize: 15.5, fontWeight: FontWeight.w800)),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.datetime,
          style: TextStyle(color: c.textPrimary),
          decoration: const InputDecoration(
            labelText: 'HH:mm',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Salvar')),
        ],
      ),
    );
    ctrl.dispose();
    if (res == null || !ehHoraValida(res)) {
      if (res != null) widget.onMsg('Informe o horário no formato HH:mm (ex.: 08:30).');
      return;
    }
    final novosPts = Map<String, String>.from(r.pontos)..[chave] = res;
    final novosNt = Map<String, bool>.from(r.pontosNaoTem)..[chave] = false;
    final novosEd = Map<String, bool>.from(r.pontosEditadosManual)..[chave] = true;
    widget.onAtualizar(r.copyWith(pontos: novosPts, pontosNaoTem: novosNt, pontosEditadosManual: novosEd));
  }

  void _baterPontoAgora(String chave) {
    final hhmm = _agoraHhMm();
    final novosPts = Map<String, String>.from(r.pontos)..[chave] = hhmm;
    final novosNt = Map<String, bool>.from(r.pontosNaoTem)..[chave] = false;
    final novosBat = Map<String, String>.from(r.pontosBatidos)..[chave] = hhmm;
    final novosEd = Map<String, bool>.from(r.pontosEditadosManual)..[chave] = false;
    widget.onAtualizar(
      r.copyWith(
        pontos: novosPts,
        pontosNaoTem: novosNt,
        pontosBatidos: novosBat,
        pontosEditadosManual: novosEd,
      ),
    );
    HapticFeedback.selectionClick();
    widget.onMsg('🕒 Ponto registrado offline às $hhmm.');
  }

  String _montarTextoPreview() {
    return montarTextoFalhaCampo(
      tecnicoNome: r.tecnico.resourceId,
      is0800: r.modoAbertura == ModoAberturaOs.chamado0800,
      isAcomp: r.modoAbertura == ModoAberturaOs.acompEmergencial,
      dados0800: r.dados0800,
      dadosAcomp: r.dadosAcomp,
      pontos: r.pontos,
      pontosNaoTem: r.pontosNaoTem,
      pontosBatidos: r.pontosBatidos,
      pontosEditadosManual: r.pontosEditadosManual,
      relatoCampo: r.relatoCampo,
      semRelato: r.semRelato,
      falhaOriginal: r.obsInicial.trim().isNotEmpty ? r.obsInicial : r.diretriz,
    );
  }

  Future<void> _enviarTeamsOffline() async {
    final texto = removerObservacaoHorariosParaTeams(_montarTextoPreview());
    await Clipboard.setData(ClipboardData(text: texto));
    final caminhos = r.fotos.map((f) => f.localPath).where((p) => File(p).existsSync()).toList();
    final res = await CofreDispositivoService().compartilharParaTeams(
      texto: texto,
      caminhosFotos: caminhos,
      titulo: '${r.localId} · ${r.diretriz}',
    );
    if (res['ok'] == true) {
      widget.onMsg('📤 Teams aberto (${caminhos.length} foto(s) e texto copiado).');
    } else {
      widget.onMsg('📋 Texto copiado! (${res['erro'] ?? 'abra o Teams para colar'})');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final woRemota = r.checkpoint.remoteWoNo;
    final tarefas = r.tarefas.isNotEmpty
        ? r.tarefas
        : [
            TarefaOfflineLocal(
              localId: 'TAR_1',
              orderNo: 10,
              description: r.diretriz,
            ),
          ];
    final idxTar = _tarefaSelIdx.clamp(0, tarefas.length - 1);
    final tarAtual = tarefas[idxTar];
    final corBorda = r.finalizadaOffline ? c.success : c.warning;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: corBorda.withOpacity(0.85), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: widget.onToggle,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: corBorda.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(color: corBorda),
                          ),
                          child: Text(
                            woRemota != null
                                ? '⚠️ PARCIAL (#$woRemota) · ${r.checkpoint.etapaAtual}/${r.checkpoint.totalEtapas}'
                                : (r.finalizadaOffline
                                    ? '⚡ OS OFFLINE · PRONTA P/ SUBIR'
                                    : '⚡ OS OFFLINE · NÃO SINCRONIZADA'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: corBorda),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(widget.aberta ? Icons.expand_less : Icons.expand_more, color: c.textMuted),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    r.diretriz,
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${r.workTypeId.isEmpty ? 'Geral' : r.workTypeId} · ${r.site}/${r.orgCode} · ${r.fotos.length} foto(s) · ${tarefas.length} tarefa(s)',
                    style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                  ),
                  if ((r.checkpoint.ultimoErro ?? '').isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      '⚠️ ${r.checkpoint.ultimoErro!}',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c.danger),
                    ),
                  ],
                  if (widget.sincronizando && r.checkpoint.ultimaEtapaNome.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      r.checkpoint.ultimaEtapaNome,
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: c.accent),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: c.accent,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                          ),
                          onPressed: widget.sincronizando ? null : widget.onSincronizarAgora,
                          icon: widget.sincronizando
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.sync_rounded, size: 18),
                          label: Text(
                            widget.sincronizando ? 'Sincronizando...' : 'Sincronizar OS',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                    if (woRemota == null) ...[
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Excluir OS Offline local',
                        onPressed: widget.sincronizando ? null : widget.onExcluir,
                        icon: Icon(Icons.delete_outline_rounded, color: c.danger),
                      ),
                    ],
                  ],
                ),
                if (widget.onVincularOsReal != null && woRemota == null) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 42,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: c.success,
                        side: BorderSide(color: c.success.withOpacity(0.75)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                      ),
                      onPressed: widget.sincronizando ? null : widget.onVincularOsReal,
                      icon: const Icon(Icons.link_rounded, size: 18),
                      label: const Text(
                        'Vincular a uma OS Real que chegou',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (widget.aberta) ...[
            Divider(height: 1, color: c.borderSubtle),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _dirCtrl,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c.textPrimary),
                    decoration: const InputDecoration(
                      labelText: 'Diretriz / Título da OS',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) => widget.onAtualizar(r.copyWith(diretriz: v)),
                  ),
                  const SizedBox(height: 10),
                  if (r.modoAbertura == ModoAberturaOs.chamado0800) _buildCampos0800(c),
                  if (r.modoAbertura == ModoAberturaOs.acompEmergencial) _buildCamposAcomp(c),
                  const SizedBox(height: 10),
                  Text('4 Horários de Atendimento (Offline)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: c.accentSoft)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _chipPonto('saida', 'Saída', c),
                      _chipPonto('chegada', 'Chegada', c),
                      _chipPonto('inicioBo', 'Início Atend.', c),
                      _chipPonto('fim', 'Finalização', c),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _relatoCtrl,
                    maxLines: 3,
                    style: TextStyle(fontSize: 12.5, color: c.textPrimary),
                    decoration: const InputDecoration(
                      labelText: 'Relato / Descrição do Atendimento',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) => widget.onAtualizar(r.copyWith(relatoCampo: v, semRelato: false)),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _capturarFotoOffline(destino: 'os'),
                          icon: const Icon(Icons.add_a_photo_rounded, size: 17),
                          label: Text(
                            'Foto na OS (${r.fotos.where((f) => f.destino == 'os').length})',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _enviarTeamsOffline,
                          icon: const Icon(Icons.share_rounded, size: 17),
                          label: const Text('Teams (Offline)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ],
                  ),
                  if (r.fotos.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 70,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: r.fotos.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (_, idx) {
                          final f = r.fotos[idx];
                          final arq = File(f.localPath);
                          return Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: arq.existsSync()
                                    ? Image.file(arq, width: 70, height: 70, fit: BoxFit.cover)
                                    : Container(
                                        width: 70,
                                        height: 70,
                                        color: c.surfaceAlt,
                                        child: Icon(Icons.image_not_supported, color: c.textMuted),
                                      ),
                              ),
                              Positioned(
                                right: 2,
                                top: 2,
                                child: GestureDetector(
                                  onTap: () {
                                    final nov = List<FotoLocalPendente>.from(r.fotos)..removeAt(idx);
                                    widget.onAtualizar(r.copyWith(fotos: nov));
                                  },
                                  child: CircleAvatar(
                                    radius: 10,
                                    backgroundColor: c.danger,
                                    child: const Icon(Icons.close, size: 12, color: Colors.white),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: c.surfaceAlt,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: c.borderSubtle),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Tarefas & Falhas p/ Painel (Offline)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: c.warning)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _novaTarCtrl,
                                style: TextStyle(fontSize: 12, color: c.textPrimary),
                                decoration: const InputDecoration(
                                  hintText: 'Nova tarefa extra...',
                                  isDense: true,
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            IconButton(
                              tooltip: 'Adicionar tarefa offline',
                              onPressed: () {
                                final d = _novaTarCtrl.text.trim();
                                if (d.isEmpty) return;
                                final nov = List<TarefaOfflineLocal>.from(tarefas)
                                  ..add(TarefaOfflineLocal(
                                    localId: 'TAR_${DateTime.now().millisecondsSinceEpoch}',
                                    orderNo: (tarefas.length + 1) * 10,
                                    description: d,
                                  ));
                                _novaTarCtrl.clear();
                                setState(() => _tarefaSelIdx = nov.length - 1);
                                widget.onAtualizar(r.copyWith(tarefas: nov));
                              },
                              icon: Icon(Icons.add_circle_rounded, color: c.accent),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<int>(
                          value: idxTar,
                          isExpanded: true,
                          dropdownColor: c.surface,
                          items: [
                            for (var i = 0; i < tarefas.length; i++)
                              DropdownMenuItem(
                                value: i,
                                child: Text('Tar. #${tarefas[i].orderNo} · ${tarefas[i].description}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _tarefaSelIdx = v);
                          },
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _falhaCtrl,
                                style: TextStyle(fontSize: 12, color: c.textPrimary),
                                decoration: const InputDecoration(
                                  hintText: 'Apontar falha p/ painel nesta tarefa...',
                                  isDense: true,
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            ElevatedButton(
                              onPressed: () {
                                final fTxt = _falhaCtrl.text.trim();
                                if (fTxt.isEmpty) return;
                                final nov = List<TarefaOfflineLocal>.from(tarefas);
                                final comb = formatarNotaInspecaoPainel([...tarAtual.falhasPainel, fTxt]);
                                nov[idxTar] = tarAtual.copyWith(falhasPainel: extrairLinhasFalhaNotaInspecao(comb));
                                _falhaCtrl.clear();
                                widget.onAtualizar(r.copyWith(tarefas: nov));
                              },
                              child: const Text('+'),
                            ),
                          ],
                        ),
                        if (tarAtual.falhasPainel.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              for (var fi = 0; fi < tarAtual.falhasPainel.length; fi++)
                                Chip(
                                  label: Text(tarAtual.falhasPainel[fi], style: const TextStyle(fontSize: 11)),
                                  onDeleted: () {
                                    final nov = List<TarefaOfflineLocal>.from(tarefas);
                                    final fList = List<String>.from(tarAtual.falhasPainel)..removeAt(fi);
                                    nov[idxTar] = tarAtual.copyWith(falhasPainel: fList);
                                    widget.onAtualizar(r.copyWith(tarefas: nov));
                                  },
                                ),
                            ],
                          ),
                        ],
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => _capturarFotoOffline(destino: 'tarefa', tarefaLocalId: tarAtual.localId),
                            icon: const Icon(Icons.photo_camera_outlined, size: 16),
                            label: Text(
                              'Anexar Foto na Tarefa (${r.fotos.where((f) => f.destino == 'tarefa' && f.tarefaLocalId == tarAtual.localId).length})',
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 46,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: r.finalizadaOffline ? c.surfaceElevated : c.success,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () {
                        final pronto = !r.finalizadaOffline;
                        widget.onAtualizar(r.copyWith(finalizadaOffline: pronto));
                        widget.onMsg(
                          pronto
                              ? '✅ OS Offline marcada como Concluída! Ao clicar em Sincronizar OS, irá direto para WORKDONE.'
                              : 'OS Offline retornada para edição em andamento.',
                        );
                      },
                      icon: Icon(r.finalizadaOffline ? Icons.edit_note_rounded : Icons.check_circle_outline_rounded),
                      label: Text(
                        r.finalizadaOffline
                            ? 'Finalizada Offline (Toque p/ Reabrir Edição)'
                            : 'Finalizar Offline (Pronta p/ WORKDONE)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  FieldTechnicalDetailsTile(
                    title: 'Detalhes técnicos da OS Offline',
                    items: {
                      'ID Local': r.localId,
                      'Site/Org': '${r.site}/${r.orgCode}',
                      if (woRemota != null) 'OS IFS': '#$woRemota',
                      'Checkpoint': '${r.checkpoint.etapaAtual}/${r.checkpoint.totalEtapas}',
                    },
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _chipPonto(String chave, String label, FieldOpsColors c) {
    final val = r.pontos[chave] ?? '';
    return ActionChip(
      backgroundColor: val.isNotEmpty ? c.success.withOpacity(0.18) : c.inputBg,
      side: BorderSide(color: val.isNotEmpty ? c.success : c.borderSubtle),
      avatar: Icon(val.isNotEmpty ? Icons.check_circle : Icons.schedule, size: 15, color: val.isNotEmpty ? c.success : c.textMuted),
      label: GestureDetector(
        onLongPress: () => _editarHorarioManual(chave, label),
        child: Text(
          val.isNotEmpty ? '$label: $val' : '$label (Bater)',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c.textPrimary),
        ),
      ),
      onPressed: () => _baterPontoAgora(chave),
    );
  }

  Widget _buildCampos0800(FieldOpsColors c) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: TextFormField(
                initialValue: (r.dados0800['cliente'] ?? '').toString(),
                style: TextStyle(fontSize: 12, color: c.textPrimary),
                decoration: const InputDecoration(labelText: 'Cliente / Endereço', isDense: true, border: OutlineInputBorder()),
                onChanged: (v) {
                  final d = Map<String, dynamic>.from(r.dados0800)..['cliente'] = v;
                  widget.onAtualizar(r.copyWith(dados0800: d));
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<String>(
                value: kOcorrencias0800.contains(r.dados0800['ocorrencia'])
                    ? r.dados0800['ocorrencia'].toString()
                    : kOcorrencias0800.first,
                isExpanded: true,
                dropdownColor: c.surface,
                decoration: const InputDecoration(labelText: 'Ocorrência', isDense: true, border: OutlineInputBorder()),
                items: kOcorrencias0800
                    .map((o) => DropdownMenuItem(
                          value: o,
                          child: Text(o, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v == null) return;
                  final d = Map<String, dynamic>.from(r.dados0800)..['ocorrencia'] = v;
                  widget.onAtualizar(r.copyWith(dados0800: d));
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCamposAcomp(FieldOpsColors c) {
    return TextFormField(
      initialValue: (r.dadosAcomp['endereco'] ?? '').toString(),
      style: TextStyle(fontSize: 12, color: c.textPrimary),
      decoration: const InputDecoration(labelText: 'Endereço do Acompanhamento', isDense: true, border: OutlineInputBorder()),
      onChanged: (v) {
        final d = Map<String, dynamic>.from(r.dadosAcomp)..['endereco'] = v;
        widget.onAtualizar(r.copyWith(dadosAcomp: d));
      },
    );
  }
}
