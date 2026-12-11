import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/storage/cofre_dispositivo_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/os_movel_service.dart';
import '../../domain/formatar_falha_campo.dart';

/// Diálogo para adicionar nova tarefa extra em uma OS ativa no IFS10.
Future<void> abrirDialogNovaTarefaOs(
  BuildContext context, {
  required OrdemMovelItem item,
  required TecnicoMovel tecnico,
  required OsMovelService service,
  required VoidCallback onRecarregarTarefas,
  required ValueChanged<String> onMsg,
}) async {
  final c = FieldOpsColors.of(context);
  final ctrl = TextEditingController();
  final desc = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(
        '➕ Adicionar Tarefa Extra',
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.textPrimary),
      ),
      content: TextField(
        controller: ctrl,
        maxLines: 2,
        style: TextStyle(color: c.textPrimary),
        decoration: InputDecoration(
          hintText: 'Ex.: Substituir regulador ou testar estanqueidade',
          hintStyle: TextStyle(color: c.textMuted),
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: c.accent, foregroundColor: Colors.white),
          onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
          child: const Text('Criar Tarefa'),
        ),
      ],
    ),
  );
  ctrl.dispose();
  if (desc == null || desc.isEmpty) return;
  try {
    onMsg('Criando tarefa extra na OS ${item.woNo}...');
    final ts = await service.adicionarTarefaExtraNaOs(
      woNo: item.woNo,
      description: desc,
      tecnico: tecnico,
      site: item.site,
      orgCode: item.orgCode,
      mchCode: item.mchCode,
    );
    onRecarregarTarefas();
    onMsg('✅ Tarefa #$ts adicionada à OS ${item.woNo}!');
  } catch (e) {
    onMsg('Erro ao criar tarefa extra: ${limparPrefixoException(e.toString())}');
  }
}

/// Diálogo de edição da diretriz (`ErrDescr`) de uma OS aberta no próprio aparelho.
Future<void> abrirDialogEditarDiretrizOs(
  BuildContext context, {
  required OrdemMovelItem item,
  required TecnicoMovel tecnico,
  required OsMovelService service,
  required Map<String, dynamic> Function() detalhesHistoricoOs,
  ValueChanged<String>? onDiretrizAlterada,
  required ValueChanged<String> onMsg,
}) async {
  final c = FieldOpsColors.of(context);
  final ctrl = TextEditingController(text: item.titulo);
  String? erroLocal;
  final salvo = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlg) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: c.accent),
        ),
        title: Row(
          children: [
            Icon(Icons.edit_rounded, color: c.accent, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Editar Diretriz · OS ${item.woNo}',
                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: c.textPrimary),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Permitido apenas em OS abertas neste dispositivo (máx. 60 caracteres).',
              style: TextStyle(fontSize: 11.5, color: c.textMuted),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              maxLength: 60,
              autofocus: true,
              style: TextStyle(color: c.textPrimary),
              decoration: InputDecoration(
                labelText: 'Nova diretriz da OS *',
                filled: true,
                fillColor: c.inputBg,
                errorText: erroLocal,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
              ),
              onChanged: (_) {
                if (erroLocal != null) setDlg(() => erroLocal = null);
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: c.accent,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.check_rounded, size: 17),
            label: const Text('Salvar Diretriz'),
            onPressed: () {
              final erro = validarDiretrizOs(ctrl.text, modo0800: false);
              if (erro != null) {
                setDlg(() => erroLocal = erro);
                return;
              }
              Navigator.pop(ctx, ctrl.text.trim());
            },
          ),
        ],
      ),
    ),
  );
  ctrl.dispose();
  if (salvo == null || salvo.isEmpty) return;
  final anterior = item.titulo;
  try {
    onMsg('Atualizando diretriz da OS ${item.woNo} no IFS10...');
    final atualizada = await service.atualizarDiretrizOsNoIFS(
      woNo: item.woNo,
      novaDiretriz: salvo,
      taskSeqPrincipal: item.taskSeq,
      diretrizAnterior: anterior,
    );
    await CofreDispositivoService().registrarEvento(
      modulo: 'os_movel',
      tipo: 'OS_DIRETRIZ_EDITADA',
      titulo: 'Diretriz editada · OS #${item.woNo}',
      subtitulo: 'De "$anterior" para "$atualizada"',
      status: 'ok',
      referencia: 'OS #${item.woNo}',
      usuarioOverride: tecnico.resourceId,
      detalhes: {
        ...detalhesHistoricoOs(),
        'diretrizAnterior': anterior,
        'novaDiretriz': atualizada,
      },
    );
    await HapticFeedback.mediumImpact();
    onDiretrizAlterada?.call(atualizada);
    onMsg('✅ Diretriz da OS ${item.woNo} atualizada!');
  } catch (e) {
    onMsg('❌ Erro ao editar diretriz: ${limparPrefixoException(e.toString())}');
  }
}

Future<({String causeId, String comentario})?> _abrirDialogMotivoCancelamento(
  BuildContext context, {
  required String tituloDialog,
  required String subtitulo,
  required String botaoConfirmar,
  required OsMovelService service,
}) async {
  final c = FieldOpsColors.of(context);
  final motivos = await service.listarMotivosCancelamento();
  if (!context.mounted) return null;
  var selCause = motivos.first.causeId;
  final obsCtrl = TextEditingController();
  String? erroObs;
  final confirmar = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlg) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: c.danger),
        ),
        title: Row(
          children: [
            Icon(Icons.cancel_outlined, color: c.danger, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                tituloDialog,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.textPrimary),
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
                subtitulo,
                style: TextStyle(fontSize: 12.5, color: c.textSecondary, height: 1.35),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: selCause,
                isExpanded: true,
                dropdownColor: c.surface,
                style: TextStyle(color: c.textPrimary, fontSize: 12.5, fontWeight: FontWeight.w600),
                decoration: InputDecoration(
                  labelText: 'Motivo do cancelamento *',
                  labelStyle: TextStyle(color: c.accentSoft),
                  filled: true,
                  fillColor: c.inputBg,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                items: motivos
                    .map(
                      (m) => DropdownMenuItem(
                        value: m.causeId,
                        child: Text('${m.causeId} · ${m.description}', overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) {
                    setDlg(() {
                      selCause = v;
                      if (v != 'OUTROS') erroObs = null;
                    });
                  }
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: obsCtrl,
                maxLines: 3,
                style: TextStyle(color: c.textPrimary, fontSize: 12.5),
                onChanged: (_) {
                  if (erroObs != null) setDlg(() => erroObs = null);
                },
                decoration: InputDecoration(
                  labelText: selCause == 'OUTROS'
                      ? 'Descreva o B.O. / motivo *'
                      : 'Justificativa / observação (opcional)',
                  labelStyle: TextStyle(
                    color: selCause == 'OUTROS' ? c.warning : c.textMuted,
                    fontWeight: selCause == 'OUTROS' ? FontWeight.w700 : FontWeight.w400,
                  ),
                  hintText: selCause == 'OUTROS'
                      ? 'Ex.: Cliente recusou acesso / endereço incorreto...'
                      : null,
                  errorText: erroObs,
                  filled: true,
                  fillColor: c.inputBg,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Voltar'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: c.danger,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.delete_forever_rounded, size: 17),
            label: Text(botaoConfirmar),
            onPressed: () {
              if (selCause == 'OUTROS' && obsCtrl.text.trim().length < 3) {
                setDlg(() => erroObs = 'Descreva o B.O. para cancelar com "Outros".');
                return;
              }
              Navigator.pop(ctx, true);
            },
          ),
        ],
      ),
    ),
  );
  final comentario = obsCtrl.text.trim();
  obsCtrl.dispose();
  if (confirmar != true) return null;
  if (selCause == 'OUTROS') {
    return (causeId: 'MOB', comentario: 'OUTROS: $comentario');
  }
  return (causeId: selCause, comentario: comentario);
}

/// Diálogo de confirmação e execução do cancelamento de qualquer OS ativa no IFS10.
Future<void> confirmarECancelarOsApp(
  BuildContext context, {
  required OrdemMovelItem item,
  required TecnicoMovel tecnico,
  required OsMovelService service,
  required Map<String, dynamic> Function() detalhesHistoricoOs,
  VoidCallback? onCancelada,
  required ValueChanged<String> onMsg,
}) async {
  final escolha = await _abrirDialogMotivoCancelamento(
    context,
    tituloDialog: 'Cancelar OS ${item.woNo}?',
    subtitulo:
        'Deseja cancelar a OS #${item.woNo} ("${item.titulo}") no IFS10?\n\nTodas as tarefas abertas serão canceladas preservando o histórico no IFS.',
    botaoConfirmar: 'Sim, Cancelar OS',
    service: service,
  );
  if (escolha == null) return;
  try {
    onMsg('Cancelando OS ${item.woNo} no IFS10...');
    await service.cancelarOsNoIfs(
      item: item,
      causeId: escolha.causeId,
      comentario: escolha.comentario.isNotEmpty
          ? escolha.comentario
          : 'Cancelada pelo técnico no app (${escolha.causeId})',
    );
    await CofreDispositivoService().registrarEvento(
      modulo: 'os_movel',
      tipo: 'OS_CANCELADA',
      titulo: 'OS #${item.woNo} cancelada no IFS10 (${escolha.causeId})',
      subtitulo: item.titulo,
      status: 'cancelado',
      referencia: 'OS #${item.woNo}',
      usuarioOverride: tecnico.resourceId,
      detalhes: {
        ...detalhesHistoricoOs(),
        'causeId': escolha.causeId,
        if (escolha.comentario.isNotEmpty) 'comentario': escolha.comentario,
      },
    );
    await HapticFeedback.heavyImpact();
    onCancelada?.call();
    onMsg('🗑️ OS ${item.woNo} cancelada no IFS10 e removida da sua fila!');
  } catch (e) {
    onMsg('❌ Erro ao cancelar OS ${item.woNo}: ${limparPrefixoException(e.toString())}');
  }
}

/// Diálogo de confirmação e cancelamento de tarefa de trabalho individual no IFS10.
Future<bool> confirmarECancelarTarefaApp(
  BuildContext context, {
  required int woNo,
  required ExecucaoTarefaMovel exec,
  required TecnicoMovel tecnico,
  required OsMovelService service,
  required ValueChanged<String> onMsg,
}) async {
  final tag = exec.actualObjectId.trim().isNotEmpty
      ? exec.actualObjectId.trim()
      : 'Tarefa ${exec.taskSeq}';
  final escolha = await _abrirDialogMotivoCancelamento(
    context,
    tituloDialog: 'Cancelar Tarefa #${exec.taskSeq}?',
    subtitulo:
        'Deseja cancelar "$tag · ${exec.description}" na OS #$woNo?\n\nA tarefa será cancelada no IFS10 sem apagar a OS nem o histórico.',
    botaoConfirmar: 'Sim, Cancelar Tarefa',
    service: service,
  );
  if (escolha == null) return false;
  try {
    onMsg('Cancelando tarefa #${exec.taskSeq} no IFS10...');
    await service.cancelarTarefaNoIfs(
      taskSeq: exec.taskSeq,
      execSeq: exec.executionInstanceSeq,
      causeId: escolha.causeId,
      comentario: escolha.comentario.isNotEmpty
          ? escolha.comentario
          : 'Tarefa cancelada pelo técnico no app (${escolha.causeId})',
    );
    await CofreDispositivoService().registrarEvento(
      modulo: 'os_movel',
      tipo: 'TAREFA_CANCELADA',
      titulo: 'Tarefa #${exec.taskSeq} ($tag) cancelada no IFS10',
      subtitulo: 'OS #$woNo · Motivo ${escolha.causeId}',
      status: 'cancelado',
      referencia: 'OS #$woNo',
      usuarioOverride: tecnico.resourceId,
      detalhes: {
        'woNo': woNo,
        'taskSeq': exec.taskSeq,
        'causeId': escolha.causeId,
        if (escolha.comentario.isNotEmpty) 'comentario': escolha.comentario,
      },
    );
    await HapticFeedback.heavyImpact();
    onMsg('🗑️ Tarefa #${exec.taskSeq} cancelada no IFS10!');
    return true;
  } catch (e) {
    onMsg('❌ Erro ao cancelar tarefa #${exec.taskSeq}: ${limparPrefixoException(e.toString())}');
    return false;
  }
}
