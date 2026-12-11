import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../core/focus/modo_foco_controller.dart';
import '../core/logging/app_logger.dart';
import '../core/network/ifs_client.dart';
import '../core/network/session_keep_alive.dart';
import '../core/platform/energia_notificacao_service.dart';
import '../core/security/app_lock_service.dart';
import '../core/security/ifs_permissions_service.dart';
import '../core/storage/cofre_dispositivo_service.dart';
import '../core/sync/sync_engine.dart';
import '../core/sync/sync_job.dart';
import '../core/theme/app_theme.dart';
import '../core/ui/app_lock_screen.dart';
import '../core/ui/permission_alert_banner.dart';
import '../core/ui/session_reauth_sheet.dart';
import '../core/ui/terminal_diagnostico_sheet.dart';
import '../core/ui/top_notification_banner.dart';
import 'app_dependencies.dart';
import 'app_sync_runner.dart';
import '../features/configuracoes/presentation/configuracoes_screen.dart';
import '../features/medidas_rds/domain/estacoes_primordiais.dart';
import '../features/medidas_rds/presentation/medidas_rds_screen.dart';
import '../features/metas/presentation/metas_screen.dart';
import '../features/os_movel/presentation/os_movel_screen.dart';
import '../features/placas/presentation/ifs_login_webview.dart';
import '../features/placas/presentation/placas_screen.dart';

/// Casca principal do aplicativo: controla portão de entrada, autenticação/reauth,
/// barra superior com `PopupMenuButton<String>`, alternância de módulos com `IndexedStack`
/// e navegação inferior dedicada por módulo.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  static const MethodChannel _canalSyncBolso = MethodChannel('br.com.msgas.placas/cofre_dispositivo');
  final CofreDispositivoService _cofre = CofreDispositivoService();
  final EnergiaNotificacaoService _energiaNotif = EnergiaNotificacaoService();
  late final AppSyncRunner _syncRunner = AppSyncRunner(cofre: _cofre);
  late final SyncEngine _syncEngine = SyncEngine(
    usarBackoffExponencial: true,
    carregarJobs: () async {
      final list = await _cofre.lerSyncJobsBrutos();
      return list.map(SyncJob.fromJson).toList();
    },
    salvarJobs: (jobs) async {
      await _cofre.salvarSyncJobsBrutos(jobs.map((e) => e.toJson()).toList());
    },
    executarJob: (job) => _syncRunner.executar(job, _syncEngine),
    onPendenciasChanged: (count) {
      unawaited(_atualizarWakeLockBolso(count > 0));
    },
    onJobErro: (job, erro) {
      if (job.tipo == SyncJobTipo.criarOs) {
        unawaited(
          _energiaNotif.notificarFalhaAberturaOs(
            diretriz: job.descricaoHumana,
            motivo: erro.mensagemAmigavel,
            aguardandoSinal: false,
          ),
        );
      }
    },
  );
  DateTime? _pausadoEm;
  bool _appEmSegundoPlano = false;
  String moduloAtivo = 'placas'; // 'placas' | 'os_movel' | 'medidas_rds'
  int abaAtual = 0; // 0: Conferir, 1: Reposic., 2: Problema, 3: Histórico, 4: Ajustes
  int abaOsMovel = 0; // 0: Minhas OS, 1: Abrir OS, 2: Histórico
  int abaMedidasRds = 0; // 0: Coletar, 1: Lançamentos, 2: Histórico
  int medidasPendentesBadge = 0;
  int placasFilaCountBadge = 0;
  bool mostrandoPortaoInicial = true;
  bool mostrandoLoginWeb = false;
  bool modoOffline = false;
  String statusSessao = 'verificando'; // 'ok', 'verificando', 'desconectado'
  int latenciaMs = 0;

  String? bannerRecomendacaoTipo; // 'sem_rede', 'lerdo', 'online_disponivel'
  Timer? _timerMonitorOffline;
  bool _sheetReauthAberta = false;
  final AppLockService _appLock = AppDependencies.padrao().appLock;
  final IfsPermissionsService _permissoesService = IfsPermissionsService();
  SessionKeepAlive? _keepAlive;
  AppLockConfig? _lockConfig;
  bool _biometriaDisp = false;
  bool _aguardandoDesbloqueio = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(ModoFocoController.instance.inicializar());
    _energiaNotif.inicializarCanalEventos();
    _energiaNotif.onRedeDisponivel = () => unawaited(_aoRedeVoltarNoDispositivo());
    _keepAlive = SessionKeepAlive(
      deveExecutar: () =>
          mounted && !modoOffline && !mostrandoPortaoInicial && !mostrandoLoginWeb && !_aguardandoDesbloqueio,
      temPendenciasEmSegundoPlano: () => _syncEngine.state.value.pendentesCount > 0,
      onPingSessao: () async {
        final d = await IfsClient().verificarSessaoDetalhada();
        if (d['estado'] == 'ok') {
          await IfsClient().persistirCookiesAtuaisDoJar();
          if (_syncEngine.state.value.pendentesCount > 0) {
            unawaited(_syncEngine.sincronizarPendentes());
          }
          return true;
        }
        return false;
      },
    )..iniciar();
    IfsClient().onLentidaoDetectada = () {
      if (mounted && !modoOffline) {
        setState(() => bannerRecomendacaoTipo = 'lerdo');
      }
    };
    IfsClient().onFalhaRedeDetectada = () {
      if (mounted && !modoOffline) {
        setState(() => bannerRecomendacaoTipo = 'sem_rede');
      }
    };
    IfsClient().onSessaoExpirada = () {
      unawaited(_tratarSessaoExpirada());
    };
    _cofre.versaoDadosNotifier.addListener(_sincronizarEstadoDoCofre);
    unawaited(_carregarDadosLocais());
    _timerMonitorOffline = Timer.periodic(const Duration(seconds: 60), (_) async {
      if (mounted && modoOffline && !mostrandoPortaoInicial && !_appEmSegundoPlano) {
        final d = await IfsClient().verificarSessaoDetalhada();
        if (d['estado'] == 'ok' && mounted) {
          setState(() => bannerRecomendacaoTipo = 'online_disponivel');
        }
      }
    });
  }

  void _sincronizarEstadoDoCofre() {
    if (!mounted) return;
    setState(() {
      placasFilaCountBadge = _cofre.placasFilaOffline.length;
      medidasPendentesBadge =
          _cofre.rdsLancamentos.where((e) => e.pendenteEnvio).length;
    });
  }

  Future<void> _carregarDadosLocais() async {
    await _cofre.inicializarERestaurar();
    // F27: recuperação pós-crash da outbox no boot, independente da aba aberta.
    await _syncEngine.inicializar();
    final p = _cofre.preferencias;
    const modulosValidos = {'placas', 'os_movel', 'medidas_rds', 'metas'};

    final lockCfg = await _appLock.carregar();
    final bioDisp = await _appLock.biometriaDisponivel();
    if (mounted) {
      setState(() {
        moduloAtivo = modulosValidos.contains(p.ultimoModulo) ? p.ultimoModulo : 'placas';
        placasFilaCountBadge = _cofre.placasFilaOffline.length;
        medidasPendentesBadge =
            _cofre.rdsLancamentos.where((e) => e.pendenteEnvio).length;
        _lockConfig = lockCfg;
        _biometriaDisp = bioDisp;
        _aguardandoDesbloqueio = lockCfg != null && lockCfg.ativo;
      });
    }
    await _checarSessaoInicial();
  }

  Future<void> _atualizarWakeLockBolso(bool ativo) async {
    try {
      await _canalSyncBolso.invokeMethod('manterSyncBolso', {
        'ativo': ativo || ModoFocoController.instance.focoEmExecucao,
      });
    } on Object catch (e) {
      AppLogger.i.debug('AppShell', 'Canal manterSyncBolso indisponível no ambiente', erro: e);
    }
  }

  Future<void> _aoRedeVoltarNoDispositivo() async {
    if (!mounted || mostrandoPortaoInicial || _aguardandoDesbloqueio) return;
    if (_syncEngine.state.value.pendentesCount > 0 && IfsClient().temCookies) {
      unawaited(_syncEngine.sincronizarPendentes());
    }
    if (modoOffline) {
      final d = await IfsClient().verificarSessaoDetalhada();
      if (d['estado'] == 'ok' && mounted) {
        setState(() => bannerRecomendacaoTipo = 'online_disponivel');
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      _appEmSegundoPlano = true;
      _pausadoEm ??= DateTime.now();
      unawaited(ModoFocoController.instance.salvarMaximoSegundoPlano());
      return;
    }
    if (state == AppLifecycleState.resumed) {
      _appEmSegundoPlano = false;
      final pausa = _pausadoEm;
      _pausadoEm = null;
      if (pausa != null &&
          DateTime.now().difference(pausa) >= const Duration(minutes: 5) &&
          _lockConfig != null &&
          _lockConfig!.ativo &&
          !mostrandoPortaoInicial) {
        if (mounted) {
          setState(() => _aguardandoDesbloqueio = true);
        }
        return;
      }
      if (!modoOffline && IfsClient().temCookies && _syncEngine.state.value.pendentesCount > 0) {
        unawaited(_syncEngine.sincronizarPendentes());
      }
    }
  }

  @override
  void dispose() {
    _energiaNotif.onRedeDisponivel = null;
    WidgetsBinding.instance.removeObserver(this);
    _keepAlive?.parar();
    _permissoesService.dispose();
    _cofre.versaoDadosNotifier.removeListener(_sincronizarEstadoDoCofre);
    _timerMonitorOffline?.cancel();
    super.dispose();
  }

  Future<void> _verificarPermissoesDaSessao({bool forcar = false}) async {
    if (!mounted || modoOffline || statusSessao != 'ok') return;
    final sid = IfsClient().sessaoIdAtual.trim();
    if (!IfsClient().temCookies || sid.isEmpty) return;
    await _permissoesService.verificarParaSessao(
      sessionId: sid,
      usuario: IfsClient().usuarioSessao,
      forcarNovaVerificacao: forcar,
    );
  }

  Future<void> _tratarSessaoExpirada() async {
    if (!mounted || modoOffline || mostrandoPortaoInicial || mostrandoLoginWeb || _sheetReauthAberta) {
      return;
    }
    _sheetReauthAberta = true;
    try {
      setState(() => statusSessao = 'desconectado');
      final res = await exibirSheetReautenticacaoIfs(
        context,
        gateway: IfsClient(),
        usuarioSugerido: _cofre.obterUsuarioSessaoAtual(),
        onAbrirTelaOficial: () {
          if (mounted) setState(() => mostrandoLoginWeb = true);
        },
      );
      if (!mounted) return;
      if (res == true) {
        setState(() {
          modoOffline = false;
          statusSessao = 'ok';
          bannerRecomendacaoTipo = null;
        });
        unawaited(_verificarPermissoesDaSessao(forcar: true));
      } else if (res == false) {
        setState(() {
          modoOffline = true;
          statusSessao = 'desconectado';
        });
      }
    } catch (e, st) {
      AppLogger.i.error('AppShell', 'Falha no diálogo de reautenticação', erro: e, stack: st);
    } finally {
      _sheetReauthAberta = false;
    }
  }

  Future<void> _checarSessaoInicial() async {
    setState(() => statusSessao = 'verificando');
    if (!IfsClient().temCookies) {
      await IfsClient().restaurarSessaoPersistida();
    }
    final d = await IfsClient().verificarSessaoDetalhada();
    if (d['estado'] == 'ok') {
      await IfsClient().persistirCookiesAtuaisDoJar();
      if (IfsClient().usuarioSessao.trim().isNotEmpty) {
        await _appLock.garantirUsuarioUnico(IfsClient().usuarioSessao);
      }
    }
    if (!mounted) return;
    setState(() {
      statusSessao = d['estado'] == 'ok' ? 'ok' : 'desconectado';
      latenciaMs = d['ms'] as int? ?? 0;
    });
    if (d['estado'] == 'ok') {
      unawaited(_verificarPermissoesDaSessao());
    }
  }

  Future<void> _desbloquearAcessoRapido() async {
    final cfg = _lockConfig;
    if (cfg != null && cfg.usuario.isNotEmpty && IfsClient().usuarioSessao.isEmpty) {
      IfsClient().usuarioSessao = cfg.usuario;
    }
    if (!IfsClient().temCookies) {
      await IfsClient().restaurarSessaoPersistida();
    }
    if (!mounted) return;
    final d = await IfsClient().verificarSessaoDetalhada();
    if (!mounted) return;
    final online = d['estado'] == 'ok';
    if (online) {
      await IfsClient().persistirCookiesAtuaisDoJar();
    }
    setState(() {
      _aguardandoDesbloqueio = false;
      mostrandoPortaoInicial = false;
      modoOffline = !online;
      statusSessao = online ? 'ok' : 'desconectado';
      latenciaMs = d['ms'] as int? ?? 0;
    });
    if (online) {
      unawaited(_verificarPermissoesDaSessao());
    }
  }

  Future<void> _selecionarModulo(String v) async {
    if (moduloAtivo == v) return;
    await HapticFeedback.selectionClick();
    setState(() => moduloAtivo = v);
    await _cofre.atualizarPreferencias((p) => p.copyWith(ultimoModulo: v));
  }

  @override
  Widget build(BuildContext context) {
    if (_aguardandoDesbloqueio && _lockConfig != null && _lockConfig!.ativo) {
      return AppLockScreen(
        config: _lockConfig!,
        lockService: _appLock,
        biometriaDisponivel: _biometriaDisp,
        onDesbloqueado: () {
          unawaited(_desbloquearAcessoRapido());
        },
        onTrocarContaIfs: () {
          setState(() {
            _aguardandoDesbloqueio = false;
            mostrandoLoginWeb = true;
          });
        },
      );
    }

    if (mostrandoLoginWeb) {
      return IfsLoginWebView(
        onLoginSucesso: () async {
          if (IfsClient().usuarioSessao.trim().isNotEmpty) {
            await _appLock.garantirUsuarioUnico(IfsClient().usuarioSessao);
          }
          final novoLock = await _appLock.carregar();
          if (!mounted) return;
          setState(() {
            _lockConfig = novoLock;
            mostrandoLoginWeb = false;
            mostrandoPortaoInicial = false;
            modoOffline = false;
            statusSessao = 'ok';
          });
          await _checarSessaoInicial();
        },
        onFechar: () => setState(() => mostrandoLoginWeb = false),
        onEntrarOffline: () => setState(() {
          mostrandoLoginWeb = false;
          mostrandoPortaoInicial = false;
          modoOffline = true;
          statusSessao = 'desconectado';
        }),
      );
    }

    if (mostrandoPortaoInicial) {
      return _buildPortaoInicial();
    }

    final c = FieldOpsColors.of(context);
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        backgroundColor: c.heroGradStart,
        flexibleSpace: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [c.heroGradStart, c.heroGradEnd],
            ),
            border: Border(bottom: BorderSide(color: c.heroBorder, width: 1)),
          ),
        ),
        titleSpacing: 12,
        title: PopupMenuButton<String>(
          initialValue: moduloAtivo,
          color: c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: c.border),
          ),
          onSelected: _selecionarModulo,
          itemBuilder: (_) => [
            _menuItemModulo(
              c,
              id: 'placas',
              icone: Icons.location_on_rounded,
              cor: c.accent,
              titulo: 'Placas',
              badge: placasFilaCountBadge,
            ),
            _menuItemModulo(
              c,
              id: 'os_movel',
              icone: Icons.smartphone_rounded,
              cor: c.success,
              titulo: 'OS Dispositivo Móvel',
            ),
            _menuItemModulo(
              c,
              id: 'medidas_rds',
              icone: Icons.speed_rounded,
              cor: c.warning,
              titulo: 'Medidas RDS',
              badge: medidasPendentesBadge,
            ),
            _menuItemModulo(
              c,
              id: 'metas',
              icone: Icons.insights_rounded,
              cor: const Color(0xFF8B5CF6),
              titulo: 'Minhas Metas',
            ),
          ],
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0284C7), Color(0xFF38BDF8)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(11),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0EA5E9).withOpacity(0.35),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Icon(_iconeModuloAtivo(), color: Colors.white, size: 21),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            _tituloModuloAtivo(),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: c.heroTitle,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ),
                        const SizedBox(width: 3),
                        const Icon(Icons.keyboard_arrow_down, color: Colors.white70, size: 18),
                      ],
                    ),
                    Text(
                      modoOffline ? 'Modo Offline · Salva no aparelho' : 'MSGÁS Operação · IFS10',
                      style: TextStyle(fontSize: 10.5, color: c.heroSubtitle, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: modoOffline
                    ? const Color(0xFFF59E0B).withOpacity(0.22)
                    : const Color(0xFF10B981).withOpacity(0.22),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(
                  color: modoOffline ? const Color(0xFFF59E0B) : const Color(0xFF34D399),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6.5,
                    height: 6.5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: modoOffline ? const Color(0xFFFBBF24) : const Color(0xFF34D399),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    modoOffline ? 'OFFLINE' : 'ONLINE',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                      color: modoOffline ? const Color(0xFFFCD34D) : const Color(0xFF6EE7B7),
                    ),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.terminal_rounded, color: Colors.white70, size: 20),
            tooltip: 'Terminal de Execução',
            onPressed: () {
              unawaited(TerminalDiagnosticoSheet.abrir(context));
            },
          ),
          IconButton(
            icon: const Icon(Icons.settings_rounded, color: Colors.white),
            tooltip: 'Configurações, Tema, Letra, Ícone e Excel',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ConfiguracoesScreen(
                    modoOffline: modoOffline,
                    statusSessao: statusSessao,
                    latenciaMs: latenciaMs,
                    onAlternarOffline: () => setState(() => modoOffline = !modoOffline),
                    onAbrirPortaoOuTrocarConta: () => setState(() => mostrandoPortaoInicial = true),
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          _buildBodyModuloAtivo(),
          Positioned(
            top: 8,
            left: 10,
            right: 10,
            child: ValueListenableBuilder<AvisoTopoCampo?>(
              valueListenable: _energiaNotif.avisoTopoNotifier,
              builder: (_, aviso, __) => TopNotificationBanner(
                aviso: aviso,
                onFechar: _energiaNotif.dispensarAvisoTopo,
                onTap: () {
                  _energiaNotif.dispensarAvisoTopo();
                  if (mounted) {
                    setState(() {
                      moduloAtivo = 'os_movel';
                      abaOsMovel = 0;
                    });
                  }
                },
              ),
            ),
          ),
        ],
      ),
        bottomNavigationBar: _buildBottomNavModuloAtivo(),
    );
  }

  Widget _buildBannerPermissoes(String moduloId, String tituloModulo) {
    if (modoOffline) return const SizedBox.shrink();
    return ValueListenableBuilder<EstadoPermissoesSessao?>(
      valueListenable: _permissoesService.estadoNotifier,
      builder: (_, estado, __) {
        if (estado == null) return const SizedBox.shrink();
        final restricoes = estado.restricoesVisiveisDoModulo(moduloId);
        if (restricoes.isEmpty) return const SizedBox.shrink();
        return PermissionAlertBanner(
          tituloModulo: tituloModulo,
          usuario: estado.usuario,
          restricoes: restricoes,
          onFechar: () => unawaited(_permissoesService.dispensarModulo(moduloId)),
        );
      },
    );
  }

  Widget _buildBodyModuloAtivo() {
    final idx = moduloAtivo == 'os_movel'
        ? 1
        : (moduloAtivo == 'medidas_rds' ? 2 : (moduloAtivo == 'metas' ? 3 : 0));
    final usuarioAtual = IfsClient().usuarioSessao.trim().isNotEmpty
        ? IfsClient().usuarioSessao.trim().toUpperCase()
        : _cofre.obterUsuarioSessaoAtual().trim().toUpperCase();
    return IndexedStack(
      index: idx,
      children: [
        Column(
          children: [
            if (bannerRecomendacaoTipo != null) _buildBannerRecomendacao(),
            _buildBannerPermissoes('placas', 'Placas'),
            Expanded(
              child: PlacasScreen(
                abaAtual: abaAtual,
                modoOffline: modoOffline,
                statusSessao: statusSessao,
                latenciaMs: latenciaMs,
                onTrocarAba: (nova) => setState(() => abaAtual = nova),
                onModoOfflineChanged: (offline) => setState(() => modoOffline = offline),
                onStatusSessaoChanged: (st) => setState(() => statusSessao = st),
                onSolicitarLoginWeb: () => setState(() => mostrandoLoginWeb = true),
                onAbrirPortaoInicial: () => setState(() => mostrandoPortaoInicial = true),
              ),
            ),
          ],
        ),
        Column(
          children: [
            _buildBannerPermissoes('os_movel', 'OS Dispositivo Móvel'),
            Expanded(
              child: OsMovelScreen(
                subAba: abaOsMovel,
                modoOffline: modoOffline,
                syncEngine: _syncEngine,
                onVoltarMinhasOs: () => setState(() => abaOsMovel = 0),
                onSolicitarLogin: () => setState(() => mostrandoLoginWeb = true),
              ),
            ),
          ],
        ),
        Column(
          children: [
            _buildBannerPermissoes('medidas_rds', 'Medidas RDS'),
            Expanded(
              child: MedidasRdsScreen(
                subAba: abaMedidasRds,
                modoOffline: modoOffline,
                syncEngine: _syncEngine,
                onSolicitarLogin: () => setState(() => mostrandoLoginWeb = true),
                onTrocarSubAba: (i) => setState(() => abaMedidasRds = i),
                onAtualizarBadgePendentes: (n) => setState(() => medidasPendentesBadge = n),
              ),
            ),
          ],
        ),
        MetasScreen(
          employeeId: usuarioAtual,
          modoOffline: modoOffline,
        ),
      ],
    );
  }

  Widget? _buildBottomNavModuloAtivo() {
    if (moduloAtivo == 'metas') return null;
    final c = FieldOpsColors.of(context);
    if (moduloAtivo == 'os_movel') {
      return BottomNavigationBar(
        currentIndex: abaOsMovel,
        type: BottomNavigationBarType.fixed,
        onTap: (i) => setState(() => abaOsMovel = i),
        backgroundColor: c.navBg,
        selectedItemColor: c.accent,
        unselectedItemColor: c.textMuted,
        selectedFontSize: 11.5,
        unselectedFontSize: 11.5,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.assignment_outlined), label: 'Minhas OS'),
          BottomNavigationBarItem(icon: Icon(Icons.add_circle_outline), label: 'Abrir OS'),
          BottomNavigationBarItem(icon: Icon(Icons.history_rounded), label: 'Histórico'),
        ],
      );
    }
    if (moduloAtivo == 'medidas_rds') {
      return BottomNavigationBar(
        currentIndex: abaMedidasRds,
        type: BottomNavigationBarType.fixed,
        onTap: (i) => setState(() => abaMedidasRds = i),
        backgroundColor: c.navBg,
        selectedItemColor: c.accent,
        unselectedItemColor: c.textMuted,
        selectedFontSize: 11.5,
        unselectedFontSize: 11.5,
        items: [
          const BottomNavigationBarItem(icon: Icon(Icons.edit_note), label: 'Coletar'),
          BottomNavigationBarItem(
            icon: Badge(
              isLabelVisible: medidasPendentesBadge > 0,
              label: Text('$medidasPendentesBadge'),
              child: const Icon(Icons.cloud_upload_outlined),
            ),
            label: 'Lançamentos',
          ),
          const BottomNavigationBarItem(icon: Icon(Icons.history_rounded), label: 'Histórico'),
        ],
      );
    }
    return BottomNavigationBar(
      currentIndex: abaAtual,
      type: BottomNavigationBarType.fixed,
      onTap: (nova) => setState(() => abaAtual = nova),
      backgroundColor: c.navBg,
      selectedItemColor: c.accent,
      unselectedItemColor: c.textMuted,
      selectedFontSize: 11,
      unselectedFontSize: 11,
      items: [
        const BottomNavigationBarItem(icon: Icon(Icons.location_on_outlined), label: 'Conferir'),
        const BottomNavigationBarItem(icon: Icon(Icons.open_with), label: 'Reposic.'),
        const BottomNavigationBarItem(icon: Icon(Icons.warning_amber_rounded), label: 'Problema'),
        BottomNavigationBarItem(
          icon: Badge(
            isLabelVisible: placasFilaCountBadge > 0,
            label: Text('$placasFilaCountBadge'),
            child: const Icon(Icons.history_rounded),
          ),
          label: 'Histórico',
        ),
        const BottomNavigationBarItem(icon: Icon(Icons.settings_outlined), label: 'Ajustes'),
      ],
    );
  }

  PopupMenuItem<String> _menuItemModulo(
    FieldOpsColors c, {
    required String id,
    required IconData icone,
    required Color cor,
    required String titulo,
    int badge = 0,
  }) {
    final ativo = moduloAtivo == id;
    return PopupMenuItem<String>(
      value: id,
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: cor.withOpacity(ativo ? 0.25 : 0.14),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: cor.withOpacity(ativo ? 0.85 : 0.35)),
            ),
            alignment: Alignment.center,
            child: Icon(icone, size: 17, color: cor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              titulo,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: ativo ? FontWeight.w800 : FontWeight.w600,
                color: c.textPrimary,
              ),
            ),
          ),
          if (badge > 0) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
              decoration: BoxDecoration(
                color: c.warning,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                '$badge',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          if (ativo) Icon(Icons.check_rounded, size: 18, color: c.accent),
        ],
      ),
    );
  }

  IconData _iconeModuloAtivo() {
    switch (moduloAtivo) {
      case 'os_movel':
        return Icons.smartphone;
      case 'medidas_rds':
        return Icons.speed;
      case 'metas':
        return Icons.insights_rounded;
      default:
        return Icons.location_on;
    }
  }

  String _tituloModuloAtivo() {
    switch (moduloAtivo) {
      case 'os_movel':
        return 'OS Dispositivo Móvel';
      case 'medidas_rds':
        return 'Medidas RDS';
      case 'metas':
        return 'Minhas Metas';
      default:
        return 'Placas';
    }
  }

  Widget _buildPortaoInicial() {
    final c = FieldOpsColors.of(context);
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: c.isDark
                ? const [Color(0xFF061326), Color(0xFF07111C)]
                : [const Color(0xFFE0F2FE), c.bg],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: c.border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(c.isDark ? 0.35 : 0.10),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF0284C7), Color(0xFF38BDF8)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0EA5E9).withOpacity(0.35),
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Icon(Icons.engineering_rounded, color: Colors.white, size: 28),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'MSGÁS SERVIÇO DE CAMPO',
                              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: c.textPrimary, letterSpacing: 0.2),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Conecte ao IFS10 para operar online ou entre em Modo Offline no campo.',
                              style: TextStyle(fontSize: 12, color: c.accentSoft),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (statusSessao == 'verificando')
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Center(child: CircularProgressIndicator(color: c.accent)),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: statusSessao == 'ok'
                            ? c.success.withOpacity(0.14)
                            : c.warning.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: statusSessao == 'ok' ? c.success : c.warning,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            statusSessao == 'ok' ? Icons.verified_user_rounded : Icons.lock_clock_rounded,
                            color: statusSessao == 'ok' ? c.success : c.warning,
                            size: 19,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              statusSessao == 'ok'
                                  ? 'Sessão IFS ativa ($latenciaMs ms). Escolha como deseja entrar:'
                                  : 'Sessão não autenticada ou sem rede. Faça login no IFS ou entre Sem Wi-Fi.',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.textPrimary),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 14),
                  if (statusSessao == 'ok') ...[
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: c.success,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                      ),
                      onPressed: () {
                        setState(() {
                          modoOffline = false;
                          mostrandoPortaoInicial = false;
                        });
                      },
                      icon: const Icon(Icons.check_circle_outline_rounded),
                      label: const Text('Continuar Conectado no IFS (Online)', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(height: 10),
                  ],
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                    ),
                    onPressed: () async {
                      if (statusSessao == 'ok') {
                        await IfsClient().limparSessao();
                      }
                      await _permissoesService.limparEstado();
                      if (!mounted) return;
                      setState(() => mostrandoLoginWeb = true);
                    },
                    icon: const Icon(Icons.language_rounded),
                    label: Text(
                      statusSessao == 'ok'
                          ? 'Trocar Conta / Logar Novamente no IFS'
                          : 'Entrar no IFS (Navegador do App)',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      children: [
                        Expanded(child: Divider(color: c.border)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text('OU SEM INTERNET', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: c.textMuted)),
                        ),
                        Expanded(child: Divider(color: c.border)),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.warning,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                    ),
                    onPressed: () {
                      setState(() {
                        modoOffline = true;
                        mostrandoPortaoInicial = false;
                      });
                    },
                    icon: const Icon(Icons.wifi_off_rounded),
                    label: const Text('Entrar Sem Wi-Fi / Modo Offline', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBannerRecomendacao() {
    final c = FieldOpsColors.of(context);
    final tipo = bannerRecomendacaoTipo!;
    final paraOffline = tipo == 'sem_rede' || tipo == 'lerdo';
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 10, 14, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.warning.withOpacity(0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.warning),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tipo == 'sem_rede'
                ? '📡 Sem resposta do IFS'
                : (tipo == 'lerdo'
                    ? '🐢 Conexão Lenta Detectada (> 5s)'
                    : '🌐 Conexão com o IFS Detectada!'),
            style: TextStyle(fontWeight: FontWeight.w800, color: c.warning),
          ),
          const SizedBox(height: 4),
          Text(
            paraOffline
                ? 'Recomendamos mudar para o Modo Offline para registrar coordenadas e fotos no aparelho sem travar.'
                : 'O IFS voltou a responder. Deseja mudar para Online e pré-processar os $placasFilaCountBadge item(ns) salvos?',
            style: TextStyle(fontSize: 12, color: c.textSecondary),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: paraOffline ? c.warning : c.success,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    setState(() {
                      modoOffline = paraOffline;
                      bannerRecomendacaoTipo = null;
                      if (!paraOffline && placasFilaCountBadge > 0) abaAtual = 3;
                    });
                    if (!paraOffline) {
                      unawaited(_verificarPermissoesDaSessao());
                    }
                  },
                  child: Text(paraOffline ? 'Mudar para Offline' : 'Ir para Online'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () => setState(() => bannerRecomendacaoTipo = null),
                child: const Text('Agora não'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
