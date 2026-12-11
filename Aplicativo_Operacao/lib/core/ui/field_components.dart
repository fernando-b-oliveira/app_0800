import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Botão primário de campo (altura mínima 52dp, alto contraste sob sol forte).
class FieldPrimaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Color? backgroundColor;
  final Color foregroundColor;
  final bool loading;
  final bool fullWidth;

  const FieldPrimaryButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
    this.backgroundColor,
    this.foregroundColor = Colors.white,
    this.loading = false,
    this.fullWidth = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final bg = backgroundColor ?? c.accent;
    final btn = ElevatedButton(
      onPressed: loading ? null : onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: foregroundColor,
        disabledBackgroundColor: bg.withOpacity(0.4),
        disabledForegroundColor: foregroundColor.withOpacity(0.75),
        minimumSize: const Size(0, 52),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: Row(
        mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (loading)
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: foregroundColor,
              ),
            )
          else if (icon != null)
            Icon(icon, size: 20),
          if (loading || icon != null) const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
    return fullWidth ? SizedBox(width: double.infinity, child: btn) : btn;
  }
}

/// Botão secundário de campo com borda de alto contraste e área de toque >= 48dp.
class FieldSecondaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Color? accentColor;
  final bool compact;

  const FieldSecondaryButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
    this.accentColor,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final cor = accentColor ?? c.accent;
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: cor,
        side: BorderSide(color: cor.withOpacity(0.75), width: 1.3),
        backgroundColor: cor.withOpacity(c.isDark ? 0.14 : 0.08),
        minimumSize: Size(0, compact ? 42 : 48),
        padding: EdgeInsets.symmetric(horizontal: compact ? 11 : 14, vertical: compact ? 8 : 11),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: compact ? 16 : 18),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: compact ? 12 : 13, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pílula de status com contraste elevado para leitura rápida em campo.
class FieldStatusPill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  final bool dense;

  const FieldStatusPill({
    super.key,
    required this.text,
    required this.color,
    this.icon,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 10, vertical: dense ? 3 : 5),
      decoration: BoxDecoration(
        color: color.withOpacity(c.isDark ? 0.22 : 0.13),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withOpacity(0.7), width: 1.1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 12.5 : 14, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: dense ? 10.5 : 11.5,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Cartão de seção padronizado para agrupar blocos operacionais com hierarquia limpa.
class FieldSectionCard extends StatelessWidget {
  final String? title;
  final String? subtitle;
  final IconData? icon;
  final Color? accentColor;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;

  const FieldSectionCard({
    super.key,
    this.title,
    this.subtitle,
    this.icon,
    this.accentColor,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(13),
  });

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final cor = accentColor ?? c.accent;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border, width: 1.1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null && title!.isNotEmpty) ...[
            Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: cor),
                  const SizedBox(width: 7),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title!,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty)
                        Text(
                          subtitle!,
                          style: TextStyle(fontSize: 11, color: c.textMuted),
                        ),
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  trailing!,
                ],
              ],
            ),
            const SizedBox(height: 10),
          ],
          child,
        ],
      ),
    );
  }
}

/// Bloco discreto e recolhido por padrão para ocultar metadados técnicos do IFS10
/// (`TaskSeq`, `ExecSeq`, `OrgCode`, `RounddefId`, `MchCode`, `ItemId`) sem poluir o card.
class FieldTechnicalDetailsTile extends StatelessWidget {
  final String title;
  final Map<String, String> items;

  const FieldTechnicalDetailsTile({
    super.key,
    this.title = 'Detalhes técnicos IFS',
    required this.items,
  });

  @override
  Widget build(BuildContext context) {
    final validos = items.entries
        .where((e) => e.value.trim().isNotEmpty)
        .toList();
    if (validos.isEmpty) return const SizedBox.shrink();
    final c = FieldOpsColors.of(context);
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: Container(
        decoration: BoxDecoration(
          color: c.surfaceAlt.withOpacity(0.65),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: c.borderSubtle),
        ),
        child: ExpansionTile(
          initiallyExpanded: false,
          tilePadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
          childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
          visualDensity: const VisualDensity(horizontal: 0, vertical: -4),
          dense: true,
          leading: Icon(Icons.info_outline_rounded, size: 15, color: c.textMuted),
          title: Text(
            title,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: c.textMuted,
            ),
          ),
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 5,
              children: validos.map((e) {
                return RichText(
                  text: TextSpan(
                    style: TextStyle(fontSize: 11, color: c.textSecondary),
                    children: [
                      TextSpan(
                        text: '${e.key}: ',
                        style: TextStyle(fontWeight: FontWeight.w700, color: c.textMuted),
                      ),
                      TextSpan(
                        text: e.value,
                        style: TextStyle(fontWeight: FontWeight.w700, color: c.textPrimary),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}
