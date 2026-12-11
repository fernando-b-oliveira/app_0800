import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/focus/modo_foco_controller.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/storage/media_local_store.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/sync/sync_job.dart';
import '../../../core/theme/app_theme.dart';
import '../data/lacres_ifs_service.dart';
import '../data/trocas_lacre_store.dart';
import '../domain/lacre_regras.dart';
import '../domain/troca_lacre.dart';

/// Contexto da tarefa onde o lacre é trocado.
class ContextoLacre {
  final int woNo;
  final int taskSeq;
  final String contract;
  final String objetoTarefa;
  final String usuario;
  final SyncEngine? syncEngine;
  const ContextoLacre({
    required this.woNo,
    required this.taskSeq,
    required this.contract,
    required this.objetoTarefa,
    required this.usuario,
    required this.syncEngine,
  });
}

const MethodChannel _kCanalCameraNativaLacre = MethodChannel('br.com.msgas.placas/camera');

Future<File?> _capturarFotoNativaOuPicker(ContextoLacre ctx) async {
  await ModoFocoController.instance.suprimirProximoPip();
  try {
    final b64 = await _kCanalCameraNativaLacre.invokeMethod<String>('tirarFotoCameraNativa');
    if (b64 != null && b64.trim().isNotEmpty) {
      final limpo = b64.contains(',') ? b64.split(',').last : b64;
      final bytes = base64Decode(limpo.trim());
      if (bytes.isNotEmpty) {
        final tmp = File(
          '${Directory.systemTemp.path}/lacre_${ctx.woNo}_${ctx.taskSeq}_${DateTime.now().millisecondsSinceEpoch}.jpg',
        );
        await tmp.writeAsBytes(bytes, flush: true);
        return tmp;
      }
    }
    return null;
  } on MissingPluginException catch (e) {
    AppLogger.i.debug('TrocaLacre', 'Canal câmera nativa indisponível; usando ImagePicker', erro: e);
  } on Object catch (e) {
    AppLogger.i.warn('TrocaLacre', 'Falha câmera nativa no lacre; fallback ImagePicker', erro: e);
  }
  await ModoFocoController.instance.suprimirProximoPip();
  final picked = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 82);
  if (picked == null) return null;
  return File(picked.path);
}

/// Foto: câmera → cópia permanente → fila `fotoTarefa` (envia online na hora ou quando voltar o sinal).
Future<File?> tirarFotoLacre(ContextoLacre ctx, String rotulo) async {
  final origem = await _capturarFotoNativaOuPicker(ctx);
  if (origem == null) return null;
  final salva = await MediaLocalStore().preservarFotoOffline(
    arquivoOrigem: origem,
    chaveReferencia: 'WO${ctx.woNo}_T${ctx.taskSeq}_LACRE',
  );
  if (origem.path.contains('${Directory.systemTemp.path}${Platform.pathSeparator}lacre_')) {
    try {
      if (await origem.exists()) await origem.delete();
    } on Object catch (e) {
      AppLogger.i.debug('TrocaLacre', 'Falha ao limpar arquivo temporário da foto', erro: e);
    }
  }
  // Fica guardada no aparelho; sobe para a TAREFA só na conclusão, depois das fotos de falha.
  await TrocasLacreStore().guardarFoto(ctx.woNo, ctx.taskSeq, {
    'localPath': salva.caminhoPermanente,
    'hash': salva.hashDeterministico,
    'rotulo': rotulo,
  });
  return File(salva.caminhoPermanente);
}

/// Na conclusão: enfileira as fotos do lacre por último (fila `fotoTarefa`, ordem de criação),
/// disparando o sync sem bloquear a UI (`timeout 45s` removido para evitar travamento da tela).
Future<void> enfileirarFotosLacre(ContextoLacre ctx) async {
  final store = TrocasLacreStore();
  final fotos = await store.fotosPendentes(ctx.woNo, ctx.taskSeq);
  if (fotos.isEmpty || ctx.syncEngine == null) return;
  for (final f in fotos) {
    await ctx.syncEngine!.enfileirar(SyncJob(
      id: 'FTL_${ctx.woNo}_${ctx.taskSeq}_${f['hash']}',
      idempotencyKey: 'FOTOTAR_${ctx.woNo}_${ctx.taskSeq}_${f['hash']}',
      tipo: SyncJobTipo.fotoTarefa,
      chaveAlvo: 'WO_${ctx.woNo}',
      descricaoHumana: '${f['rotulo'] ?? 'Foto lacre'} · tarefa #${ctx.taskSeq} (OS #${ctx.woNo})',
      payload: {'woNo': ctx.woNo, 'taskSeq': ctx.taskSeq, 'localPath': f['localPath'], 'hash': f['hash']},
      criadoEmIso: DateTime.now().toIso8601String(),
    ));
  }
  await store.limparFotos(ctx.woNo, ctx.taskSeq);
  // Sobe em segundo plano sem travar a transição de conclusão na tela.
  unawaited(
    ctx.syncEngine!.sincronizarPendentes(
      filtrarChaveAlvo: 'WO_${ctx.woNo}',
      ignorarBackoff: true,
    ),
  );
}

Future<TrocaLacre?> abrirTrocaLacreSheet(BuildContext context, ContextoLacre ctx, {LacresIfsService? service}) =>
    showModalBottomSheet<TrocaLacre>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => TrocaLacreSheet(ctx: ctx, service: service ?? LacresIfsService()),
    );

/// Fluxo curto: equipamento → 2 fotos → número → Confirmar → checklist por etapa.
class TrocaLacreSheet extends StatefulWidget {
  final ContextoLacre ctx;
  final LacresIfsService service;
  const TrocaLacreSheet({super.key, required this.ctx, required this.service});

  @override
  State<TrocaLacreSheet> createState() => _TrocaLacreSheetState();
}

class _TrocaLacreSheetState extends State<TrocaLacreSheet> {
  final _numero = TextEditingController();
  final _store = TrocasLacreStore();
  List<EquipamentoLacre>? _equips;
  bool _semSinal = false;
  EquipamentoLacre? _equip;
  LacreAtivo? _antigo;
  TipoLacre _tipo = TipoLacre.meia;
  File? _fotoAntigo;
  File? _fotoNovo;
  String? _erro;
  bool _enviando = false;
  TrocaLacre? _resultado;

  ContextoLacre get ctx => widget.ctx;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _numero.dispose();
    super.dispose();
  }

  Future<void> _carregar() async {
    try {
      final l = await widget.service.equipamentosComLacres(ctx.objetoTarefa).timeout(const Duration(seconds: 20));
      if (!mounted) return;
      setState(() => _equips = l.isNotEmpty ? l : [EquipamentoLacre(mchCode: ctx.objetoTarefa, nome: 'Objeto da tarefa')]);
      if (_equips!.length == 1) _escolher(_equips!.first);
    } on Object {
      if (!mounted) return;
      setState(() {
        _semSinal = true;
        _equips = [EquipamentoLacre(mchCode: ctx.objetoTarefa, nome: 'Objeto da tarefa (sem sinal)')];
      });
      _escolher(_equips!.first);
    }
  }

  void _escolher(EquipamentoLacre e) => setState(() {
        _equip = e;
        _antigo = e.lacres.isNotEmpty ? e.lacres.first : null;
        _tipo = sugerirTipoLacre(atual: _antigo?.tipo, mchType: e.mchType, nomeEquip: e.nome);
        _erro = null;
      });

  Future<void> _foto(bool antigo) async {
    try {
      final f = await tirarFotoLacre(ctx, antigo ? 'Foto lacre ANTIGO' : 'Foto lacre NOVO');
      if (f != null && mounted) setState(() => antigo ? _fotoAntigo = f : _fotoNovo = f);
    } on Object catch (e) {
      if (mounted) setState(() => _erro = 'Não consegui salvar a foto: $e');
    }
  }

  Future<void> _confirmar() async {
    final equip = _equip;
    final numero = _numero.text.trim();
    final erroNum = validarNumeroLacre(numero);
    final faltaFoto = _fotoNovo == null || (_antigo != null && _fotoAntigo == null);
    setState(() => _erro = equip == null
        ? 'Escolha o equipamento.'
        : erroNum ?? (faltaFoto ? 'Tire a foto do lacre antigo e do novo.' : null));
    if (_erro != null || equip == null) return;
    if (ctx.syncEngine == null) {
      setState(() => _erro = 'Fila offline indisponível nesta tela.');
      return;
    }
    setState(() => _enviando = true);
    try {
      var posseAnterior = '';
      if (!_semSinal) {
        try {
          final bloqueio = await widget.service
              .conferirLacreNovo(_tipo, numero, equipamento: equip.mchCode)
              .timeout(const Duration(seconds: 15));
          if (bloqueio != null) {
            setState(() => _erro = bloqueio);
            return;
          }
        } on TimeoutException {
          // sem sinal: segue para a fila; o IFS confere no envio.
        } on SocketException {
          // idem
        }
        // CA-71: lacre na posse de outro técnico → pergunta e transfere antes da baixa.
        var posse = '';
        try {
          posse = await widget.service.posseDoLacreNovo(_tipo, numero).timeout(const Duration(seconds: 15));
        } on Object {
          posse = ''; // sem sinal/sem permissão de leitura: segue como hoje
        }
        final destino = localEstoqueLacre(_tipo, ctx.usuario);
        if (precisaTransferirPosse(posse, destino)) {
          if (!mounted) return;
          final sim = await showDialog<bool>(
            context: context,
            builder: (dctx) => AlertDialog(
              title: const Text('Lacre de outro técnico'),
              content: Text('O lacre ${_tipo.rotulo} nº $numero está na posse de $posse.\n\n'
                  'Tirar da posse de $posse e passar para você ($destino)?\n'
                  'Isso fica registrado nas Notas Livres da OS.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(dctx, false), child: const Text('Não')),
                FilledButton(onPressed: () => Navigator.pop(dctx, true), child: const Text('Sim, passar para mim')),
              ],
            ),
          );
          if (sim != true) {
            setState(() => _erro = 'Lacre nº $numero está com $posse. Confira o número ou aceite a transferência.');
            return;
          }
          posseAnterior = posse;
        }
      }
      final troca = TrocaLacre(
        id: 'LACRE_${ctx.woNo}_${ctx.taskSeq}_${_tipo.name}_$numero',
        woNo: ctx.woNo,
        taskSeq: ctx.taskSeq,
        contract: ctx.contract,
        equipamento: equip.mchCode,
        equipamentoNome: equip.nome,
        posseAnterior: posseAnterior,
        antigoMchCode: _antigo?.mchCode ?? '',
        tipo: _tipo,
        novoSerial: numero,
        usuario: ctx.usuario,
        criadoEmIso: DateTime.now().toIso8601String(),
      );
      await _store.salvar(troca);
      await ctx.syncEngine!.enfileirar(SyncJob(
        id: '${troca.id}_${DateTime.now().millisecondsSinceEpoch}',
        idempotencyKey: troca.id,
        tipo: SyncJobTipo.trocaLacre,
        chaveAlvo: 'WO_${ctx.woNo}',
        descricaoHumana: 'Troca de lacre ${_tipo.rotulo} nº $numero em ${equip.mchCode} (OS #${ctx.woNo})',
        payload: {'trocaId': troca.id, 'troca': troca.toJson()},
        criadoEmIso: troca.criadoEmIso,
      ));
      await HapticFeedback.mediumImpact();
      try {
        await ctx.syncEngine!
            .sincronizarPendentes(filtrarChaveAlvo: 'WO_${ctx.woNo}', ignorarBackoff: true)
            .timeout(const Duration(seconds: 90));
      } on Object {
        // segue na fila
      }
      // Se já havia sincronização rodando, o job roda logo depois: relê o estado salvo por até ~30 s.
      var atual = await _store.porId(troca.id) ?? troca;
      for (var i = 0; i < 15 && mounted && atual.status(EtapaLacre.nota) == StatusEtapaLacre.pendente && !atual.comErro; i++) {
        await Future<void>.delayed(const Duration(seconds: 2));
        unawaited(ctx.syncEngine!.sincronizarPendentes(filtrarChaveAlvo: 'WO_${ctx.woNo}', ignorarBackoff: true));
        atual = await _store.porId(troca.id) ?? atual;
      }
      if (mounted) setState(() => _resultado = atual);
    } on Object catch (e) {
      if (mounted) setState(() => _erro = '$e');
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final titulo = TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: c.textPrimary);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
        child: _resultado != null ? _checklist(c, _resultado!) : _formulario(c, titulo),
      ),
    );
  }

  Widget _formulario(FieldOpsColors c, TextStyle titulo) {
    final equips = _equips;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('🔒 Trocar lacre · OS #${ctx.woNo}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
        if (_semSinal)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Sem sinal: a troca vai para a fila e o IFS confere no envio.',
                style: TextStyle(fontSize: 11.5, color: c.warning, fontWeight: FontWeight.w700)),
          ),
        const SizedBox(height: 12),
        Text('1. Equipamento', style: titulo),
        const SizedBox(height: 6),
        if (equips == null)
          const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()))
        else
          ...equips.take(12).map((e) => Card(
                margin: const EdgeInsets.only(bottom: 6),
                color: _equip?.mchCode == e.mchCode ? c.accent.withOpacity(0.18) : null,
                child: ListTile(
                  dense: true,
                  leading: Icon(e.lacres.isNotEmpty ? Icons.star_rounded : Icons.settings_input_component_rounded,
                      color: e.lacres.isNotEmpty ? c.warning : c.textMuted),
                  title: Text(e.mchCode, style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(
                      [if (e.nome.isNotEmpty) e.nome, if (e.lacres.isNotEmpty) 'Lacre atual: ${e.lacres.map((l) => '${l.tipo?.rotulo ?? ''} ${l.serial}').join(', ')}']
                          .join('\n')),
                  onTap: () => _escolher(e),
                ),
              )),
        if ((_equip?.lacres.length ?? 0) > 1) ...[
          Text('Qual lacre saiu?', style: titulo),
          Wrap(
            spacing: 6,
            children: _equip!.lacres
                .map((l) => ChoiceChip(
                      label: Text('${l.tipo?.rotulo ?? ''} ${l.serial}'),
                      selected: _antigo?.mchCode == l.mchCode,
                      onSelected: (_) => setState(() => _antigo = l),
                    ))
                .toList(),
          ),
        ],
        const SizedBox(height: 12),
        Text('2. Fotos', style: titulo),
        const SizedBox(height: 6),
        Row(children: [
          if (_antigo != null) ...[
            Expanded(child: _botaoFoto(c, 'Lacre ANTIGO', _fotoAntigo, () => _foto(true))),
            const SizedBox(width: 8),
          ],
          Expanded(child: _botaoFoto(c, 'Lacre NOVO', _fotoNovo, () => _foto(false))),
        ]),
        const SizedBox(height: 12),
        Text('3. Lacre novo', style: titulo),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          children: TipoLacre.values
              .map((t) => ChoiceChip(label: Text(t.rotulo), selected: _tipo == t, onSelected: (_) => setState(() => _tipo = t)))
              .toList(),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _numero,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 2),
          decoration: const InputDecoration(labelText: 'Número do lacre novo', border: OutlineInputBorder()),
        ),
        if (_erro != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_erro!, style: TextStyle(color: c.danger, fontWeight: FontWeight.w800)),
          ),
        const SizedBox(height: 14),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: c.success, minimumSize: const Size.fromHeight(54)),
          onPressed: _enviando ? null : _confirmar,
          icon: _enviando
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.lock_rounded),
          label: Text(_enviando ? 'Enviando ao IFS...' : 'Confirmar troca',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
        ),
      ],
    );
  }

  Widget _botaoFoto(FieldOpsColors c, String rotulo, File? foto, VoidCallback onTap) => OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(86)),
        onPressed: _enviando ? null : onTap,
        child: foto != null
            ? Column(mainAxisSize: MainAxisSize.min, children: [
                ClipRRect(borderRadius: BorderRadius.circular(6), child: Image.file(foto, height: 52, fit: BoxFit.cover)),
                Text('✅ $rotulo', style: const TextStyle(fontSize: 11)),
              ])
            : Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.photo_camera_rounded, size: 28),
                Text('Foto $rotulo', style: const TextStyle(fontWeight: FontWeight.w800)),
              ]),
      );

  Widget _checklist(FieldOpsColors c, TrocaLacre t) {
    Widget linha(String texto, StatusEtapaLacre s) {
      final (icone, cor, sufixo) = switch (s) {
        StatusEtapaLacre.ok => (Icons.check_circle_rounded, c.success, ''),
        StatusEtapaLacre.aguardandoEscritorio => (Icons.schedule_rounded, c.warning, ' · aguardando escritório'),
        StatusEtapaLacre.erro => (Icons.error_rounded, c.danger, ' · erro'),
        StatusEtapaLacre.pendente => (Icons.cloud_upload_rounded, c.textMuted, ' · na fila'),
      };
      return ListTile(
        dense: true,
        leading: Icon(icone, color: cor),
        title: Text('$texto$sufixo', style: TextStyle(fontWeight: FontWeight.w800, color: cor)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('🔒 Lacre ${t.tipo.rotulo} nº ${t.novoSerial}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
        Text('${t.equipamento}${t.antigoSerial.isNotEmpty ? ' · saiu ${t.antigoSerial}' : ''}',
            style: TextStyle(color: c.textMuted)),
        const SizedBox(height: 8),
        linha('Fotos (fila de fotos)', StatusEtapaLacre.ok),
        for (final e in EtapaLacre.values) linha(e.rotulo, t.status(e)),
        if (t.ultimoErro != null && !t.concluida)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(t.ultimoErro!, style: TextStyle(fontSize: 12, color: t.comErro ? c.danger : c.textSecondary)),
          ),
        const SizedBox(height: 10),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          onPressed: () => Navigator.pop(context, t),
          child: const Text('OK', style: TextStyle(fontWeight: FontWeight.w900)),
        ),
      ],
    );
  }
}
