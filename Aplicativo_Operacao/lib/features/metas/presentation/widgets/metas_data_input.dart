import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_theme.dart';

/// Formata dígitos digitados manualmente para `DD/MM/AAAA` automaticamente.
class MascaraDataPtBrFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final clamped = digits.length > 8 ? digits.substring(0, 8) : digits;
    final buf = StringBuffer();
    for (var i = 0; i < clamped.length; i++) {
      if (i == 2 || i == 4) buf.write('/');
      buf.write(clamped[i]);
    }
    final formatted = buf.toString();
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

/// Faz parse estrito de `DD/MM/AAAA` validando mês e dia reais no calendário.
DateTime? parseDataPtBrEstrita(String texto) {
  final m = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(texto.trim());
  if (m == null) return null;
  final d = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final y = int.parse(m.group(3)!);
  if (mo < 1 || mo > 12 || d < 1 || d > 31 || y < 2000 || y > 2100) return null;
  final dt = DateTime(y, mo, d);
  if (dt.year != y || dt.month != mo || dt.day != d) return null;
  return dt;
}

String formatarDataPtBr(DateTime dt) =>
    '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';

/// Campo compacto `DE` / `ATÉ` com máscara automática `DD/MM/AAAA` e botão de calendário.
class CampoDataMetaInput extends StatelessWidget {
  final String rotulo;
  final TextEditingController controller;
  final bool destaqueAtivo;
  final bool somentehHoje;
  final ValueChanged<DateTime> onDataDigitada;
  final VoidCallback onAbrirCalendario;

  const CampoDataMetaInput({
    super.key,
    required this.rotulo,
    required this.controller,
    required this.destaqueAtivo,
    this.somentehHoje = false,
    required this.onDataDigitada,
    required this.onAbrirCalendario,
  });

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    return Container(
      padding: const EdgeInsets.only(left: 9, right: 2, top: 2, bottom: 2),
      decoration: BoxDecoration(
        color: c.inputBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: destaqueAtivo ? c.accent.withOpacity(0.75) : c.borderSubtle,
        ),
      ),
      child: Row(
        children: [
          Text(
            '$rotulo ',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: c.textMuted),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              inputFormatters: [MascaraDataPtBrFormatter()],
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: somentehHoje ? c.accent : c.textPrimary,
              ),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 6),
                hintText: 'DD/MM/AAAA',
                hintStyle: TextStyle(fontSize: 11, color: c.textMuted),
              ),
              onChanged: (v) {
                final dt = parseDataPtBrEstrita(v);
                if (dt != null) onDataDigitada(dt);
              },
            ),
          ),
          IconButton(
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            padding: EdgeInsets.zero,
            tooltip: 'Escolher no calendário',
            onPressed: onAbrirCalendario,
            icon: Icon(Icons.calendar_today_rounded, size: 14, color: c.accent),
          ),
        ],
      ),
    );
  }
}
