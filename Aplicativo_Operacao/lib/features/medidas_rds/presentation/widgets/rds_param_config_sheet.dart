import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/estacoes_primordiais.dart';
import 'rds_dialogs.dart';

/// Exige digitação literal de `CONFIRMAR` antes de liberar qualquer edição de ordem/parâmetros.
Future<bool> solicitarConfirmacaoEscritaRds(
  BuildContext context, {
  required String titulo,
  required String descricao,
}) async {
  final c = FieldOpsColors.of(context);
  final ctrl = TextEditingController();
  var valido = false;

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlg) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: c.warning.withOpacity(0.8)),
        ),
        title: Text(titulo, style: TextStyle(fontWeight: FontWeight.w800, color: c.textPrimary)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(descricao, style: TextStyle(fontSize: 12.5, color: c.textSecondary, height: 1.35)),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              textCapitalization: TextCapitalization.characters,
              autofocus: true,
              style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w800, letterSpacing: 1),
              decoration: InputDecoration(
                labelText: 'Digite CONFIRMAR para liberar',
                hintText: 'CONFIRMAR',
                filled: true,
                fillColor: c.inputBg,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
              ),
              onChanged: (v) {
                setDlg(() => valido = v.trim().toUpperCase() == 'CONFIRMAR');
              },
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: valido ? c.warning : c.border,
              foregroundColor: Colors.white,
            ),
            onPressed: valido ? () => Navigator.pop(ctx, true) : null,
            child: const Text('Confirmar'),
          ),
        ],
      ),
    ),
  );

  ctrl.dispose();
  return ok == true;
}

/// Sheet protegido por confirmação para reordenar, silenciar ou adicionar parâmetros da estação.
class RdsParamConfigSheet extends StatefulWidget {
  final EstacaoPrimordial estacao;
  final RdsConfigEstacao? configAtual;

  const RdsParamConfigSheet({
    super.key,
    required this.estacao,
    required this.configAtual,
  });

  static Future<RdsConfigEstacao?> abrir(
    BuildContext context, {
    required EstacaoPrimordial estacao,
    required RdsConfigEstacao? configAtual,
  }) async {
    if (!context.mounted) return null;

    return showModalBottomSheet<RdsConfigEstacao>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => RdsParamConfigSheet(
        estacao: estacao,
        configAtual: configAtual,
      ),
    );
  }

  @override
  State<RdsParamConfigSheet> createState() => _RdsParamConfigSheetState();
}

class _RdsParamConfigSheetState extends State<RdsParamConfigSheet> {
  late List<ParametroRds> _lista;
  late Set<String> _silenciados;
  late List<ParametroRds> _extras;

  @override
  void initState() {
    super.initState();
    final pers = aplicarPersonalizacaoParametrosRds(
      widget.estacao.parametros,
      widget.configAtual,
      estacaoId: widget.estacao.id,
    );
    _lista = [...pers.ativos, ...pers.silenciados];
    _silenciados = pers.silenciados.map((e) => e.chaveParametro.toUpperCase()).toSet();
    _extras = List<ParametroRds>.from(widget.configAtual?.extras ?? const []);
  }

  void _mover(int idx, int delta) {
    final novo = idx + delta;
    if (novo < 0 || novo >= _lista.length) return;
    setState(() {
      final item = _lista.removeAt(idx);
      _lista.insert(novo, item);
    });
  }

  Future<void> _adicionarExtra() async {
    final novo = await RdsDialogs.abrirAdicionarParametro(context);
    if (novo == null || !mounted) return;
    final kUp = novo.chaveParametro.toUpperCase();
    if (_lista.any((e) => e.chaveParametro.toUpperCase() == kUp)) return;
    setState(() {
      _extras.add(novo);
      _lista.add(novo);
    });
  }

  Future<void> _restaurarPadrao() async {
    final ok = await solicitarConfirmacaoEscritaRds(
      context,
      titulo: 'Restaurar ordem oficial?',
      descricao: 'Isso remove personalizações desta estação e restaura a ordem física oficial e todos os parâmetros.',
    );
    if (!ok || !mounted) return;
    Navigator.pop(context, const RdsConfigEstacao());
  }

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.82,
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
          border: Border.all(color: c.border),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 8),
              child: Row(
                children: [
                  Icon(Icons.tune_rounded, color: c.accent, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Parâmetros · ${widget.estacao.tagPadrao}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                    ),
                  ),
                  TextButton(
                    onPressed: _restaurarPadrao,
                    child: Text('Restaurar', style: TextStyle(color: c.warning, fontWeight: FontWeight.w700)),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close_rounded, color: c.textMuted),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Silencie parâmetros pouco usados ou ajuste a ordem dentro do bloco.',
                      style: TextStyle(fontSize: 11.5, color: c.textMuted),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _adicionarExtra,
                    icon: Icon(Icons.add_circle_outline_rounded, size: 16, color: c.accent),
                    label: Text('Novo', style: TextStyle(color: c.accentSoft, fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: _lista.length,
                itemBuilder: (_, i) {
                  final p = _lista[i];
                  final kUp = p.chaveParametro.toUpperCase();
                  final sil = _silenciados.contains(kUp);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: sil ? c.surfaceAlt : c.inputBg,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: sil ? c.borderSubtle : c.border),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: i > 0 ? () => _mover(i, -1) : null,
                          icon: const Icon(Icons.arrow_upward_rounded, size: 17),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: i < _lista.length - 1 ? () => _mover(i, 1) : null,
                          icon: const Icon(Icons.arrow_downward_rounded, size: 17),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.nome,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: sil ? c.textMuted : c.textPrimary,
                                  decoration: sil ? TextDecoration.lineThrough : null,
                                ),
                              ),
                              Text(
                                '${p.codigo}${ehParametroCorretorVazao(p) ? ' · CV' : ''}',
                                style: TextStyle(fontSize: 10.5, color: c.accentSoft),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: sil ? 'Reativar parâmetro' : 'Silenciar parâmetro',
                          icon: Icon(
                            sil ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                            color: sil ? c.warning : c.success,
                            size: 20,
                          ),
                          onPressed: () {
                            setState(() {
                              if (sil) {
                                _silenciados.remove(kUp);
                              } else {
                                _silenciados.add(kUp);
                              }
                            });
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.success,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: () async {
                    final ok = await solicitarConfirmacaoEscritaRds(
                      context,
                      titulo: 'Salvar nova ordem / visibilidade?',
                      descricao:
                          'Esta configuração passará a valer no módulo RDS e nas OSs de Rota desta estação. Digite CONFIRMAR para salvar.',
                    );
                    if (!ok || !context.mounted) return;
                    final cfg = RdsConfigEstacao(
                      ordemChaves: _lista.map((e) => e.chaveParametro).toList(),
                      silenciadosChaves: _silenciados.toList(),
                      extras: _extras,
                    );
                    Navigator.pop(context, cfg);
                  },
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Salvar Configuração', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
