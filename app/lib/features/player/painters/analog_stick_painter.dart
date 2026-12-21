part of '../touch_painters.dart';

/// Recessed multi-ring Circle Pad analog stick (handheld / console style).
class CirclePadStick extends StatefulWidget {
  final double size;
  final void Function(int bit, bool pressed) onButton;
  final bool hapticsEnabled;

  const CirclePadStick({
    super.key,
    required this.size,
    required this.onButton,
    this.hapticsEnabled = true,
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
      if (nextLeft && widget.hapticsEnabled) HapticFeedback.lightImpact();
      _left = nextLeft;
      widget.onButton(JoypadBits.left, _left);
    }
    if (nextRight != _right) {
      if (nextRight && widget.hapticsEnabled) HapticFeedback.lightImpact();
      _right = nextRight;
      widget.onButton(JoypadBits.right, _right);
    }
    if (nextUp != _up) {
      if (nextUp && widget.hapticsEnabled) HapticFeedback.lightImpact();
      _up = nextUp;
      widget.onButton(JoypadBits.up, _up);
    }
    if (nextDown != _down) {
      if (nextDown && widget.hapticsEnabled) HapticFeedback.lightImpact();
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
        if (widget.hapticsEnabled) HapticFeedback.lightImpact();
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
