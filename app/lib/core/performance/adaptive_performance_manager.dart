import 'dart:collection';
import 'dart:math' as math;

import 'core_performance_policy.dart';
import 'device_capabilities.dart';
import 'memory_thermal_managers.dart';

/// Snapshot of real-time emulation metrics fed into [AdaptivePerformanceManager].
class PerformanceSample {
  final double fps;
  final double targetFps;
  final double frametimeMs;
  final int droppedFrames;
  final int audioUnderruns;
  final double ramPssMb;
  final int thermalStatus;
  final double? thermalHeadroom;
  final bool powerSaveMode;

  const PerformanceSample({
    required this.fps,
    required this.targetFps,
    required this.frametimeMs,
    this.droppedFrames = 0,
    this.audioUnderruns = 0,
    this.ramPssMb = 0.0,
    this.thermalStatus = 0,
    this.thermalHeadroom,
    this.powerSaveMode = false,
  });

  /// True emulation speed percentage relative to the content's original FPS.
  double get emulationSpeedPercent {
    if (targetFps <= 0) return 100.0;
    return ((fps / targetFps) * 100.0).clamp(0.0, 200.0);
  }
}

/// Concrete adaptive action applied (or reverted) during an active session.
enum AdaptiveActionType {
  disableOptionalShader,
  reduceInternalScale,
  enableSmartFrameskip,
  enableAggressiveFrameskip,
  increaseAudioBuffer,
  restoreInternalScale,
  relaxFrameskip,
  rollbackHarmfulChange,
}

class AdaptiveAdjustment {
  final AdaptiveActionType type;
  final String description;
  final DateTime timestampUtc;
  final bool isRecovery;
  final bool isRollback;

  const AdaptiveAdjustment({
    required this.type,
    required this.description,
    required this.timestampUtc,
    this.isRecovery = false,
    this.isRollback = false,
  });
}

/// Callbacks bridging [AdaptivePerformanceManager] decisions to the active core.
class AdaptiveActionCallbacks {
  final void Function()? onDisableOptionalShader;
  final void Function(int newScale)? onSetInternalScale;
  final void Function(int mode)? onSetFrameskipMode;
  final void Function(int bufferMs)? onSetAudioBufferMs;

  const AdaptiveActionCallbacks({
    this.onDisableOptionalShader,
    this.onSetInternalScale,
    this.onSetFrameskipMode,
    this.onSetAudioBufferMs,
  });
}

/// Central real-time adaptive supervisor with moving averages, p95/p99
/// frametime tracking, hysteresis, cooldowns, gradual recovery, and automatic
/// rollback if a degradation step worsens frametime p95.
class AdaptivePerformanceManager {
  static const int _windowCapacity = 120;

  final CorePerformancePolicy policy;
  final PerformanceTier tier;
  final bool enabled;
  final Duration minAdjustmentInterval;
  final int minSamplesBeforeAdjust;
  final AdaptiveActionCallbacks callbacks;

  final ThermalManager thermalManager = ThermalManager();
  final Queue<double> _frametimeWindow = Queue<double>();
  final Queue<double> _speedWindow = Queue<double>();
  final List<AdaptiveAdjustment> _history = <AdaptiveAdjustment>[];

  int _currentScale;
  final int _maxAllowedScale;
  int _currentFrameskipMode;
  int _currentAudioBufferMs;
  bool _optionalShaderActive;

  DateTime? _lastAdjustmentAt;
  int _consecutivePoorWindows = 0;
  int _consecutiveGoodWindows = 0;
  int _lastUnderrunTotal = 0;

  // Rollback verification state
  AdaptiveActionType? _pendingVerifyAction;
  double? _preAdjustmentP95Ms;
  int? _rollbackPreviousScale;
  int? _rollbackPreviousFrameskip;
  int? _rollbackPreviousAudioMs;
  int _samplesSinceLastAdjust = 0;

  AdaptivePerformanceManager({
    required this.policy,
    required this.tier,
    required int initialScale,
    required int maxAllowedScale,
    required int initialFrameskipMode,
    required int initialAudioBufferMs,
    bool initialOptionalShaderActive = false,
    this.enabled = true,
    this.minAdjustmentInterval = const Duration(seconds: 12),
    this.minSamplesBeforeAdjust = 20,
    this.callbacks = const AdaptiveActionCallbacks(),
  })  : _currentScale = initialScale.clamp(1, 3),
        _maxAllowedScale = maxAllowedScale.clamp(1, 3),
        _currentFrameskipMode = initialFrameskipMode.clamp(0, 2),
        _currentAudioBufferMs = initialAudioBufferMs.clamp(32, 180),
        _optionalShaderActive = initialOptionalShaderActive;

  int get currentScale => _currentScale;
  int get currentFrameskipMode => _currentFrameskipMode;
  int get currentAudioBufferMs => _currentAudioBufferMs;
  bool get optionalShaderActive => _optionalShaderActive;
  List<AdaptiveAdjustment> get history =>
      List<AdaptiveAdjustment>.unmodifiable(_history);
  AdaptiveAdjustment? get lastAdjustment =>
      _history.isEmpty ? null : _history.last;

  double get averageFrametimeMs {
    if (_frametimeWindow.isEmpty) return 0.0;
    var sum = 0.0;
    for (final v in _frametimeWindow) {
      sum += v;
    }
    return sum / _frametimeWindow.length;
  }

  double get frametimeP95Ms => _percentile(0.95);
  double get frametimeP99Ms => _percentile(0.99);

  double get averageSpeedPercent {
    if (_speedWindow.isEmpty) return 100.0;
    var sum = 0.0;
    for (final v in _speedWindow) {
      sum += v;
    }
    return sum / _speedWindow.length;
  }

  double _percentile(double q) {
    if (_frametimeWindow.isEmpty) return 0.0;
    final sorted = _frametimeWindow.toList()..sort();
    final idx = ((sorted.length - 1) * q).round().clamp(0, sorted.length - 1);
    return sorted[idx];
  }

  /// Feeds a new telemetry sample and returns an [AdaptiveAdjustment] when a
  /// safe, hysteresis-validated adjustment (or rollback/recovery) is applied.
  AdaptiveAdjustment? recordSample(
    PerformanceSample sample, {
    DateTime? nowUtc,
  }) {
    final now = nowUtc ?? DateTime.now().toUtc();
    if (sample.frametimeMs > 0 && sample.frametimeMs.isFinite) {
      _frametimeWindow.addLast(sample.frametimeMs);
      while (_frametimeWindow.length > _windowCapacity) {
        _frametimeWindow.removeFirst();
      }
    }
    _speedWindow.addLast(sample.emulationSpeedPercent);
    while (_speedWindow.length > _windowCapacity) {
      _speedWindow.removeFirst();
    }

    thermalManager.update(
      thermalStatus: sample.thermalStatus,
      thermalHeadroom: sample.thermalHeadroom,
      powerSaveMode: sample.powerSaveMode,
    );

    final newUnderruns = math.max(0, sample.audioUnderruns - _lastUnderrunTotal);
    _lastUnderrunTotal = sample.audioUnderruns;

    if (!enabled) return null;

    if (_pendingVerifyAction != null) {
      _samplesSinceLastAdjust++;
      if (_samplesSinceLastAdjust >= minSamplesBeforeAdjust) {
        final rollback = _verifyOrRollback(now);
        if (rollback != null) return rollback;
      }
    }

    if (_frametimeWindow.length < minSamplesBeforeAdjust) return null;

    final targetMs = sample.targetFps > 0 ? (1000.0 / sample.targetFps) : 16.67;
    final p95 = frametimeP95Ms;
    final avgSpeed = averageSpeedPercent;
    final thermal = thermalManager.advice;

    // Respect native 30 FPS titles on 3D consoles (3DS, N64, GC/Wii, PS2):
    // a core holding >= 28.5 FPS with stable p95 <= 38ms and no audio underruns
    // is running at full speed for a 30 FPS game and must NOT be downgraded.
    final isStableNative30Fps = policy.is3d &&
        sample.fps >= 28.5 &&
        sample.fps <= 34.0 &&
        p95 <= 38.5 &&
        thermal == ThermalAdvice.normal &&
        newUnderruns < 4;

    // Hysteresis thresholds:
    // Degrade only when speed < 92% OR p95 > 1.32x target OR thermal throttle/critical OR sustained underruns.
    final isUnderperforming = !isStableNative30Fps &&
        (avgSpeed < 92.0 ||
            p95 > (targetMs * 1.32) ||
            thermal == ThermalAdvice.throttle ||
            thermal == ThermalAdvice.critical ||
            newUnderruns >= 4);

    // Recover only when comfortably healthy: speed >= 98.5% AND p95 <= 1.08x target AND thermal normal.
    final hasClearHeadroom = avgSpeed >= 98.5 &&
        p95 <= (targetMs * 1.08) &&
        thermal == ThermalAdvice.normal &&
        newUnderruns == 0;

    if (isUnderperforming) {
      _consecutivePoorWindows++;
      _consecutiveGoodWindows = 0;
    } else if (hasClearHeadroom) {
      _consecutiveGoodWindows++;
      _consecutivePoorWindows = 0;
    } else {
      _consecutivePoorWindows = 0;
      _consecutiveGoodWindows = 0;
    }

    // Enforce cooldown between adjustments to prevent oscillation.
    if (_lastAdjustmentAt != null &&
        now.difference(_lastAdjustmentAt!) < minAdjustmentInterval) {
      return null;
    }

    // Require 3 consecutive poor evaluations (or immediate action on severe thermal).
    if (_consecutivePoorWindows >= 3 || thermal == ThermalAdvice.critical) {
      _consecutivePoorWindows = 0;
      return _applyNextDegradation(now, newUnderruns: newUnderruns, p95: p95);
    }

    // Require 8 consecutive healthy evaluations before gradual recovery.
    if (_consecutiveGoodWindows >= 8) {
      _consecutiveGoodWindows = 0;
      return _applyGradualRecovery(now);
    }

    return null;
  }

  AdaptiveAdjustment? _applyNextDegradation(
    DateTime now, {
    required int newUnderruns,
    required double p95,
  }) {
    // 1. Disable optional GPU shader effect first (zero impact on game logic).
    if (_optionalShaderActive && callbacks.onDisableOptionalShader != null) {
      _optionalShaderActive = false;
      callbacks.onDisableOptionalShader!();
      return _recordAdjustment(
        AdaptiveAdjustment(
          type: AdaptiveActionType.disableOptionalShader,
          description: 'Filtro/shader opcional desativado para estabilizar FPS',
          timestampUtc: now,
        ),
        p95Before: p95,
      );
    }

    // 2. Reduce 3D internal resolution scale step-by-step down to 1x native.
    if (policy.supportsInternalScale &&
        _currentScale > 1 &&
        callbacks.onSetInternalScale != null) {
      final prev = _currentScale;
      _currentScale = prev - 1;
      callbacks.onSetInternalScale!(_currentScale);
      _rollbackPreviousScale = prev;
      return _recordAdjustment(
        AdaptiveAdjustment(
          type: AdaptiveActionType.reduceInternalScale,
          description: 'Resolução interna 3D reduzida para ${_currentScale}x',
          timestampUtc: now,
        ),
        p95Before: p95,
      );
    }

    // 3. Increase audio buffer margin if audio underruns are occurring.
    if (newUnderruns >= 3 &&
        _currentAudioBufferMs < 144 &&
        callbacks.onSetAudioBufferMs != null) {
      final prev = _currentAudioBufferMs;
      _currentAudioBufferMs = (prev + 24).clamp(32, 160);
      callbacks.onSetAudioBufferMs!(_currentAudioBufferMs);
      _rollbackPreviousAudioMs = prev;
      return _recordAdjustment(
        AdaptiveAdjustment(
          type: AdaptiveActionType.increaseAudioBuffer,
          description:
              'Buffer de áudio ampliado para ${_currentAudioBufferMs}ms (anti-estalos)',
          timestampUtc: now,
        ),
        p95Before: p95,
      );
    }

    // 4. Enable controlled readback/frameskip on supported cores.
    if (policy.supportsControlledFrameskip &&
        _currentFrameskipMode < 2 &&
        callbacks.onSetFrameskipMode != null) {
      final prev = _currentFrameskipMode;
      _currentFrameskipMode = prev + 1;
      callbacks.onSetFrameskipMode!(_currentFrameskipMode);
      _rollbackPreviousFrameskip = prev;
      final isAggr = _currentFrameskipMode == 2;
      return _recordAdjustment(
        AdaptiveAdjustment(
          type: isAggr
              ? AdaptiveActionType.enableAggressiveFrameskip
              : AdaptiveActionType.enableSmartFrameskip,
          description: isAggr
              ? 'Readback Skip agressivo ativado para manter 100% da velocidade'
              : 'Readback Skip inteligente ativado',
          timestampUtc: now,
        ),
        p95Before: p95,
      );
    }

    return null;
  }

  AdaptiveAdjustment? _applyGradualRecovery(DateTime now) {
    // 1. Relax aggressive frameskip back toward smart/off first.
    if (_currentFrameskipMode > policy.recommendedFrameskipMode(tier) &&
        callbacks.onSetFrameskipMode != null) {
      _currentFrameskipMode--;
      callbacks.onSetFrameskipMode!(_currentFrameskipMode);
      return _recordAdjustment(
        AdaptiveAdjustment(
          type: AdaptiveActionType.relaxFrameskip,
          description:
              'Folga detectada: Readback Skip reduzido para nível $_currentFrameskipMode',
          timestampUtc: now,
          isRecovery: true,
        ),
      );
    }

    // 2. Gradually restore 3D internal resolution up to the profile's max cap.
    if (policy.supportsInternalScale &&
        _currentScale < _maxAllowedScale &&
        callbacks.onSetInternalScale != null) {
      _currentScale++;
      callbacks.onSetInternalScale!(_currentScale);
      return _recordAdjustment(
        AdaptiveAdjustment(
          type: AdaptiveActionType.restoreInternalScale,
          description:
              'Folga térmica/GPU: resolução interna restaurada para ${_currentScale}x',
          timestampUtc: now,
          isRecovery: true,
        ),
      );
    }

    return null;
  }

  AdaptiveAdjustment? _verifyOrRollback(DateTime now) {
    final action = _pendingVerifyAction;
    final beforeP95 = _preAdjustmentP95Ms;
    _pendingVerifyAction = null;
    _preAdjustmentP95Ms = null;
    _samplesSinceLastAdjust = 0;

    if (action == null || beforeP95 == null || beforeP95 <= 0) return null;

    // If frametime p95 became > 15% WORSE after the adjustment, revert it.
    final afterP95 = frametimeP95Ms;
    if (afterP95 > beforeP95 * 1.15) {
      switch (action) {
        case AdaptiveActionType.reduceInternalScale:
          if (_rollbackPreviousScale != null) {
            _currentScale = _rollbackPreviousScale!;
            callbacks.onSetInternalScale?.call(_currentScale);
          }
        case AdaptiveActionType.enableSmartFrameskip:
        case AdaptiveActionType.enableAggressiveFrameskip:
          if (_rollbackPreviousFrameskip != null) {
            _currentFrameskipMode = _rollbackPreviousFrameskip!;
            callbacks.onSetFrameskipMode?.call(_currentFrameskipMode);
          }
        case AdaptiveActionType.increaseAudioBuffer:
          if (_rollbackPreviousAudioMs != null) {
            _currentAudioBufferMs = _rollbackPreviousAudioMs!;
            callbacks.onSetAudioBufferMs?.call(_currentAudioBufferMs);
          }
        default:
          return null;
      }
      final adj = AdaptiveAdjustment(
        type: AdaptiveActionType.rollbackHarmfulChange,
        description: 'Ajuste revertido automaticamente (p95 piorou)',
        timestampUtc: now,
        isRollback: true,
      );
      _history.add(adj);
      _lastAdjustmentAt = now;
      return adj;
    }
    return null;
  }

  AdaptiveAdjustment _recordAdjustment(
    AdaptiveAdjustment adj, {
    double? p95Before,
  }) {
    _history.add(adj);
    if (_history.length > 25) {
      _history.removeAt(0);
    }
    _lastAdjustmentAt = adj.timestampUtc;
    if (p95Before != null && !adj.isRecovery && !adj.isRollback) {
      _pendingVerifyAction = adj.type;
      _preAdjustmentP95Ms = p95Before;
      _samplesSinceLastAdjust = 0;
    }
    return adj;
  }
}
