import 'package:flutter/material.dart';

import 'tokens.dart';

/// Aliases de cor mantidos para compatibilidade com o cÃ³digo existente.
///
/// Os nomes antigos (`bluePrimary`, `greenAction`, ...) continuam vÃ¡lidos, mas
/// todos apontam para a paleta semÃ¢ntica em `tokens.dart`. CÃ³digo novo deve
/// preferir os nomes semÃ¢nticos (`accent`, `success`, `danger`, ...).
class AppColors {
  // ----- Nomes legados (compatibilidade) -----
  static const Color bgPrimary = AppPalette.bg;
  static const Color bgSecondary = AppPalette.surfaceAlt;
  static const Color sidebarBg = AppPalette.sidebar;
  static const Color cardSurface = AppPalette.surface;
  static const Color cardSurfaceHover = AppPalette.surfaceAlt;
  static const Color border = AppPalette.border;
  static const Color borderSubtle = AppPalette.borderSubtle;

  static const Color bluePrimary = AppPalette.accent;
  static const Color blueAccent = AppPalette.accentBright;
  static const Color greenAction = AppPalette.success;
  static const Color redDanger = AppPalette.danger;
  static const Color yellowAlert = AppPalette.warning;

  static const Color textPrimary = AppPalette.text;
  static const Color textSecondary = AppPalette.textMuted;

  // ----- Nomes semÃ¢nticos (preferir nos novos widgets) -----
  static const Color bg = AppPalette.bg;
  static const Color surface = AppPalette.surface;
  static const Color surfaceAlt = AppPalette.surfaceAlt;
  static const Color sidebar = AppPalette.sidebar;
  static const Color text = AppPalette.text;
  static const Color textMuted = AppPalette.textMuted;
  static const Color textDisabled = AppPalette.textDisabled;
  static const Color accent = AppPalette.accent;
  static const Color accentBright = AppPalette.accentBright;
  static const Color accentSoft = AppPalette.accentSoft;
  static const Color onAccent = AppPalette.onAccent;
  static const Color success = AppPalette.success;
  static const Color danger = AppPalette.danger;
  static const Color warning = AppPalette.warning;
  static const Color info = AppPalette.info;
  static const Color scrim = AppPalette.scrim;
  static const Color scrimStrong = AppPalette.scrimStrong;
}

class AppTheme {
  static const Color background = AppPalette.bg;
  static const Color surface = AppPalette.surface;
  static const Color surfaceElevated = AppPalette.surfaceAlt;
  static const Color sidebar = AppPalette.sidebar;
  static const Color border = AppPalette.border;
  static const Color accent = AppPalette.accent;
  static const Color playGreen = AppPalette.success;

  /// DecoraÃ§Ã£o de card discreta (substitui o antigo "neon" com glow).
  ///
  /// O nome foi mantido para nÃ£o quebrar as ~30 chamadas existentes, mas o
  /// resultado agora Ã©: superfÃ­cie sÃ³lida, borda de 1px, sombra preta sutil e,
  /// quando focado, anel de 2px com o acento Ãºnico (sem brilho colorido).
  static BoxDecoration neonCardDecoration({
    bool focused = false,
    double radius = Radii.md,
    Color? backgroundColor,
  }) {
    return BoxDecoration(
      color: backgroundColor ?? AppPalette.surface,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: focused ? AppPalette.accent : AppPalette.border,
        width: focused ? 2 : 1,
      ),
      boxShadow: focused
          ? Elevation.focusRingWithDepth(AppPalette.accent)
          : Elevation.level1,
    );
  }

  /// Nome semÃ¢ntico para cÃ³digo novo.
  static BoxDecoration cardDecoration({
    bool focused = false,
    double radius = Radii.md,
    Color? backgroundColor,
  }) =>
      neonCardDecoration(
        focused: focused,
        radius: radius,
        backgroundColor: backgroundColor,
      );

  /// Anel de foco reutilizÃ¡vel para botÃµes e alvos interativos.
  static List<BoxShadow> focusRing({Color color = AppPalette.accent}) =>
      Elevation.focusRingWithDepth(color);

  static ThemeData dark() {
    const scheme = ColorScheme.dark(
      primary: AppPalette.accent,
      onPrimary: AppPalette.onAccent,
      primaryContainer: AppPalette.accentSoft,
      onPrimaryContainer: AppPalette.accentBright,
      secondary: AppPalette.accentBright,
      onSecondary: AppPalette.onAccent,
      surface: AppPalette.surface,
      onSurface: AppPalette.text,
      surfaceContainerHighest: AppPalette.surfaceAlt,
      onSurfaceVariant: AppPalette.textMuted,
      outline: AppPalette.border,
      outlineVariant: AppPalette.borderSubtle,
      error: AppPalette.danger,
      onError: AppPalette.bg,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: AppTypography.bodyFamily,
      scaffoldBackgroundColor: AppPalette.bg,
      canvasColor: AppPalette.bg,
      colorScheme: scheme,
      extensions: const <ThemeExtension<dynamic>>[AppTokens.dark],
      textTheme: AppTypography.textTheme,
      primaryTextTheme: AppTypography.textTheme,
      iconTheme: const IconThemeData(color: AppPalette.textMuted, size: 20),
      dividerColor: AppPalette.borderSubtle,
      focusColor: AppPalette.accent.withValues(alpha: 0.16),
      hoverColor: AppPalette.text.withValues(alpha: 0.04),
      highlightColor: AppPalette.text.withValues(alpha: 0.06),
      splashColor: AppPalette.text.withValues(alpha: 0.04),
      cardTheme: CardThemeData(
        color: AppPalette.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.md),
          side: const BorderSide(color: AppPalette.border),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppPalette.bg,
        foregroundColor: AppPalette.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: AppTypography.h3,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppPalette.accent,
          foregroundColor: AppPalette.onAccent,
          textStyle: const TextStyle(
            fontFamily: AppTypography.bodyFamily,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.sm),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.lg,
            vertical: Spacing.md,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppPalette.text,
          side: const BorderSide(color: AppPalette.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.sm),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: Spacing.lg,
            vertical: Spacing.md,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppPalette.accent,
          textStyle: const TextStyle(
            fontFamily: AppTypography.bodyFamily,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppPalette.accent,
        linearTrackColor: AppPalette.border,
        circularTrackColor: AppPalette.border,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppPalette.surfaceAlt,
        contentTextStyle: const TextStyle(
          fontFamily: AppTypography.bodyFamily,
          fontSize: 13,
          color: AppPalette.text,
        ),
        actionTextColor: AppPalette.accent,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.sm),
          side: const BorderSide(color: AppPalette.border),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: AppPalette.surfaceAlt,
          borderRadius: BorderRadius.circular(Radii.xs),
          border: Border.all(color: AppPalette.border),
        ),
        textStyle: const TextStyle(
          fontFamily: AppTypography.bodyFamily,
          fontSize: 12,
          color: AppPalette.text,
        ),
      ),
    );
  }
}
