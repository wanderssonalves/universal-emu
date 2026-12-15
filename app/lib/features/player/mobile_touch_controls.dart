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
        opacity: 0.82,
        positions: {
          'l': Offset(0.11, 0.61),
          'r': Offset(0.89, 0.61),
          'l2': Offset(0.28, 0.61),
          'r2': Offset(0.72, 0.61),
          'dpad': Offset(0.16, 0.74),
          'stick': Offset(0.22, 0.90),
          'abxy': Offset(0.79, 0.87),
          'center': Offset(0.50, 0.79),
        },
      );
    }
    return const TouchControlLayout(
      scale: 1.0,
      opacity: 0.82,
      positions: {
        'l': Offset(0.07, 0.12),
        'r': Offset(0.93, 0.12),
        'l2': Offset(0.18, 0.12),
        'r2': Offset(0.82, 0.12),
        'dpad': Offset(0.09, 0.60),
        'stick': Offset(0.19, 0.82),
        'abxy': Offset(0.88, 0.72),
        'center': Offset(0.52, 0.90),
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
      isPortrait ? 'touchLayout_v2_portrait' : 'touchLayout_v2_landscape';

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

/// Custom-drawn vector virtual gamepad overlay (zero emojis) with unified
/// cross D-Pad, contoured L/R shoulders, Circle Pad analog stick, circular
/// X/Y/A/B + SELECT/START buttons, haptic feedback, and layout editor.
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

  /// Returns true for 3D consoles that benefit from extra L2/R2 shoulder triggers.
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
  static const Color _btnBase = Color(0xFF84878E);
  static const Color _btnPressed = Color(0xFFB4B8C0);
  static const Color _glyphDark = Color(0xFF141519);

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

  void _updatePos(String key, Offset delta, Size area) {
    if (area.width <= 0 || area.height <= 0) return;
    final cur = _layout.positions[key] ?? const Offset(0.5, 0.5);
    final next = Offset(
      (cur.dx + delta.dx / area.width).clamp(0.04, 0.96),
      (cur.dy + delta.dy / area.height).clamp(0.04, 0.96),
    );
    final updated = Map<String, Offset>.from(_layout.positions)..[key] = next;
    setState(() => _layout = _layout.copyWith(positions: updated));
  }

  Future<void> _saveAndExit(bool isPortrait) async {
    await TouchControlLayout.save(_layout, isPortrait: isPortrait);
    widget.onExitEditor();
  }

  void _resetLayout(bool isPortrait) {
    setState(() => _layout = TouchControlLayout.defaultFor(isPortrait: isPortrait));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final area = Size(constraints.maxWidth, constraints.maxHeight);
          final isPortrait = area.height > area.width;
          _ensureLayoutLoaded(isPortrait);

          final s = _layout.scale;
          final op = widget.isEditing ? 0.92 : _layout.opacity;

          final dpadSize = (isPortrait ? 124.0 : 118.0) * s;
          final stickSize = (isPortrait ? 114.0 : 112.0) * s;
          final abxySize = (isPortrait ? 136.0 : 132.0) * s;
          final shoulderW = (isPortrait ? 78.0 : 76.0) * s;
          final shoulderH = (isPortrait ? 38.0 : 36.0) * s;
          final sysSize = (isPortrait ? 40.0 : 38.0) * s;

          Widget place({
            required String keyName,
            required double width,
            required double height,
            required Widget child,
          }) {
            final frac = _layout.positions[keyName] ?? const Offset(0.5, 0.5);
            final left = (frac.dx * area.width - width / 2)
                .clamp(0.0, math.max(0.0, area.width - width))
                .toDouble();
            final top = (frac.dy * area.height - height / 2)
                .clamp(0.0, math.max(0.0, area.height - height))
                .toDouble();

            Widget content = Opacity(opacity: op, child: child);
            if (widget.isEditing) {
              content = GestureDetector(
                onPanUpdate: (d) => _updatePos(keyName, d.delta, area),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: Radii.mdAll,
                    border: Border.all(
                      color: AppColors.accent.withValues(alpha: 0.9),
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
              width: width,
              height: height,
              child: content,
            );
          }

          return Stack(
            children: [
              // Contoured L / R shoulders
              place(
                keyName: 'l',
                width: shoulderW,
                height: shoulderH,
                child: _ShoulderButton(
                  label: 'L',
                  isLeft: true,
                  bit: JoypadBits.l,
                  onButton: widget.onButton,
                ),
              ),
              place(
                keyName: 'r',
                width: shoulderW,
                height: shoulderH,
                child: _ShoulderButton(
                  label: 'R',
                  isLeft: false,
                  bit: JoypadBits.r,
                  onButton: widget.onButton,
                ),
              ),
              if (_is3D) ...[
                place(
                  keyName: 'l2',
                  width: shoulderW * 0.85,
                  height: shoulderH * 0.88,
                  child: _ShoulderButton(
                    label: 'L2',
                    isLeft: true,
                    bit: JoypadBits.l2,
                    onButton: widget.onButton,
                  ),
                ),
                place(
                  keyName: 'r2',
                  width: shoulderW * 0.85,
                  height: shoulderH * 0.88,
                  child: _ShoulderButton(
                    label: 'R2',
                    isLeft: false,
                    bit: JoypadBits.r2,
                    onButton: widget.onButton,
                  ),
                ),
              ],
              // Unified cross D-Pad (8-way + diagonal slide)
              place(
                keyName: 'dpad',
                width: dpadSize,
                height: dpadSize,
                child: _CrossDpad(
                  size: dpadSize,
                  onButton: widget.onButton,
                ),
              ),
              // Recessed Circle Pad analog stick
              place(
                keyName: 'stick',
                width: stickSize,
                height: stickSize,
                child: _CirclePadStick(
                  size: stickSize,
                  onButton: widget.onButton,
                ),
              ),
              // Matte circular X/Y/A/B diamond
              place(
                keyName: 'abxy',
                width: abxySize,
                height: abxySize,
                child: _AbxyDiamond(
                  size: abxySize,
                  baseColor: _btnBase,
                  pressedColor: _btnPressed,
                  glyphColor: _glyphDark,
                  onButton: widget.onButton,
                ),
              ),
              // Compact circular SELECT / START
              place(
                keyName: 'center',
                width: sysSize * 2 + 16 * s,
                height: sysSize,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _SystemCircleButton(
                      label: 'SELECT',
                      size: sysSize,
                      bit: JoypadBits.select,
                      baseColor: _btnBase,
                      pressedColor: _btnPressed,
                      glyphColor: _glyphDark,
                      onButton: widget.onButton,
                    ),
                    _SystemCircleButton(
                      label: 'START',
                      size: sysSize,
                      bit: JoypadBits.start,
                      baseColor: _btnBase,
                      pressedColor: _btnPressed,
                      glyphColor: _glyphDark,
                      onButton: widget.onButton,
                    ),
                  ],
                ),
              ),
              // Interactive layout editor bar
              if (widget.isEditing)
                Positioned(
                  top: 8,
                  left: 12,
                  right: 12,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: AppTheme.cardDecoration(radius: Radii.md),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.tune_rounded,
                                  size: 16,
                                  color: AppColors.accent,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Editar Controles (${isPortrait ? "Retrato" : "Paisagem"})',
                                    style: AppTypography.title
                                        .copyWith(fontSize: 13),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => _resetLayout(isPortrait),
                                  child: const Text('Resetar'),
                                ),
                                const SizedBox(width: 4),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppColors.accent,
                                    foregroundColor: AppColors.onAccent,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                  ),
                                  onPressed: () => _saveAndExit(isPortrait),
                                  child: const Text('Salvar'),
                                ),
                              ],
                            ),
                            Row(
                              children: [
                                Text('Tamanho',
                                    style: AppTypography.caption
                                        .copyWith(fontSize: 11)),
                                Expanded(
                                  child: Slider(
                                    value: _layout.scale,
                                    min: 0.70,
                                    max: 1.35,
                                    activeColor: AppColors.accent,
                                    onChanged: (v) => setState(
                                      () => _layout = _layout.copyWith(scale: v),
                                    ),
                                  ),
                                ),
                                Text('Opacidade',
                                    style: AppTypography.caption
                                        .copyWith(fontSize: 11)),
                                Expanded(
                                  child: Slider(
                                    value: _layout.opacity,
                                    min: 0.30,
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
            ],
          );
        },
      ),
    );
  }
}

/// Unified Nintendo/Citra-style rounded cross D-Pad with 4 engraved notch marks
/// and smooth 8-direction (including diagonal) thumb sliding.
class _CrossDpad extends StatefulWidget {
  final double size;
  final void Function(int bit, bool pressed) onButton;

  const _CrossDpad({required this.size, required this.onButton});

  @override
  State<_CrossDpad> createState() => _CrossDpadState();
}

class _CrossDpadState extends State<_CrossDpad> {
  bool _up = false;
  bool _down = false;
  bool _left = false;
  bool _right = false;

  void _applyVector(Offset localPos) {
    final c = widget.size / 2;
    final dx = localPos.dx - c;
    final dy = localPos.dy - c;
    final dist = math.sqrt(dx * dx + dy * dy);
    final deadzone = widget.size * 0.11;

    bool up = false;
    bool down = false;
    bool left = false;
    bool right = false;

    if (dist > deadzone) {
      final angle = math.atan2(dy, dx); // -pi..pi
      // 8-way sector mapping (allows crisp cardinal + diagonal inputs)
      const pi = math.pi;
      right = angle > -pi * 3 / 8 && angle < pi * 3 / 8;
      left = angle > pi * 5 / 8 || angle < -pi * 5 / 8;
      down = angle > pi / 8 && angle < pi * 7 / 8;
      up = angle < -pi / 8 && angle > -pi * 7 / 8;
    }

    if (up != _up || down != _down || left != _left || right != _right) {
      if ((up && !_up) ||
          (down && !_down) ||
          (left && !_left) ||
          (right && !_right)) {
        HapticFeedback.lightImpact();
      }
      widget.onButton(JoypadBits.up, up);
      widget.onButton(JoypadBits.down, down);
      widget.onButton(JoypadBits.left, left);
      widget.onButton(JoypadBits.right, right);
      setState(() {
        _up = up;
        _down = down;
        _left = left;
        _right = right;
      });
    }
  }

  void _releaseAll() {
    if (_up || _down || _left || _right) {
      widget.onButton(JoypadBits.up, false);
      widget.onButton(JoypadBits.down, false);
      widget.onButton(JoypadBits.left, false);
      widget.onButton(JoypadBits.right, false);
      setState(() {
        _up = false;
        _down = false;
        _left = false;
        _right = false;
      });
    }
  }

  @override
  void dispose() {
    if (_up) widget.onButton(JoypadBits.up, false);
    if (_down) widget.onButton(JoypadBits.down, false);
    if (_left) widget.onButton(JoypadBits.left, false);
    if (_right) widget.onButton(JoypadBits.right, false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => _applyVector(e.localPosition),
      onPointerMove: (e) => _applyVector(e.localPosition),
      onPointerUp: (_) => _releaseAll(),
      onPointerCancel: (_) => _releaseAll(),
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: _CrossDpadPainter(
          up: _up,
          down: _down,
          left: _left,
          right: _right,
        ),
      ),
    );
  }
}

class _CrossDpadPainter extends CustomPainter {
  final bool up;
  final bool down;
  final bool left;
  final bool right;

  const _CrossDpadPainter({
    required this.up,
    required this.down,
    required this.left,
    required this.right,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final arm = w * 0.34;
    final offset = (w - arm) / 2;
    final r = Radius.circular(w * 0.065);

    final anyPressed = up || down || left || right;
    final basePaint = Paint()
      ..color = anyPressed ? const Color(0xFF9699A1) : const Color(0xFF84878E)
      ..style = PaintingStyle.fill;

    // Unified rounded cross via Path union
    final vert = Path()
      ..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(offset, 0, arm, h), r));
    final horiz = Path()
      ..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, offset, w, arm), r));
    final crossPath = Path.combine(PathOperation.union, vert, horiz);
    canvas.drawPath(crossPath, basePaint);

    // Subtle highlight on pressed direction arm
    final hiPaint = Paint()..color = const Color(0x40FFFFFF);
    if (up) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(offset, 0, arm, offset), r),
        hiPaint,
      );
    }
    if (down) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(offset, h - offset, arm, offset), r),
        hiPaint,
      );
    }
    if (left) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(0, offset, offset, arm), r),
        hiPaint,
      );
    }
    if (right) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(w - offset, offset, offset, arm), r),
        hiPaint,
      );
    }

    // 4 clean engraved dark directional notch bars (zero emojis)
    final notchPaint = Paint()
      ..color = const Color(0xFF141519)
      ..strokeWidth = (w * 0.036).clamp(2.4, 4.8)
      ..strokeCap = StrokeCap.round;

    final cx = w / 2;
    final cy = h / 2;
    final notchLen = w * 0.11;
    final notchInset = w * 0.095;

    // Top vertical notch
    canvas.drawLine(
      Offset(cx, notchInset),
      Offset(cx, notchInset + notchLen),
      notchPaint,
    );
    // Bottom vertical notch
    canvas.drawLine(
      Offset(cx, h - notchInset - notchLen),
      Offset(cx, h - notchInset),
      notchPaint,
    );
    // Left horizontal notch
    canvas.drawLine(
      Offset(notchInset, cy),
      Offset(notchInset + notchLen, cy),
      notchPaint,
    );
    // Right horizontal notch
    canvas.drawLine(
      Offset(w - notchInset - notchLen, cy),
      Offset(w - notchInset, cy),
      notchPaint,
    );
  }

  @override
  bool shouldRepaint(_CrossDpadPainter old) =>
      old.up != up || old.down != down || old.left != left || old.right != right;
}

/// Contoured curved shoulder button (L / R / L2 / R2) matching handheld triggers.
class _ShoulderButton extends StatefulWidget {
  final String label;
  final bool isLeft;
  final int bit;
  final void Function(int bit, bool pressed) onButton;

  const _ShoulderButton({
    required this.label,
    required this.isLeft,
    required this.bit,
    required this.onButton,
  });

  @override
  State<_ShoulderButton> createState() => _ShoulderButtonState();
}

class _ShoulderButtonState extends State<_ShoulderButton> {
  bool _pressed = false;

  void _set(bool v) {
    if (_pressed == v) return;
    if (v) HapticFeedback.lightImpact();
    setState(() => _pressed = v);
    widget.onButton(widget.bit, v);
  }

  @override
  void dispose() {
    if (_pressed) widget.onButton(widget.bit, false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: CustomPaint(
        painter: _ShoulderPainter(isLeft: widget.isLeft, pressed: _pressed),
        child: Center(
          child: Text(
            widget.label,
            style: const TextStyle(
              color: Color(0xFF141519),
              fontSize: 17,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
            ),
          ),
        ),
      ),
    );
  }
}

class _ShoulderPainter extends CustomPainter {
  final bool isLeft;
  final bool pressed;

  const _ShoulderPainter({required this.isLeft, required this.pressed});

  @override
  void paint(Canvas canvas, Size size) {
    final outer = Radius.circular(size.height * 0.72);
    final inner = Radius.circular(size.height * 0.22);
    final rrect = isLeft
        ? RRect.fromRectAndCorners(
            Offset.zero & size,
            topLeft: outer,
            topRight: inner,
            bottomLeft: inner,
            bottomRight: inner,
          )
        : RRect.fromRectAndCorners(
            Offset.zero & size,
            topLeft: inner,
            topRight: outer,
            bottomLeft: inner,
            bottomRight: inner,
          );

    final paint = Paint()
      ..color = pressed ? const Color(0xFFB4B8C0) : const Color(0xFF84878E)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(_ShoulderPainter old) =>
      old.isLeft != isLeft || old.pressed != pressed;
}

/// Recessed multi-ring Circle Pad analog stick (3DS / handheld style).
class _CirclePadStick extends StatefulWidget {
  final double size;
  final void Function(int bit, bool pressed) onButton;

  const _CirclePadStick({
    required this.size,
    required this.onButton,
  });

  @override
  State<_CirclePadStick> createState() => _CirclePadStickState();
}

class _CirclePadStickState extends State<_CirclePadStick> {
  Offset _knob = Offset.zero;
  bool _up = false;
  bool _down = false;
  bool _left = false;
  bool _right = false;

  void _update(Offset localPos) {
    final center = Offset(widget.size / 2, widget.size / 2);
    final maxR = widget.size * 0.28;
    var delta = localPos - center;
    final dist = delta.distance;
    if (dist > maxR && dist > 0) {
      delta = Offset(delta.dx / dist * maxR, delta.dy / dist * maxR);
    }
    setState(() => _knob = delta);

    final nx = delta.dx / maxR;
    final ny = delta.dy / maxR;
    const dead = 0.28;
    final nextLeft = nx < -dead;
    final nextRight = nx > dead;
    final nextUp = ny < -dead;
    final nextDown = ny > dead;

    if (nextLeft != _left) {
      if (nextLeft) HapticFeedback.lightImpact();
      _left = nextLeft;
      widget.onButton(JoypadBits.left, _left);
    }
    if (nextRight != _right) {
      if (nextRight) HapticFeedback.lightImpact();
      _right = nextRight;
      widget.onButton(JoypadBits.right, _right);
    }
    if (nextUp != _up) {
      if (nextUp) HapticFeedback.lightImpact();
      _up = nextUp;
      widget.onButton(JoypadBits.up, _up);
    }
    if (nextDown != _down) {
      if (nextDown) HapticFeedback.lightImpact();
      _down = nextDown;
      widget.onButton(JoypadBits.down, _down);
    }
  }

  void _release() {
    setState(() => _knob = Offset.zero);
    if (_left) {
      _left = false;
      widget.onButton(JoypadBits.left, false);
    }
    if (_right) {
      _right = false;
      widget.onButton(JoypadBits.right, false);
    }
    if (_up) {
      _up = false;
      widget.onButton(JoypadBits.up, false);
    }
    if (_down) {
      _down = false;
      widget.onButton(JoypadBits.down, false);
    }
  }

  @override
  void dispose() {
    if (_left) widget.onButton(JoypadBits.left, false);
    if (_right) widget.onButton(JoypadBits.right, false);
    if (_up) widget.onButton(JoypadBits.up, false);
    if (_down) widget.onButton(JoypadBits.down, false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final capSize = widget.size * 0.56;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        HapticFeedback.lightImpact();
        _update(e.localPosition);
      },
      onPointerMove: (e) => _update(e.localPosition),
      onPointerUp: (_) => _release(),
      onPointerCancel: (_) => _release(),
      child: SizedBox.square(
        dimension: widget.size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Recessed concave outer housing
            Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const RadialGradient(
                  colors: [
                    Color(0xFF0E0F12),
                    Color(0xFF1F2026),
                    Color(0xFF474952),
                    Color(0xFF23252C),
                  ],
                  stops: [0.42, 0.72, 0.90, 1.0],
                ),
                border: Border.all(
                  color: const Color(0xFF565963),
                  width: 1.5,
                ),
              ),
            ),
            // Movable smooth thumb cap
            Transform.translate(
              offset: _knob,
              child: Container(
                width: capSize,
                height: capSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF9A9DA5),
                      Color(0xFF6B6E76),
                    ],
                  ),
                  border: Border.all(
                    color: const Color(0xFF4A4D55),
                    width: 2.0,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x88000000),
                      blurRadius: 6,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Clean matte-gray circular X/Y/A/B diamond cluster.
class _AbxyDiamond extends StatelessWidget {
  final double size;
  final Color baseColor;
  final Color pressedColor;
  final Color glyphColor;
  final void Function(int bit, bool pressed) onButton;

  const _AbxyDiamond({
    required this.size,
    required this.baseColor,
    required this.pressedColor,
    required this.glyphColor,
    required this.onButton,
  });

  @override
  Widget build(BuildContext context) {
    final btn = size * 0.36;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: _FaceCircleButton(
              label: 'X',
              size: btn,
              bit: JoypadBits.x,
              baseColor: baseColor,
              pressedColor: pressedColor,
              glyphColor: glyphColor,
              onButton: onButton,
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: _FaceCircleButton(
              label: 'B',
              size: btn,
              bit: JoypadBits.b,
              baseColor: baseColor,
              pressedColor: pressedColor,
              glyphColor: glyphColor,
              onButton: onButton,
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: _FaceCircleButton(
              label: 'Y',
              size: btn,
              bit: JoypadBits.y,
              baseColor: baseColor,
              pressedColor: pressedColor,
              glyphColor: glyphColor,
              onButton: onButton,
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: _FaceCircleButton(
              label: 'A',
              size: btn,
              bit: JoypadBits.a,
              baseColor: baseColor,
              pressedColor: pressedColor,
              glyphColor: glyphColor,
              onButton: onButton,
            ),
          ),
        ],
      ),
    );
  }
}

class _FaceCircleButton extends StatefulWidget {
  final String label;
  final double size;
  final int bit;
  final Color baseColor;
  final Color pressedColor;
  final Color glyphColor;
  final void Function(int bit, bool pressed) onButton;

  const _FaceCircleButton({
    required this.label,
    required this.size,
    required this.bit,
    required this.baseColor,
    required this.pressedColor,
    required this.glyphColor,
    required this.onButton,
  });

  @override
  State<_FaceCircleButton> createState() => _FaceCircleButtonState();
}

class _FaceCircleButtonState extends State<_FaceCircleButton> {
  bool _pressed = false;

  void _set(bool v) {
    if (_pressed == v) return;
    if (v) HapticFeedback.lightImpact();
    setState(() => _pressed = v);
    widget.onButton(widget.bit, v);
  }

  @override
  void dispose() {
    if (_pressed) widget.onButton(widget.bit, false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 55),
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _pressed ? widget.pressedColor : widget.baseColor,
        ),
        alignment: Alignment.center,
        child: Text(
          widget.label,
          style: TextStyle(
            color: widget.glyphColor,
            fontSize: (widget.size * 0.44).clamp(15.0, 24.0),
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _SystemCircleButton extends StatefulWidget {
  final String label;
  final double size;
  final int bit;
  final Color baseColor;
  final Color pressedColor;
  final Color glyphColor;
  final void Function(int bit, bool pressed) onButton;

  const _SystemCircleButton({
    required this.label,
    required this.size,
    required this.bit,
    required this.baseColor,
    required this.pressedColor,
    required this.glyphColor,
    required this.onButton,
  });

  @override
  State<_SystemCircleButton> createState() => _SystemCircleButtonState();
}

class _SystemCircleButtonState extends State<_SystemCircleButton> {
  bool _pressed = false;

  void _set(bool v) {
    if (_pressed == v) return;
    if (v) HapticFeedback.lightImpact();
    setState(() => _pressed = v);
    widget.onButton(widget.bit, v);
  }

  @override
  void dispose() {
    if (_pressed) widget.onButton(widget.bit, false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 55),
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _pressed ? widget.pressedColor : widget.baseColor,
        ),
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              widget.label,
              style: TextStyle(
                color: widget.glyphColor,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
