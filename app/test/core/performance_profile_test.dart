import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/core/performance/device_capabilities.dart';
import 'package:universal_emu/core/settings/per_game_settings.dart';
import 'package:universal_emu/core/settings/performance_profile.dart';
import 'package:universal_emu/features/player/widgets/performance_hud.dart';

import '../fakes/fake_native_bridge.dart';

void main() {
  group('PerformanceProfiles & PerGameOverride', () {
    test('maps all 7 performance profiles and defaults new installs to automatico', () {
      expect(
        PerformanceProfiles.fromWire('automatico'),
        PerformanceProfileId.automatico,
      );
      expect(
        PerformanceProfiles.fromWire('economico'),
        PerformanceProfileId.economico,
      );
      expect(
        PerformanceProfiles.fromWire('celular_fraco'),
        PerformanceProfileId.celularFraco,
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
        PerformanceProfiles.fromWire('personalizado'),
        PerformanceProfileId.personalizado,
      );
      expect(
        PerformanceProfiles.fromWire(null),
        PerformanceProfileId.automatico,
      );

      // Entry-level device stays protected at 1x even if Qualidade is chosen
      const entryCaps = SimulatedDevicePreset.entry2GbLowRam;
      final entryQuality = PerformanceProfiles.resolveForCore(
        profile: PerformanceProfileId.qualidade,
        coreId: 'ppsspp',
        capabilities: entryCaps,
      );
      expect(entryQuality.scale, 1);
      expect(entryQuality.lowResourceUi, isTrue);

      // Flagship Android allows 2x on PPSSPP under Qualidade
      const flagshipCaps = SimulatedDevicePreset.flagship12Gb;
      final flagshipQuality = PerformanceProfiles.resolveForCore(
        profile: PerformanceProfileId.qualidade,
        coreId: 'ppsspp',
        capabilities: flagshipCaps,
      );
      expect(flagshipQuality.scale, 2);

      const ov = PerGameOverride(performanceProfile: 'celular_fraco');
      final decoded = PerGameOverride.fromJson(ov.toJson());
      expect(decoded.performanceProfile, 'celular_fraco');
    });

    testWidgets(
      'PerformanceHudOverlay renders real telemetry cleanly without overflow',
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
                frametimeP95Ms: 18.2,
                emulationSpeedPercent: 99.7,
                droppedFrames: 0,
                audioUnderruns: 0,
                profileLabel: 'Automático',
                tierLabel: 'Alto',
                lastAdaptiveAction: 'Escala interna 1x',
              ),
            ],
          ),
          size: TestFixtures.mobileViewport,
        );
        expect(errors, isEmpty);
        expect(find.byKey(const ValueKey('player-perf-hud')), findsOneWidget);
        expect(find.textContaining('59.8 FPS'), findsOneWidget);
        expect(find.textContaining('citra (400x480)'), findsOneWidget);
        expect(find.textContaining('Automático'), findsOneWidget);
      },
    );
  });
}
