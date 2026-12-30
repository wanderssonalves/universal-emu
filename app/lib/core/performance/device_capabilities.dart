import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Five hardware capability tiers derived from combined CPU, GPU, RAM,
/// thermal, and calibration measurements (never a fixed phone-model table).
enum PerformanceTier {
  muitoBaixo,
  baixo,
  intermediario,
  alto,
  muitoAlto;

  String get wireName => switch (this) {
        PerformanceTier.muitoBaixo => 'muito_baixo',
        PerformanceTier.baixo => 'baixo',
        PerformanceTier.intermediario => 'intermediario',
        PerformanceTier.alto => 'alto',
        PerformanceTier.muitoAlto => 'muito_alto',
      };

  String get label => switch (this) {
        PerformanceTier.muitoBaixo => 'Muito baixo',
        PerformanceTier.baixo => 'Baixo',
        PerformanceTier.intermediario => 'Intermediário',
        PerformanceTier.alto => 'Alto',
        PerformanceTier.muitoAlto => 'Muito alto',
      };

  int get rank => index;

  bool get isLowEnd =>
      this == PerformanceTier.muitoBaixo || this == PerformanceTier.baixo;

  static PerformanceTier fromWire(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'muito_baixo':
        return PerformanceTier.muitoBaixo;
      case 'baixo':
        return PerformanceTier.baixo;
      case 'intermediario':
        return PerformanceTier.intermediario;
      case 'alto':
        return PerformanceTier.alto;
      case 'muito_alto':
        return PerformanceTier.muitoAlto;
      default:
        return PerformanceTier.intermediario;
    }
  }
}

/// Snapshot of real device hardware and OS capabilities.
class DeviceCapabilities {
  final String platform;
  final int sdkInt;
  final String osVersion;
  final String socModel;
  final String socManufacturer;
  final List<String> supportedAbis;
  final int cpuCores;
  final int perfCores;
  final int effCores;
  final int maxFreqKhz;
  final int minFreqKhz;
  final bool hasNeon;
  final int glEsMajor;
  final int glEsMinor;
  final int vulkanVersion;
  final int vulkanLevel;
  final bool supportsHardwareBuffer;
  final int totalRamMb;
  final int availRamMb;
  final bool isLowRamDevice;
  final int memoryClassMb;
  final int largeMemoryClassMb;
  final int pageSizeBytes;
  final int screenWidth;
  final int screenHeight;
  final double refreshRateHz;
  final int availStorageMb;
  final int thermalStatus;
  final double? thermalHeadroom;
  final bool isPowerSaveMode;
  final int batteryLevel;
  final double batteryTempC;
  final double? calibrationScore;

  const DeviceCapabilities({
    required this.platform,
    this.sdkInt = 0,
    this.osVersion = '',
    this.socModel = '',
    this.socManufacturer = '',
    this.supportedAbis = const <String>[],
    this.cpuCores = 4,
    this.perfCores = 2,
    this.effCores = 2,
    this.maxFreqKhz = 0,
    this.minFreqKhz = 0,
    this.hasNeon = false,
    this.glEsMajor = 3,
    this.glEsMinor = 0,
    this.vulkanVersion = 0,
    this.vulkanLevel = 0,
    this.supportsHardwareBuffer = false,
    this.totalRamMb = 4096,
    this.availRamMb = 2048,
    this.isLowRamDevice = false,
    this.memoryClassMb = 256,
    this.largeMemoryClassMb = 512,
    this.pageSizeBytes = 4096,
    this.screenWidth = 1080,
    this.screenHeight = 2400,
    this.refreshRateHz = 60.0,
    this.availStorageMb = 4096,
    this.thermalStatus = 0,
    this.thermalHeadroom,
    this.isPowerSaveMode = false,
    this.batteryLevel = 100,
    this.batteryTempC = 30.0,
    this.calibrationScore,
  });

  bool get isAndroid => platform == 'android';
  bool get isArm64 =>
      supportedAbis.any((a) => a.toLowerCase().contains('arm64'));
  bool get hasVulkan => vulkanVersion > 0;
  bool get hasGles3 => glEsMajor >= 3;
  bool get is16KbPageDevice => pageSizeBytes >= 16384;

  /// Cache invalidation fingerprint: changes when OS, GPU/Vulkan version,
  /// or hardware changes (never tied to any game).
  String get fingerprint =>
      '$platform|$sdkInt|$socModel|$cpuCores|$maxFreqKhz|$glEsMajor.$glEsMinor|$vulkanVersion|$totalRamMb';

  DeviceCapabilities copyWith({
    int? availRamMb,
    int? thermalStatus,
    double? thermalHeadroom,
    bool? isPowerSaveMode,
    int? batteryLevel,
    double? batteryTempC,
    double? calibrationScore,
  }) {
    return DeviceCapabilities(
      platform: platform,
      sdkInt: sdkInt,
      osVersion: osVersion,
      socModel: socModel,
      socManufacturer: socManufacturer,
      supportedAbis: supportedAbis,
      cpuCores: cpuCores,
      perfCores: perfCores,
      effCores: effCores,
      maxFreqKhz: maxFreqKhz,
      minFreqKhz: minFreqKhz,
      hasNeon: hasNeon,
      glEsMajor: glEsMajor,
      glEsMinor: glEsMinor,
      vulkanVersion: vulkanVersion,
      vulkanLevel: vulkanLevel,
      supportsHardwareBuffer: supportsHardwareBuffer,
      totalRamMb: totalRamMb,
      availRamMb: availRamMb ?? this.availRamMb,
      isLowRamDevice: isLowRamDevice,
      memoryClassMb: memoryClassMb,
      largeMemoryClassMb: largeMemoryClassMb,
      pageSizeBytes: pageSizeBytes,
      screenWidth: screenWidth,
      screenHeight: screenHeight,
      refreshRateHz: refreshRateHz,
      availStorageMb: availStorageMb,
      thermalStatus: thermalStatus ?? this.thermalStatus,
      thermalHeadroom: thermalHeadroom ?? this.thermalHeadroom,
      isPowerSaveMode: isPowerSaveMode ?? this.isPowerSaveMode,
      batteryLevel: batteryLevel ?? this.batteryLevel,
      batteryTempC: batteryTempC ?? this.batteryTempC,
      calibrationScore: calibrationScore ?? this.calibrationScore,
    );
  }

  /// Multi-factor hardware classification combining RAM, CPU topology/clocks,
  /// GPU API level, calibration benchmark, and thermal/power state.
  PerformanceTier classifyTier() {
    if (!isAndroid) {
      if (cpuCores >= 8 && totalRamMb >= 12000) {
        return PerformanceTier.muitoAlto;
      }
      if (cpuCores >= 4 && totalRamMb >= 6000) {
        return PerformanceTier.alto;
      }
      return PerformanceTier.intermediario;
    }

    // Hard low-RAM / entry guardrails: never over-classify 2-3 GB low-RAM phones.
    if (isLowRamDevice || totalRamMb <= 2400) {
      return PerformanceTier.muitoBaixo;
    }

    var score = 0.0;

    // 1. RAM contribution (0..30)
    if (totalRamMb >= 10000) {
      score += 30;
    } else if (totalRamMb >= 7500) {
      score += 25;
    } else if (totalRamMb >= 5500) {
      score += 18;
    } else if (totalRamMb >= 3600) {
      score += 11;
    } else {
      score += 4;
    }

    // 2. CPU topology, ARM64/NEON, and peak frequency (0..35)
    if (isArm64 && hasNeon) score += 8;
    if (cpuCores >= 8) {
      score += 7;
    } else if (cpuCores >= 6) {
      score += 5;
    } else if (cpuCores >= 4) {
      score += 3;
    }
    if (perfCores >= 4) {
      score += 8;
    } else if (perfCores >= 2) {
      score += 5;
    } else {
      score += 2;
    }
    if (maxFreqKhz >= 2800000) {
      score += 12;
    } else if (maxFreqKhz >= 2300000) {
      score += 9;
    } else if (maxFreqKhz >= 1950000) {
      score += 5;
    } else if (maxFreqKhz > 0) {
      score += 2;
    } else {
      score += 4; // Frequency unreadable on some Android kernels
    }

    // 3. GPU & Graphics API support (0..20)
    if (hasGles3) score += 8;
    if (glEsMajor > 3 || (glEsMajor == 3 && glEsMinor >= 2)) score += 4;
    if (hasVulkan) score += 5;
    if (vulkanLevel >= 1 && supportsHardwareBuffer) score += 3;

    // 4. Measured micro-calibration score (0..15, normalized 0..100)
    final cal = calibrationScore;
    if (cal != null && cal.isFinite && cal > 0) {
      score += (cal.clamp(0.0, 100.0) / 100.0) * 15.0;
    } else {
      score += 7.5; // Neutral before calibration finishes
    }

    // 5. Thermal / battery-saver / memory pressure penalties
    if (thermalStatus >= 3) {
      score -= 18;
    } else if (thermalStatus == 2) {
      score -= 8;
    }
    if (isPowerSaveMode) {
      score -= 10;
    }
    if (availRamMb > 0 && availRamMb < 600) {
      score -= 12;
    }

    if (score >= 91) return PerformanceTier.muitoAlto;
    if (score >= 66) return PerformanceTier.alto;
    if (score >= 52) return PerformanceTier.intermediario;
    if (score >= 28) return PerformanceTier.baixo;
    return PerformanceTier.muitoBaixo;
  }

  factory DeviceCapabilities.fromAndroidMap(Map<String, dynamic> map) {
    final abis = (map['supportedAbis'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList(growable: false) ??
        const <String>[];
    return DeviceCapabilities(
      platform: (map['platform'] as String?) ?? 'android',
      sdkInt: (map['sdkInt'] as num?)?.toInt() ?? 0,
      osVersion: (map['androidRelease'] as String?) ?? '',
      socModel: (map['socModel'] as String?) ?? '',
      socManufacturer: (map['socManufacturer'] as String?) ?? '',
      supportedAbis: abis,
      cpuCores: (map['cpuCores'] as num?)?.toInt() ?? 4,
      perfCores: (map['perfCores'] as num?)?.toInt() ?? 2,
      effCores: (map['effCores'] as num?)?.toInt() ?? 2,
      maxFreqKhz: (map['maxFreqKhz'] as num?)?.toInt() ?? 0,
      minFreqKhz: (map['minFreqKhz'] as num?)?.toInt() ?? 0,
      hasNeon: (map['hasNeon'] as bool?) ?? true,
      glEsMajor: (map['glEsMajor'] as num?)?.toInt() ?? 3,
      glEsMinor: (map['glEsMinor'] as num?)?.toInt() ?? 0,
      vulkanVersion: (map['vulkanVersion'] as num?)?.toInt() ?? 0,
      vulkanLevel: (map['vulkanLevel'] as num?)?.toInt() ?? 0,
      supportsHardwareBuffer: (map['supportsHardwareBuffer'] as bool?) ?? false,
      totalRamMb: (map['totalRamMb'] as num?)?.toInt() ?? 4096,
      availRamMb: (map['availRamMb'] as num?)?.toInt() ?? 2048,
      isLowRamDevice: (map['isLowRamDevice'] as bool?) ?? false,
      memoryClassMb: (map['memoryClassMb'] as num?)?.toInt() ?? 256,
      largeMemoryClassMb: (map['largeMemoryClassMb'] as num?)?.toInt() ?? 512,
      pageSizeBytes: (map['pageSizeBytes'] as num?)?.toInt() ?? 4096,
      screenWidth: (map['screenWidth'] as num?)?.toInt() ?? 1080,
      screenHeight: (map['screenHeight'] as num?)?.toInt() ?? 2400,
      refreshRateHz: (map['refreshRateHz'] as num?)?.toDouble() ?? 60.0,
      availStorageMb: (map['availStorageMb'] as num?)?.toInt() ?? 4096,
      thermalStatus: (map['thermalStatus'] as num?)?.toInt() ?? 0,
      thermalHeadroom: (map['thermalHeadroom'] as num?)?.toDouble(),
      isPowerSaveMode: (map['isPowerSaveMode'] as bool?) ?? false,
      batteryLevel: (map['batteryLevel'] as num?)?.toInt() ?? 100,
      batteryTempC: (map['batteryTempC'] as num?)?.toDouble() ?? 30.0,
    );
  }
}

/// Controlled hardware simulation presets for testing adaptive policies on
/// entry-level, mid-range, and flagship Android profiles without root.
abstract final class SimulatedDevicePreset {
  static const DeviceCapabilities entry2GbLowRam = DeviceCapabilities(
    platform: 'android',
    sdkInt: 30,
    osVersion: '11',
    socModel: 'Simulated Entry Quad-Core',
    supportedAbis: <String>['armeabi-v7a', 'arm64-v8a'],
    cpuCores: 4,
    perfCores: 1,
    effCores: 3,
    maxFreqKhz: 1600000,
    minFreqKhz: 1200000,
    hasNeon: true,
    glEsMajor: 3,
    glEsMinor: 0,
    vulkanVersion: 0,
    vulkanLevel: 0,
    supportsHardwareBuffer: true,
    totalRamMb: 2048,
    availRamMb: 480,
    isLowRamDevice: true,
    memoryClassMb: 128,
    largeMemoryClassMb: 256,
    screenWidth: 720,
    screenHeight: 1600,
    refreshRateHz: 60.0,
    calibrationScore: 18.0,
  );

  static const DeviceCapabilities entry3GbUnisoc = DeviceCapabilities(
    platform: 'android',
    sdkInt: 31,
    osVersion: '12',
    socModel: 'Simulated Entry Octa-Core 3GB',
    supportedAbis: <String>['arm64-v8a'],
    cpuCores: 8,
    perfCores: 2,
    effCores: 6,
    maxFreqKhz: 1800000,
    minFreqKhz: 1400000,
    hasNeon: true,
    glEsMajor: 3,
    glEsMinor: 2,
    vulkanVersion: 4198400,
    vulkanLevel: 0,
    supportsHardwareBuffer: true,
    totalRamMb: 3072,
    availRamMb: 900,
    isLowRamDevice: false,
    memoryClassMb: 192,
    largeMemoryClassMb: 384,
    screenWidth: 720,
    screenHeight: 1600,
    refreshRateHz: 60.0,
    calibrationScore: 30.0,
  );

  static const DeviceCapabilities mid4GbSnapdragon = DeviceCapabilities(
    platform: 'android',
    sdkInt: 33,
    osVersion: '13',
    socModel: 'Simulated Mid-Entry 4GB',
    supportedAbis: <String>['arm64-v8a'],
    cpuCores: 8,
    perfCores: 2,
    effCores: 6,
    maxFreqKhz: 2200000,
    minFreqKhz: 1700000,
    hasNeon: true,
    glEsMajor: 3,
    glEsMinor: 2,
    vulkanVersion: 4202496,
    vulkanLevel: 1,
    supportsHardwareBuffer: true,
    totalRamMb: 4096,
    availRamMb: 1500,
    isLowRamDevice: false,
    memoryClassMb: 256,
    largeMemoryClassMb: 512,
    screenWidth: 1080,
    screenHeight: 2400,
    refreshRateHz: 90.0,
    calibrationScore: 52.0,
  );

  static const DeviceCapabilities high8GbDimensity = DeviceCapabilities(
    platform: 'android',
    sdkInt: 34,
    osVersion: '14',
    socModel: 'Simulated Upper-Mid 8GB',
    supportedAbis: <String>['arm64-v8a'],
    cpuCores: 8,
    perfCores: 4,
    effCores: 4,
    maxFreqKhz: 2600000,
    minFreqKhz: 1800000,
    hasNeon: true,
    glEsMajor: 3,
    glEsMinor: 2,
    vulkanVersion: 4206592,
    vulkanLevel: 1,
    supportsHardwareBuffer: true,
    totalRamMb: 8192,
    availRamMb: 3800,
    isLowRamDevice: false,
    memoryClassMb: 256,
    largeMemoryClassMb: 512,
    screenWidth: 1080,
    screenHeight: 2400,
    refreshRateHz: 120.0,
    calibrationScore: 78.0,
  );

  static const DeviceCapabilities flagship12Gb = DeviceCapabilities(
    platform: 'android',
    sdkInt: 36,
    osVersion: '16',
    socModel: 'Simulated Flagship 12GB',
    supportedAbis: <String>['arm64-v8a'],
    cpuCores: 8,
    perfCores: 4,
    effCores: 4,
    maxFreqKhz: 3200000,
    minFreqKhz: 2000000,
    hasNeon: true,
    glEsMajor: 3,
    glEsMinor: 2,
    vulkanVersion: 4206592,
    vulkanLevel: 1,
    supportsHardwareBuffer: true,
    totalRamMb: 12288,
    availRamMb: 6000,
    isLowRamDevice: false,
    memoryClassMb: 512,
    largeMemoryClassMb: 1024,
    screenWidth: 1220,
    screenHeight: 2712,
    refreshRateHz: 144.0,
    calibrationScore: 94.0,
  );
}

/// Centralized hardware detector with singleton caching and test injection.
class HardwareDetector {
  HardwareDetector._();
  static final HardwareDetector instance = HardwareDetector._();

  static const MethodChannel _androidChannel =
      MethodChannel('universal_emu/android');

  DeviceCapabilities? _cached;
  DeviceCapabilities? _simulatedOverride;

  DeviceCapabilities get current =>
      _simulatedOverride ?? _cached ?? _fallbackDesktopOrDefault();

  PerformanceTier get currentTier => current.classifyTier();

  bool get isSimulating => _simulatedOverride != null;

  /// Injects a controlled simulated hardware profile (non-destructive, in-memory).
  void setSimulatedCapabilities(DeviceCapabilities? simulated) {
    _simulatedOverride = simulated;
  }

  void updateCalibrationScore(double score) {
    final base = _cached ?? _fallbackDesktopOrDefault();
    _cached = base.copyWith(calibrationScore: score);
  }

  Future<DeviceCapabilities> detect({bool forceRefresh = false}) async {
    if (_simulatedOverride != null) return _simulatedOverride!;
    if (_cached != null && !forceRefresh) return _cached!;

    if (!kIsWeb && Platform.isAndroid) {
      try {
        final raw = await _androidChannel
            .invokeMapMethod<String, dynamic>('getDeviceCapabilities');
        if (raw != null) {
          final prevCal = _cached?.calibrationScore;
          _cached = DeviceCapabilities.fromAndroidMap(raw)
              .copyWith(calibrationScore: prevCal);
          return _cached!;
        }
      } catch (_) {}
    }

    _cached = _fallbackDesktopOrDefault();
    return _cached!;
  }

  DeviceCapabilities _fallbackDesktopOrDefault() {
    final cores = kIsWeb ? 4 : Platform.numberOfProcessors;
    return DeviceCapabilities(
      platform: kIsWeb
          ? 'web'
          : (Platform.isAndroid
              ? 'android'
              : (Platform.isWindows ? 'windows' : 'linux')),
      cpuCores: cores,
      perfCores: cores,
      effCores: 0,
      hasNeon: !kIsWeb && Platform.isAndroid,
      glEsMajor: 3,
      glEsMinor: 2,
      vulkanVersion: 4206592,
      vulkanLevel: 1,
      supportsHardwareBuffer: !kIsWeb && Platform.isAndroid,
      totalRamMb: (!kIsWeb && Platform.isAndroid) ? 4096 : 16384,
      availRamMb: (!kIsWeb && Platform.isAndroid) ? 2048 : 8192,
    );
  }
}
