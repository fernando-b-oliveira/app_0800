part of '../os_rota_card.dart';

extension _OsRotaCardCancelExt on _OsRotaCardState {
  String _prePausaEfetivo(ExecucaoTarefaMovel exec) {
    final salvo = (_estadosAntesPausa['${exec.taskSeq}'] ?? '').trim().toUpperCase();
    if (salvo.isNotEmpty) return salvo;
    if ((exec.workStartIso ?? '').trim().isEmpty) return 'ONROUTE';
    return '';
  }

  Future<bool> _cancelarTarefa(ExecucaoTarefaMovel exec) async {
    if (_ocupadoTaskSeq != null) return false;
    await widget.onSalvarAgora?.call();
    if (!mounted) return false;
    _atualizarUi(() => _ocupadoTaskSeq = exec.taskSeq);
    try {
      final ok = await confirmarECancelarTarefaApp(
        context,
        woNo: widget.item.woNo,
        exec: exec,
        tecnico: widget.tecnico,
        service: widget.service,
        onMsg: widget.onMsg,
      );
      if (!ok || !mounted) return false;
      _atualizarUi(() {
        _estadosLocais['${exec.taskSeq}'] = 'CANCELLED';
        if (_tarefaExpandida == exec.taskSeq) _tarefaExpandida = 0;
      });
      await widget.onSalvarAgora?.call();
      unawaited(ModoFocoController.instance.encerrarFoco(woNo: widget.item.woNo, taskSeq: exec.taskSeq));
      await widget.onRecarregarLista();
      return true;
    } finally {
      if (mounted) _atualizarUi(() => _ocupadoTaskSeq = null);
    }
  }

  Future<void> _cancelarOsRota() async {
    if (_ocupadoTaskSeq != null || _concluindoOs) return;
    await widget.onSalvarAgora?.call();
    if (!mounted) return;
    await confirmarECancelarOsApp(
      context,
      item: widget.item,
      tecnico: widget.tecnico,
      service: widget.service,
      detalhesHistoricoOs: () => {
        'woNo': widget.item.woNo,
        'titulo': widget.item.titulo,
        'totalTarefas': widget.item.atribuicoes.length,
        'rota': true,
      },
      onCancelada: widget.onCancelada,
      onMsg: widget.onMsg,
    );
  }

  Widget _acoesTopoExpandido(FieldOpsColors c) => Wrap(
        alignment: WrapAlignment.end,
        spacing: 8,
        runSpacing: 6,
        children: [
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: c.accent,
              side: BorderSide(color: c.accent.withOpacity(0.75)),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: const Size(0, 32),
              visualDensity: VisualDensity.compact,
            ),
            onPressed: () => anexarPdfComRenomeacaoOs(
              context,
              woNo: widget.item.woNo,
              tituloOs: widget.item.titulo,
              tecnicoId: widget.tecnico.resourceId,
              service: widget.service,
              syncEngine: widget.syncEngine,
              onMsg: widget.onMsg,
            ),
            icon: const Icon(Icons.picture_as_pdf_rounded, size: 15),
            label: const Text(
              'Anexar PDF',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
          ),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: c.danger,
              side: BorderSide(color: c.danger.withOpacity(0.7)),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: const Size(0, 32),
              visualDensity: VisualDensity.compact,
            ),
            onPressed: _cancelarOsRota,
            icon: const Icon(Icons.cancel_outlined, size: 15),
            label: const Text(
              'Cancelar OS',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      );
}
