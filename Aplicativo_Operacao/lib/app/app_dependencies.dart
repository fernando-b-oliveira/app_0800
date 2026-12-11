import '../core/network/ifs_client.dart';
import '../core/network/ifs_gateway.dart';
import '../core/security/app_lock_service.dart';
import '../core/storage/cofre_dispositivo_service.dart';
import '../features/os_movel/data/os_movel_service.dart';
import '../features/os_movel/data/os_offline_repository.dart';
import '../features/os_movel/data/os_offline_sync_orchestrator.dart';
import '../features/os_movel/data/os_queue_repository.dart';

/// Container centralizado de dependências do aplicativo (`ARQ-04`).
///
/// Evita instanciação avulsa de serviços dentro de widgets e facilita injeção em testes.
class AppDependencies {
  final IfsGateway ifs;
  final CofreDispositivoService cofre;
  final AppLockService appLock;
  final OsMovelService osService;
  final OsQueueRepository osQueueRepo;
  final OsOfflineRepository osOfflineRepo;
  final OsOfflineSyncOrchestrator osOfflineOrchestrator;

  AppDependencies._({
    required this.ifs,
    required this.cofre,
    required this.appLock,
    required this.osService,
    required this.osQueueRepo,
    required this.osOfflineRepo,
    required this.osOfflineOrchestrator,
  });

  static AppDependencies? _instancia;

  factory AppDependencies.padrao() {
    return _instancia ??= AppDependencies.criar();
  }

  factory AppDependencies.criar({
    IfsGateway? ifs,
    CofreDispositivoService? cofre,
    AppLockService? appLock,
  }) {
    final gw = ifs ?? IfsClient();
    final cf = cofre ?? CofreDispositivoService();
    final lk = appLock ?? AppLockService();
    final osSvc = OsMovelService(ifs: gw);
    final qRepo = OsQueueRepository(cofre: cf);
    final offRepo = OsOfflineRepository(cofre: cf);
    final orch = OsOfflineSyncOrchestrator(osService: osSvc, repo: offRepo, cofre: cf);
    return AppDependencies._(
      ifs: gw,
      cofre: cf,
      appLock: lk,
      osService: osSvc,
      osQueueRepo: qRepo,
      osOfflineRepo: offRepo,
      osOfflineOrchestrator: orch,
    );
  }
}
