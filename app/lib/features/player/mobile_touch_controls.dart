import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/bridge/native_bridge.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/console_branding.dart';
import '../../core/theme/tokens.dart';
import 'player_screen.dart';

/// Persisted touch-control layout configuration for a single orientation.
class TouchControlLayout {
  final double scale;
  final double opacity;
  final Map<String, Offset> positions;

  const TouchControlLayout({
    required this.scale,
    required this.opacity,
    required this.positions,
  });

  static TouchControlLayout defaultFor({required bool isPortrait}) {
    if (isPortrait) {
      return const TouchControlLayout(
        scale: 1.0,
        opacity: 0.72,
        positions: {
          'l': Offset(0.08, 0.56),
          'r': Offset(0.92, 0.56),
          'l2': Offset(0.24, 0.56),
          'r2': Offset(0.76, 0.56),
          'dpad': Offset(0.18, 0.74),
          'stick': Offset(0.32, 0.88),
          'abxy': Offset(0.82, 0.74),
          'center': Offset(0.50, 0.94),
        },
      );
    }
    return const TouchControlLayout(
      scale: 1.0,
      opacity: 0.72,
      positions: {
        'l': Offset(0.07, 0.14),
        'r': Offset(0.93, 0.14),
        'l2': Offset(0.18, 0.14),
        'r2': Offset(0.82, 0.14),
        'dpad': Offset(0.12, 0.68),
        'stick': Offset(0.27, 0.78),
        'abxy': Offset(0.88, 0.68),
        'center': Offset(0.50, 0.90),
      },
    );
  }

  TouchControlLayout copyWith({
    double? scale,
    double? opacity,
    Map<String, Offset>? positions,
  }) {
    return TouchControlLayout(
      scale: scale ?? this.scale,
      opacity: opacity ?? this.opacity,
      positions: positions ?? Map<String, Offset>.from(this.positions),
    );
  }

  Map<String, dynamic> toJson() => {
        'scale': scale,
        'opacity': opacity,
        'positions': positions.map(
          (k, v) => MapEntry(k, {'x': v.dx, 'y': v.dy}),
        ),
      };

  static TouchControlLayout fromJson(
    Map<String, dynamic> json, {
    required bool isPortrait,
  }) {
    final fallback = defaultFor(isPortrait: isPortrait);
    final scale = ((json['scale'] as num?)?.toDouble() ?? fallback.scale)
        .clamp(0.65, 1.45);
    final opacity = ((json['opacity'] as num?)?.toDouble() ?? fallback.opacity)
        .clamp(0.25, 1.0);
    final posMap = Map<String, Offset>.from(fallback.positions);
    final rawPos = json['positions'];
    if (rawPos is Map<String, dynamic>) {
      for (final entry in rawPos.entries) {
        final v = entry.value;
        if (v is Map<String, dynamic>) {
          final x = (v['x'] as num?)?.toDouble();
          final y = (v['y'] as num?)?.toDouble();
          if (x != null && y != null) {
            posMap[entry.key] = Offset(x.clamp(0.02, 0.98), y.clamp(0.02, 0.98));
          }
        }
      }
    }
    return TouchControlLayout(
      scale: scale,
      opacity: opacity,
      positions: posMap,
    );
  }

  static String storageKey({required bool isPortrait}) =>
      isPortrait ? 'touchLayout_portrait' : 'touchLayout_landscape';

  static Future<TouchControlLayout> load({required bool isPortrait}) async {
    try {
      final raw = await NativeBridge.instance.loadSettingsJson();
      if (raw == null || raw.isEmpty) {
        return defaultFor(isPortrait: isPortrait);
      }
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final saved = map[storageKey(isPortrait: isPortrait)];
      if (saved is Map<String, dynamic>) {
        return fromJson(saved, isPortrait: isPortrait);
      }
    } catch (_) {}
    return defaultFor(isPortrait: isPortrait);
  }

  static Future<void> save(
    TouchControlLayout layout, {
    required bool isPortrait,
  }) async {
    try {
      final raw = await NativeBridge.instance.loadSettingsJson();
      final map = (raw != null && raw.isNotEmpty)
          ? (jsonDecode(raw) as Map<String, dynamic>)
          : <String, dynamic>{};
      map[storageKey(isPortrait: isPortrait)] = layout.toJson();
      await NativeBridge.instance.saveSettingsJson(jsonEncode(map));
    } catch (_) {}
  }
}

/// Virtual touch controls overlay with analog thumbstick, L2/R2 for 3D consoles,
/// haptic feedback, and an interactive per-orientation layout editor.
class MobileTouchControls extends StatefulWidget {
  final ConsoleBrand brand;
  final String coreId;
  final String system;
  final bool isEditing;
  final VoidCallback onExitEditor;
  final void Function(int bit, bool pressed) onButton;

  const MobileTouchControls({
    super.key,
    required this.brand,
    required this.coreId,
    required this.system,
    required this.isEditing,
    required this.onExitEditor,
    required this.onButton,
  });

  /// Returns true for 3D consoles that benefit from a left analog stick and L2/R2.
  static bool is3DConsole(String coreId, String system) {
    final c = coreId.toLowerCase();
    final s = system.toLowerCase();
    const keywords = <String>[
      'n64',
      'mupen',
      'parallel',
      'ps1',
      'psx',
      'pcsx',
      'swanstation',
      'duckstation',
      'beetle_psx',
      'psp',
      'ppsspp',
      'dreamcast',
      'flycast',
      '3ds',
      'citra',
      'azahar',
      'ps2',
      'pcsx2',
      'gamecube',
      'dolphin',
      'wii',
      'cemu',
      'switch',
      'vita',
      'ps3',
    ];
    for (final k in keywords) {
      if (c.contains(k) || s.contains(k)) return true;
    }
    return false;
  }

  @override
  State<MobileTouchControls> createState() => _MobileTouchControlsState();
}

class _MobileTouchControlsState extends State<MobileTouchControls> {
  bool? _loadedPortrait;
  TouchControlLayout _layout = TouchControlLayout.defaultFor(isPortrait: true);

  bool get _is3D => MobileTouchControls.is3DConsole(widget.coreId, widget.system);

  Future<void> _ensureLayoutLoaded(bool isPortrait) async {
    if (_loadedPortrait == isPortrait) return;
    _loadedPortrait = isPortrait;
    final loaded = await TouchControlLayout.load(isPortrait: isPortrait);
    if (mounted && _loadedPortrait == isPortrait) {
      setState(() => _layout = loaded);
    }
  }

  void _updateControlPosition(
    String id,
    Offset delta,
    Size areaSize,
  ) {
    if (areaSize.width <= 0 || areaSize.height <= 0) return;
    final current = _layout.positions[id] ?? const Offset(0.5, 0.5);
    final next = Offset(
      (current.dx + delta.dx / areaSize.width).clamp(0.04, 0.96),
      (current.dy + delta.dy / areaSize.height).clamp(0.04, 0.96),
    );
    final updated = Map<String, Offset>.from(_layout.positions)..[id] = next;
    setState(() => _layout = _layout.copyWith(positions: updated));
  }

  Future<void> _saveAndExit(bool isPortrait) async {
    await TouchControlLayout.save(_layout, isPortrait: isPortrait);
    widget.onExitEditor();
  }

  void _resetLayout(bool isPortrait) {
    setState(() {
      _layout = TouchControlLayout.defaultFor(isPortrait: isPortrait);
    });
  }

  void _pressButton(int bit, bool pressed) {
    if (pressed) {
      HapticFeedback.lightImpact();
    }
    widget.onButton(bit, pressed);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final isPortrait = size.height >= size.width;
          if (_loadedPortrait != isPortrait) {
            _layout = TouchControlLayout.defaultFor(isPortrait: isPortrait);
            _ensureLayoutLoaded(isPortrait);
          }

          final scale = _layout.scale;
          final padSize = (isPortrait ? 118.0 : 128.0) * scale;
          final btnSize = (isPortrait ? 38.0 : 42.0) * scale;
          final stickSize = (isPortrait ? 92.0 : 100.0) * scale;

          Widget placeControl({
            required String id,
            required Size childSize,
            required Widget child,
          }) {
            final pos = _layout.positions[id] ?? const Offset(0.5, 0.5);
            final left = (pos.dx * size.width - childSize.width / 2)
                .clamp(4.0, math.max(4.0, size.width - childSize.width - 4.0))
                .toDouble();
            final top = (pos.dy * size.height - childSize.height / 2)
                .clamp(4.0, math.max(4.0, size.height - childSize.height - 4.0))
                .toDouble();

            Widget content = Opacity(
              opacity: widget.isEditing
                  ? math.max(0.85, _layout.opacity)
                  : _layout.opacity,
              child: child,
            );

            if (widget.isEditing) {
              content = GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: (d) => _updateControlPosition(id, d.delta, size),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: Radii.mdAll,
                    border: Border.all(
                      color: AppColors.accent,
                      width: 1.5,
                    ),
                    color: AppColors.accent.withValues(alpha: 0.12),
                  ),
                  child: IgnorePointer(child: content),
                ),
              );
            }

            return Positioned(
              left: left,
              top: top,
              child: content,
            );
          }

          final dpad = SizedBox(
            width: padSize,
            height: padSize,
            child: Stack(
              children: [
                Align(
                  alignment: Alignment.topCenter,
                  child: _touchButton('▲', btnSize, JoypadBits.up),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: _touchButton('▼', btnSize, JoypadBits.down),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: _touchButton('◀', btnSize, JoypadBits.left),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: _touchButton('▶', btnSize, JoypadBits.right),
                ),
              ],
            ),
          );

          final abxy = SizedBox(
            width: padSize,
            height: padSize,
            child: Stack(
              children: [
                Align(
                  alignment: Alignment.topCenter,
                  child: _touchButton('X', btnSize, JoypadBits.x),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: _touchButton('B', btnSize, JoypadBits.b),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: _touchButton('Y', btnSize, JoypadBits.y),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: _touchButton('A', btnSize, JoypadBits.a),
                ),
              ],
            ),
          );

          final pillW = 54.0 * scale;
          final pillH = 28.0 * scale;
          final centerW = 164.0 * scale;
          final centerH = 32.0 * scale;

          final centerPills = Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _pillButton('SEL', JoypadBits.select, scale: scale),
              SizedBox(width: 8 * scale),
              _pillButton('START', JoypadBits.start, scale: scale),
            ],
          );

          return Stack(
            children: [
              placeControl(
                id: 'l',
                childSize: Size(pillW, pillH),
                child: _pillButton('L', JoypadBits.l, scale: scale),
              ),
              placeControl(
                id: 'r',
                childSize: Size(pillW, pillH),
                child: _pillButton('R', JoypadBits.r, scale: scale),
              ),
              if (_is3D) ...[
                placeControl(
                  id: 'l2',
                  childSize: Size(pillW, pillH),
                  child: _pillButton('L2', JoypadBits.l2, scale: scale),
                ),
                placeControl(
                  id: 'r2',
                  childSize: Size(pillW, pillH),
                  child: _pillButton('R2', JoypadBits.r2, scale: scale),
                ),
              ],
              placeControl(
                id: 'dpad',
                childSize: Size(padSize, padSize),
                child: dpad,
              ),
              if (_is3D)
                placeControl(
                  id: 'stick',
                  childSize: Size(stickSize, stickSize),
                  child: _VirtualThumbstick(
                    size: stickSize,
                    accentColor: widget.brand.primary,
                    onDirectionChanged: (up, down, left, right) {
                      widget.onButton(JoypadBits.up, up);
                      widget.onButton(JoypadBits.down, down);
                      widget.onButton(JoypadBits.left, left);
                      widget.onButton(JoypadBits.right, right);
                    },
                  ),
                ),
              placeControl(
                id: 'abxy',
                childSize: Size(padSize, padSize),
                child: abxy,
              ),
              placeControl(
                id: 'center',
                childSize: Size(centerW, centerH),
                child: centerPills,
              ),
              if (widget.isEditing)
                Positioned(
                  top: 8,
                  left: 12,
                  right: 12,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Material(
                        color: AppColors.surface.withValues(alpha: 0.95),
                        borderRadius: Radii.mdAll,
                        elevation: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: Radii.mdAll,
                            border: Border.all(color: AppColors.accent),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.open_with,
                                    size: 16,
                                    color: AppColors.accent,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Editar Layout (${isPortrait ? 'Retrato' : 'Paisagem'})',
                                      style: AppTypography.label.copyWith(
                                        color: AppColors.text,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () => _resetLayout(isPortrait),
                                    child: const Text('Resetar'),
                                  ),
                                  FilledButton(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: AppColors.accent,
                                      foregroundColor: AppColors.onAccent,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 4,
                                      ),
                                      minimumSize: const Size(0, 30),
                                    ),
                                    onPressed: () => _saveAndExit(isPortrait),
                                    child: const Text('Salvar'),
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  Text(
                                    'Tam',
                                    style: AppTypography.caption.copyWith(
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                  Expanded(
                                    child: Slider(
                                      value: _layout.scale,
                                      min: 0.65,
                                      max: 1.45,
                                      activeColor: AppColors.accent,
                                      onChanged: (v) => setState(
                                        () => _layout =
                                            _layout.copyWith(scale: v),
                                      ),
                                    ),
                                  ),
                                  Text(
                                    'Opac',
                                    style: AppTypography.caption.copyWith(
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                  Expanded(
                                    child: Slider(
                                      value: _layout.opacity,
                                      min: 0.25,
                                      max: 1.0,
                                      activeColor: AppColors.accent,
                                      onChanged: (v) => setState(
                                        () => _layout =
                                            _layout.copyWith(opacity: v),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _pillButton(String label, int bit, {required double scale}) {
    return GestureDetector(
      onTapDown: (_) => _pressButton(bit, true),
      onTapUp: (_) => _pressButton(bit, false),
      onTapCancel: () => _pressButton(bit, false),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: 12 * scale,
          vertical: 5 * scale,
        ),
        decoration: BoxDecoration(
          color: AppColors.scrim,
          borderRadius: Radii.lgAll,
          border: Border.all(
            color: widget.brand.primary.withValues(alpha: 0.65),
          ),
        ),
        child: Text(
          label,
          style: AppTypography.mono.copyWith(
            fontSize: (11 * scale).clamp(9.0, 15.0),
            color: AppColors.text,
          ),
        ),
      ),
    );
  }

  Widget _touchButton(String label, double size, int bit) {
    return GestureDetector(
      onTapDown: (_) => _pressButton(bit, true),
      onTapUp: (_) => _pressButton(bit, false),
      onTapCancel: () => _pressButton(bit, false),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.scrim,
          shape: BoxShape.circle,
          border: Border.all(
            color: widget.brand.primary.withValues(alpha: 0.65),
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: AppTypography.title.copyWith(
            fontSize: (size * 0.32).clamp(10.0, 18.0),
            color: AppColors.text,
          ),
        ),
      ),
    );
  }
}

class _VirtualThumbstick extends StatefulWidget {
  final double size;
  final Color accentColor;
  final void Function(bool up, bool down, bool left, bool right)
      onDirectionChanged;

  const _VirtualThumbstick({
    required this.size,
    required this.accentColor,
    required this.onDirectionChanged,
  });

  @override
  State<_VirtualThumbstick> createState() => _VirtualThumbstickState();
}

class _VirtualThumbstickState extends State<_VirtualThumbstick> {
  Offset _knobOffset = Offset.zero;
  bool _engaged = false;

  void _updateFromLocal(Offset localPosition) {
    final radius = widget.size / 2;
    final maxTravel = radius * 0.58;
    final raw = localPosition - Offset(radius, radius);
    final dist = raw.distance;
    final clamped =
        dist > maxTravel && dist > 0 ? raw * (maxTravel / dist) : raw;

    final nx = maxTravel > 0 ? clamped.dx / maxTravel : 0.0;
    final ny = maxTravel > 0 ? clamped.dy / maxTravel : 0.0;
    const deadzone = 0.24;

    final up = ny < -deadzone;
    final down = ny > deadzone;
    final left = nx < -deadzone;
    final right = nx > deadzone;
    final nowEngaged = up || down || left || right;

    if (nowEngaged && !_engaged) {
      HapticFeedback.lightImpact();
    }
    _engaged = nowEngaged;

    setState(() => _knobOffset = clamped);
    widget.onDirectionChanged(up, down, left, right);
  }

  void _reset() {
    _engaged = false;
    setState(() => _knobOffset = Offset.zero);
    widget.onDirectionChanged(false, false, false, false);
  }

  @override
  Widget build(BuildContext context) {
    final knobSize = widget.size * 0.42;
    return GestureDetector(
      onPanStart: (d) => _updateFromLocal(d.localPosition),
      onPanUpdate: (d) => _updateFromLocal(d.localPosition),
      onPanEnd: (_) => _reset(),
      onPanCancel: _reset,
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.scrim.withValues(alpha: 0.72),
          border: Border.all(
            color: widget.accentColor.withValues(alpha: 0.6),
            width: 1.5,
          ),
        ),
        child: Center(
          child: Transform.translate(
            offset: _knobOffset,
            child: Container(
              width: knobSize,
              height: knobSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.accentColor.withValues(alpha: 0.85),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.75),
                  width: 1.5,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
