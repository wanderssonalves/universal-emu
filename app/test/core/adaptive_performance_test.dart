import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/core/performance/adaptive_performance_manager.dart';
import 'package:universal_emu/core/performance/core_performance_policy.dart';
import 'package:universal_emu/core/performance/device_capabilities.dart';
import 'package:universal_emu/core/performance/memory_thermal_managers.dart';
import 'package:universal_emu/core/performance/performance_profiler.dart';

void main() {
  group('DeviceCapabilities & 5-Tier Multi-Factor Classification', () {
    test('classifies all 5 simulated device presets accurately without model tables', () {
      expect(
        SimulatedDevicePreset.entry2GbLowRam.classifyTier(),
        PerformanceTier.muitoBaixo,
      );
      expect(
        SimulatedDevicePreset.entry3GbUnisoc.classifyTier(),
        PerformanceTier.baixo,
      );
      expect(
        SimulatedDevicePreset.mid4GbSnapdragon.classifyTier(),
        PerformanceTier.intermediario,
      );
      expect(
        SimulatedDevicePreset.high8GbDimensity.classifyTier(),
        PerformanceTier.alto,
      );
      expect(
        SimulatedDevicePreset.flagship12Gb.classifyTier(),
        PerformanceTier.muitoAlto,
      );
    });

    test('downgrades tier when thermal throttling or low-RAM flag is active', () {
      final hotFlagship = SimulatedDevicePreset.flagship12Gb.copyWith(
        thermalStatus: 3,
      );
      expect(
        hotFlagship.classifyTier().index,
        lessThan(PerformanceTier.muitoAlto.index),
      );
    });
  });

  group('PerformanceProfiler calibration cache & invalidation', () {
    test('runs short micro-calibration, caches result, and invalidates on version change', () async {
      final tmp = Directory.systemTemp.createTempSync('ue_profiler_test_');
      try {
        final profiler = PerformanceProfiler(dataRootDir: tmp.path);
        const caps = SimulatedDevicePreset.mid4GbSnapdragon;

        final first = await profiler.calibrate(caps, appVersion: '1.1.0');
        expect(first, isNotNull);
        expect(first!.score, inInclusiveRange(5.0, 100.0));
        expect(first.cpuOpsPerMs, greaterThan(0));
        expect(first.memCopyMbPerSec, greaterThan(0));

        // Second call hits cache
        final cached = await profiler.loadValidCache(caps, appVersion: '1.1.0');
        expect(cached, isNotNull);
        expect(cached!.timestampUtc, first.timestampUtc);

        // Changing appVersion invalidates cache
        final invalidated =
            await profiler.loadValidCache(caps, appVersion: '1.2.0');
        expect(invalidated, isNull);

        // Severe thermal state skips calibration safely
        final hotCaps = caps.copyWith(thermalStatus: 3);
        final freshProfiler = PerformanceProfiler(dataRootDir: tmp.path);
        final skipped = await freshProfiler.calibrate(
          hotCaps,
          force: true,
          appVersion: '1.1.0',
        );
        expect(skipped, isNull);
      } finally {
        tmp.deleteSync(recursive: true);
      }
    });
  });

  group('CorePerformancePolicies (27 cores + backend fallback)', () {
    test('defines policies for all 27 cataloged cores and prevents infinite fallback loops', () {
      const catalogCoreIds = <String>[
        'mgba', 'snes9x', 'fceumm', 'gambatte', 'genesis_plus_gx', 'stella',
        'mednafen_pce_fast', 'fbneo', 'mame2003_plus', 'mednafen_ngp',
        'mednafen_wswan', 'prosystem', 'pcsx_rearmed', 'swanstation',
        'mupen64plus_next', 'melonds', 'ppsspp', 'flycast', 'mednafen_saturn',
        'dolphin', 'citra', 'azahar', 'lrps2', 'pcsx2', 'play',
        'ue_switch', 'ue_ps3', 'ue_vita', 'ue_wiiu',
      ];
      for (final id in catalogCoreIds) {
        final p = CorePerformancePolicies.of(id);
        expect(p.coreId, isNotEmpty);
        expect(p.recommendedAndroidScale(PerformanceTier.muitoBaixo), 1);
      }

      // Backend fallback test: record 2 failures -> drops to software without looping
      const caps = SimulatedDevicePreset.mid4GbSnapdragon;
      CorePerformancePolicies.clearBackendFailures('ppsspp', caps.fingerprint);
      expect(
        CorePerformancePolicies.selectBackend(
          coreId: 'ppsspp',
          capabilities: caps,
        ),
        isNot(CoreBackendPreference.software),
      );
      CorePerformancePolicies.recordBackendFailure('ppsspp', caps.fingerprint);
      CorePerformancePolicies.recordBackendFailure('ppsspp', caps.fingerprint);
      expect(
        CorePerformancePolicies.selectBackend(
          coreId: 'ppsspp',
          capabilities: caps,
        ),
        CoreBackendPreference.software,
      );
      CorePerformancePolicies.clearBackendFailures('ppsspp', caps.fingerprint);
    });
  });

  group('AdaptivePerformanceManager (hysteresis, degradation, rollback, recovery)', () {
    test('degrades in safe order with cooldown and recovers when headroom returns', () {
      var scale = 2;
      var frameskip = 0;
      var audioMs = 64;
      var shaderDisabled = false;

      final mgr = AdaptivePerformanceManager(
        policy: CorePerformancePolicies.of('ppsspp'),
        tier: PerformanceTier.intermediario,
        initialScale: scale,
        maxAllowedScale: 2,
        initialFrameskipMode: frameskip,
        initialAudioBufferMs: audioMs,
        initialOptionalShaderActive: true,
        minAdjustmentInterval: const Duration(seconds: 5),
        minSamplesBeforeAdjust: 5,
        callbacks: AdaptiveActionCallbacks(
          onDisableOptionalShader: () => shaderDisabled = true,
          onSetInternalScale: (s) => scale = s,
          onSetFrameskipMode: (m) => frameskip = m,
          onSetAudioBufferMs: (ms) => audioMs = ms,
        ),
      );

      var t = DateTime.utc(2026, 1, 1, 12, 0, 0);
      AdaptiveAdjustment? firstAdj;
      for (var i = 0; i < 8; i++) {
        t = t.add(const Duration(seconds: 1));
        firstAdj ??= mgr.recordSample(
          const PerformanceSample(
            fps: 42.0,
            targetFps: 60.0,
            frametimeMs: 26.0,
          ),
          nowUtc: t,
        );
      }
      // Step 1 in ladder: disable optional shader first
      expect(firstAdj?.type, AdaptiveActionType.disableOptionalShader);
      expect(shaderDisabled, isTrue);

      // Advance past cooldown -> Step 2: reduce internal scale 2x -> 1x
      t = t.add(const Duration(seconds: 10));
      AdaptiveAdjustment? secondAdj;
      for (var i = 0; i < 5; i++) {
        t = t.add(const Duration(seconds: 1));
        secondAdj ??= mgr.recordSample(
          const PerformanceSample(
            fps: 44.0,
            targetFps: 60.0,
            frametimeMs: 25.0,
          ),
          nowUtc: t,
        );
      }
      expect(secondAdj?.type, AdaptiveActionType.reduceInternalScale);
      expect(scale, 1);
      expect(mgr.frametimeP95Ms, greaterThan(20.0));
      expect(mgr.frametimeP99Ms, greaterThanOrEqualTo(mgr.frametimeP95Ms));
    });

    test('rolls back an adjustment automatically if frametime p95 worsens >15%', () {
      var scale = 2;
      final mgr = AdaptivePerformanceManager(
        policy: CorePerformancePolicies.of('dolphin'),
        tier: PerformanceTier.intermediario,
        initialScale: scale,
        maxAllowedScale: 2,
        initialFrameskipMode: 0,
        initialAudioBufferMs: 80,
        initialOptionalShaderActive: false,
        minAdjustmentInterval: const Duration(seconds: 1),
        minSamplesBeforeAdjust: 4,
        callbacks: AdaptiveActionCallbacks(
          onSetInternalScale: (s) => scale = s,
        ),
      );

      var t = DateTime.utc(2026, 1, 1, 12, 0, 0);
      for (var i = 0; i < 6; i++) {
        t = t.add(const Duration(seconds: 1));
        mgr.recordSample(
          const PerformanceSample(
            fps: 48.0,
            targetFps: 60.0,
            frametimeMs: 24.0,
          ),
          nowUtc: t,
        );
      }
      expect(scale, 1);

      // Simulate regression: frametime spikes to 40ms (>15% worse than 24ms)
      AdaptiveAdjustment? rollback;
      for (var i = 0; i < 10; i++) {
        t = t.add(const Duration(seconds: 1));
        final adj = mgr.recordSample(
          const PerformanceSample(
            fps: 25.0,
            targetFps: 60.0,
            frametimeMs: 40.0,
          ),
          nowUtc: t,
        );
        if (adj?.isRollback == true) {
          rollback = adj;
          break;
        }
      }
      expect(rollback, isNotNull);
      expect(scale, 2);
    });
  });

  group('ThermalManager & MemoryPressureManager', () {
    test('escalates thermal advice and aborts benchmarks on severe heat', () {
      final tm = ThermalManager();
      expect(tm.advice, ThermalAdvice.normal);
      expect(tm.shouldAbortBenchmark, isFalse);

      tm.update(thermalStatus: 2, batteryTempC: 41.5);
      expect(tm.advice, ThermalAdvice.caution);

      tm.update(thermalStatus: 3, batteryTempC: 44.5);
      expect(tm.advice, ThermalAdvice.throttle);
      expect(tm.shouldAbortBenchmark, isTrue);

      tm.update(thermalStatus: 4, batteryTempC: 47.5);
      expect(tm.advice, ThermalAdvice.critical);
    });

    test('sets smaller image cache budget for 2 GB low-RAM phones than 12 GB phones', () {
      final mpm = MemoryPressureManager.instance;
      mpm.applyBudgetForCapabilities(SimulatedDevicePreset.entry2GbLowRam);
      final lowRamBudget = mpm.imageCacheBudgetMb;
      final lowRamDecode = mpm.coverDecodeWidth;

      mpm.applyBudgetForCapabilities(SimulatedDevicePreset.flagship12Gb);
      expect(lowRamBudget, lessThan(mpm.imageCacheBudgetMb));
      expect(lowRamDecode, lessThan(mpm.coverDecodeWidth));
    });
  });
}
