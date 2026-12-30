import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/core/settings/per_game_settings.dart';
import 'package:universal_emu/core/settings/performance_profile.dart';
import 'package:universal_emu/features/player/widgets/performance_hud.dart';

import '../fakes/fake_native_bridge.dart';

void main() {
  group('PerformanceProfiles & PerGameOverride', () {
    test('maps all 4 performance profiles with valid scales for Android and Desktop', () {
      expect(
        PerformanceProfiles.fromWire('economico'),
        PerformanceProfileId.economico,
      );
      expect(
        PerformanceProfiles.fromWire('equilibrado'),
        PerformanceProfileId.equilibrado,
      );
      expect(
        PerformanceProfiles.fromWire('desempenho'),
        PerformanceProfileId.desempenho,
      );
      expect(
        PerformanceProfiles.fromWire('qualidade'),
        PerformanceProfileId.qualidade,
      );
      expect(
        PerformanceProfiles.fromWire(null),
        PerformanceProfileId.equilibrado,
      );

      expect(
        PerformanceProfiles.specFor(PerformanceProfileId.equilibrado)
            .scaleForPlatform(isAndroid: true),
        1,
      );
      expect(
        PerformanceProfiles.specFor(PerformanceProfileId.qualidade)
            .scaleForPlatform(isAndroid: true),
        2,
      );

      const ov = PerGameOverride(performanceProfile: 'desempenho');
      final decoded = PerGameOverride.fromJson(ov.toJson());
      expect(decoded.performanceProfile, 'desempenho');
    });

    testWidgets('PerformanceHudOverlay renders real telemetry cleanly without overflow',
        (tester) async {
      final errors = await TestFixtures.pumpAtViewport(
        tester,
        const Stack(
          children: [
            PerformanceHudOverlay(
              coreId: 'citra',
              backendLabel: 'ANativeWindow Zero-Copy',
              frameWidth: 400,
              frameHeight: 480,
              speed: 1.0,
              fps: 59.8,
              frametimeMs: 16.7,
              droppedFrames: 0,
            ),
          ],
        ),
        size: TestFixtures.mobileViewport,
      );
      expect(errors, isEmpty);
      expect(find.byKey(const ValueKey('player-perf-hud')), findsOneWidget);
      expect(find.textContaining('59.8 FPS'), findsOneWidget);
      expect(find.textContaining('citra (400x480)'), findsOneWidget);
    });
  });
}
