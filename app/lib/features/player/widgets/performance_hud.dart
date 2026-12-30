import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';

/// Optional adaptive telemetry details forwarded from [PlayerSessionController].
class PlayerPerfTelemetry {
  final double frametimeP95Ms;
  final double emulationSpeedPercent;
  final int audioUnderruns;
  final String profileLabel;
  final String tierLabel;
  final String? lastAdaptiveAction;

  const PlayerPerfTelemetry({
    this.frametimeP95Ms = 0.0,
    this.emulationSpeedPercent = 100.0,
    this.audioUnderruns = 0,
    this.profileLabel = 'Automático',
    this.tierLabel = '',
    this.lastAdaptiveAction,
  });
}

/// Compact, non-intrusive live performance telemetry overlay driven exclusively
/// by real frame timestamps, Rust perf counters, active adaptive profile, and
/// Android PowerManager/Debug PSS.
class PerformanceHudOverlay extends StatefulWidget {
  final String coreId;
  final String backendLabel;
  final int frameWidth;
  final int frameHeight;
  final double speed;
  final double fps;
  final double frametimeMs;
  final double frametimeP95Ms;
  final double emulationSpeedPercent;
  final int droppedFrames;
  final int audioUnderruns;
  final String profileLabel;
  final String tierLabel;
  final String? lastAdaptiveAction;
  final VoidCallback? onExportSnapshot;

  const PerformanceHudOverlay({
    super.key,
    required this.coreId,
    required this.backendLabel,
    required this.frameWidth,
    required this.frameHeight,
    required this.speed,
    required this.fps,
    required this.frametimeMs,
    this.frametimeP95Ms = 0.0,
    this.emulationSpeedPercent = 100.0,
    required this.droppedFrames,
    this.audioUnderruns = 0,
    this.profileLabel = 'Automático',
    this.tierLabel = '',
    this.lastAdaptiveAction,
    this.onExportSnapshot,
  });

  @override
  State<PerformanceHudOverlay> createState() => _PerformanceHudOverlayState();
}

class _PerformanceHudOverlayState extends State<PerformanceHudOverlay> {
  static const MethodChannel _androidChannel =
      MethodChannel('universal_emu/android');

  Timer? _pollTimer;
  double? _pssMb;
  int _thermalStatus = 0;

  @override
  void initState() {
    super.initState();
    _pollTelemetry();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _pollTelemetry(),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _pollTelemetry() async {
    if (kIsWeb || !Platform.isAndroid) {
      if (mounted) {
        setState(() {
          _pssMb = ProcessInfo.currentRss / (1024 * 1024);
        });
      }
      return;
    }
    try {
      final res = await _androidChannel
          .invokeMapMethod<String, dynamic>('getRuntimeTelemetry');
      if (!mounted || res == null) return;
      setState(() {
        _pssMb = (res['pssMb'] as num?)?.toDouble();
        _thermalStatus = (res['thermalStatus'] as num?)?.toInt() ?? 0;
      });
    } catch (_) {}
  }

  String _thermalLabel(int status) {
    switch (status) {
      case 0:
        return 'Normal';
      case 1:
        return 'Leve';
      case 2:
        return 'Moderado';
      case 3:
        return 'Severo';
      case 4:
      case 5:
      case 6:
        return 'Crítico';
      default:
        return 'Normal';
    }
  }

  Color _thermalColor(int status) {
    if (status >= 3) return AppColors.danger;
    if (status == 2) return AppColors.warning;
    return AppColors.success;
  }

  String buildExportJson() {
    return const JsonEncoder.withIndent('  ').convert(<String, dynamic>{
      'timestampUtc': DateTime.now().toUtc().toIso8601String(),
      'coreId': widget.coreId,
      'backend': widget.backendLabel,
      'resolution': '${widget.frameWidth}x${widget.frameHeight}',
      'fps': double.parse(widget.fps.toStringAsFixed(1)),
      'emulationSpeedPercent':
          double.parse(widget.emulationSpeedPercent.toStringAsFixed(1)),
      'frametimeMs': double.parse(widget.frametimeMs.toStringAsFixed(2)),
      'frametimeP95Ms': double.parse(widget.frametimeP95Ms.toStringAsFixed(2)),
      'speed': widget.speed,
      'droppedFrames': widget.droppedFrames,
      'audioUnderruns': widget.audioUnderruns,
      'profile': widget.profileLabel,
      'tier': widget.tierLabel,
      if (widget.lastAdaptiveAction != null)
        'lastAdaptiveAction': widget.lastAdaptiveAction,
      if (_pssMb != null) 'ramMb': double.parse(_pssMb!.toStringAsFixed(1)),
      'thermalStatus': _thermalStatus,
      'thermalLabel': _thermalLabel(_thermalStatus),
    });
  }

  @override
  Widget build(BuildContext context) {
    final resText = (widget.frameWidth > 0 && widget.frameHeight > 0)
        ? '${widget.frameWidth}x${widget.frameHeight}'
        : '--';
    final ramText = _pssMb != null ? '${_pssMb!.round()} MB' : '--';
    final tColor = _thermalColor(_thermalStatus);
    final p95Text = widget.frametimeP95Ms > 0
        ? ' (p95 ${widget.frametimeP95Ms.toStringAsFixed(1)}ms)'
        : '';
    final tierSuffix =
        widget.tierLabel.isNotEmpty ? ' · ${widget.tierLabel}' : '';

    return Positioned(
      top: 48,
      left: 10,
      child: SafeArea(
        child: IgnorePointer(
          ignoring: widget.onExportSnapshot == null,
          child: Container(
            key: const ValueKey('player-perf-hud'),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.scrim.withValues(alpha: 0.78),
              borderRadius: Radii.smAll,
              border: Border.all(color: AppColors.border),
            ),
            child: DefaultTextStyle(
              style: AppTypography.mono.copyWith(
                fontSize: 10.5,
                color: AppColors.text,
                height: 1.35,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${widget.fps.toStringAsFixed(1)} FPS (${widget.emulationSpeedPercent.round()}%) • ${widget.frametimeMs.toStringAsFixed(1)}ms$p95Text',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.accent,
                        ),
                      ),
                      if (widget.onExportSnapshot != null) ...[
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () {
                            Clipboard.setData(
                              ClipboardData(text: buildExportJson()),
                            );
                            widget.onExportSnapshot?.call();
                          },
                          child: const Icon(
                            Icons.copy_rounded,
                            size: 13,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text('${widget.coreId} ($resText) · ${widget.backendLabel}'),
                  Text('Perfil: ${widget.profileLabel}$tierSuffix'),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'RAM: $ramText • Drop: ${widget.droppedFrames} • Áudio: ${widget.audioUnderruns} • ',
                      ),
                      Text(
                        'Térmico: ${_thermalLabel(_thermalStatus)}',
                        style: TextStyle(
                          color: tColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  if (widget.lastAdaptiveAction != null &&
                      widget.lastAdaptiveAction!.isNotEmpty)
                    Text(
                      'Auto: ${widget.lastAdaptiveAction}',
                      style: const TextStyle(
                        color: AppColors.accentBright,
                        fontSize: 9.5,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
