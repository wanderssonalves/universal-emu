import 'package:flutter/material.dart';

/// ============================================================================
/// Universal Emu â€” Design Tokens
/// DireÃ§Ã£o: Console Archive (carvÃ£o quente, editorial, acento Ãºnico "Ember").
/// Fonte da verdade visual: docs/design/DIRECTION.md e o board do Figma
/// "Universal Emu â€” Design System".
///
/// Regra: nenhuma cor, espaÃ§amento, raio, duraÃ§Ã£o ou sombra deve ser escrita
/// "na mÃ£o" fora deste arquivo. Widgets consomem estes tokens (ou os aliases
/// legados de `AppColors`, que apontam para cÃ¡).
/// ============================================================================

/// Paleta semÃ¢ntica. Cores de console NÃƒO ficam aqui â€” elas vivem em
/// `console_branding.dart` e sÃ£o usadas apenas como sinal (borda/realce).
abstract final class AppPalette {
  // SuperfÃ­cies
  static const Color bg = Color(0xFF0E0D0B);
  static const Color surface = Color(0xFF171512);
  static const Color surfaceAlt = Color(0xFF1F1C18);
  static const Color sidebar = Color(0xFF12100E);

  // Linhas
  static const Color border = Color(0xFF2E2A24);
  static const Color borderSubtle = Color(0xFF221F1A);

  // Texto
  static const Color text = Color(0xFFF2EDE4);
  static const Color textMuted = Color(0xFFA39B8D);
  static const Color textDisabled = Color(0xFF6B645A);

  // Acento Ãºnico (Ember)
  static const Color accent = Color(0xFFE8A33D);
  static const Color accentBright = Color(0xFFF0B45C);
  static const Color accentSoft = Color(0xFF3A2A14);
  static const Color onAccent = Color(0xFF141008);

  // SemÃ¢ntica de estado
  static const Color success = Color(0xFF7FB069);
  static const Color danger = Color(0xFFD96C5F);
  static const Color warning = Color(0xFFE8C547);
  static const Color info = Color(0xFF7C93A8);

  // Scrims (overlays)
  static const Color scrim = Color(0xCC0A0908);
  static const Color scrimStrong = Color(0xF20B0A09);
}

/// Escala de espaÃ§amento â€” grid base de 4px.
abstract final class Spacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;
  static const double huge = 64;
}

/// Raios contidos: 4/8/12/16. Nada de 24+ em cards.
abstract final class Radii {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double pill = 999;

  static BorderRadius get xsAll => BorderRadius.circular(xs);
  static BorderRadius get smAll => BorderRadius.circular(sm);
  static BorderRadius get mdAll => BorderRadius.circular(md);
  static BorderRadius get lgAll => BorderRadius.circular(lg);
  static BorderRadius get pillAll => BorderRadius.circular(pill);
}

/// Tipografia. Display = Space Grotesk, leitura = Inter, dados = JetBrains Mono.
abstract final class AppTypography {
  static const String displayFamily = 'SpaceGrotesk';
  static const String bodyFamily = 'Inter';
  static const String monoFamily = 'JetBrainsMono';

  static const TextStyle display = TextStyle(
    fontFamily: displayFamily,
    fontSize: 96,
    height: 1.0,
    fontWeight: FontWeight.w700,
    letterSpacing: -2,
    color: AppPalette.text,
  );

  static const TextStyle h1 = TextStyle(
    fontFamily: displayFamily,
    fontSize: 40,
    height: 1.15,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
    color: AppPalette.text,
  );

  static const TextStyle h2 = TextStyle(
    fontFamily: displayFamily,
    fontSize: 28,
    height: 1.2,
    fontWeight: FontWeight.w700,
    color: AppPalette.text,
  );

  static const TextStyle h3 = TextStyle(
    fontFamily: displayFamily,
    fontSize: 22,
    height: 1.25,
    fontWeight: FontWeight.w500,
    color: AppPalette.text,
  );

  static const TextStyle title = TextStyle(
    fontFamily: bodyFamily,
    fontSize: 16,
    height: 1.3,
    fontWeight: FontWeight.w600,
    color: AppPalette.text,
  );

  static const TextStyle body = TextStyle(
    fontFamily: bodyFamily,
    fontSize: 15,
    height: 1.5,
    fontWeight: FontWeight.w400,
    color: AppPalette.text,
  );

  static const TextStyle bodyMuted = TextStyle(
    fontFamily: bodyFamily,
    fontSize: 15,
    height: 1.5,
    fontWeight: FontWeight.w400,
    color: AppPalette.textMuted,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: bodyFamily,
    fontSize: 12,
    height: 1.4,
    fontWeight: FontWeight.w400,
    color: AppPalette.textMuted,
  );

  static const TextStyle label = TextStyle(
    fontFamily: monoFamily,
    fontSize: 11,
    height: 1.45,
    fontWeight: FontWeight.w500,
    letterSpacing: 1.5,
    color: AppPalette.textMuted,
  );

  static const TextStyle mono = TextStyle(
    fontFamily: monoFamily,
    fontSize: 12,
    height: 1.4,
    fontWeight: FontWeight.w400,
    color: AppPalette.textMuted,
  );

  static const TextTheme textTheme = TextTheme(
    displayLarge: display,
    displayMedium: TextStyle(
      fontFamily: displayFamily,
      fontSize: 64,
      height: 1.05,
      fontWeight: FontWeight.w700,
      letterSpacing: -1.5,
      color: AppPalette.text,
    ),
    displaySmall: TextStyle(
      fontFamily: displayFamily,
      fontSize: 48,
      height: 1.1,
      fontWeight: FontWeight.w700,
      letterSpacing: -1,
      color: AppPalette.text,
    ),
    headlineLarge: h1,
    headlineMedium: h2,
    headlineSmall: h3,
    titleLarge: TextStyle(
      fontFamily: displayFamily,
      fontSize: 20,
      height: 1.25,
      fontWeight: FontWeight.w500,
      color: AppPalette.text,
    ),
    titleMedium: title,
    titleSmall: TextStyle(
      fontFamily: bodyFamily,
      fontSize: 14,
      height: 1.3,
      fontWeight: FontWeight.w600,
      color: AppPalette.text,
    ),
    bodyLarge: body,
    bodyMedium: TextStyle(
      fontFamily: bodyFamily,
      fontSize: 14,
      height: 1.45,
      fontWeight: FontWeight.w400,
      color: AppPalette.text,
    ),
    bodySmall: caption,
    labelLarge: TextStyle(
      fontFamily: bodyFamily,
      fontSize: 14,
      height: 1.2,
      fontWeight: FontWeight.w600,
      color: AppPalette.text,
    ),
    labelMedium: mono,
    labelSmall: label,
  );
}

/// ElevaÃ§Ã£o â€” sombras pretas discretas. Sem glow colorido.
abstract final class Elevation {
  static const List<BoxShadow> level0 = <BoxShadow>[];

  static const List<BoxShadow> level1 = <BoxShadow>[
    BoxShadow(
      color: Color(0x33000000),
      blurRadius: 8,
      offset: Offset(0, 2),
    ),
  ];

  static const List<BoxShadow> level2 = <BoxShadow>[
    BoxShadow(
      color: Color(0x40000000),
      blurRadius: 16,
      offset: Offset(0, 6),
    ),
  ];

  static const List<BoxShadow> level3 = <BoxShadow>[
    BoxShadow(
      color: Color(0x59000000),
      blurRadius: 32,
      offset: Offset(0, 12),
    ),
  ];

  /// Anel de foco de 2px (offset visual via spread), conforme acessibilidade.
  static List<BoxShadow> focusRing(Color color, {double width = 2}) => <BoxShadow>[
        BoxShadow(color: color, blurRadius: 0, spreadRadius: width),
      ];

  static List<BoxShadow> focusRingWithDepth(Color color) => <BoxShadow>[
        ...focusRing(color),
        ...level1,
      ];
}

/// Movimento â€” curto, funcional, com reduce-motion respeitado pelo framework.
abstract final class Motion {
  static const Duration fast = Duration(milliseconds: 120);
  static const Duration medium = Duration(milliseconds: 180);
  static const Duration slow = Duration(milliseconds: 240);
  static const Duration ambient = Duration(milliseconds: 500);

  static const Curve standard = Curves.easeOutCubic;
  static const Curve emphasized = Curves.easeOutQuint;
  static const Curve exit = Curves.easeInCubic;
}

/// Tokens expostos via `Theme.of(context).extension<AppTokens>()`.
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.bg,
    required this.surface,
    required this.surfaceAlt,
    required this.sidebar,
    required this.border,
    required this.borderSubtle,
    required this.text,
    required this.textMuted,
    required this.textDisabled,
    required this.accent,
    required this.accentBright,
    required this.accentSoft,
    required this.onAccent,
    required this.success,
    required this.danger,
    required this.warning,
    required this.info,
    required this.scrim,
  });

  final Color bg;
  final Color surface;
  final Color surfaceAlt;
  final Color sidebar;
  final Color border;
  final Color borderSubtle;
  final Color text;
  final Color textMuted;
  final Color textDisabled;
  final Color accent;
  final Color accentBright;
  final Color accentSoft;
  final Color onAccent;
  final Color success;
  final Color danger;
  final Color warning;
  final Color info;
  final Color scrim;

  static const AppTokens dark = AppTokens(
    bg: AppPalette.bg,
    surface: AppPalette.surface,
    surfaceAlt: AppPalette.surfaceAlt,
    sidebar: AppPalette.sidebar,
    border: AppPalette.border,
    borderSubtle: AppPalette.borderSubtle,
    text: AppPalette.text,
    textMuted: AppPalette.textMuted,
    textDisabled: AppPalette.textDisabled,
    accent: AppPalette.accent,
    accentBright: AppPalette.accentBright,
    accentSoft: AppPalette.accentSoft,
    onAccent: AppPalette.onAccent,
    success: AppPalette.success,
    danger: AppPalette.danger,
    warning: AppPalette.warning,
    info: AppPalette.info,
    scrim: AppPalette.scrim,
  );

  @override
  AppTokens copyWith({
    Color? bg,
    Color? surface,
    Color? surfaceAlt,
    Color? sidebar,
    Color? border,
    Color? borderSubtle,
    Color? text,
    Color? textMuted,
    Color? textDisabled,
    Color? accent,
    Color? accentBright,
    Color? accentSoft,
    Color? onAccent,
    Color? success,
    Color? danger,
    Color? warning,
    Color? info,
    Color? scrim,
  }) {
    return AppTokens(
      bg: bg ?? this.bg,
      surface: surface ?? this.surface,
      surfaceAlt: surfaceAlt ?? this.surfaceAlt,
      sidebar: sidebar ?? this.sidebar,
      border: border ?? this.border,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      text: text ?? this.text,
      textMuted: textMuted ?? this.textMuted,
      textDisabled: textDisabled ?? this.textDisabled,
      accent: accent ?? this.accent,
      accentBright: accentBright ?? this.accentBright,
      accentSoft: accentSoft ?? this.accentSoft,
      onAccent: onAccent ?? this.onAccent,
      success: success ?? this.success,
      danger: danger ?? this.danger,
      warning: warning ?? this.warning,
      info: info ?? this.info,
      scrim: scrim ?? this.scrim,
    );
  }

  @override
  AppTokens lerp(ThemeExtension<AppTokens>? other, double t) {
    if (other is! AppTokens) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppTokens(
      bg: mix(bg, other.bg),
      surface: mix(surface, other.surface),
      surfaceAlt: mix(surfaceAlt, other.surfaceAlt),
      sidebar: mix(sidebar, other.sidebar),
      border: mix(border, other.border),
      borderSubtle: mix(borderSubtle, other.borderSubtle),
      text: mix(text, other.text),
      textMuted: mix(textMuted, other.textMuted),
      textDisabled: mix(textDisabled, other.textDisabled),
      accent: mix(accent, other.accent),
      accentBright: mix(accentBright, other.accentBright),
      accentSoft: mix(accentSoft, other.accentSoft),
      onAccent: mix(onAccent, other.onAccent),
      success: mix(success, other.success),
      danger: mix(danger, other.danger),
      warning: mix(warning, other.warning),
      info: mix(info, other.info),
      scrim: mix(scrim, other.scrim),
    );
  }
}

/// Atalho: `context.tokens.accent`.
extension AppTokensX on BuildContext {
  AppTokens get tokens =>
      Theme.of(this).extension<AppTokens>() ?? AppTokens.dark;
}
