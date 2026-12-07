import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/bridge/native_bridge.dart';

/// Bitmasks oficiais do libretro Joypad (`RETRO_DEVICE_ID_JOYPAD_*`).
class JoypadBits {
  static const int b = 1 << 0;
  static const int y = 1 << 1;
  static const int select = 1 << 2;
  static const int start = 1 << 3;
  static const int up = 1 << 4;
  static const int down = 1 << 5;
  static const int left = 1 << 6;
  static const int right = 1 << 7;
  static const int a = 1 << 8;
  static const int x = 1 << 9;
  static const int l = 1 << 10;
  static const int r = 1 << 11;
}

/// Tela de emulação em tela cheia conectada ao `NativeBridge` com teclado,
/// controles touch e overlay rápido (Pause, Fast-Forward, Save/Load State).
class PlayerScreen extends StatefulWidget {
  final String gameTitle;

  const PlayerScreen({super.key, required this.gameTitle});

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  final FocusNode _focusNode = FocusNode();
  ui.Image? _currentFrame;
  bool _paused = false;
  bool _fastForward = false;
  bool _showOverlay = false;
  int _inputBitmask = 0;

  void _setButton(int bit, bool pressed) {
    final next = pressed ? (_inputBitmask | bit) : (_inputBitmask & ~bit);
    if (next != _inputBitmask) {
      _inputBitmask = next;
      NativeBridge.instance.sendInput(0, _inputBitmask);
    }
  }

  void _handleKeyEvent(KeyEvent event) {
    final pressed = event is KeyDownEvent || event is KeyRepeatEvent;
    final released = event is KeyUpEvent;
    if (!pressed && !released) return;

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.keyW) {
      _setButton(JoypadBits.up, pressed);
    } else if (key == LogicalKeyboardKey.arrowDown || key == LogicalKeyboardKey.keyS) {
      _setButton(JoypadBits.down, pressed);
    } else if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.keyA) {
      _setButton(JoypadBits.left, pressed);
    } else if (key == LogicalKeyboardKey.arrowRight || key == LogicalKeyboardKey.keyD) {
      _setButton(JoypadBits.right, pressed);
    } else if (key == LogicalKeyboardKey.keyZ) {
      _setButton(JoypadBits.b, pressed);
    } else if (key == LogicalKeyboardKey.keyX) {
      _setButton(JoypadBits.a, pressed);
    } else if (key == LogicalKeyboardKey.enter) {
      _setButton(JoypadBits.start, pressed);
    } else if (key == LogicalKeyboardKey.shiftRight) {
      _setButton(JoypadBits.select, pressed);
    } else if (key == LogicalKeyboardKey.escape && event is KeyDownEvent) {
      setState(() => _showOverlay = !_showOverlay);
    }
  }

  /// Atualiza a textura de vídeo a partir de um buffer RGBA8888 vindo do Rust.
  void updateFramebuffer(Uint8List rgbaBytes, int width, int height) {
    ui.decodeImageFromPixels(
      rgbaBytes,
      width,
      height,
      ui.PixelFormat.rgba8888,
      (ui.Image img) {
        if (!mounted) {
          img.dispose();
          return;
        }
        final old = _currentFrame;
        setState(() => _currentFrame = img);
        old?.dispose();
      },
    );
  }

  @override
  void dispose() {
    NativeBridge.instance.stop();
    _focusNode.dispose();
    _currentFrame?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.sizeOf(context).width < 800;

    return KeyboardListener(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: GestureDetector(
          onTap: () => setState(() => _showOverlay = !_showOverlay),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Center(
                child: AspectRatio(
                  aspectRatio: 4 / 3,
                  child: _currentFrame != null
                      ? RawImage(
                          image: _currentFrame,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.none,
                        )
                      : Container(
                          color: const Color(0xFF0B0C0E),
                          alignment: Alignment.center,
                          child: Text(
                            NativeBridge.instance.isAvailable
                                ? 'Motor nativo conectado — aguardando vídeo de "${widget.gameTitle}"...'
                                : 'Preview UI: "${widget.gameTitle}"\n(Setas/WASD + Z/X + Enter prontos para o motor nativo)',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white54),
                          ),
                        ),
                ),
              ),
              if (isMobile) _TouchControlsOverlay(onButton: _setButton),
              if (_showOverlay)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    child: Container(
                      color: Colors.black87,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.arrow_back),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                          Expanded(
                            child: Text(
                              widget.gameTitle,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          IconButton(
                            tooltip: _paused ? 'Retomar' : 'Pausar',
                            icon: Icon(_paused ? Icons.play_arrow : Icons.pause),
                            onPressed: () {
                              setState(() => _paused = !_paused);
                              if (_paused) {
                                NativeBridge.instance.pause();
                              } else {
                                NativeBridge.instance.resume();
                              }
                            },
                          ),
                          IconButton(
                            tooltip: 'Fast-Forward (2x)',
                            icon: Icon(
                              Icons.fast_forward,
                              color: _fastForward ? Colors.amber : null,
                            ),
                            onPressed: () {
                              setState(() => _fastForward = !_fastForward);
                              NativeBridge.instance
                                  .setFastForward(_fastForward ? 2.0 : 1.0);
                            },
                          ),
                          IconButton(
                            tooltip: 'Reset',
                            icon: const Icon(Icons.refresh),
                            onPressed: () => NativeBridge.instance.reset(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TouchControlsOverlay extends StatelessWidget {
  final void Function(int bit, bool pressed) onButton;

  const _TouchControlsOverlay({required this.onButton});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            _touchButton('D-PAD', 84, JoypadBits.right),
            Row(
              children: [
                _touchButton('B', 56, JoypadBits.b),
                const SizedBox(width: 16),
                _touchButton('A', 56, JoypadBits.a),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _touchButton(String label, double size, int bit) {
    return GestureDetector(
      onTapDown: (_) => onButton(bit, true),
      onTapUp: (_) => onButton(bit, false),
      onTapCancel: () => onButton(bit, false),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white24),
        ),
        alignment: Alignment.center,
        child: Text(label, style: const TextStyle(fontSize: 12, color: Colors.white70)),
      ),
    );
  }
}
