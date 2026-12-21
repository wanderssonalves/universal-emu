import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/console_branding.dart';
import '../../core/theme/tokens.dart';
import 'console_touch_layouts.dart';
import 'player_screen.dart';
import 'touch_painters.dart';

export 'console_touch_layouts.dart' show TouchControlLayout;

/// Custom-drawn vector virtual gamepad overlay (zero emojis) that automatically
/// adapts its layout and button symbols to the active console (Sony PlayStation,
/// Nintendo SNES/NDS/3DS/Switch, GBA, GB/NES, Sega 6-button, N64, Dreamcast).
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

  static bool is3DConsole(String coreId, String system) =>
      ConsoleGamepadProfile.resolve(coreId, system).hasAnalog;

  @override
  State<MobileTouchControls> createState() => _MobileTouchControlsState();
}

class _MobileTouchControlsState extends State<MobileTouchControls> {
  static const Color _btnBase = Color(0xFF84878E);
  static const Color _btnPressed = Color(0xFFB4B8C0);
  static const Color _glyphDark = Color(0xFF141519);

  bool? _loadedPortrait;
  TouchControlLayout _layout = TouchControlLayout.defaultFor(isPortrait: true);

  ConsoleGamepadProfile get _profile =>
      ConsoleGamepadProfile.resolve(widget.coreId, widget.system);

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
    setState(
      () => _layout = TouchControlLayout.defaultFor(isPortrait: isPortrait),
    );
  }

  Widget _buildFaceCluster(ConsoleGamepadProfile profile, double clusterSize) {
    return switch (profile.family) {
      GamepadFamily.playstation || GamepadFamily.psp => PlayStationDiamond(
          size: clusterSize,
          baseColor: _btnBase,
          pressedColor: _btnPressed,
          onButton: widget.onButton,
        ),
      GamepadFamily.gba || GamepadFamily.gbNes => TwoButtonCluster(
          size: clusterSize,
          baseColor: _btnBase,
          pressedColor: _btnPressed,
          glyphColor: _glyphDark,
          onButton: widget.onButton,
        ),
      GamepadFamily.sega6 => SegaSixButtonCluster(
          size: clusterSize,
          baseColor: _btnBase,
          pressedColor: _btnPressed,
          glyphColor: _glyphDark,
          onButton: widget.onButton,
        ),
      GamepadFamily.n64 => N64ButtonCluster(
          size: clusterSize,
          baseColor: _btnBase,
          pressedColor: _btnPressed,
          glyphColor: _glyphDark,
          onButton: widget.onButton,
        ),
      GamepadFamily.dreamcast => AbxyDiamond(
          size: clusterSize,
          topLabel: 'Y',
          leftLabel: 'X',
          rightLabel: 'B',
          bottomLabel: 'A',
          topBit: JoypadBits.y,
          leftBit: JoypadBits.x,
          rightBit: JoypadBits.a,
          bottomBit: JoypadBits.b,
          baseColor: _btnBase,
          pressedColor: _btnPressed,
          glyphColor: _glyphDark,
          onButton: widget.onButton,
        ),
      GamepadFamily.nintendo4 => AbxyDiamond(
          size: clusterSize,
          topLabel: 'X',
          leftLabel: 'Y',
          rightLabel: 'A',
          bottomLabel: 'B',
          topBit: JoypadBits.x,
          leftBit: JoypadBits.y,
          rightBit: JoypadBits.a,
          bottomBit: JoypadBits.b,
          baseColor: _btnBase,
          pressedColor: _btnPressed,
          glyphColor: _glyphDark,
          onButton: widget.onButton,
        ),
    };
  }

  Widget _buildEditorBar(bool isPortrait) {
    return Positioned(
      top: 8,
      left: 12,
      right: 12,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                        style: AppTypography.title.copyWith(fontSize: 13),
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
                    Text(
                      'Tamanho',
                      style: AppTypography.caption.copyWith(fontSize: 11),
                    ),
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
                    Text(
                      'Opacidade',
                      style: AppTypography.caption.copyWith(fontSize: 11),
                    ),
                    Expanded(
                      child: Slider(
                        value: _layout.opacity,
                        min: 0.30,
                        max: 1.0,
                        activeColor: AppColors.accent,
                        onChanged: (v) => setState(
                          () => _layout = _layout.copyWith(opacity: v),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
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
          final abxySize = (profile.family == GamepadFamily.sega6
                  ? (isPortrait ? 156.0 : 150.0)
                  : (isPortrait ? 138.0 : 134.0)) *
              s;
          final shoulderW = (isPortrait ? 78.0 : 76.0) * s;
          final shoulderH = (isPortrait ? 38.0 : 36.0) * s;
          final sysSize = (isPortrait ? 40.0 : 38.0) * s;

          Widget place({
            required String keyName,
            required double width,
            required double height,
            required Widget child,
            Offset? overrideFrac,
          }) {
            final frac = overrideFrac ??
                _layout.positions[keyName] ??
                const Offset(0.5, 0.5);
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

          final dpadOverride = !profile.hasAnalog && isPortrait
              ? const Offset(0.18, 0.84)
              : null;

          return Stack(
            children: [
              if (profile.hasShoulders) ...[
                place(
                  keyName: 'l',
                  width: shoulderW,
                  height: shoulderH,
                  child: ShoulderButton(
                    label: profile.leftShoulder,
                    isLeft: true,
                    bit: JoypadBits.l,
                    onButton: widget.onButton,
                  ),
                ),
                place(
                  keyName: 'r',
                  width: shoulderW,
                  height: shoulderH,
                  child: ShoulderButton(
                    label: profile.rightShoulder,
                    isLeft: false,
                    bit: JoypadBits.r,
                    onButton: widget.onButton,
                  ),
                ),
              ],
              if (profile.hasExtraTriggers) ...[
                place(
                  keyName: 'l2',
                  width: shoulderW * 0.85,
                  height: shoulderH * 0.88,
                  child: ShoulderButton(
                    label: profile.leftTrigger,
                    isLeft: true,
                    bit: JoypadBits.l2,
                    onButton: widget.onButton,
                  ),
                ),
                if (profile.family != GamepadFamily.n64)
                  place(
                    keyName: 'r2',
                    width: shoulderW * 0.85,
                    height: shoulderH * 0.88,
                    child: ShoulderButton(
                      label: profile.rightTrigger,
                      isLeft: false,
                      bit: JoypadBits.r2,
                      onButton: widget.onButton,
                    ),
                  ),
              ],
              place(
                keyName: 'dpad',
                width: dpadSize,
                height: dpadSize,
                overrideFrac: widget.isEditing ? null : dpadOverride,
                child: CrossDpad(size: dpadSize, onButton: widget.onButton),
              ),
              if (profile.hasAnalog)
                place(
                  keyName: 'stick',
                  width: stickSize,
                  height: stickSize,
                  child: CirclePadStick(
                    size: stickSize,
                    onButton: widget.onButton,
                  ),
                ),
              place(
                keyName: 'abxy',
                width: abxySize,
                height: abxySize,
                child: _buildFaceCluster(profile, abxySize),
              ),
              place(
                keyName: 'center',
                width: profile.showSelect ? (sysSize * 2 + 16 * s) : sysSize,
                height: sysSize,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (profile.showSelect)
                      SystemCircleButton(
                        label: profile.selectLabel,
                        size: sysSize,
                        bit: JoypadBits.select,
                        baseColor: _btnBase,
                        pressedColor: _btnPressed,
                        glyphColor: _glyphDark,
                        onButton: widget.onButton,
                      ),
                    SystemCircleButton(
                      label: profile.startLabel,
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
              if (widget.isEditing) _buildEditorBar(isPortrait),
            ],
          );
        },
      ),
    );
  }
}
