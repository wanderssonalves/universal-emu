import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import 'device_capabilities.dart';

/// Thermal mitigation advice produced by [ThermalManager].
enum ThermalAdvice {
  normal,
  caution,
  throttle,
  critical,
}

/// Evaluates Android thermal status (0..6), `thermalHeadroom`, battery temp,
/// and Power Save Mode to guide smooth degradation & recovery without ever
/// bypassing OS thermal protections.
class ThermalManager {
  int _thermalStatus = 0;
  double? _thermalHeadroom;
  bool _powerSaveMode = false;
  double _batteryTempC = 30.0;

  int get thermalStatus => _thermalStatus;
  double? get thermalHeadroom => _thermalHeadroom;
  bool get powerSaveMode => _powerSaveMode;
  double get batteryTempC => _batteryTempC;

  void update({
    required int thermalStatus,
    double? thermalHeadroom,
    bool? powerSaveMode,
    double? batteryTempC,
  }) {
    _thermalStatus = thermalStatus.clamp(0, 6);
    if (thermalHeadroom != null) _thermalHeadroom = thermalHeadroom;
    if (powerSaveMode != null) _powerSaveMode = powerSaveMode;
    if (batteryTempC != null) _batteryTempC = batteryTempC;
  }

  ThermalAdvice get advice {
    if (_thermalStatus >= 4 || _batteryTempC >= 47.0) {
      return ThermalAdvice.critical;
    }
    if (_thermalStatus == 3 ||
        _batteryTempC >= 44.0 ||
        (_thermalHeadroom != null && _thermalHeadroom! >= 0.95)) {
      return ThermalAdvice.throttle;
    }
    if (_thermalStatus == 2 ||
        _powerSaveMode ||
        _batteryTempC >= 41.0 ||
        (_thermalHeadroom != null && _thermalHeadroom! >= 0.80)) {
      return ThermalAdvice.caution;
    }
    return ThermalAdvice.normal;
  }

  bool get shouldAbortBenchmark =>
      _thermalStatus >= 3 || _batteryTempC >= 46.0;

  String get label => switch (_thermalStatus) {
        0 => 'Normal',
        1 => 'Leve',
        2 => 'Moderado',
        3 => 'Severo',
        _ => 'Crítico',
      };
}

/// Memory budget & Android `onTrimMemory` listener that dynamically caps
/// Flutter's image cache and frees invisible resources on low-RAM phones.
class MemoryPressureManager {
  MemoryPressureManager._();
  static final MemoryPressureManager instance = MemoryPressureManager._();

  static const EventChannel _trimChannel =
      EventChannel('universal_emu/memory_pressure');

  StreamSubscription<dynamic>? _trimSub;
  int _lastTrimLevel = 0;
  int _imageCacheBudgetMb = 64;
  int _coverDecodeWidth = 320;

  int get lastTrimLevel => _lastTrimLevel;
  int get imageCacheBudgetMb => _imageCacheBudgetMb;
  int get coverDecodeWidth => _coverDecodeWidth;

  void startListening() {
    if (kIsWeb || !Platform.isAndroid || _trimSub != null) return;
    _trimSub = _trimChannel.receiveBroadcastStream().listen(
      (dynamic event) {
        if (event is Map) {
          final level = (event['trimLevel'] as num?)?.toInt() ?? 0;
          handleTrimMemory(level);
        }
      },
      onError: (_) {},
    );
  }

  /// Applies dynamic Flutter image-cache budgets proportional to hardware tier.
  void applyBudgetForCapabilities(DeviceCapabilities caps) {
    final tier = caps.classifyTier();
    final int maxBytesMb;
    final int maxEntries;
    final int decodeWidth;

    if (caps.isLowRamDevice || caps.totalRamMb <= 2400 || tier == PerformanceTier.muitoBaixo) {
      maxBytesMb = 20;
      maxEntries = 40;
      decodeWidth = 180;
    } else if (caps.totalRamMb <= 3500 || tier == PerformanceTier.baixo) {
      maxBytesMb = 32;
      maxEntries = 64;
      decodeWidth = 220;
    } else if (caps.totalRamMb <= 5500 || tier == PerformanceTier.intermediario) {
      maxBytesMb = 56;
      maxEntries = 100;
      decodeWidth = 280;
    } else {
      maxBytesMb = 96;
      maxEntries = 160;
      decodeWidth = 360;
    }

    _imageCacheBudgetMb = maxBytesMb;
    _coverDecodeWidth = decodeWidth;

    try {
      final cache = PaintingBinding.instance.imageCache;
      cache.maximumSize = maxEntries;
      cache.maximumSizeBytes = maxBytesMb * 1024 * 1024;
    } catch (_) {
      // Safe when invoked in pure unit tests without WidgetsBinding.
    }
  }

  /// Responds to Android `ComponentCallbacks2.TRIM_MEMORY_*` notifications.
  void handleTrimMemory(int trimLevel) {
    _lastTrimLevel = trimLevel;
    // TRIM_MEMORY_RUNNING_MODERATE=5, RUNNING_LOW=10, RUNNING_CRITICAL=15, UI_HIDDEN=20
    if (trimLevel >= 10) {
      releaseNonEssentialCaches(aggressive: trimLevel >= 15);
    }
  }

  /// Releases decoded cover art and non-visible image cache entries (e.g.
  /// right before starting a heavy 3D emulation session on low-RAM devices).
  void releaseNonEssentialCaches({bool aggressive = false}) {
    try {
      final cache = PaintingBinding.instance.imageCache;
      cache.clear();
      if (aggressive) {
        cache.clearLiveImages();
      }
    } catch (_) {}
  }

  Future<void> dispose() async {
    await _trimSub?.cancel();
    _trimSub = null;
  }
}

/// Global reactive switch controlling low-resource Flutter UI optimizations
/// (disabling blur/BackdropFilter, heavy shadows, and background animations).
class LowResourceUiMode {
  LowResourceUiMode._();

  static final ValueNotifier<bool> enabled = ValueNotifier<bool>(false);

  static void evaluate({
    required DeviceCapabilities capabilities,
    required bool forceLowResourceProfile,
  }) {
    final tier = capabilities.classifyTier();
    final shouldEnable = forceLowResourceProfile ||
        tier.isLowEnd ||
        capabilities.isLowRamDevice ||
        capabilities.isPowerSaveMode ||
        capabilities.thermalStatus >= 2;
    if (enabled.value != shouldEnable) {
      enabled.value = shouldEnable;
    }
  }
}
