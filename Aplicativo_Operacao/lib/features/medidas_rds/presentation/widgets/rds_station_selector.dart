import 'package:flutter/material.dart';
import '../../../../core/network/ifs_client.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/estacoes_primordiais.dart';

/// Seletor universal de estações RDS/SPC/ODO (busca local, busca ao vivo no IFS10 e TAG manual).
class RdsStationSelector extends StatelessWidget {
  final EstacaoPrimordial? estacaoSelecionada;
  final bool seletorExpandido;
  final bool carregandoParamsEstacao;
  final bool sincronizandoCatalogo;
  final bool buscandoNoIfs;
  final TextEditingController buscaEstacaoCtrl;
  final String termoBusca;
  final String filtroCategoria;
  final List<EstacaoPrimordial> catalogo;
  final List<EstacaoPrimordial> resultadosBuscaIfs;
  final VoidCallback onExpandirSeletor;
  final VoidCallback onRecolherSeletor;
  final ValueChanged<EstacaoPrimordial> onSelecionarEstacao;
  final ValueChanged<EstacaoPrimordial> onRecarregarParamsVivos;
  final VoidCallback onSincronizarCatalogoIfs;
  final VoidCallback onBuscarNoIfsAoVivo;
  final ValueChanged<String> onAbrirTagManual;
  final ValueChanged<String> onAlterarTermoBusca;
  final VoidCallback onLimparBusca;
  final ValueChanged<String> onAlterarCategoria;

  const RdsStationSelector({
    super.key,
    required this.estacaoSelecionada,
    required this.seletorExpandido,
    required this.carregandoParamsEstacao,
    required this.sincronizandoCatalogo,
    required this.buscandoNoIfs,
    required this.buscaEstacaoCtrl,
    required this.termoBusca,
    required this.filtroCategoria,
    required this.catalogo,
    required this.resultadosBuscaIfs,
    required this.onExpandirSeletor,
    required this.onRecolherSeletor,
    required this.onSelecionarEstacao,
    required this.onRecarregarParamsVivos,
    required this.onSincronizarCatalogoIfs,
    required this.onBuscarNoIfsAoVivo,
    required this.onAbrirTagManual,
    required this.onAlterarTermoBusca,
    required this.onLimparBusca,
    required this.onAlterarCategoria,
  });

  ({String label, Color cor}) _estiloCategoria(String categoria, FieldOpsColors c) {
    switch (categoria) {
      case 'primordial':
        return (label: 'PRIMORDIAL', cor: const Color(0xFFF59E0B));
      case 'rds_central':
        return (label: 'RDS CENTRAL', cor: c.accent);
      case 'rds_periferica':
        return (label: 'RDS PERIF.', cor: const Color(0xFF06B6D4));
      case 'spc':
        return (label: 'SPC / CAT.', cor: const Color(0xFFA855F7));
      default:
        return (label: 'IFS10', cor: c.success);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final est = estacaoSelecionada;

    if (est != null && !seletorExpandido) {
      final badge = _estiloCategoria(est.categoria, c);
      return Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.accent.withOpacity(0.55)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: badge.cor.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: badge.cor.withOpacity(0.6)),
                  ),
                  child: Text(
                    badge.label,
                    style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: badge.cor),
                  ),
                ),
                const SizedBox(width: 7),
                Text(
                  '${est.tagPadrao} · ${est.site}',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: c.accentSoft,
                  ),
                ),
                const Spacer(),
                if (IfsClient().temCookies)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Recarregar parâmetros do IFS10',
                    onPressed: carregandoParamsEstacao ? null : () => onRecarregarParamsVivos(est),
                    icon: carregandoParamsEstacao
                        ? SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
                          )
                        : Icon(Icons.sync_rounded, size: 18, color: c.accent),
                  ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: c.accentSoft,
                    side: BorderSide(color: c.accent.withOpacity(0.6)),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                  ),
                  onPressed: onExpandirSeletor,
                  icon: const Icon(Icons.search_rounded, size: 15),
                  label: const Text('Trocar', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              est.nome,
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: c.textPrimary),
            ),
            const SizedBox(height: 2),
            Text(
              '${est.parametros.length} parâmetro(s) configurado(s) para coleta',
              style: TextStyle(fontSize: 11, color: c.textMuted, fontWeight: FontWeight.w600),
            ),
            if (carregandoParamsEstacao) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(minHeight: 3, color: c.accent, backgroundColor: c.borderSubtle),
              ),
              const SizedBox(height: 4),
              Text(
                'Verificando parâmetros reais no IFS10...',
                style: TextStyle(fontSize: 10.5, color: c.accentSoft),
              ),
            ],
          ],
        ),
      );
    }

    final qtdPrimordiais = catalogo.where((e) => e.categoria == 'primordial').length;
    final qtdRds = catalogo
        .where((e) => e.categoria == 'primordial' || e.categoria == 'rds_central' || e.categoria == 'rds_periferica')
        .length;
    final qtdSpc = catalogo.where((e) => e.categoria == 'spc').length;
    final qtdIfs = catalogo.where((e) => e.sincronizadaIfs || e.categoria == 'ifs_dinamica').length;

    final filtradasBase = filtrarEstacoesRds(
      catalogo: catalogo,
      query: termoBusca,
      filtroCategoria: filtroCategoria,
    );

    final chavesPresentes = filtradasBase.map((e) => e.chaveUnica).toSet();
    final extrasBuscaIfs = <EstacaoPrimordial>[];
    if (termoBusca.trim().length >= 2 && resultadosBuscaIfs.isNotEmpty) {
      final normExtras = filtrarEstacoesRds(
        catalogo: resultadosBuscaIfs,
        query: termoBusca,
        filtroCategoria: filtroCategoria == 'ifs' ? 'todas' : filtroCategoria,
      );
      for (final ex in normExtras) {
        if (!chavesPresentes.contains(ex.chaveUnica)) {
          extrasBuscaIfs.add(ex);
          chavesPresentes.add(ex.chaveUnica);
        }
      }
    }

    final listaExibida = [...extrasBuscaIfs, ...filtradasBase];
    final chips = [
      (id: 'todas', label: 'Todas (${catalogo.length})'),
      (id: 'primordial', label: 'Primordiais ($qtdPrimordiais)'),
      (id: 'rds', label: 'RDS ($qtdRds)'),
      (id: 'spc', label: 'SPC ($qtdSpc)'),
      (id: 'ifs', label: 'IFS10 ($qtdIfs)'),
    ];

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.travel_explore_rounded, size: 17, color: c.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'ESTAÇÃO / OBJETO (TODAS DO SISTEMA)',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: c.accentSoft, letterSpacing: 0.35),
                ),
              ),
              InkWell(
                onTap: sincronizandoCatalogo ? null : onSincronizarCatalogoIfs,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: c.accent.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: c.accent.withOpacity(0.55)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (sincronizandoCatalogo)
                        SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
                        )
                      else
                        Icon(Icons.cloud_sync_rounded, size: 13, color: c.accent),
                      const SizedBox(width: 4),
                      Text(
                        sincronizandoCatalogo ? 'Sincronizando...' : 'Sincronizar IFS',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: c.accentSoft),
                      ),
                    ],
                  ),
                ),
              ),
              if (est != null) ...[
                const SizedBox(width: 6),
                InkWell(
                  onTap: onRecolherSeletor,
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(Icons.close_rounded, size: 18, color: c.textMuted),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 9),
          TextField(
            controller: buscaEstacaoCtrl,
            style: TextStyle(color: c.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w600),
            onChanged: onAlterarTermoBusca,
            decoration: InputDecoration(
              hintText: 'Pesquisar qualquer estação (TAG, nome, posto, site)...',
              hintStyle: TextStyle(color: c.textMuted, fontSize: 12.5, fontWeight: FontWeight.w400),
              prefixIcon: Icon(Icons.search_rounded, color: c.accent),
              suffixIcon: termoBusca.isNotEmpty
                  ? IconButton(
                      icon: Icon(Icons.clear_rounded, color: c.textMuted, size: 18),
                      onPressed: onLimparBusca,
                    )
                  : null,
              filled: true,
              fillColor: c.inputBg,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: c.borderSubtle),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: c.accent, width: 1.5),
              ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: chips.map((ch) {
                final sel = filtroCategoria == ch.id;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    selected: sel,
                    showCheckmark: false,
                    selectedColor: c.accent.withOpacity(0.24),
                    backgroundColor: c.inputBg,
                    side: BorderSide(color: sel ? c.accent : c.borderSubtle),
                    label: Text(
                      ch.label,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                        color: sel ? (c.isDark ? Colors.white : c.accent) : c.textSecondary,
                      ),
                    ),
                    onSelected: (_) => onAlterarCategoria(ch.id),
                  ),
                );
              }).toList(),
            ),
          ),
          if (termoBusca.trim().length >= 2) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: c.accentSoft,
                      side: BorderSide(color: c.accent.withOpacity(0.55)),
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: buscandoNoIfs ? null : onBuscarNoIfsAoVivo,
                    icon: buscandoNoIfs
                        ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: c.accent))
                        : const Icon(Icons.travel_explore_rounded, size: 15),
                    label: Text(
                      buscandoNoIfs ? 'Buscando...' : 'Buscar no IFS10',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: c.textPrimary,
                      side: BorderSide(color: c.border),
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: () => onAbrirTagManual(termoBusca),
                    icon: const Icon(Icons.edit_location_alt_outlined, size: 15),
                    label: const Text(
                      'Usar TAG Manual',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${listaExibida.length} estação(ões) encontrada(s)',
                style: TextStyle(fontSize: 11, color: c.textMuted, fontWeight: FontWeight.w600),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => onAbrirTagManual(termoBusca),
                icon: Icon(Icons.add_circle_outline_rounded, size: 14, color: c.accent),
                label: Text('Informar TAG', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c.accentSoft)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          if (listaExibida.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: c.surfaceAlt,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: c.borderSubtle),
              ),
              child: Column(
                children: [
                  Text(
                    'Nenhuma estação encontrada no catálogo local para "$termoBusca".',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: c.textSecondary, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Toque em "Buscar no IFS10" ou "Usar TAG Manual" acima para lançar qualquer ativo.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: c.textMuted),
                  ),
                ],
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: listaExibida.length,
                itemBuilder: (ctx, i) {
                  final item = listaExibida[i];
                  final selecionado = estacaoSelecionada?.chaveUnica == item.chaveUnica;
                  final badge = _estiloCategoria(item.categoria, c);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    decoration: BoxDecoration(
                      color: selecionado ? c.accent.withOpacity(0.14) : c.inputBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selecionado ? c.accent : c.borderSubtle,
                        width: selecionado ? 1.4 : 1,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => onSelecionarEstacao(item),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1.5),
                                        decoration: BoxDecoration(
                                          color: badge.cor.withOpacity(0.18),
                                          borderRadius: BorderRadius.circular(5),
                                        ),
                                        child: Text(
                                          badge.label,
                                          style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: badge.cor),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '${item.tagPadrao} · ${item.site}',
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: c.accentSoft,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    item.nome,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c.textPrimary),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: c.chipBg,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                item.parametros.isEmpty ? 'Auto IFS' : '${item.parametros.length} campos',
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: c.textSecondary),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(Icons.chevron_right_rounded, size: 18, color: c.textMuted),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
