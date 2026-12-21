import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'player_screen.dart';

/// Sony PlayStation vector diamond: △ (Triangle), ○ (Circle), ✕ (Cross), □ (Square)
/// painted purely with CustomPainter (zero emojis).
enum PsSymbol { triangle, circle, cross, square }

class PlayStationDiamond extends StatelessWidget {
  final double size;
  final Color baseColor;
  final Color pressedColor;
  final void Function(int bit, bool pressed) onButton;

  const PlayStationDiamond({
    super.key,
    required this.size,
    required this.baseColor,
    required this.pressedColor,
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
            child: _PsSymbolButton(
              symbol: PsSymbol.triangle,
              symbolColor: const Color(0xFF1F6E58),
              size: btn,
              bit: JoypadBits.x,
              baseColor: baseColor,
              pressedColor: pressedColor,
              onButton: onButton,
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: _PsSymbolButton(
              symbol: PsSymbol.circle,
              symbolColor: const Color(0xFF8C2A2A),
              size: btn,
              bit: JoypadBits.a,
              baseColor: baseColor,
              pressedColor: pressedColor,
              onButton: onButton,
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: _PsSymbolButton(
              symbol: PsSymbol.cross,
              symbolColor: const Color(0xFF234D8C),
              size: btn,
              bit: JoypadBits.b,
              baseColor: baseColor,
              pressedColor: pressedColor,
              onButton: onButton,
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: _PsSymbolButton(
              symbol: PsSymbol.square,
              symbolColor: const Color(0xFF7A326D),
              size: btn,
              bit: JoypadBits.y,
              baseColor: baseColor,
              pressedColor: pressedColor,
              onButton: onButton,
            ),
          ),
        ],
      ),
    );
  }
}

class _PsSymbolButton extends StatefulWidget {
  final PsSymbol symbol;
  final Color symbolColor;
  final double size;
  final int bit;
  final Color baseColor;
  final Color pressedColor;
  final void Function(int bit, bool pressed) onButton;

  const _PsSymbolButton({
    required this.symbol,
    required this.symbolColor,
    required this.size,
    required this.bit,
    required this.baseColor,
    required this.pressedColor,
    required this.onButton,
  });

  @override
  State<_PsSymbolButton> createState() => _PsSymbolButtonState();
}

class _PsSymbolButtonState extends State<_PsSymbolButton> {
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
        child: CustomPaint(
          painter: _PsSymbolPainter(
            symbol: widget.symbol,
            color: widget.symbolColor,
          ),
        ),
      ),
    );
  }
}

class _PsSymbolPainter extends CustomPainter {
  final PsSymbol symbol;
  final Color color;

  const _PsSymbolPainter({required this.symbol, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width * 0.24;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = (size.width * 0.075).clamp(2.4, 3.8)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    switch (symbol) {
      case PsSymbol.triangle:
        final path = Path()
          ..moveTo(c.dx, c.dy - r)
          ..lineTo(c.dx + r * 0.95, c.dy + r * 0.8)
          ..lineTo(c.dx - r * 0.95, c.dy + r * 0.8)
          ..close();
        canvas.drawPath(path, paint);
      case PsSymbol.circle:
        canvas.drawCircle(c, r * 0.92, paint);
      case PsSymbol.cross:
        final d = r * 0.82;
        canvas.drawLine(
            Offset(c.dx - d, c.dy - d), Offset(c.dx + d, c.dy + d), paint);
        canvas.drawLine(
            Offset(c.dx + d, c.dy - d), Offset(c.dx - d, c.dy + d), paint);
      case PsSymbol.square:
        final d = r * 0.82;
        canvas.drawRect(
            Rect.fromLTRB(c.dx - d, c.dy - d, c.dx + d, c.dy + d), paint);
    }
  }

  @override
  bool shouldRepaint(_PsSymbolPainter old) =>
      old.symbol != symbol || old.color != color;
}

/// Classic 2-button ergonomic diagonal cluster for GBA, GB/GBC, NES, Atari.
class TwoButtonCluster extends StatelessWidget {
  final double size;
  final Color baseColor;
  final Color pressedColor;
  final Color glyphColor;
  final void Function(int bit, bool pressed) onButton;

  const TwoButtonCluster({
    super.key,
    required this.size,
    required this.baseColor,
    required this.pressedColor,
    required this.glyphColor,
    required this.onButton,
  });

  @override
  Widget build(BuildContext context) {
    final btn = size * 0.43;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        children: [
          Align(
            alignment: const Alignment(-0.85, 0.45),
            child: FaceCircleButton(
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
            alignment: const Alignment(0.85, -0.35),
            child: FaceCircleButton(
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

/// Authentic Sega 6-button layout (X/Y/Z top row + A/B/C bottom row).
class SegaSixButtonCluster extends StatelessWidget {
  final double size;
  final Color baseColor;
  final Color pressedColor;
  final Color glyphColor;
  final void Function(int bit, bool pressed) onButton;

  const SegaSixButtonCluster({
    super.key,
    required this.size,
    required this.baseColor,
    required this.pressedColor,
    required this.glyphColor,
    required this.onButton,
  });

  @override
  Widget build(BuildContext context) {
    final smallBtn = size * 0.27;
    final mainBtn = size * 0.30;
    return SizedBox.square(
      dimension: size,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              FaceCircleButton(
                label: 'X',
                size: smallBtn,
                bit: JoypadBits.l,
                baseColor: baseColor,
                pressedColor: pressedColor,
                glyphColor: glyphColor,
                onButton: onButton,
              ),
              FaceCircleButton(
                label: 'Y',
                size: smallBtn,
                bit: JoypadBits.x,
                baseColor: baseColor,
                pressedColor: pressedColor,
                glyphColor: glyphColor,
                onButton: onButton,
              ),
              FaceCircleButton(
                label: 'Z',
                size: smallBtn,
                bit: JoypadBits.r,
                baseColor: baseColor,
                pressedColor: pressedColor,
                glyphColor: glyphColor,
                onButton: onButton,
              ),
            ],
          ),
          SizedBox(height: size * 0.08),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              FaceCircleButton(
                label: 'A',
                size: mainBtn,
                bit: JoypadBits.y,
                baseColor: baseColor,
                pressedColor: pressedColor,
                glyphColor: glyphColor,
                onButton: onButton,
              ),
              FaceCircleButton(
                label: 'B',
                size: mainBtn,
                bit: JoypadBits.b,
                baseColor: baseColor,
                pressedColor: pressedColor,
                glyphColor: glyphColor,
                onButton: onButton,
              ),
              FaceCircleButton(
                label: 'C',
                size: mainBtn,
                bit: JoypadBits.a,
                baseColor: baseColor,
                pressedColor: pressedColor,
                glyphColor: glyphColor,
                onButton: onButton,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Authentic N64 face cluster: big A & B + C-buttons cluster.
class N64ButtonCluster extends StatelessWidget {
  final double size;
  final Color baseColor;
  final Color pressedColor;
  final Color glyphColor;
  final void Function(int bit, bool pressed) onButton;

  const N64ButtonCluster({
    super.key,
    required this.size,
    required this.baseColor,
    required this.pressedColor,
    required this.glyphColor,
    required this.onButton,
  });

  @override
  Widget build(BuildContext context) {
    final mainBtn = size * 0.34;
    final cBtn = size * 0.25;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        children: [
          // C-buttons (top-right)
          Align(
            alignment: const Alignment(0.35, -0.95),
            child: FaceCircleButton(
              label: 'C',
              size: cBtn,
              bit: JoypadBits.x,
              baseColor: baseColor,
              pressedColor: pressedColor,
              glyphColor: glyphColor,
              onButton: onButton,
            ),
          ),
          Align(
            alignment: const Alignment(0.95, -0.35),
            child: FaceCircleButton(
              label: 'C',
              size: cBtn,
              bit: JoypadBits.r2,
              baseColor: baseColor,
              pressedColor: pressedColor,
              glyphColor: glyphColor,
              onButton: onButton,
            ),
          ),
          // B (left) & A (bottom)
          Align(
            alignment: const Alignment(-0.75, 0.25),
            child: FaceCircleButton(
              label: 'B',
              size: mainBtn,
              bit: JoypadBits.y,
              baseColor: baseColor,
              pressedColor: pressedColor,
              glyphColor: glyphColor,
              onButton: onButton,
            ),
          ),
          Align(
            alignment: const Alignment(0.15, 0.85),
            child: FaceCircleButton(
              label: 'A',
              size: mainBtn,
              bit: JoypadBits.b,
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

/// Unified Nintendo/Citra-style rounded cross D-Pad with 4 engraved notch marks
/// and smooth 8-direction (including diagonal) thumb sliding.
class CrossDpad extends StatefulWidget {
  final double size;
  final void Function(int bit, bool pressed) onButton;

  const CrossDpad({super.key, required this.size, required this.onButton});

  @override
  State<CrossDpad> createState() => _CrossDpadState();
}

class _CrossDpadState extends State<CrossDpad> {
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
      final angle = math.atan2(dy, dx);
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

    final vert = Path()
      ..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(offset, 0, arm, h), r));
    final horiz = Path()
      ..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, offset, w, arm), r));
    final crossPath = Path.combine(PathOperation.union, vert, horiz);
    canvas.drawPath(crossPath, basePaint);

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

    final notchPaint = Paint()
      ..color = const Color(0xFF141519)
      ..strokeWidth = (w * 0.036).clamp(2.4, 4.8)
      ..strokeCap = StrokeCap.round;

    final cx = w / 2;
    final cy = h / 2;
    final notchLen = w * 0.11;
    final notchInset = w * 0.095;

    canvas.drawLine(
      Offset(cx, notchInset),
      Offset(cx, notchInset + notchLen),
      notchPaint,
    );
    canvas.drawLine(
      Offset(cx, h - notchInset - notchLen),
      Offset(cx, h - notchInset),
      notchPaint,
    );
    canvas.drawLine(
      Offset(notchInset, cy),
      Offset(notchInset + notchLen, cy),
      notchPaint,
    );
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

/// Contoured curved shoulder button (L / R / L1 / R1 / L2 / R2 / ZL / ZR / Z).
class ShoulderButton extends StatefulWidget {
  final String label;
  final bool isLeft;
  final int bit;
  final void Function(int bit, bool pressed) onButton;

  const ShoulderButton({
    super.key,
    required this.label,
    required this.isLeft,
    required this.bit,
    required this.onButton,
  });

  @override
  State<ShoulderButton> createState() => _ShoulderButtonState();
}

class _ShoulderButtonState extends State<ShoulderButton> {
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
              fontSize: 16,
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

/// Recessed multi-ring Circle Pad analog stick (handheld / console style).
class CirclePadStick extends StatefulWidget {
  final double size;
  final void Function(int bit, bool pressed) onButton;

  const CirclePadStick({
    super.key,
    required this.size,
    required this.onButton,
  });

  @override
  State<CirclePadStick> createState() => _CirclePadStickState();
}

class _CirclePadStickState extends State<CirclePadStick> {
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

/// Clean matte-gray circular 4-button diamond cluster (Nintendo X/Y/A/B or Dreamcast Y/X/B/A).
class AbxyDiamond extends StatelessWidget {
  final double size;
  final String topLabel;
  final String leftLabel;
  final String rightLabel;
  final String bottomLabel;
  final int topBit;
  final int leftBit;
  final int rightBit;
  final int bottomBit;
  final Color baseColor;
  final Color pressedColor;
  final Color glyphColor;
  final void Function(int bit, bool pressed) onButton;

  const AbxyDiamond({
    super.key,
    required this.size,
    required this.topLabel,
    required this.leftLabel,
    required this.rightLabel,
    required this.bottomLabel,
    required this.topBit,
    required this.leftBit,
    required this.rightBit,
    required this.bottomBit,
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
            child: FaceCircleButton(
              label: topLabel,
              size: btn,
              bit: topBit,
              baseColor: baseColor,
              pressedColor: pressedColor,
              glyphColor: glyphColor,
              onButton: onButton,
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: FaceCircleButton(
              label: bottomLabel,
              size: btn,
              bit: bottomBit,
              baseColor: baseColor,
              pressedColor: pressedColor,
              glyphColor: glyphColor,
              onButton: onButton,
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: FaceCircleButton(
              label: leftLabel,
              size: btn,
              bit: leftBit,
              baseColor: baseColor,
              pressedColor: pressedColor,
              glyphColor: glyphColor,
              onButton: onButton,
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: FaceCircleButton(
              label: rightLabel,
              size: btn,
              bit: rightBit,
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

class FaceCircleButton extends StatefulWidget {
  final String label;
  final double size;
  final int bit;
  final Color baseColor;
  final Color pressedColor;
  final Color glyphColor;
  final void Function(int bit, bool pressed) onButton;

  const FaceCircleButton({
    super.key,
    required this.label,
    required this.size,
    required this.bit,
    required this.baseColor,
    required this.pressedColor,
    required this.glyphColor,
    required this.onButton,
  });

  @override
  State<FaceCircleButton> createState() => _FaceCircleButtonState();
}

class _FaceCircleButtonState extends State<FaceCircleButton> {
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
            fontSize: (widget.size * 0.44).clamp(14.0, 24.0),
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class SystemCircleButton extends StatefulWidget {
  final String label;
  final double size;
  final int bit;
  final Color baseColor;
  final Color pressedColor;
  final Color glyphColor;
  final void Function(int bit, bool pressed) onButton;

  const SystemCircleButton({
    super.key,
    required this.label,
    required this.size,
    required this.bit,
    required this.baseColor,
    required this.pressedColor,
    required this.glyphColor,
    required this.onButton,
  });

  @override
  State<SystemCircleButton> createState() => _SystemCircleButtonState();
}

class _SystemCircleButtonState extends State<SystemCircleButton> {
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
