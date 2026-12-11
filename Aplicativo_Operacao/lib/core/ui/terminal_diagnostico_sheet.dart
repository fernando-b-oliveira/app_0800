import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../logging/app_logger.dart';
import '../theme/app_theme.dart';

/// Terminal compacto de diagnóstico (sucessos, avisos e erros sanitizados) com cópia em 1 toque.
class TerminalDiagnosticoSheet extends StatefulWidget {
  const TerminalDiagnosticoSheet({super.key});

  static Future<void> abrir(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const TerminalDiagnosticoSheet(),
    );
  }

  @override
  State<TerminalDiagnosticoSheet> createState() => _TerminalDiagnosticoSheetState();
}

class _TerminalDiagnosticoSheetState extends State<TerminalDiagnosticoSheet> {
  String _filtro = 'todos'; // 'todos' | 'erros'

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final todas = AppLogger.i.entradas.reversed.toList();
    final filtradas = _filtro == 'erros'
        ? todas.where((e) => e.nivel == LogNivel.error || e.nivel == LogNivel.warn).toList()
        : todas;

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.78,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF090E17),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
          border: Border.all(color: c.border),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
                border: Border(bottom: BorderSide(color: c.borderSubtle)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.terminal_rounded, color: Color(0xFF38BDF8), size: 18),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(
                      'Terminal de Execução',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => setState(() => _filtro = _filtro == 'todos' ? 'erros' : 'todos'),
                    child: Text(
                      _filtro == 'todos' ? 'Erros' : 'Tudo',
                      style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Copiar log completo',
                    icon: const Icon(Icons.copy_rounded, color: Color(0xFF34D399), size: 18),
                    onPressed: () async {
                      final texto = AppLogger.i.exportarDiagnosticoTexto();
                      await Clipboard.setData(ClipboardData(text: texto));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context)
                        ..clearSnackBars()
                        ..showSnackBar(
                          const SnackBar(
                            content: Text('Terminal copiado'),
                            duration: Duration(seconds: 2),
                          ),
                        );
                    },
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Limpar terminal',
                    icon: const Icon(Icons.delete_sweep_outlined, color: Colors.white54, size: 18),
                    onPressed: () {
                      AppLogger.i.limpar();
                      setState(() {});
                    },
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Fechar',
                    icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 18),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: filtradas.isEmpty
                  ? const Center(
                      child: Text(
                        'Nenhum registro no terminal ainda.',
                        style: TextStyle(color: Colors.white54, fontSize: 12.5),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: filtradas.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (_, i) {
                        final item = filtradas[i];
                        final cor = item.nivel == LogNivel.error
                            ? const Color(0xFFF87171)
                            : (item.nivel == LogNivel.warn
                                ? const Color(0xFFFBBF24)
                                : const Color(0xFF34D399));
                        return SelectableText(
                          item.formatarLinha(),
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            height: 1.35,
                            color: cor,
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
