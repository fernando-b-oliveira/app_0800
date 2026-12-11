import 'package:flutter/material.dart';
import '../../../../core/storage/cofre_dispositivo_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../data/medidas_rds_service.dart';
import '../../domain/estacoes_primordiais.dart';

/// v3.6.0 (CA-60 / CA-61): fluxo completo de cancelamento de medições RDS já gravadas no IFS10.
/// Escolha (1 ou todas) → confirmação com valores → `MarkAsIncorrect` → histórico `RDS_CANCELADO`.
/// Retorna a mensagem para o técnico, ou `null` se ele desistiu.
Future<String?> executarFluxoCancelarRds({
  required BuildContext context,
  required MedidasRdsService service,
  required LancamentoRdsOffline item,
  required List<EstacaoPrimordial> catalogo,
}) async {
  final est = resolverEstacaoRds(
    item.estacaoId,
    catalogoExtras: catalogo,
    site: item.site,
    nomeFallback: item.estacaoNome,
    tagFallback: item.tagPadrao,
    parametrosSnapshot: item.parametrosSnapshot,
  );
  final opcoes = <({String chave, String rotulo})>[];
  for (final chave in item.chavesCancelaveis) {
    final p = est.parametros.where((x) => x.chaveParametro.toUpperCase() == chave.toUpperCase()).firstOrNull;
    final v = item.valores[chave] ?? (p != null ? item.valores[p.codigo] : null);
    final un = (p == null || p.unidade == '*') ? '' : ' ${p.unidade}';
    opcoes.add((chave: chave, rotulo: '${p?.nome ?? chave} (${p?.codigo ?? chave}): ${v?.valor ?? '?'}$un'));
  }
  if (opcoes.isEmpty) return 'Nada para cancelar neste lançamento.';

  final escolhidas = await showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => _FolhaCancelarRds(titulo: '${item.estacaoNome} · ${item.tagPadrao}', opcoes: opcoes),
  );
  if (escolhidas == null || escolhidas.isEmpty || !context.mounted) return null;

  final c = FieldOpsColors.of(context);
  final rotulos = opcoes.where((o) => escolhidas.contains(o.chave)).map((o) => '• ${o.rotulo}').join('\n');
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Cancelar ${escolhidas.length} medida(s) no IFS?'),
      content: Text(
        '$rotulos\n\nElas serão marcadas como leitura incorreta no IFS10 e deixam de contar. '
        'O registro fica no histórico do IFS (não é apagado).',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Voltar')),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: c.danger, foregroundColor: Colors.white),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Cancelar no IFS'),
        ),
      ],
    ),
  );
  if (ok != true) return null;

  final res = await service.cancelarMedicoesNoIfs(item, chaves: escolhidas);
  await CofreDispositivoService().registrarEvento(
    modulo: 'medidas_rds',
    tipo: 'RDS_CANCELADO',
    titulo: 'Cancelado no IFS — ${item.estacaoNome}',
    subtitulo: '${res.okCount} medida(s) cancelada(s)${res.erroCount > 0 ? ' · ${res.erroCount} erro(s)' : ''}',
    status: res.erroCount == 0 ? 'ok' : (res.okCount > 0 ? 'parcial' : 'erro'),
    referencia: item.tagPadrao,
    detalhes: {
      ...service.montarDetalhesHistorico(res.lancamentoAtualizado, erros: res.erros),
      'canceladosCodigos': res.lancamentoAtualizado.canceladosCodigos,
    },
  );
  if (res.erroInterrupcao != null) {
    return '📵 Sem conexão com o IFS: ${res.okCount} cancelada(s). Tente de novo quando tiver sinal.';
  }
  if (res.erroCount > 0) return '⚠️ ${res.okCount} cancelada(s), ${res.erroCount} erro(s): ${res.erros.first}';
  return '🗑️ ${res.okCount} medida(s) cancelada(s) no IFS.';
}

class _FolhaCancelarRds extends StatefulWidget {
  final String titulo;
  final List<({String chave, String rotulo})> opcoes;
  const _FolhaCancelarRds({required this.titulo, required this.opcoes});

  @override
  State<_FolhaCancelarRds> createState() => _FolhaCancelarRdsState();
}

class _FolhaCancelarRdsState extends State<_FolhaCancelarRds> {
  final Set<String> _sel = {};

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final todas = _sel.length == widget.opcoes.length;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Cancelar medidas no IFS', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.textPrimary)),
            Text(widget.titulo, style: TextStyle(fontSize: 12, color: c.textMuted)),
            CheckboxListTile(
              value: todas,
              onChanged: (v) => setState(() {
                _sel.clear();
                if (v == true) _sel.addAll(widget.opcoes.map((o) => o.chave));
              }),
              title: const Text('Cancelar tudo', style: TextStyle(fontWeight: FontWeight.w800)),
              controlAffinity: ListTileControlAffinity.leading,
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final o in widget.opcoes)
                    CheckboxListTile(
                      dense: true,
                      value: _sel.contains(o.chave),
                      onChanged: (v) => setState(() => v == true ? _sel.add(o.chave) : _sel.remove(o.chave)),
                      title: Text(o.rotulo),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: c.danger, foregroundColor: Colors.white),
              onPressed: _sel.isEmpty ? null : () => Navigator.pop(context, _sel.toList()),
              icon: const Icon(Icons.block_rounded),
              label: Text('Cancelar ${_sel.length} selecionada(s)'),
            ),
          ],
        ),
      ),
    );
  }
}
