import 'package:flutter/material.dart';

class FieldOpsColors extends ThemeExtension<FieldOpsColors> {
  final bool isDark;
  final Color bg;
  final Color surface;
  final Color surfaceAlt;
  final Color surfaceElevated;
  final Color inputBg;
  final Color navBg;
  final Color chipBg;
  final Color border;
  final Color borderSubtle;
  final Color heroGradStart;
  final Color heroGradEnd;
  final Color heroBorder;
  final Color heroTitle;
  final Color heroSubtitle;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color accentSoft;
  final Color success;
  final Color warning;
  final Color danger;
  final Color purple;

  const FieldOpsColors({
    required this.isDark,
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.surfaceElevated,
    required this.inputBg,
    required this.navBg,
    required this.chipBg,
    required this.border,
    required this.borderSubtle,
    required this.heroGradStart,
    required this.heroGradEnd,
    required this.heroBorder,
    required this.heroTitle,
    required this.heroSubtitle,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.accentSoft,
    required this.success,
    required this.warning,
    required this.danger,
    required this.purple,
  });

  static const FieldOpsColors dark = FieldOpsColors(
    isDark: true,
    bg: Color(0xFF07111C),
    surface: Color(0xFF101F34),
    surfaceAlt: Color(0xFF0E1D31),
    surfaceElevated: Color(0xFF132D52),
    inputBg: Color(0xFF07111C),
    navBg: Color(0xFF0E1C2B),
    chipBg: Color(0xFF162A44),
    border: Color(0xFF233650),
    borderSubtle: Color(0xFF1E3350),
    heroGradStart: Color(0xFF0C1D36),
    heroGradEnd: Color(0xFF132D52),
    heroBorder: Color(0xFF28466E),
    heroTitle: Color(0xFFFFFFFF),
    heroSubtitle: Color(0xFF93C5FD),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFE2E8F0),
    textMuted: Color(0xFF94A3B8),
    accent: Color(0xFF38BDF8),
    accentSoft: Color(0xFF7DD3FC),
    success: Color(0xFF10B981),
    warning: Color(0xFFF59E0B),
    danger: Color(0xFFEF4444),
    purple: Color(0xFFA855F7),
  );

  static const FieldOpsColors light = FieldOpsColors(
    isDark: false,
    bg: Color(0xFFF1F5F9),
    surface: Color(0xFFFFFFFF),
    surfaceAlt: Color(0xFFF8FAFC),
    surfaceElevated: Color(0xFFE0F2FE),
    inputBg: Color(0xFFF8FAFC),
    navBg: Color(0xFFFFFFFF),
    chipBg: Color(0xFFE2E8F0),
    border: Color(0xFFCBD5E1),
    borderSubtle: Color(0xFFE2E8F0),
    heroGradStart: Color(0xFF003B6F),
    heroGradEnd: Color(0xFF0369A1),
    heroBorder: Color(0xFF0284C7),
    heroTitle: Color(0xFFFFFFFF),
    heroSubtitle: Color(0xFFDBEAFE),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF334155),
    textMuted: Color(0xFF64748B),
    accent: Color(0xFF0284C7),
    accentSoft: Color(0xFF0369A1),
    success: Color(0xFF059669),
    warning: Color(0xFFD97706),
    danger: Color(0xFFDC2626),
    purple: Color(0xFF7C3AED),
  );

  static FieldOpsColors of(BuildContext context) {
    final ext = Theme.of(context).extension<FieldOpsColors>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.light ? light : dark;
  }

  @override
  FieldOpsColors copyWith({
    bool? isDark,
    Color? bg,
    Color? surface,
    Color? surfaceAlt,
    Color? surfaceElevated,
    Color? inputBg,
    Color? navBg,
    Color? chipBg,
    Color? border,
    Color? borderSubtle,
    Color? heroGradStart,
    Color? heroGradEnd,
    Color? heroBorder,
    Color? heroTitle,
    Color? heroSubtitle,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? accent,
    Color? accentSoft,
    Color? success,
    Color? warning,
    Color? danger,
    Color? purple,
  }) {
    return FieldOpsColors(
      isDark: isDark ?? this.isDark,
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      surfaceElevated: surfaceElevated ?? this.surfaceElevated,
      inputBg: inputBg ?? this.inputBg,
      navBg: navBg ?? this.navBg,
      chipBg: chipBg ?? this.chipBg,
      border: border ?? this.border,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      heroGradStart: heroGradStart ?? this.heroGradStart,
      heroGradEnd: heroGradEnd ?? this.heroGradEnd,
      heroBorder: heroBorder ?? this.heroBorder,
      heroTitle: heroTitle ?? this.heroTitle,
      heroSubtitle: heroSubtitle ?? this.heroSubtitle,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textMuted: textMuted ?? this.textMuted,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      danger: danger ?? this.danger,
      purple: purple ?? this.purple,
    );
  }

  @override
  FieldOpsColors lerp(ThemeExtension<FieldOpsColors>? other, double t) {
    if (other is! FieldOpsColors) return this;
    return FieldOpsColors(
      isDark: t < 0.5 ? isDark : other.isDark,
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceAlt: Color.lerp(surfaceAlt, other.surfaceAlt, t)!,
      surfaceElevated: Color.lerp(surfaceElevated, other.surfaceElevated, t)!,
      inputBg: Color.lerp(inputBg, other.inputBg, t)!,
      navBg: Color.lerp(navBg, other.navBg, t)!,
      chipBg: Color.lerp(chipBg, other.chipBg, t)!,
      border: Color.lerp(border, other.border, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      heroGradStart: Color.lerp(heroGradStart, other.heroGradStart, t)!,
      heroGradEnd: Color.lerp(heroGradEnd, other.heroGradEnd, t)!,
      heroBorder: Color.lerp(heroBorder, other.heroBorder, t)!,
      heroTitle: Color.lerp(heroTitle, other.heroTitle, t)!,
      heroSubtitle: Color.lerp(heroSubtitle, other.heroSubtitle, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      purple: Color.lerp(purple, other.purple, t)!,
    );
  }
}

class AppTheme {
  static ThemeMode parseThemeMode(String v) {
    switch (v.trim().toLowerCase()) {
      case 'claro':
      case 'light':
        return ThemeMode.light;
      case 'sistema':
      case 'system':
        return ThemeMode.system;
      default:
        return ThemeMode.dark;
    }
  }

  static ThemeData dark() {
    const c = FieldOpsColors.dark;
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: c.bg,
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF0C1D36),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      colorScheme: ColorScheme.dark(
        primary: c.accent,
        secondary: c.success,
        surface: c.surface,
        onSurface: c.textPrimary,
      ),
      cardTheme: CardTheme(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: c.border),
        ),
      ),
      dialogTheme: DialogTheme(
        backgroundColor: c.surface,
        titleTextStyle: TextStyle(color: c.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
        contentTextStyle: TextStyle(color: c.textSecondary, fontSize: 13.5),
      ),
      extensions: const [FieldOpsColors.dark],
    );
  }

  static ThemeData light() {
    const c = FieldOpsColors.light;
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: c.bg,
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF003B6F),
        foregroundColor: Colors.white,
        elevation: 2,
      ),
      colorScheme: ColorScheme.light(
        primary: c.accent,
        secondary: c.success,
        surface: c.surface,
        onSurface: c.textPrimary,
      ),
      cardTheme: CardTheme(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: c.border),
        ),
      ),
      dialogTheme: DialogTheme(
        backgroundColor: c.surface,
        titleTextStyle: TextStyle(color: c.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
        contentTextStyle: TextStyle(color: c.textSecondary, fontSize: 13.5),
      ),
      extensions: const [FieldOpsColors.light],
    );
  }
}
