import '../../../core/logging/app_logger.dart';
import '../../../core/storage/cofre_dispositivo_service.dart';
import '../../../core/sync/serial_async_lock.dart';
import '../domain/os_offline_models.dart';

/// Repositório local atômico da fila de Ordens de Serviço abertas Offline (`OFF-...`).
class OsOfflineRepository {
  final CofreDispositivoService _cofre;
  static final SerialAsyncLock _lock = SerialAsyncLock();

  OsOfflineRepository({CofreDispositivoService? cofre})
      : _cofre = cofre ?? CofreDispositivoService();

  Future<List<OsOfflineRegistro>> _listarSemLock() async {
    final brutos = await _cofre.lerOsOfflineBrutas();
    final lista = <OsOfflineRegistro>[];
    for (final raw in brutos) {
      try {
        final reg = OsOfflineRegistro.fromJson(raw);
        if (reg.localId.isNotEmpty) {
          lista.add(reg);
        }
      } catch (e) {
        AppLogger.i.warn('OsOfflineRepo', 'Registro OS offline corrompido ignorado', erro: e);
      }
    }
    lista.sort((a, b) => b.criadoEmIso.compareTo(a.criadoEmIso));
    return lista;
  }

  Future<List<OsOfflineRegistro>> listar() => _lock.run(_listarSemLock);

  Future<void> salvarOuAtualizar(OsOfflineRegistro reg) => _lock.run(() async {
        final atual = await _listarSemLock();
        final idx = atual.indexWhere((e) => e.localId == reg.localId);
        final atualizado = reg.copyWith(atualizadoEmIso: DateTime.now().toIso8601String());
        if (idx >= 0) {
          atual[idx] = atualizado;
        } else {
          atual.insert(0, atualizado);
        }
        await _cofre.salvarOsOfflineBrutas(atual.map((e) => e.toJson()).toList());
      });

  Future<void> remover(String localId) => _lock.run(() async {
        final atual = await _listarSemLock();
        atual.removeWhere((e) => e.localId == localId);
        await _cofre.salvarOsOfflineBrutas(atual.map((e) => e.toJson()).toList());
      });
}
