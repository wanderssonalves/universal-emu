import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';

/// Compact, non-intrusive live performance telemetry overlay driven exclusively
/// by real frame timestamps, active backend state, and Android PowerManager/Debug PSS.
class PerformanceHudOverlay extends StatefulWidget {
  final String coreId;
  final String backendLabel;
  final int frameWidth;
  final int frameHeight;
  final double speed;
  final double fps;
  final double frametimeMs;
  final int droppedFrames;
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
    required this.droppedFrames,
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
      'frametimeMs': double.parse(widget.frametimeMs.toStringAsFixed(2)),
      'speed': widget.speed,
      'droppedFrames': widget.droppedFrames,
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
                        '${widget.fps.toStringAsFixed(1)} FPS  •  ${widget.frametimeMs.toStringAsFixed(1)} ms',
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
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('RAM: $ramText  •  Drop: ${widget.droppedFrames}  •  '),
                      Text(
                        'Térmico: ${_thermalLabel(_thermalStatus)}',
                        style: TextStyle(color: tColor, fontWeight: FontWeight.w600),
                      ),
                    ],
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
