part of '../touch_painters.dart';

/// Contoured curved shoulder button (L / R / L1 / R1 / L2 / R2 / ZL / ZR / Z).
class ShoulderButton extends StatefulWidget {
  final String label;
  final bool isLeft;
  final int bit;
  final void Function(int bit, bool pressed) onButton;
  final bool hapticsEnabled;

  const ShoulderButton({
    super.key,
    required this.label,
    required this.isLeft,
    required this.bit,
    required this.onButton,
    this.hapticsEnabled = true,
  });

  @override
  State<ShoulderButton> createState() => _ShoulderButtonState();
}

class _ShoulderButtonState extends State<ShoulderButton> {
  bool _pressed = false;

  void _set(bool v) {
    if (_pressed == v) return;
    if (v && widget.hapticsEnabled) HapticFeedback.selectionClick();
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

class SystemCircleButton extends StatefulWidget {
  final String label;
  final double size;
  final int bit;
  final Color baseColor;
  final Color pressedColor;
  final Color glyphColor;
  final void Function(int bit, bool pressed) onButton;
  final bool hapticsEnabled;

  const SystemCircleButton({
    super.key,
    required this.label,
    required this.size,
    required this.bit,
    required this.baseColor,
    required this.pressedColor,
    required this.glyphColor,
    required this.onButton,
    this.hapticsEnabled = true,
  });

  @override
  State<SystemCircleButton> createState() => _SystemCircleButtonState();
}

class _SystemCircleButtonState extends State<SystemCircleButton> {
  bool _pressed = false;

  void _set(bool v) {
    if (_pressed == v) return;
    if (v && widget.hapticsEnabled) HapticFeedback.selectionClick();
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
