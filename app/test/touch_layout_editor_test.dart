import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:universal_emu/core/theme/app_theme.dart';
import 'package:universal_emu/core/theme/console_branding.dart';
import 'package:universal_emu/features/player/mobile_touch_controls.dart';
import 'package:universal_emu/features/player/player_screen.dart'
    show JoypadBits;

void main() {
  group('TouchLayoutConfig serialization & per-console persistence', () {
    test('defaults include all 9 expected clusters in both orientations', () {
      for (final isPortrait in [true, false]) {
        final cfg = TouchLayoutConfig.defaultFor(isPortrait: isPortrait);
        for (final key in TouchLayoutConfig.clusterKeys) {
          expect(cfg.positions.containsKey(key), isTrue, reason: 'Missing $key');
          final pos = cfg.positionFor(key);
          expect(pos.dx, inInclusiveRange(0.04, 0.96));
          expect(pos.dy, inInclusiveRange(0.04, 0.96));
        }
        expect(cfg.scale, 1.0);
        expect(cfg.opacity, inInclusiveRange(0.20, 1.0));
      }
    });

    test('persists independently per consoleId and orientation in settings map',
        () {
      final baseSettings = <String, dynamic>{
        'globalAspect': 'original',
        'touchHapticsEnabled': true,
      };

      final mgbaPortrait = TouchLayoutConfig.defaultFor(isPortrait: true)
          .copyWith(scale: 1.2, opacity: 0.65)
          .withClusterPosition('dpad', const Offset(0.20, 0.80))
          .withClusterScale('abxy', 1.35);

      final psxLandscape = TouchLayoutConfig.defaultFor(isPortrait: false)
          .copyWith(scale: 0.85, opacity: 0.45)
          .withClusterPosition('shortcuts', const Offset(0.52, 0.14))
          .withClusterScale('l2', 0.9);

      var map = TouchLayoutConfig.writeToSettingsMap(
        baseSettings,
        mgbaPortrait,
        consoleId: 'mGBA',
        isPortrait: true,
      );
      map = TouchLayoutConfig.writeToSettingsMap(
        map,
        psxLandscape,
        consoleId: 'pcsx_rearmed',
        isPortrait: false,
      );

      // Unrelated settings are preserved.
      expect(map['globalAspect'], 'original');
      expect(map['touchHapticsEnabled'], isTrue);

      final restoredMgba = TouchLayoutConfig.fromSettingsMap(
        map,
        consoleId: 'mgba',
        isPortrait: true,
      );
      expect(restoredMgba.scale, closeTo(1.2, 1e-6));
      expect(restoredMgba.opacity, closeTo(0.65, 1e-6));
      expect(restoredMgba.positionFor('dpad'), const Offset(0.20, 0.80));
      expect(restoredMgba.scaleFor('abxy'), closeTo(1.35, 1e-6));
      expect(restoredMgba.scaleFor('dpad'), closeTo(1.2, 1e-6));

      final restoredPsx = TouchLayoutConfig.fromSettingsMap(
        map,
        consoleId: 'PCSX_REARMED',
        isPortrait: false,
      );
      expect(restoredPsx.scale, closeTo(0.85, 1e-6));
      expect(restoredPsx.opacity, closeTo(0.45, 1e-6));
      expect(restoredPsx.positionFor('shortcuts'), const Offset(0.52, 0.14));
      expect(restoredPsx.scaleFor('l2'), closeTo(0.9, 1e-6));

      // Unsaved orientation falls back cleanly to default.
      final mgbaLandscape = TouchLayoutConfig.fromSettingsMap(
        map,
        consoleId: 'mgba',
        isPortrait: false,
      );
      expect(mgbaLandscape.scale, 1.0);
    });

    test('falls back to legacy touchLayout_v2 keys with x/y coordinates', () {
      final legacyMap = <String, dynamic>{
        'touchLayout_v2_portrait': <String, dynamic>{
          'scale': 1.15,
          'opacity': 0.70,
          'positions': <String, dynamic>{
            'dpad': <String, dynamic>{'x': 0.22, 'y': 0.78},
          },
        },
      };

      final restored = TouchLayoutConfig.fromSettingsMap(
        legacyMap,
        consoleId: 'snes9x',
        isPortrait: true,
      );
      expect(restored.scale, closeTo(1.15, 1e-6));
      expect(restored.opacity, closeTo(0.70, 1e-6));
      expect(restored.positionFor('dpad'), const Offset(0.22, 0.78));
    });
  });

  group('TouchLayoutConfig clamping & grid snap math', () {
    test('clamps out-of-range scale, opacity, groupScales, and coordinates',
        () {
      final parsed = TouchLayoutConfig.fromJson(
        <String, dynamic>{
          'scale': 9.99,
          'opacity': 0.01,
          'positions': <String, dynamic>{
            'dpad': <String, dynamic>{'dx': -0.5, 'dy': 1.8},
            'abxy': <String, dynamic>{'dx': double.nan, 'dy': 0.5},
            'shortcuts': <String, dynamic>{'dx': 0.0, 'dy': 1.0},
          },
          'groupScales': <String, dynamic>{
            'dpad': 0.1,
            'abxy': 3.5,
            'stick': double.infinity,
          },
        },
        isPortrait: true,
      );

      expect(parsed.scale, TouchLayoutConfig.maxScale);
      expect(parsed.opacity, TouchLayoutConfig.minOpacity);
      expect(parsed.positionFor('dpad'), const Offset(0.04, 0.96));
      expect(parsed.positionFor('shortcuts'), const Offset(0.04, 0.96));
      // NaN position falls back to default.
      expect(
        parsed.positionFor('abxy'),
        TouchLayoutConfig.defaultFor(isPortrait: true).positionFor('abxy'),
      );
      expect(parsed.scaleFor('dpad'), TouchLayoutConfig.minScale);
      expect(parsed.scaleFor('abxy'), TouchLayoutConfig.maxScale);
      // Infinity groupScale ignored, falls back to global scale.
      expect(parsed.scaleFor('stick'), parsed.scale);
    });

    test('snaps coordinates to 0.02 grid and clamps into [0.04, 0.96]', () {
      expect(TouchLayoutConfig.snapValue(0.131), closeTo(0.14, 1e-6));
      expect(TouchLayoutConfig.snapValue(0.129), closeTo(0.12, 1e-6));
      expect(TouchLayoutConfig.snapValue(0.01), closeTo(0.04, 1e-6));
      expect(TouchLayoutConfig.snapValue(0.99), closeTo(0.96, 1e-6));
      expect(
        TouchLayoutConfig.snapValue(0.131, enabled: false),
        closeTo(0.131, 1e-6),
      );

      final snapped = TouchLayoutConfig.snapOffset(const Offset(0.151, 0.889));
      expect(snapped.dx, closeTo(0.16, 1e-6));
      expect(snapped.dy, closeTo(0.88, 1e-6));
    });
  });

  group('GamepadInputMath (deadzone & bitmask helpers)', () {
    test('applies deadzone with smooth rescaling and bounds clamping', () {
      expect(GamepadInputMath.applyDeadzone(0.0), 0.0);
      expect(GamepadInputMath.applyDeadzone(0.11), 0.0);
      expect(GamepadInputMath.applyDeadzone(-0.119), 0.0);
      expect(GamepadInputMath.applyDeadzone(1.0), closeTo(1.0, 1e-6));
      expect(GamepadInputMath.applyDeadzone(-1.0), closeTo(-1.0, 1e-6));
      expect(GamepadInputMath.applyDeadzone(1.5), closeTo(1.0, 1e-6));
      expect(GamepadInputMath.applyDeadzone(double.nan), 0.0);

      // Midpoint between 0.12 and 1.0 is 0.56 -> should rescale to 0.5.
      expect(GamepadInputMath.applyDeadzone(0.56), closeTo(0.5, 1e-6));
      expect(GamepadInputMath.applyDeadzone(-0.56), closeTo(-0.5, 1e-6));
    });

    test('maps analog/hat axes to Libretro D-Pad bitmask and combines masks',
        () {
      expect(GamepadInputMath.axisToDpadBits(x: 0.0, y: 0.0), 0);
      expect(
        GamepadInputMath.axisToDpadBits(x: -0.8, y: -0.8),
        JoypadBits.left | JoypadBits.up,
      );
      expect(
        GamepadInputMath.axisToDpadBits(x: 0.9, y: 0.7),
        JoypadBits.right | JoypadBits.down,
      );

      var mask = 0;
      mask = GamepadInputMath.setBit(mask, JoypadBits.a, true);
      mask = GamepadInputMath.setBit(mask, JoypadBits.b, true);
      expect(mask, JoypadBits.a | JoypadBits.b);
      mask = GamepadInputMath.setBit(mask, JoypadBits.a, false);
      expect(mask, JoypadBits.b);

      expect(
        GamepadInputMath.combineBitmasks(JoypadBits.b, JoypadBits.start),
        JoypadBits.b | JoypadBits.start,
      );
    });
  });

  group('MobileTouchControls & TouchLayoutEditorOverlay widget tests', () {
    testWidgets(
      'editor overlay renders without overflow at 360x800 and selects clusters',
      (tester) async {
        final errors = <String>[];
        final prev = FlutterError.onError;
        FlutterError.onError = (d) => errors.add(d.exceptionAsString());
        try {
          tester.view.physicalSize = const Size(360, 800);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          var exited = false;
          TouchLayoutConfig? savedConfig;
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.dark(),
              home: Scaffold(
                body: MobileTouchControls(
                  brand: ConsoleBranding.of('mgba'),
                  coreId: 'mgba',
                  system: 'Game Boy Advance',
                  isEditing: true,
                  hapticsEnabled: false,
                  onSaveLayout: (cfg, _) async => savedConfig = cfg,
                  onExitEditor: () => exited = true,
                  onButton: (_, __) {},
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(errors, isEmpty, reason: errors.join('\n'));
          expect(
            find.byKey(const ValueKey('touch-layout-editor-bar')),
            findsOneWidget,
          );
          expect(find.text('Global'), findsOneWidget);
          expect(find.text('Grade (Snap)'), findsOneWidget);
          expect(find.text('Resetar Padrão'), findsOneWidget);
          expect(find.text('Salvar'), findsOneWidget);

          // Tap D-Pad cluster to select it.
          await tester.tap(find.byKey(const ValueKey('touch-cluster-dpad')));
          await tester.pump();
          expect(find.text('D-Pad'), findsOneWidget);

          // Toggle Snap off.
          await tester.tap(find.byKey(const ValueKey('touch-editor-snap-toggle')));
          await tester.pump();

          // Tap Save and verify callback fires.
          await tester.tap(find.byKey(const ValueKey('touch-editor-save-btn')));
          await tester.pumpAndSettle();
          expect(savedConfig, isNotNull);
          expect(exited, isTrue);
        } finally {
          FlutterError.onError = prev;
        }
      },
    );

    testWidgets(
      'shortcut buttons trigger 2x & Rewind and show lock icon in Hardcore mode',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        var ffTapped = false;
        var rwTapped = false;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark(),
            home: Scaffold(
              body: MobileTouchControls(
                brand: ConsoleBranding.of('snes9x'),
                coreId: 'snes9x',
                system: 'Super Nintendo',
                isEditing: false,
                hapticsEnabled: false,
                speed: 2.0,
                rewindBlockedByHardcore: true,
                onToggleFastForward: () => ffTapped = true,
                onRewind: () => rwTapped = true,
                onExitEditor: () {},
                onButton: (_, __) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('touch-shortcut-ff')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('touch-shortcut-rewind')),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.lock_rounded), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('touch-shortcut-ff')));
        await tester.tap(find.byKey(const ValueKey('touch-shortcut-rewind')));
        await tester.pump();

        expect(ffTapped, isTrue);
        expect(rwTapped, isTrue);
      },
    );
  });
}
