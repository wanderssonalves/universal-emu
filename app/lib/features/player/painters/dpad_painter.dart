part of '../touch_painters.dart';

/// Unified Nintendo/Citra-style rounded cross D-Pad with 4 engraved notch marks
/// and smooth 8-direction (including diagonal) thumb sliding.
class CrossDpad extends StatefulWidget {
  final double size;
  final void Function(int bit, bool pressed) onButton;
  final bool hapticsEnabled;

  const CrossDpad({
    super.key,
    required this.size,
    required this.onButton,
    this.hapticsEnabled = true,
  });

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
      if (widget.hapticsEnabled &&
          ((up && !_up) ||
              (down && !_down) ||
              (left && !_left) ||
              (right && !_right))) {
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
