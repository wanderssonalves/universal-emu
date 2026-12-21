import 'dart:convert';
import 'dart:ui' show Offset;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/bridge/native_bridge.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import 'player_session_controller.dart' show JoypadBits;

/// Normalized per-console, per-orientation virtual touch layout configuration.
///
/// Persisted in `settings.json` under `touchLayouts[consoleId][orientation]`.
class TouchLayoutConfig {
  static const double minScale = 0.70;
  static const double maxScale = 1.50;
  static const double minOpacity = 0.20;
  static const double maxOpacity = 1.00;
  static const double minCoord = 0.04;
  static const double maxCoord = 0.96;
  static const double defaultSnapStep = 0.02;

  static const List<String> clusterKeys = <String>[
    'dpad',
    'stick',
    'abxy',
    'l',
    'r',
    'l2',
    'r2',
    'center',
    'shortcuts',
  ];

  static const Map<String, String> clusterLabels = <String, String>{
    'dpad': 'D-Pad',
    'stick': 'Analógico',
    'abxy': 'Botões',
    'l': 'L / L1',
    'r': 'R / R1',
    'l2': 'L2 / ZL',
    'r2': 'R2 / ZR',
    'center': 'Start / Select',
    'shortcuts': 'Atalhos (2x / RW)',
  };

  final double scale;
  final double opacity;
  final Map<String, Offset> positions;
  final Map<String, double> groupScales;

  const TouchLayoutConfig({
    required this.scale,
    required this.opacity,
    required this.positions,
    this.groupScales = const <String, double>{},
  });

  static String normalizeConsoleId(String consoleId) {
    final normalized = consoleId.trim().toLowerCase();
    return normalized.isEmpty ? 'default' : normalized;
  }

  static String orientationKey({required bool isPortrait}) =>
      isPortrait ? 'portrait' : 'landscape';

  static String legacyStorageKey({required bool isPortrait}) =>
      isPortrait ? 'touchLayout_v2_portrait' : 'touchLayout_v2_landscape';

  static String labelForCluster(String key) => clusterLabels[key] ?? key;

  /// Clamps a single normalized coordinate into the safe `[minCoord, maxCoord]` range.
  static double clampCoord(double value) =>
      value.clamp(minCoord, maxCoord).toDouble();

  /// Clamps a normalized [Offset] into safe screen bounds.
  static Offset clampPosition(Offset pos) =>
      Offset(clampCoord(pos.dx), clampCoord(pos.dy));

  /// Clamps a scale factor into `[minScale, maxScale]`.
  static double clampScale(double value) =>
      value.clamp(minScale, maxScale).toDouble();

  /// Clamps opacity into `[minOpacity, maxOpacity]`.
  static double clampOpacity(double value) =>
      value.clamp(minOpacity, maxOpacity).toDouble();

  /// Snaps a normalized coordinate to [step] when [enabled] is true and clamps it.
  static double snapValue(
    double value, {
    double step = defaultSnapStep,
    bool enabled = true,
  }) {
    if (!enabled || step <= 0) {
      return clampCoord(value);
    }
    final snapped = (value / step).round() * step;
    // Round to 4 decimal places to avoid binary floating-point drift (e.g. 0.30000000000000004).
    final clean = (snapped * 10000).round() / 10000.0;
    return clampCoord(clean);
  }

  /// Snaps a normalized [Offset] to the grid when [enabled] is true and clamps it.
  static Offset snapOffset(
    Offset pos, {
    double step = defaultSnapStep,
    bool enabled = true,
  }) {
    return Offset(
      snapValue(pos.dx, step: step, enabled: enabled),
      snapValue(pos.dy, step: step, enabled: enabled),
    );
  }

  static TouchLayoutConfig defaultFor({required bool isPortrait}) {
    if (isPortrait) {
      return const TouchLayoutConfig(
        scale: 1.0,
        opacity: 0.82,
        positions: <String, Offset>{
          'l': Offset(0.11, 0.61),
          'r': Offset(0.89, 0.61),
          'l2': Offset(0.28, 0.61),
          'r2': Offset(0.72, 0.61),
          'dpad': Offset(0.16, 0.74),
          'stick': Offset(0.22, 0.90),
          'abxy': Offset(0.79, 0.86),
          'center': Offset(0.50, 0.79),
          'shortcuts': Offset(0.50, 0.61),
        },
      );
    }
    return const TouchLayoutConfig(
      scale: 1.0,
      opacity: 0.82,
      positions: <String, Offset>{
        'l': Offset(0.07, 0.12),
        'r': Offset(0.93, 0.12),
        'l2': Offset(0.18, 0.12),
        'r2': Offset(0.82, 0.12),
        'dpad': Offset(0.09, 0.60),
        'stick': Offset(0.19, 0.82),
        'abxy': Offset(0.87, 0.72),
        'center': Offset(0.50, 0.90),
        'shortcuts': Offset(0.50, 0.12),
      },
    );
  }

  /// Effective scale for a specific cluster (falls back to global [scale]).
  double scaleFor(String clusterKey) =>
      clampScale(groupScales[clusterKey] ?? scale);

  /// Normalized position for a specific cluster (clamped into safe bounds).
  Offset positionFor(String clusterKey) =>
      clampPosition(positions[clusterKey] ?? const Offset(0.50, 0.50));

  TouchLayoutConfig copyWith({
    double? scale,
    double? opacity,
    Map<String, Offset>? positions,
    Map<String, double>? groupScales,
  }) {
    return TouchLayoutConfig(
      scale: clampScale(scale ?? this.scale),
      opacity: clampOpacity(opacity ?? this.opacity),
      positions: positions ?? Map<String, Offset>.from(this.positions),
      groupScales: groupScales ?? Map<String, double>.from(this.groupScales),
    );
  }

  TouchLayoutConfig withClusterPosition(
    String clusterKey,
    Offset pos, {
    bool snap = false,
    double snapStep = defaultSnapStep,
  }) {
    final nextPos = snap
        ? snapOffset(pos, step: snapStep, enabled: true)
        : clampPosition(pos);
    final updated = Map<String, Offset>.from(positions)..[clusterKey] = nextPos;
    return copyWith(positions: updated);
  }

  TouchLayoutConfig withClusterScale(String clusterKey, double newScale) {
    final updated = Map<String, double>.from(groupScales)
      ..[clusterKey] = clampScale(newScale);
    return copyWith(groupScales: updated);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'scale': clampScale(scale),
        'opacity': clampOpacity(opacity),
        'positions': positions.map(
          (k, v) => MapEntry(k, <String, double>{
            'dx': clampCoord(v.dx),
            'dy': clampCoord(v.dy),
          }),
        ),
        if (groupScales.isNotEmpty)
          'groupScales': groupScales.map(
            (k, v) => MapEntry(k, clampScale(v)),
          ),
      };

  static TouchLayoutConfig fromJson(
    Map<String, dynamic> json, {
    required bool isPortrait,
  }) {
    final fallback = defaultFor(isPortrait: isPortrait);
    final scale =
        clampScale((json['scale'] as num?)?.toDouble() ?? fallback.scale);
    final opacity =
        clampOpacity((json['opacity'] as num?)?.toDouble() ?? fallback.opacity);

    final posMap = Map<String, Offset>.from(fallback.positions);
    final rawPos = json['positions'];
    if (rawPos is Map) {
      for (final entry in rawPos.entries) {
        final key = entry.key.toString();
        final v = entry.value;
        if (v is Map) {
          // Support both new {'dx','dy'} and legacy {'x','y'} schemas.
          final x = ((v['dx'] ?? v['x']) as num?)?.toDouble();
          final y = ((v['dy'] ?? v['y']) as num?)?.toDouble();
          if (x != null && y != null && x.isFinite && y.isFinite) {
            posMap[key] = clampPosition(Offset(x, y));
          }
        }
      }
    }

    final scalesMap = <String, double>{};
    final rawScales = json['groupScales'];
    if (rawScales is Map) {
      for (final entry in rawScales.entries) {
        final v = entry.value;
        if (v is num && v.isFinite) {
          scalesMap[entry.key.toString()] = clampScale(v.toDouble());
        }
      }
    }

    return TouchLayoutConfig(
      scale: scale,
      opacity: opacity,
      positions: posMap,
      groupScales: scalesMap,
    );
  }

  /// Extracts the layout for [consoleId] and [isPortrait] from a parsed
  /// `settings.json` map, with transparent fallback to legacy v2 keys.
  static TouchLayoutConfig fromSettingsMap(
    Map<String, dynamic> settingsMap, {
    required String consoleId,
    required bool isPortrait,
  }) {
    final normalizedId = normalizeConsoleId(consoleId);
    final orient = orientationKey(isPortrait: isPortrait);
    final allLayouts = settingsMap['touchLayouts'];
    if (allLayouts is Map) {
      final consoleEntry = allLayouts[normalizedId];
      if (consoleEntry is Map) {
        final orientEntry = consoleEntry[orient];
        if (orientEntry is Map) {
          return fromJson(
            Map<String, dynamic>.from(orientEntry),
            isPortrait: isPortrait,
          );
        }
      }
    }

    // Fallback to legacy v2 orientation-only storage if present.
    final legacy = settingsMap[legacyStorageKey(isPortrait: isPortrait)];
    if (legacy is Map) {
      return fromJson(
        Map<String, dynamic>.from(legacy),
        isPortrait: isPortrait,
      );
    }

    return defaultFor(isPortrait: isPortrait);
  }

  /// Writes [config] into a `settings.json` map under
  /// `touchLayouts[consoleId][orientation]` without mutating unrelated keys.
  static Map<String, dynamic> writeToSettingsMap(
    Map<String, dynamic> settingsMap,
    TouchLayoutConfig config, {
    required String consoleId,
    required bool isPortrait,
  }) {
    final next = Map<String, dynamic>.from(settingsMap);
    final normalizedId = normalizeConsoleId(consoleId);
    final orient = orientationKey(isPortrait: isPortrait);

    final rawLayouts = next['touchLayouts'];
    final allLayouts = rawLayouts is Map
        ? Map<String, dynamic>.from(rawLayouts)
        : <String, dynamic>{};

    final rawConsole = allLayouts[normalizedId];
    final consoleLayouts = rawConsole is Map
        ? Map<String, dynamic>.from(rawConsole)
        : <String, dynamic>{};

    consoleLayouts[orient] = config.toJson();
    allLayouts[normalizedId] = consoleLayouts;
    next['touchLayouts'] = allLayouts;
    return next;
  }

  static Future<TouchLayoutConfig> load({
    required String consoleId,
    required bool isPortrait,
  }) async {
    try {
      final raw = await NativeBridge.instance.loadSettingsJson();
      if (raw == null || raw.isEmpty) {
        return defaultFor(isPortrait: isPortrait);
      }
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return fromSettingsMap(
        map,
        consoleId: consoleId,
        isPortrait: isPortrait,
      );
    } catch (_) {}
    return defaultFor(isPortrait: isPortrait);
  }

  static Future<void> save(
    TouchLayoutConfig config, {
    required String consoleId,
    required bool isPortrait,
  }) async {
    try {
      final raw = await NativeBridge.instance.loadSettingsJson();
      final map = (raw != null && raw.isNotEmpty)
          ? (jsonDecode(raw) as Map<String, dynamic>)
          : <String, dynamic>{};
      final updated = writeToSettingsMap(
        map,
        config,
        consoleId: consoleId,
        isPortrait: isPortrait,
      );
      await NativeBridge.instance.saveSettingsJson(jsonEncode(updated));
    } catch (_) {}
  }
}

/// Pure math helpers for physical Android/XInput gamepad deadzone rescaling and
/// Libretro Joypad bitmask manipulation.
class GamepadInputMath {
  static const double defaultDeadzone = 0.12;

  /// Applies radial/axial deadzone with smooth rescaling into `[-1.0, 1.0]`.
  static double applyDeadzone(
    double value, {
    double deadzone = defaultDeadzone,
  }) {
    if (!value.isFinite) return 0.0;
    final dz = deadzone.clamp(0.0, 0.95);
    final clamped = value.clamp(-1.0, 1.0);
    final absVal = clamped.abs();
    if (absVal < dz) return 0.0;
    final rescaled = (absVal - dz) / (1.0 - dz);
    return (clamped < 0 ? -rescaled : rescaled).clamp(-1.0, 1.0);
  }

  /// Converts normalized analog/hat `(x, y)` axes into Libretro D-Pad bitmask.
  static int axisToDpadBits({
    required double x,
    required double y,
    double threshold = 0.25,
  }) {
    var mask = 0;
    if (x < -threshold) mask |= JoypadBits.left;
    if (x > threshold) mask |= JoypadBits.right;
    if (y < -threshold) mask |= JoypadBits.up;
    if (y > threshold) mask |= JoypadBits.down;
    return mask;
  }

  /// Sets or clears [bit] in [mask] and returns the updated 16-bit joypad mask.
  static int setBit(int mask, int bit, bool pressed) {
    final next = pressed ? (mask | bit) : (mask & ~bit);
    return next & 0xFFFF;
  }

  /// Combines two joypad bitmasks (e.g. hardware gamepad + touch overlay).
  static int combineBitmasks(int a, int b) => (a | b) & 0xFFFF;
}

/// Interactive floating editor bar for [MobileTouchControls].
///
/// Lets the player select a cluster (or edit globally), adjust **Tamanho** and
/// **Opacidade**, toggle **Grade (Snap)**, **Resetar Padrão**, and **Salvar**.
class TouchLayoutEditorOverlay extends StatelessWidget {
  final bool isPortrait;
  final TouchLayoutConfig config;
  final String? selectedCluster;
  final bool snapEnabled;
  final bool hapticsEnabled;
  final VoidCallback onClearSelection;
  final ValueChanged<double> onScaleChanged;
  final ValueChanged<double> onOpacityChanged;
  final ValueChanged<bool> onToggleSnap;
  final VoidCallback onResetDefault;
  final VoidCallback onSave;

  const TouchLayoutEditorOverlay({
    super.key,
    required this.isPortrait,
    required this.config,
    required this.selectedCluster,
    required this.snapEnabled,
    this.hapticsEnabled = true,
    required this.onClearSelection,
    required this.onScaleChanged,
    required this.onOpacityChanged,
    required this.onToggleSnap,
    required this.onResetDefault,
    required this.onSave,
  });

  void _clickHaptic() {
    if (hapticsEnabled) {
      HapticFeedback.selectionClick();
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeScale = selectedCluster != null
        ? config.scaleFor(selectedCluster!)
        : config.scale;
    final scaleTargetLabel = selectedCluster != null
        ? TouchLayoutConfig.labelForCluster(selectedCluster!)
        : 'Global';

    return Positioned(
      top: 8,
      left: 10,
      right: 10,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Material(
            color: Colors.transparent,
            child: Container(
              key: const ValueKey('touch-layout-editor-bar'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: AppTheme.cardDecoration(radius: Radii.md),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.tune_rounded,
                        size: 16,
                        color: AppColors.accent,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Editar Controles (${isPortrait ? "Retrato" : "Paisagem"})',
                          style: AppTypography.title.copyWith(fontSize: 12.5),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        key: const ValueKey('touch-editor-selection-chip'),
                        borderRadius: Radii.pillAll,
                        onTap: selectedCluster == null
                            ? null
                            : () {
                                _clickHaptic();
                                onClearSelection();
                              },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: selectedCluster != null
                                ? AppColors.accentSoft
                                : AppColors.surfaceAlt,
                            borderRadius: Radii.pillAll,
                            border: Border.all(
                              color: selectedCluster != null
                                  ? AppColors.accent
                                  : AppColors.borderSubtle,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                scaleTargetLabel,
                                style: AppTypography.mono.copyWith(
                                  fontSize: 10.5,
                                  color: selectedCluster != null
                                      ? AppColors.accent
                                      : AppColors.textMuted,
                                ),
                              ),
                              if (selectedCluster != null) ...[
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.close_rounded,
                                  size: 12,
                                  color: AppColors.accent,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  _EditorSliderRow(
                    sliderKey: const ValueKey('touch-editor-scale-slider'),
                    label: 'Tamanho',
                    valueLabel: '${(activeScale * 100).round()}%',
                    value: activeScale,
                    min: TouchLayoutConfig.minScale,
                    max: TouchLayoutConfig.maxScale,
                    onChanged: onScaleChanged,
                  ),
                  _EditorSliderRow(
                    sliderKey: const ValueKey('touch-editor-opacity-slider'),
                    label: 'Opacidade',
                    valueLabel: '${(config.opacity * 100).round()}%',
                    value: config.opacity,
                    min: TouchLayoutConfig.minOpacity,
                    max: TouchLayoutConfig.maxOpacity,
                    onChanged: onOpacityChanged,
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilterChip(
                        key: const ValueKey('touch-editor-snap-toggle'),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        avatar: Icon(
                          Icons.grid_on_rounded,
                          size: 14,
                          color: snapEnabled
                              ? AppColors.accent
                              : AppColors.textMuted,
                        ),
                        label: Text(
                          'Grade (Snap)',
                          style: AppTypography.caption.copyWith(
                            fontSize: 11,
                            color: snapEnabled
                                ? AppColors.text
                                : AppColors.textMuted,
                          ),
                        ),
                        selected: snapEnabled,
                        selectedColor: AppColors.accentSoft,
                        side: BorderSide(
                          color: snapEnabled
                              ? AppColors.accent
                              : AppColors.border,
                        ),
                        showCheckmark: false,
                        onSelected: (v) {
                          _clickHaptic();
                          onToggleSnap(v);
                        },
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            key: const ValueKey('touch-editor-reset-btn'),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                            ),
                            onPressed: () {
                              _clickHaptic();
                              onResetDefault();
                            },
                            child: const Text(
                              'Resetar Padrão',
                              style: TextStyle(fontSize: 11.5),
                            ),
                          ),
                          const SizedBox(width: 4),
                          FilledButton(
                            key: const ValueKey('touch-editor-save-btn'),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.accent,
                              foregroundColor: AppColors.onAccent,
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                            ),
                            onPressed: () {
                              _clickHaptic();
                              onSave();
                            },
                            child: const Text(
                              'Salvar',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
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

class _EditorSliderRow extends StatelessWidget {
  final Key sliderKey;
  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  const _EditorSliderRow({
    required this.sliderKey,
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 28,
      child: Row(
        children: [
          SizedBox(
            width: 66,
            child: Text(
              label,
              style: AppTypography.caption.copyWith(
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 13),
              ),
              child: Slider(
                key: sliderKey,
                value: value.clamp(min, max),
                min: min,
                max: max,
                activeColor: AppColors.accent,
                inactiveColor: AppColors.border,
                onChanged: onChanged,
              ),
            ),
          ),
          SizedBox(
            width: 38,
            child: Text(
              valueLabel,
              textAlign: TextAlign.end,
              style: AppTypography.mono.copyWith(
                fontSize: 10.5,
                color: AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Subtle visual alignment grid rendered behind touch clusters when Snap is active.
class TouchLayoutGridPainter extends CustomPainter {
  final double step;

  const TouchLayoutGridPainter({
    this.step = TouchLayoutConfig.defaultSnapStep,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (step <= 0 || size.width <= 0 || size.height <= 0) return;
    final minorPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..strokeWidth = 0.75;
    final majorPaint = Paint()
      ..color = AppColors.accent.withValues(alpha: 0.14)
      ..strokeWidth = 1.0;

    final count = (1.0 / step).round();
    for (var i = 1; i < count; i++) {
      final frac = i * step;
      final isMajor = i % 5 == 0;
      final paint = isMajor ? majorPaint : minorPaint;
      final x = frac * size.width;
      final y = frac * size.height;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(TouchLayoutGridPainter oldDelegate) =>
      oldDelegate.step != step;
}
