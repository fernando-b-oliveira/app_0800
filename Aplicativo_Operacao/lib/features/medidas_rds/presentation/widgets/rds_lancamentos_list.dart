import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/estacoes_primordiais.dart';

/// Aba Lançamentos do módulo RDS: sub-abas Pendentes (offline/parcial) × Enviados (v3.6.0, CA-59).
class RdsLancamentosList extends StatefulWidget {
  final bool carregandoLista;
  final bool enviandoTodos;
  final String? enviandoId;
  final List<LancamentoRdsOffline> lancamentos;
  final List<EstacaoPrimordial> catalogoCompleto;
  final Future<void> Function() onRefresh;
  final VoidCallback onEnviarTodos;
  final ValueChanged<LancamentoRdsOffline> onEnviarUm;
  final ValueChanged<LancamentoRdsOffline> onEditar;
  final ValueChanged<LancamentoRdsOffline> onExcluir;
  final ValueChanged<LancamentoRdsOffline> onCancelar;
  final VoidCallback onIrParaColetar;

  const RdsLancamentosList({
    super.key,
    required this.carregandoLista,
    required this.enviandoTodos,
    required this.enviandoId,
    required this.lancamentos,
    required this.catalogoCompleto,
    required this.onRefresh,
    required this.onEnviarTodos,
    required this.onEnviarUm,
    required this.onEditar,
    required this.onExcluir,
    required this.onCancelar,
    required this.onIrParaColetar,
  });

  @override
  State<RdsLancamentosList> createState() => _RdsLancamentosListState();
}

class _RdsLancamentosListState extends State<RdsLancamentosList> {
  bool _abaEnviados = false;

  String _fmtData(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';

  String _fmtHora(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    if (widget.carregandoLista) {
      return Center(child: CircularProgressIndicator(color: c.accent));
    }
    final listaPend = widget.lancamentos.where((e) => e.pendenteEnvio).toList();
    final listaEnv = widget.lancamentos.where((e) => !e.pendenteEnvio).toList();
    final pendentes = listaPend.length;
    final enviados = listaEnv.where((e) => e.status == 'enviado').length;
    final visiveis = _abaEnviados ? listaEnv : listaPend;

    return RefreshIndicator(
      color: c.accent,
      onRefresh: widget.onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 30),
        children: [
          Row(
            children: [
              _kpiRds('Pendentes / Parciais', pendentes, Icons.cloud_upload_outlined, c.warning, c),
              const SizedBox(width: 8),
              _kpiRds('Lançados no IFS', enviados, Icons.task_alt_rounded, c.success, c),
            ],
          ),
          const SizedBox(height: 10),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, icon: const Icon(Icons.cloud_upload_outlined), label: Text('Pendentes ($pendentes)')),
              ButtonSegment(value: true, icon: const Icon(Icons.task_alt_rounded), label: Text('Enviados (${listaEnv.length})')),
            ],
            selected: {_abaEnviados},
            onSelectionChanged: (s) => setState(() => _abaEnviados = s.first),
          ),
          const SizedBox(height: 10),
          if (!_abaEnviados && pendentes > 0) ...[
            SizedBox(
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: c.accent,
                  foregroundColor: Colors.white,
                  elevation: 3,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                ),
                onPressed: widget.enviandoTodos || widget.enviandoId != null ? null : widget.onEnviarTodos,
                icon: widget.enviandoTodos
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.rocket_launch_rounded),
                label: Text(
                  widget.enviandoTodos
                      ? 'Enviando...'
                      : 'Enviar Todos Pendentes ($pendentes)',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_abaEnviados && visiveis.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Nenhum lançamento enviado ao IFS ainda.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: c.textMuted),
              ),
            )
          else if (visiveis.isEmpty)
            Container(
              padding: const EdgeInsets.all(26),
              decoration: BoxDecoration(
                color: c.surfaceAlt,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: c.border),
              ),
              child: Column(
                children: [
                  Icon(Icons.inventory_2_outlined, size: 42, color: c.accent.withOpacity(0.65)),
                  const SizedBox(height: 10),
                  Text(
                    'Nenhum lançamento pendente',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: c.textPrimary),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Use a aba Coletar para preencher os dados da estação.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: c.textMuted),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.accent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: widget.onIrParaColetar,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Ir para Coletar', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            )
          else
            for (final item in visiveis) _buildCardLancamento(item, c),
        ],
      ),
    );
  }

  Widget _kpiRds(String titulo, int valor, IconData icone, Color cor, FieldOpsColors c) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: cor.withOpacity(0.45)),
        ),
        child: Row(
          children: [
            Icon(icone, size: 18, color: cor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                titulo,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c.textSecondary),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: cor.withOpacity(0.2),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                '$valor',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: cor),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCardLancamento(LancamentoRdsOffline item, FieldOpsColors c) {
    final dt = DateTime.tryParse(item.dataHoraIso) ?? DateTime.now();
    final preenchidos = item.valores.values.where((v) => !v.naoTem && v.valor.trim().isNotEmpty).length;
    final naoTemCount = item.valores.values.where((v) => v.naoTem).length;
    final enviadosCount = item.enviadosCodigos.length;
    final estRes = resolverEstacaoRds(
      item.estacaoId,
      catalogoExtras: widget.catalogoCompleto,
      site: item.site,
      nomeFallback: item.estacaoNome,
      tagFallback: item.tagPadrao,
      parametrosSnapshot: item.parametrosSnapshot,
    );
    final faltamCount = itensProntosParaEnvio(item, estacao: estRes).length;
    final ehEnviando = widget.enviandoId == item.id;
    final enviadoTotal = !item.pendenteEnvio;
    final cancelaveis = item.chavesCancelaveis.length;
    final canceladas = item.canceladosCodigos.length;

    final Color corStatus;
    final String labelStatus;
    if (item.status == 'cancelado') {
      corStatus = c.textMuted;
      labelStatus = 'Cancelado';
    } else if (enviadoTotal) {
      corStatus = c.success;
      labelStatus = 'Enviado';
    } else if (item.status == 'parcial') {
      corStatus = c.warning;
      labelStatus = 'Parcial';
    } else {
      corStatus = c.accent;
      labelStatus = 'Pré-salvo';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: corStatus.withOpacity(0.55)),
      ),
      child: Container(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: corStatus, width: 4.5)),
        ),
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.estacaoNome,
                        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${item.tagPadrao} · ${item.site} · ${_fmtData(dt)} às ${_fmtHora(dt)}',
                        style: TextStyle(fontSize: 11.5, color: c.accentSoft, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: corStatus.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: corStatus),
                  ),
                  child: Text(labelStatus, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: corStatus)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '$preenchidos medida(s) · $naoTemCount "Não tem"${enviadosCount > 0 ? ' · $enviadosCount enviada(s)' : ''}'
              '${canceladas > 0 ? ' · $canceladas cancelada(s)' : ''}',
              style: TextStyle(fontSize: 12, color: c.textSecondary),
            ),
            if (item.ultimoErro.isNotEmpty) ...[
              const SizedBox(height: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: c.danger.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: c.danger.withOpacity(0.6)),
                ),
                child: Text(
                  item.ultimoErro,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: c.danger, fontWeight: FontWeight.w600),
                ),
              ),
            ],
            const SizedBox(height: 11),
            if (enviadoTotal)
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: c.danger, side: BorderSide(color: c.danger)),
                  onPressed: cancelaveis == 0 || ehEnviando ? null : () => widget.onCancelar(item),
                  icon: const Icon(Icons.block_rounded, size: 15),
                  label: Text(
                    cancelaveis == 0 ? 'Cancelado no IFS' : 'Cancelar no IFS',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                ),
              )
            else
            Row(
              children: [
                if (cancelaveis > 0)
                  IconButton(
                    onPressed: ehEnviando ? null : () => widget.onCancelar(item),
                    icon: Icon(Icons.block_rounded, color: c.danger),
                    tooltip: 'Cancelar no IFS as $cancelaveis já enviada(s)',
                  ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: c.textPrimary,
                    side: BorderSide(color: c.border),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: ehEnviando ? null : () => widget.onEditar(item),
                  icon: const Icon(Icons.edit_rounded, size: 15),
                  label: const Text('Editar', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 6),
                IconButton(
                  onPressed: ehEnviando ? null : () => widget.onExcluir(item),
                  icon: Icon(Icons.delete_outline_rounded, color: c.danger),
                  tooltip: 'Excluir',
                ),
                const Spacer(),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: enviadoTotal ? c.border : c.success,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                  ),
                  onPressed: (ehEnviando || widget.enviandoTodos || enviadoTotal) ? null : () => widget.onEnviarUm(item),
                  icon: ehEnviando
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Icon(enviadoTotal ? Icons.check_rounded : Icons.send_rounded, size: 15),
                  label: Text(
                    ehEnviando
                        ? 'Enviando...'
                        : (enviadoTotal
                            ? 'Lançado'
                            : (faltamCount > 0 && enviadosCount > 0 ? 'Reenviar ($faltamCount)' : 'Lançar no IFS')),
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
