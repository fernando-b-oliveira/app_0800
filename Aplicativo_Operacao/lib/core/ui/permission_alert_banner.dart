import 'package:flutter/material.dart';
import '../security/ifs_permissions_service.dart';
import '../theme/app_theme.dart';

/// Aviso discreto no topo do módulo exibindo restrições reais de permissão
/// verificadas para a sessão/cookie atual, com botão `X` para ocultar até o próximo login.
class PermissionAlertBanner extends StatelessWidget {
  final String tituloModulo;
  final String usuario;
  final List<RestricaoPermissaoItem> restricoes;
  final VoidCallback onFechar;

  const PermissionAlertBanner({
    super.key,
    required this.tituloModulo,
    required this.usuario,
    required this.restricoes,
    required this.onFechar,
  });

  @override
  Widget build(BuildContext context) {
    if (restricoes.isEmpty) {
      return const SizedBox.shrink();
    }

    final c = FieldOpsColors.of(context);
    final usuarioLimpo = usuario.trim();

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 10, 14, 0),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: c.warning.withOpacity(0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.warning.withOpacity(0.85)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(Icons.gpp_maybe_rounded, color: c.warning, size: 19),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Text(
                      'Restrição de permissão · $tituloModulo',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: c.warning,
                        height: 1.2,
                      ),
                    ),
                    if (usuarioLimpo.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: c.surface.withOpacity(0.85),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: c.warning.withOpacity(0.5)),
                        ),
                        child: Text(
                          usuarioLimpo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: c.textPrimary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                key: ValueKey('perm_banner_close_$tituloModulo'),
                tooltip: 'Fechar aviso nesta sessão',
                onPressed: onFechar,
                padding: const EdgeInsets.all(6),
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                icon: Icon(Icons.close_rounded, color: c.textSecondary, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final item in restricoes)
                    Padding(
                      padding: const EdgeInsets.only(right: 6, bottom: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '• ',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: c.warning,
                              height: 1.25,
                            ),
                          ),
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: '${item.acao}: ',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: c.textPrimary,
                                      height: 1.25,
                                    ),
                                  ),
                                  TextSpan(
                                    text: item.detalhe,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w500,
                                      color: c.textSecondary,
                                      height: 1.25,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 2),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Text(
              'Verificado neste login · toque no X para ocultar até o próximo login.',
              style: TextStyle(
                fontSize: 10.5,
                color: c.textMuted,
                height: 1.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
