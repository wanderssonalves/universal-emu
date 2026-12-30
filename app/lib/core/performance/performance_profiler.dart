import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import 'device_capabilities.dart';

/// Result of a short, non-blocking CPU/memory capability micro-calibration.
class CalibrationResult {
  final String fingerprint;
  final String appVersion;
  final double score; // 0..100 normalized
  final double cpuOpsPerMs;
  final double memCopyMbPerSec;
  final int durationMs;
  final DateTime timestampUtc;

  const CalibrationResult({
    required this.fingerprint,
    required this.appVersion,
    required this.score,
    required this.cpuOpsPerMs,
    required this.memCopyMbPerSec,
    required this.durationMs,
    required this.timestampUtc,
  });

  Map<String, dynamic> toJson() => <String, dynamic>{
        'fingerprint': fingerprint,
        'appVersion': appVersion,
        'score': double.parse(score.toStringAsFixed(2)),
        'cpuOpsPerMs': double.parse(cpuOpsPerMs.toStringAsFixed(2)),
        'memCopyMbPerSec': double.parse(memCopyMbPerSec.toStringAsFixed(1)),
        'durationMs': durationMs,
        'timestampUtc': timestampUtc.toUtc().toIso8601String(),
      };

  static CalibrationResult? fromJson(Map<String, dynamic> map) {
    final fp = map['fingerprint'] as String?;
    final ver = map['appVersion'] as String?;
    final score = (map['score'] as num?)?.toDouble();
    final cpu = (map['cpuOpsPerMs'] as num?)?.toDouble();
    final mem = (map['memCopyMbPerSec'] as num?)?.toDouble();
    final dur = (map['durationMs'] as num?)?.toInt();
    final ts = DateTime.tryParse((map['timestampUtc'] as String?) ?? '');
    if (fp == null || ver == null || score == null || ts == null) return null;
    return CalibrationResult(
      fingerprint: fp,
      appVersion: ver,
      score: score.clamp(0.0, 100.0),
      cpuOpsPerMs: cpu ?? 0.0,
      memCopyMbPerSec: mem ?? 0.0,
      durationMs: dur ?? 0,
      timestampUtc: ts.toUtc(),
    );
  }
}

/// Runs a brief (~25-40ms) off-UI-thread micro-calibration to measure real
/// single-thread integer/pixel throughput and memory bandwidth, caching the
/// result until hardware/driver/app version changes.
class PerformanceProfiler {
  static const String cacheFileName = 'hardware_calibration.json';
  static const String currentAppVersion = '1.1.0';

  final String dataRootDir;
  CalibrationResult? _lastResult;

  PerformanceProfiler({required this.dataRootDir});

  CalibrationResult? get lastResult => _lastResult;

  File get _cacheFile =>
      File('$dataRootDir${Platform.pathSeparator}$cacheFileName');

  /// Loads cached calibration if valid for [capabilities.fingerprint] and
  /// [appVersion]. Returns `null` if missing or invalidated.
  Future<CalibrationResult?> loadValidCache(
    DeviceCapabilities capabilities, {
    String appVersion = currentAppVersion,
  }) async {
    if (kIsWeb || dataRootDir.isEmpty) return null;
    try {
      final file = _cacheFile;
      if (!file.existsSync()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      final parsed = CalibrationResult.fromJson(decoded);
      if (parsed == null) return null;
      if (parsed.fingerprint != capabilities.fingerprint ||
          parsed.appVersion != appVersion) {
        return null;
      }
      _lastResult = parsed;
      return parsed;
    } catch (_) {
      return null;
    }
  }

  /// Runs or reuses calibration without blocking UI startup.
  /// Automatically skips running if thermal state is severe (>= 3).
  Future<CalibrationResult?> calibrate(
    DeviceCapabilities capabilities, {
    bool force = false,
    String appVersion = currentAppVersion,
  }) async {
    if (!force) {
      final cached = await loadValidCache(capabilities, appVersion: appVersion);
      if (cached != null) return cached;
    }

    // Do not stress a thermally throttled device.
    if (capabilities.thermalStatus >= 3) {
      return _lastResult;
    }

    final raw = kIsWeb
        ? _runMicroBenchmark(0)
        : await Isolate.run(() => _runMicroBenchmark(0));

    final result = CalibrationResult(
      fingerprint: capabilities.fingerprint,
      appVersion: appVersion,
      score: raw.score,
      cpuOpsPerMs: raw.cpuOpsPerMs,
      memCopyMbPerSec: raw.memCopyMbPerSec,
      durationMs: raw.durationMs,
      timestampUtc: DateTime.now().toUtc(),
    );
    _lastResult = result;
    await _saveCache(result);
    return result;
  }

  Future<void> _saveCache(CalibrationResult result) async {
    if (kIsWeb || dataRootDir.isEmpty) return;
    try {
      final dir = Directory(dataRootDir);
      if (!dir.existsSync()) dir.createSync(recursive: true);
      final file = _cacheFile;
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(jsonEncode(result.toJson()), flush: true);
      await tmp.rename(file.path);
    } catch (_) {}
  }

  static ({
    double score,
    double cpuOpsPerMs,
    double memCopyMbPerSec,
    int durationMs,
  }) _runMicroBenchmark(int _) {
    final totalWatch = Stopwatch()..start();

    // 1. Short integer + bit-unpack loop (simulates RGB565/CPU decode workload)
    const int iterations = 220000;
    final cpuWatch = Stopwatch()..start();
    var acc = 0x12345678;
    for (var i = 0; i < iterations; i++) {
      final p = (i * 2654435761) & 0xFFFF;
      final r = ((p >> 11) & 0x1F) << 3;
      final g = ((p >> 5) & 0x3F) << 2;
      final b = (p & 0x1F) << 3;
      acc = (acc ^ (r | (g << 8) | (b << 16))) & 0x7FFFFFFF;
    }
    cpuWatch.stop();
    final cpuUs = cpuWatch.elapsedMicroseconds.clamp(1, 60000000);
    final cpuOpsPerMs = iterations / (cpuUs / 1000.0);

    // 2. Short 1 MB memory bandwidth check (4 passes)
    const int bufBytes = 512 * 1024;
    final src = Uint8List(bufBytes);
    final dst = Uint8List(bufBytes);
    src[0] = acc & 0xFF;
    final memWatch = Stopwatch()..start();
    for (var pass = 0; pass < 4; pass++) {
      dst.setAll(0, src);
    }
    memWatch.stop();
    final memUs = memWatch.elapsedMicroseconds.clamp(1, 60000000);
    const totalMb = (bufBytes * 4) / (1024.0 * 1024.0);
    final memCopyMbPerSec = totalMb / (memUs / 1000000.0);

    totalWatch.stop();

    // Normalize against empirical mobile Dart AOT ranges:
    // Entry ~15k ops/ms, Mid ~45k ops/ms, Flagship ~95k+ ops/ms
    final cpuNorm = ((cpuOpsPerMs / 95000.0) * 65.0).clamp(0.0, 65.0);
    // Entry ~350 MB/s, Mid ~1200 MB/s, Flagship ~2800+ MB/s
    final memNorm = ((memCopyMbPerSec / 2600.0) * 35.0).clamp(0.0, 35.0);
    final score = (cpuNorm + memNorm).clamp(5.0, 100.0);

    return (
      score: score,
      cpuOpsPerMs: cpuOpsPerMs,
      memCopyMbPerSec: memCopyMbPerSec,
      durationMs: totalWatch.elapsedMilliseconds,
    );
  }
}
