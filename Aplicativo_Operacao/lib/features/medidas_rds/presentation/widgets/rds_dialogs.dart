import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/estacoes_primordiais.dart';

/// Diálogos auxiliares do módulo RDS (Estação Manual por TAG e Parâmetro Extra).
class RdsDialogs {
  static Future<EstacaoPrimordial?> abrirTagManual(
    BuildContext context, {
    String tagInicial = '',
  }) async {
    final c = FieldOpsColors.of(context);
    final tagCtrl = TextEditingController(text: tagInicial.trim().toUpperCase());
    final nomeCtrl = TextEditingController();
    var siteSel = 'CGR';

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: c.accent.withOpacity(0.6)),
          ),
          title: Text('Estação Manual (TAG IFS)', style: TextStyle(fontWeight: FontWeight.w800, color: c.textPrimary)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Informe a TAG exata do ativo no IFS10 para lançar medidas mesmo sem sincronizar antes.',
                style: TextStyle(fontSize: 12, color: c.textMuted),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: siteSel,
                dropdownColor: c.surface,
                style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700),
                decoration: InputDecoration(
                  labelText: 'Site (Contract)',
                  labelStyle: TextStyle(color: c.accentSoft),
                  filled: true,
                  fillColor: c.inputBg,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
                ),
                items: const ['CGR', 'TLG', 'CRB', 'DOU', 'COR']
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDlg(() => siteSel = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: tagCtrl,
                textCapitalization: TextCapitalization.characters,
                style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w800),
                decoration: InputDecoration(
                  labelText: 'TAG do Objeto (MchCode) *',
                  hintText: 'Ex: TLG-ERS-01 ou CGR3-XX',
                  labelStyle: TextStyle(color: c.accentSoft),
                  hintStyle: TextStyle(color: c.textMuted),
                  filled: true,
                  fillColor: c.inputBg,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: nomeCtrl,
                style: TextStyle(color: c.textPrimary),
                decoration: InputDecoration(
                  labelText: 'Nome da Estação (opcional)',
                  hintText: 'Ex: Estação Industrial',
                  labelStyle: TextStyle(color: c.accentSoft),
                  hintStyle: TextStyle(color: c.textMuted),
                  filled: true,
                  fillColor: c.inputBg,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: c.accent, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Selecionar'),
            ),
          ],
        ),
      ),
    );

    final tagFinal = tagCtrl.text.trim().toUpperCase();
    final nomeFinal = nomeCtrl.text.trim();
    tagCtrl.dispose();
    nomeCtrl.dispose();

    if (confirmar != true || tagFinal.isEmpty) return null;
    return EstacaoPrimordial(
      id: tagFinal,
      nome: nomeFinal.isNotEmpty ? nomeFinal : tagFinal,
      tagPadrao: tagFinal,
      descPadrao: nomeFinal.isNotEmpty ? nomeFinal : 'Estação $siteSel · $tagFinal',
      site: siteSel,
      categoria: 'ifs_dinamica',
      sincronizadaIfs: false,
      parametros: const [],
    );
  }

  static Future<ParametroRds?> abrirAdicionarParametro(BuildContext context) async {
    final c = FieldOpsColors.of(context);
    final codCtrl = TextEditingController();
    final nomeCtrl = TextEditingController();
    var unSel = 'Kgf/cm²';
    var tpSel = 'RDS_PRES';

    const comuns = [
      'P_ENT', 'PSAI', 'T_ENT', 'T_SAI', 'M_MED', 'PMED', 'T_MED', 'V_COR',
      'V_NCO', '%NO', 'TB', 'EN_EL', 'XVTA', 'XVTB', 'TELEM', 'ODOR',
      'PTMAX', 'PTMIN', 'PTPRE', 'PTCA',
    ];

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: c.accent.withOpacity(0.6)),
          ),
          title: Text('Adicionar Parâmetro IFS', style: TextStyle(fontWeight: FontWeight.w800, color: c.textPrimary)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Toque em um código comum ou digite outro:', style: TextStyle(fontSize: 11.5, color: c.textMuted)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: comuns.map((cod) {
                    return ActionChip(
                      backgroundColor: c.chipBg,
                      label: Text(cod, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: c.accentSoft)),
                      onPressed: () {
                        final inf = inferirParametroRds(codigo: cod);
                        setDlg(() {
                          codCtrl.text = inf.codigo;
                          nomeCtrl.text = inf.nome;
                          if (['*', 'Kgf/cm²', '°C', 'm3', 'V', 'kWh', '%', 'L'].contains(inf.unidade)) {
                            unSel = inf.unidade;
                          }
                          tpSel = inf.testPointPadrao;
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: codCtrl,
                  textCapitalization: TextCapitalization.characters,
                  style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w800),
                  decoration: InputDecoration(
                    labelText: 'ParameterCode *',
                    hintText: 'Ex: P_ENT, PTMAX, M_MED',
                    labelStyle: TextStyle(color: c.accentSoft),
                    hintStyle: TextStyle(color: c.textMuted),
                    filled: true,
                    fillColor: c.inputBg,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
                  ),
                ),
                const SizedBox(height: 9),
                TextField(
                  controller: nomeCtrl,
                  style: TextStyle(color: c.textPrimary),
                  decoration: InputDecoration(
                    labelText: 'Descrição (opcional)',
                    labelStyle: TextStyle(color: c.accentSoft),
                    filled: true,
                    fillColor: c.inputBg,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
                  ),
                ),
                const SizedBox(height: 9),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: unSel,
                        dropdownColor: c.surface,
                        style: TextStyle(color: c.textPrimary, fontSize: 13),
                        decoration: InputDecoration(
                          labelText: 'Unidade',
                          labelStyle: TextStyle(color: c.accentSoft),
                          filled: true,
                          fillColor: c.inputBg,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
                        ),
                        items: const ['*', 'Kgf/cm²', '°C', 'm3', 'V', 'kWh', '%', 'L', 'm³/h']
                            .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setDlg(() => unSel = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: tpSel,
                        isExpanded: true,
                        dropdownColor: c.surface,
                        style: TextStyle(color: c.textPrimary, fontSize: 12.5),
                        decoration: InputDecoration(
                          labelText: 'TestPointId',
                          labelStyle: TextStyle(color: c.accentSoft),
                          filled: true,
                          fillColor: c.inputBg,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
                        ),
                        items: const ['RDS_PRES', 'PONTO DE TESTE', 'I.ODOR', 'MPMSG']
                            .map((tp) => DropdownMenuItem(value: tp, child: Text(tp, overflow: TextOverflow.ellipsis)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setDlg(() => tpSel = v);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: c.success, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Incluir'),
            ),
          ],
        ),
      ),
    );

    final codFinal = codCtrl.text.trim().toUpperCase();
    final nomeFinal = nomeCtrl.text.trim();
    codCtrl.dispose();
    nomeCtrl.dispose();

    if (ok != true || codFinal.isEmpty) return null;
    return inferirParametroRds(
      codigo: codFinal,
      nomeIfs: nomeFinal.isNotEmpty ? nomeFinal : null,
      unidadeIfs: unSel,
      testPointId: tpSel,
    );
  }
}
