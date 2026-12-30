import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:universal_emu/core/profile/player_profile.dart';
import 'package:universal_emu/core/theme/app_theme.dart';
import 'package:universal_emu/features/player/player_screen.dart';

void main() {
  testWidgets(
      'PlayerScreen isolates video, touch controls, and HUD in separate RepaintBoundaries on mobile without blocking input',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark().copyWith(platform: TargetPlatform.android),
        home: const PlayerScreen(
          gameTitle: 'Pokemon Test',
          system: 'Nintendo 3DS',
          coreId: 'citra',
        ),
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey('player-video-repaint-boundary')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('player-touch-repaint-boundary')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('player-hud-repaint-boundary')),
      findsOneWidget,
    );

    // Tapping the minimalist corner menu button opens the compact slide-over side menu directly.
    await tester.tap(find.byKey(const ValueKey('quick-menu-pill')));
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.byKey(const ValueKey('player-side-menu')), findsOneWidget);
  });

  test(
      'PlayerSessionController only starts _raTimer when RetroAchievements is connected',
      () {
    expect(PlayerProfileStore.instance.raConnected, isFalse);

    final controller = PlayerSessionController(
      gameTitle: 'Offline Session',
      system: 'Nintendo 3DS',
      coreId: 'citra',
      initialCanSaveState: false,
    );
    addTearDown(controller.dispose);

    controller.syncRaTimerWithProfile();
    expect(controller.isRaTimerActive, isFalse);

    controller.syncRaTimerWithProfile(raConnectedOverride: true);
    expect(controller.isRaTimerActive, isTrue);

    controller.syncRaTimerWithProfile(raConnectedOverride: false);
    expect(controller.isRaTimerActive, isFalse);
  });
}
