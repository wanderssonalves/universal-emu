part of '../touch_painters.dart';

/// Classic 2-button ergonomic diagonal cluster for GBA, GB/GBC, NES, Atari.
class TwoButtonCluster extends StatelessWidget {
  final double size;
  final Color baseColor;
  final Color pressedColor;
  final Color glyphColor;
  final void Function(int bit, bool pressed) onButton;
  final bool hapticsEnabled;

  const TwoButtonCluster({
    super.key,
    required this.size,
    required this.baseColor,
    required this.pressedColor,
    required this.glyphColor,
    required this.onButton,
    this.hapticsEnabled = true,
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
              hapticsEnabled: hapticsEnabled,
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
              hapticsEnabled: hapticsEnabled,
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
  final bool hapticsEnabled;

  const SegaSixButtonCluster({
    super.key,
    required this.size,
    required this.baseColor,
    required this.pressedColor,
    required this.glyphColor,
    required this.onButton,
    this.hapticsEnabled = true,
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
                hapticsEnabled: hapticsEnabled,
              ),
              FaceCircleButton(
                label: 'Y',
                size: smallBtn,
                bit: JoypadBits.x,
                baseColor: baseColor,
                pressedColor: pressedColor,
                glyphColor: glyphColor,
                onButton: onButton,
                hapticsEnabled: hapticsEnabled,
              ),
              FaceCircleButton(
                label: 'Z',
                size: smallBtn,
                bit: JoypadBits.r,
                baseColor: baseColor,
                pressedColor: pressedColor,
                glyphColor: glyphColor,
                onButton: onButton,
                hapticsEnabled: hapticsEnabled,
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
                hapticsEnabled: hapticsEnabled,
              ),
              FaceCircleButton(
                label: 'B',
                size: mainBtn,
                bit: JoypadBits.b,
                baseColor: baseColor,
                pressedColor: pressedColor,
                glyphColor: glyphColor,
                onButton: onButton,
                hapticsEnabled: hapticsEnabled,
              ),
              FaceCircleButton(
                label: 'C',
                size: mainBtn,
                bit: JoypadBits.a,
                baseColor: baseColor,
                pressedColor: pressedColor,
                glyphColor: glyphColor,
                onButton: onButton,
                hapticsEnabled: hapticsEnabled,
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
  final bool hapticsEnabled;

  const N64ButtonCluster({
    super.key,
    required this.size,
    required this.baseColor,
    required this.pressedColor,
    required this.glyphColor,
    required this.onButton,
    this.hapticsEnabled = true,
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
              hapticsEnabled: hapticsEnabled,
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
              hapticsEnabled: hapticsEnabled,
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
              hapticsEnabled: hapticsEnabled,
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
              hapticsEnabled: hapticsEnabled,
            ),
          ),
        ],
      ),
    );
  }
}
