import 'package:flutter/material.dart';

class AppColors {
  static const Color bgPrimary = Color(0xFF0B0E14);
  static const Color bgSecondary = Color(0xFF121620);
  static const Color sidebarBg = Color(0xFF0E131D);
  static const Color cardSurface = Color(0xFF151D2A);
  static const Color cardSurfaceHover = Color(0xFF1B2536);
  static const Color border = Color(0xFF29364A);
  static const Color borderSubtle = Color(0xFF1C2536);

  static const Color bluePrimary = Color(0xFF008CFF);
  static const Color blueAccent = Color(0xFF00C8FF);
  static const Color greenAction = Color(0xFF16D900);
  static const Color redDanger = Color(0xFFEF4444);
  static const Color yellowAlert = Color(0xFFFACC15);

  static const Color textPrimary = Color(0xFFF5F7FA);
  static const Color textSecondary = Color(0xFF94A3B8);
}

class AppTheme {
  static const Color background = AppColors.bgPrimary;
  static const Color surface = AppColors.cardSurface;
  static const Color surfaceElevated = AppColors.bgSecondary;
  static const Color border = AppColors.border;
  static const Color accent = AppColors.bluePrimary;
  static const Color playGreen = AppColors.greenAction;

  static BoxDecoration neonCardDecoration({
    bool focused = false,
    double radius = 12,
    Color? backgroundColor,
  }) {
    return BoxDecoration(
      color: backgroundColor ?? AppColors.cardSurface,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: focused ? AppColors.blueAccent : AppColors.border,
        width: focused ? 2 : 1,
      ),
      boxShadow: focused
          ? [
              BoxShadow(
                color: AppColors.bluePrimary.withValues(alpha: 0.45),
                blurRadius: 18,
                spreadRadius: 1,
              ),
            ]
          : null,
    );
  }

  static ThemeData dark() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: 'Segoe UI',
      scaffoldBackgroundColor: AppColors.bgPrimary,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.bluePrimary,
        secondary: AppColors.blueAccent,
        surface: AppColors.cardSurface,
        error: AppColors.redDanger,
      ),
      textTheme: const TextTheme(
        bodyLarge: TextStyle(color: AppColors.textPrimary),
        bodyMedium: TextStyle(color: AppColors.textPrimary),
        bodySmall: TextStyle(color: AppColors.textSecondary),
      ),
      cardTheme: CardThemeData(
        color: AppColors.cardSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
      dividerColor: AppColors.borderSubtle,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.bgPrimary,
        elevation: 0,
        centerTitle: false,
      ),
    );
  }
}
