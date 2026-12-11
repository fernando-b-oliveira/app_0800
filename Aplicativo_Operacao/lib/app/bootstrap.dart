import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/logging/app_logger.dart';
import '../core/theme/app_theme.dart';
import '../features/medidas_rds/data/catalogo_estacoes_data.dart';

/// Executa o aplicativo dentro de barreira global contra crashes síncronos e assíncronos.
Future<void> executarAppBlindado(Widget app) async {
  await runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    await CatalogoEstacoesData.carregarDeAssets();

    FlutterError.onError = (FlutterErrorDetails details) {
      AppLogger.i.error(
        'FlutterError',
        details.exceptionAsString(),
        erro: details.exception,
        stack: details.stack,
      );
      FlutterError.presentError(details);
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      AppLogger.i.error(
        'PlatformDispatcher',
        'Erro assíncrono não capturado',
        erro: error,
        stack: stack,
      );
      return true;
    };

    ErrorWidget.builder = (FlutterErrorDetails details) => _ErroAmigavelWidget(
          resumo: AppLogger.sanitizarTexto(details.exceptionAsString()),
        );

    runApp(app);
  }, (Object error, StackTrace stack) {
    AppLogger.i.error(
      'RunZonedGuarded',
      'Exceção não tratada capturada pela barreira global',
      erro: error,
      stack: stack,
    );
  });
}

class _ErroAmigavelWidget extends StatelessWidget {
  final String resumo;

  const _ErroAmigavelWidget({required this.resumo});

  @override
  Widget build(BuildContext context) {
    const c = FieldOpsColors.dark;
    return Material(
      color: c.bg,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: c.warning.withOpacity(0.7)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.shield_rounded, color: c.warning, size: 40),
                const SizedBox(height: 10),
                Text(
                  'Esta seção encontrou um erro visual',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: c.textPrimary),
                ),
                const SizedBox(height: 6),
                Text(
                  'Seus rascunhos, fotos e registros continuam protegidos no aparelho.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: c.textSecondary),
                ),
                const SizedBox(height: 10),
                Text(
                  resumo,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, fontFamily: 'monospace', color: c.textMuted),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(
                      ClipboardData(text: AppLogger.i.exportarDiagnosticoTexto()),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Copiar Diagnóstico'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
