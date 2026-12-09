import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:universal_emu/core/theme/app_theme.dart';
import 'package:universal_emu/core/theme/tokens.dart';

void main() {
  test('tema aplica a paleta Console Archive e expõe AppTokens', () {
    final theme = AppTheme.dark();

    expect(theme.brightness, Brightness.dark);
    expect(theme.colorScheme.primary, AppPalette.accent);
    expect(theme.scaffoldBackgroundColor, AppPalette.bg);
    expect(theme.extension<AppTokens>(), isNotNull);
    expect(theme.extension<AppTokens>()!.accent, AppPalette.accent);
  });

  test('card focado usa anel de acento, não glow colorido difuso', () {
    final focused = AppTheme.neonCardDecoration(focused: true);
    final idle = AppTheme.neonCardDecoration();

    final focusedBorder = focused.border! as Border;
    final idleBorder = idle.border! as Border;

    expect(focusedBorder.top.color, AppPalette.accent);
    expect(focusedBorder.top.width, 2);
    expect(idleBorder.top.color, AppPalette.border);
    expect(focused.boxShadow, isNotNull);
    expect(idle.boxShadow, isNotNull);
  });
}
