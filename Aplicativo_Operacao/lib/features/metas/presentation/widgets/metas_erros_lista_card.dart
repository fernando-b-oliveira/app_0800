import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../domain/metas_regras.dart';

/// Card expansível de **Pontos de Atenção** listando apenas os apontamentos com erro
/// do técnico autenticado no período selecionado.
class MetasErrosListaCard extends StatelessWidget {
  final List<ApontamentoMeta> erros;
  final String filtroErro;
  final ValueChanged<String> onSelecionarFiltroErro;

  const MetasErrosListaCard({
    super.key,
    required this.erros,
    required this.filtroErro,
    required this.onSelecionarFiltroErro,
  });

  String _fmtData(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                erros.isEmpty ? Icons.verified_rounded : Icons.warning_amber_rounded,
                size: 18,
                color: erros.isEmpty ? c.success : c.warning,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  erros.isEmpty
                      ? 'Nenhum erro no período!'
                      : 'Pontos de Atenção (${erros.length})',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              _chipFiltroErro('todos', 'Todos', c),
              _chipFiltroErro('sem_viagem', 'Sem viagem', c),
              _chipFiltroErro('longo', 'Acima 8h', c),
            ],
          ),
          if (erros.isEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Todos os seus apontamentos analisados neste filtro estão dentro da meta.',
              style: TextStyle(fontSize: 12, color: c.textSecondary),
            ),
          ] else ...[
            const SizedBox(height: 10),
            for (final a in erros.take(25))
              Container(
                margin: const EdgeInsets.only(bottom: 7),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: c.inputBg,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: c.danger.withOpacity(0.35)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: c.danger.withOpacity(0.16),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              a.motivo,
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: c.danger),
                            ),
                          ),
                          Text(
                            '${_fmtData(a.inicio)} · Tar. ${a.tarefa}',
                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: c.textMuted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      a.descricao.isNotEmpty ? a.descricao : 'Tarefa ${a.tarefa}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${a.categoria == 'Travel' ? 'Viagem' : 'Serviço'} · ${a.horas != null ? '${a.horas!.toStringAsFixed(2)} h' : 'sem horas'} · ${a.org}',
                      style: TextStyle(fontSize: 10.5, color: c.textSecondary),
                    ),
                  ],
                ),
              ),
            if (erros.length > 25)
              Text(
                'Mostrando os 25 mais recentes de ${erros.length} apontamentos com atenção.',
                style: TextStyle(fontSize: 11, color: c.textMuted, fontWeight: FontWeight.w600),
              ),
          ],
        ],
      ),
    );
  }

  Widget _chipFiltroErro(String id, String label, FieldOpsColors c) {
    final ativo = filtroErro == id;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: ativo ? Colors.white : c.textSecondary,
        ),
      ),
      selected: ativo,
      selectedColor: c.accent,
      backgroundColor: c.inputBg,
      onSelected: (_) => onSelecionarFiltroErro(id),
    );
  }
}
