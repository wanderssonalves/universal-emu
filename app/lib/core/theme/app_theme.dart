import 'package:flutter/material.dart';

class AppTheme {
  static const Color background = Color(0xFF0E1015);
  static const Color surface = Color(0xFF161922);
  static const Color surfaceElevated = Color(0xFF1E2230);
  static const Color border = Color(0xFF262B3D);
  static const Color accent = Color(0xFF3B82F6);
  static const Color playGreen = Color(0xFF22C55E);

  static ThemeData dark() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,
      colorScheme: const ColorScheme.dark(
        primary: accent,
        secondary: playGreen,
        surface: surface,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: border),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        elevation: 0,
        centerTitle: false,
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: Color(0x2A3B82F6),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: surface,
        indicatorColor: Color(0x2A3B82F6),
      ),
    );
  }
}
