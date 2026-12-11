import 'package:flutter/material.dart';
import 'app/app_shell.dart';
import 'app/bootstrap.dart';
import 'core/focus/modo_foco_overlay.dart';
import 'core/storage/cofre_dispositivo_service.dart';
import 'core/theme/app_theme.dart';

Future<void> main() async {
  await executarAppBlindado(const PlacasApp());
}

class PlacasApp extends StatefulWidget {
  const PlacasApp({super.key});

  @override
  State<PlacasApp> createState() => _PlacasAppState();
}

class _PlacasAppState extends State<PlacasApp> with WidgetsBindingObserver {
  final CofreDispositivoService _cofre = CofreDispositivoService();
  bool _recarregandoResume = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cofre.inicializarERestaurar();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_recarregandoResume) {
      _recarregandoResume = true;
      _cofre.inicializarERestaurar(forcarReleituraExterna: true).whenComplete(() {
        _recarregandoResume = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<PreferenciasApp>(
      valueListenable: _cofre.preferenciasNotifier,
      builder: (context, prefs, _) {
        return MaterialApp(
          title: 'MSGÁS SERVIÇO DE CAMPO',
          debugShowCheckedModeBanner: false,
          themeMode: AppTheme.parseThemeMode(prefs.tema),
          darkTheme: AppTheme.dark(),
          theme: AppTheme.light(),
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            return MediaQuery(
              data: mq.copyWith(textScaler: TextScaler.linear(prefs.escalaFonte)),
              child: ModoFocoOverlay(
                child: child ?? const SizedBox.shrink(),
              ),
            );
          },
          home: const AppShell(),
        );
      },
    );
  }
}
