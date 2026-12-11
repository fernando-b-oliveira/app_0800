import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class SyncStatusBar extends StatelessWidget {
  final bool offlineOuCache;
  final bool sessaoExpirada;
  final bool sincronizando;
  final String? cacheAtualizadoEmIso;
  final int osOfflineCount;
  final int outboxCount;
  final String? avisoExtra;
  final VoidCallback? onSincronizar;
  final VoidCallback? onReconectar;

  const SyncStatusBar({
    super.key,
    required this.offlineOuCache,
    this.sessaoExpirada = false,
    this.sincronizando = false,
    this.cacheAtualizadoEmIso,
    this.osOfflineCount = 0,
    this.outboxCount = 0,
    this.avisoExtra,
    this.onSincronizar,
    this.onReconectar,
  });

  int get totalPendentes => osOfflineCount + outboxCount;

  String _fmtData(String? iso) {
    if (iso == null || iso.trim().isEmpty) return '';
    final dt = DateTime.tryParse(iso);
    if (dt == null) return '';
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mi = dt.minute.toString().padLeft(2, '0');
    return '$dd/$mm $hh:$mi';
  }

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final corBase = sessaoExpirada
        ? c.danger
        : (offlineOuCache
            ? c.warning
            : (totalPendentes > 0 ? c.accent : c.success));

    final dtStr = _fmtData(cacheAtualizadoEmIso);
    final titulo = sessaoExpirada
        ? 'Sessão IFS10 expirada · Modo Offline'
        : offlineOuCache
            ? 'Modo Offline · Últimas OS em cache${dtStr.isNotEmpty ? ' ($dtStr)' : ''}'
            : totalPendentes > 0
                ? 'Conexão restaurada · $totalPendentes pendência(s) para sincronizar'
                : 'Conectado ao IFS10${dtStr.isNotEmpty ? ' · Sync $dtStr' : ''}';

    final subtituloParts = <String>[
      if (osOfflineCount > 0) '$osOfflineCount OS Offline',
      if (outboxCount > 0) '$outboxCount ação(ões) na fila',
      if ((avisoExtra ?? '').trim().isNotEmpty) avisoExtra!.trim(),
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: corBase.withOpacity(c.isDark ? 0.14 : 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: corBase.withOpacity(0.65), width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                sessaoExpirada
                    ? Icons.lock_clock_rounded
                    : (offlineOuCache
                        ? Icons.cloud_off_rounded
                        : (totalPendentes > 0 ? Icons.sync_problem_rounded : Icons.cloud_done_rounded)),
                size: 20,
                color: corBase,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      titulo,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: c.textPrimary,
                      ),
                    ),
                    if (subtituloParts.isNotEmpty)
                      Text(
                        subtituloParts.join(' · '),
                        style: TextStyle(fontSize: 11, color: c.textSecondary, fontWeight: FontWeight.w600),
                      ),
                  ],
                ),
              ),
              if (offlineOuCache && onReconectar != null && !sincronizando)
                TextButton.icon(
                  onPressed: onReconectar,
                  icon: Icon(Icons.refresh_rounded, size: 17, color: corBase),
                  label: Text(
                    sessaoExpirada ? 'Entrar' : 'Reconectar',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: corBase),
                  ),
                ),
            ],
          ),
          if (totalPendentes > 0 && onSincronizar != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 46,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: offlineOuCache || sessaoExpirada ? c.warning : c.accent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: sincronizando ? null : onSincronizar,
                icon: sincronizando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                      )
                    : const Icon(Icons.sync_rounded, size: 20),
                label: Text(
                  sincronizando
                      ? 'Sincronizando pendências com o IFS10...'
                      : (offlineOuCache || sessaoExpirada
                          ? 'Reconectar e Sincronizar OS ($totalPendentes)'
                          : 'Sincronizar OS ($totalPendentes)'),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
