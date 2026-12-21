part of '../touch_painters.dart';

/// Sony PlayStation vector diamond: △ (Triangle), ○ (Circle), ✕ (Cross), □ (Square)
/// painted purely with CustomPainter (zero emojis).
enum PsSymbol { triangle, circle, cross, square }

class PlayStationDiamond extends StatelessWidget {
  final double size;
  final Color baseColor;
  final Color pressedColor;
  final void Function(int bit, bool pressed) onButton;
  final bool hapticsEnabled;

  const PlayStationDiamond({
    super.key,
    required this.size,
    required this.baseColor,
    required this.pressedColor,
    required this.onButton,
    this.hapticsEnabled = true,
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
              hapticsEnabled: hapticsEnabled,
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
              hapticsEnabled: hapticsEnabled,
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
              hapticsEnabled: hapticsEnabled,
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
              hapticsEnabled: hapticsEnabled,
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
  final bool hapticsEnabled;

  const _PsSymbolButton({
    required this.symbol,
    required this.symbolColor,
    required this.size,
    required this.bit,
    required this.baseColor,
    required this.pressedColor,
    required this.onButton,
    required this.hapticsEnabled,
  });

  @override
  State<_PsSymbolButton> createState() => _PsSymbolButtonState();
}

class _PsSymbolButtonState extends State<_PsSymbolButton> {
  bool _pressed = false;

  void _set(bool v) {
    if (_pressed == v) return;
    if (v && widget.hapticsEnabled) HapticFeedback.lightImpact();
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
  final bool hapticsEnabled;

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
    this.hapticsEnabled = true,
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
              hapticsEnabled: hapticsEnabled,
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
              hapticsEnabled: hapticsEnabled,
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
              hapticsEnabled: hapticsEnabled,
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
              hapticsEnabled: hapticsEnabled,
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
  final bool hapticsEnabled;

  const FaceCircleButton({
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
  State<FaceCircleButton> createState() => _FaceCircleButtonState();
}

class _FaceCircleButtonState extends State<FaceCircleButton> {
  bool _pressed = false;

  void _set(bool v) {
    if (_pressed == v) return;
    if (v && widget.hapticsEnabled) HapticFeedback.lightImpact();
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
