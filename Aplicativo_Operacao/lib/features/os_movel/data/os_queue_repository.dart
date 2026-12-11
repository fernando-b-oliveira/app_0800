import '../../../core/logging/app_logger.dart';
import '../../../core/storage/cofre_dispositivo_service.dart';
import '../domain/formatar_falha_campo.dart';
import '../domain/os_offline_models.dart';

/// Persiste e recupera localmente o snapshot das últimas OS vinculadas ao técnico
/// para exibição e continuidade de trabalho quando o servidor/login cair.
class OsQueueRepository {
  final CofreDispositivoService _cofre;

  OsQueueRepository({CofreDispositivoService? cofre})
      : _cofre = cofre ?? CofreDispositivoService();

  Future<void> salvarSnapshot({
    required TecnicoMovel tecnico,
    required List<OrdemMovelItem> ordens,
  }) async {
    try {
      final snap = OsFilaSnapshot(
        atualizadoEmIso: DateTime.now().toIso8601String(),
        tecnico: tecnico,
        ordens: ordens,
      );
      await _cofre.salvarCacheFilaOs(snap.toJson());
    } catch (e) {
      AppLogger.i.warn('OsQueueRepository', 'Falha ao persistir snapshot offline de OS', erro: e);
    }
  }

  Future<OsFilaSnapshot?> lerUltimoSnapshot({String usuarioEsperado = ''}) async {
    final raw = await _cofre.lerCacheFilaOs();
    if (raw == null || raw.isEmpty) return null;
    try {
      final snap = OsFilaSnapshot.fromJson(raw);
      if (snap.ordens.isEmpty && snap.tecnico.resourceId.isEmpty) return null;
      final esperado = usuarioEsperado.replaceAll(RegExp(r'[\r\n\t]+'), '').trim().toUpperCase();
      if (esperado.isNotEmpty) {
        final rId = snap.tecnico.resourceId.replaceAll(RegExp(r'[\r\n\t]+'), '').trim().toUpperCase();
        final eId = snap.tecnico.employeeId.replaceAll(RegExp(r'[\r\n\t]+'), '').trim().toUpperCase();
        if (rId != esperado && eId != esperado) {
          AppLogger.i.warn(
            'OsQueueRepository',
            'Snapshot offline descartado por pertencer a outro usuário',
            detalhes: {'esperado': esperado, 'snapshot': rId.isNotEmpty ? rId : eId},
          );
          return null;
        }
      }
      return snap;
    } catch (e) {
      AppLogger.i.warn('OsQueueRepository', 'Snapshot offline de OS inválido', erro: e);
      return null;
    }
  }

  TecnicoMovel criarTecnicoFallbackLocal({String usuarioSugerido = ''}) {
    final user = usuarioSugerido.trim().isNotEmpty
        ? usuarioSugerido.trim().toUpperCase()
        : _cofre.obterUsuarioSessaoAtual().trim().toUpperCase();
    return TecnicoMovel(
      site: 'CGR',
      orgCode: 'OCGR',
      company: 'MSGAS',
      employeeId: user == 'DISPOSITIVO LOCAL' ? '' : user,
      resourceId: user == 'DISPOSITIVO LOCAL' ? 'OFFLINE' : user,
      resourceSeq: 0,
    );
  }
}
