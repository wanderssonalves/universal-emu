import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/console_branding.dart';
import '../../core/theme/tokens.dart';
import 'console_touch_layouts.dart';
import 'player_screen.dart';
import 'touch_layout_editor.dart';
import 'touch_painters.dart';

export 'console_touch_layouts.dart' show TouchControlLayout;
export 'touch_layout_editor.dart'
    show GamepadInputMath, TouchLayoutConfig, TouchLayoutEditorOverlay;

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
  final bool hapticsEnabled;
  final double speed;
  final VoidCallback? onToggleFastForward;
  final VoidCallback? onRewind;
  final bool rewindBlockedByHardcore;
  final bool showShortcuts;
  final Future<void> Function(TouchLayoutConfig config, bool isPortrait)?
      onSaveLayout;

  const MobileTouchControls({
    super.key,
    required this.brand,
    required this.coreId,
    required this.system,
    required this.isEditing,
    required this.onExitEditor,
    required this.onButton,
    this.hapticsEnabled = true,
    this.speed = 1.0,
    this.onToggleFastForward,
    this.onRewind,
    this.rewindBlockedByHardcore = false,
    this.showShortcuts = true,
    this.onSaveLayout,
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
  String? _loadedConsoleId;
  TouchLayoutConfig _layout = TouchLayoutConfig.defaultFor(isPortrait: true);
  String? _selectedCluster;
  bool _snapEnabled = true;

  String get _consoleId => TouchLayoutConfig.normalizeConsoleId(
        widget.coreId.isNotEmpty ? widget.coreId : widget.system,
      );

  ConsoleGamepadProfile get _profile =>
      ConsoleGamepadProfile.resolve(widget.coreId, widget.system);

  Future<void> _ensureLayoutLoaded(bool isPortrait) async {
    final consoleId = _consoleId;
    if (_loadedPortrait == isPortrait && _loadedConsoleId == consoleId) return;
    _loadedPortrait = isPortrait;
    _loadedConsoleId = consoleId;
    final loaded = await TouchLayoutConfig.load(
      consoleId: consoleId,
      isPortrait: isPortrait,
    );
    if (mounted &&
        _loadedPortrait == isPortrait &&
        _loadedConsoleId == consoleId) {
      setState(() => _layout = loaded);
    }
  }

  void _selectCluster(String keyName) {
    if (widget.hapticsEnabled) {
      HapticFeedback.selectionClick();
    }
    setState(() => _selectedCluster = keyName);
  }

  void _updatePos(String keyName, Offset delta, Size area) {
    if (area.width <= 0 || area.height <= 0) return;
    final cur = _layout.positionFor(keyName);
    final rawNext = Offset(
      cur.dx + delta.dx / area.width,
      cur.dy + delta.dy / area.height,
    );
    setState(() {
      _selectedCluster = keyName;
      _layout = _layout.withClusterPosition(
        keyName,
        rawNext,
        snap: _snapEnabled,
      );
    });
  }

  void _handleScaleChanged(double v) {
    setState(() {
      if (_selectedCluster != null) {
        _layout = _layout.withClusterScale(_selectedCluster!, v);
      } else {
        _layout = _layout.copyWith(scale: v);
      }
    });
  }

  void _handleOpacityChanged(double v) {
    setState(() => _layout = _layout.copyWith(opacity: v));
  }

  Future<void> _saveAndExit(bool isPortrait) async {
    if (widget.onSaveLayout != null) {
      await widget.onSaveLayout!(_layout, isPortrait);
    } else {
      await TouchLayoutConfig.save(
        _layout,
        consoleId: _consoleId,
        isPortrait: isPortrait,
      );
    }
    if (mounted) {
      setState(() => _selectedCluster = null);
    }
    widget.onExitEditor();
  }

  void _resetLayout(bool isPortrait) {
    setState(() {
      _selectedCluster = null;
      _layout = TouchLayoutConfig.defaultFor(isPortrait: isPortrait);
    });
  }

  Widget _buildFaceCluster(ConsoleGamepadProfile profile, double clusterSize) {
    return switch (profile.family) {
      GamepadFamily.playstation || GamepadFamily.psp => PlayStationDiamond(
          size: clusterSize,
          baseColor: _btnBase,
          pressedColor: _btnPressed,
          onButton: widget.onButton,
          hapticsEnabled: widget.hapticsEnabled,
        ),
      GamepadFamily.gba || GamepadFamily.gbNes => TwoButtonCluster(
          size: clusterSize,
          baseColor: _btnBase,
          pressedColor: _btnPressed,
          glyphColor: _glyphDark,
          onButton: widget.onButton,
          hapticsEnabled: widget.hapticsEnabled,
        ),
      GamepadFamily.sega6 => SegaSixButtonCluster(
          size: clusterSize,
          baseColor: _btnBase,
          pressedColor: _btnPressed,
          glyphColor: _glyphDark,
          onButton: widget.onButton,
          hapticsEnabled: widget.hapticsEnabled,
        ),
      GamepadFamily.n64 => N64ButtonCluster(
          size: clusterSize,
          baseColor: _btnBase,
          pressedColor: _btnPressed,
          glyphColor: _glyphDark,
          onButton: widget.onButton,
          hapticsEnabled: widget.hapticsEnabled,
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
          hapticsEnabled: widget.hapticsEnabled,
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
          hapticsEnabled: widget.hapticsEnabled,
        ),
    };
  }

  Widget _buildShortcutCluster(double scale) {
    final fastForwardActive = widget.speed > 1.0;
    final ffLabel = fastForwardActive ? '${widget.speed.toInt()}x' : '2x';
    final pillH = 30.0 * scale;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Expanded(
          child: _ShortcutPillButton(
            key: const ValueKey('touch-shortcut-ff'),
            icon: Icons.fast_forward_rounded,
            label: ffLabel,
            height: pillH,
            active: fastForwardActive,
            accentColor: widget.brand.primary,
            hapticsEnabled: widget.hapticsEnabled,
            onTap: widget.onToggleFastForward,
          ),
        ),
        SizedBox(width: 6 * scale),
        Expanded(
          child: _ShortcutPillButton(
            key: const ValueKey('touch-shortcut-rewind'),
            icon: widget.rewindBlockedByHardcore
                ? Icons.lock_rounded
                : Icons.fast_rewind_rounded,
            label: 'RW',
            height: pillH,
            locked: widget.rewindBlockedByHardcore,
            accentColor: widget.brand.primary,
            hapticsEnabled: widget.hapticsEnabled,
            onTap: widget.onRewind,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    final showShortcutsCluster = widget.showShortcuts &&
        (widget.onToggleFastForward != null ||
            widget.onRewind != null ||
            widget.isEditing);

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final area = Size(constraints.maxWidth, constraints.maxHeight);
          final isPortrait = area.height > area.width;
          _ensureLayoutLoaded(isPortrait);

          final op = widget.isEditing
              ? math.max(_layout.opacity, 0.45)
              : _layout.opacity;

          double sFor(String keyName) => _layout.scaleFor(keyName);

          final dpadSize = (isPortrait ? 124.0 : 118.0) * sFor('dpad');
          final stickSize = (isPortrait ? 114.0 : 112.0) * sFor('stick');
          final abxySize = (profile.family == GamepadFamily.sega6
                  ? (isPortrait ? 156.0 : 150.0)
                  : (isPortrait ? 138.0 : 134.0)) *
              sFor('abxy');
          final lW = (isPortrait ? 78.0 : 76.0) * sFor('l');
          final lH = (isPortrait ? 38.0 : 36.0) * sFor('l');
          final rW = (isPortrait ? 78.0 : 76.0) * sFor('r');
          final rH = (isPortrait ? 38.0 : 36.0) * sFor('r');
          final l2W = (isPortrait ? 78.0 : 76.0) * 0.85 * sFor('l2');
          final l2H = (isPortrait ? 38.0 : 36.0) * 0.88 * sFor('l2');
          final r2W = (isPortrait ? 78.0 : 76.0) * 0.85 * sFor('r2');
          final r2H = (isPortrait ? 38.0 : 36.0) * 0.88 * sFor('r2');
          final centerScale = sFor('center');
          final sysSize = (isPortrait ? 40.0 : 38.0) * centerScale;
          final shortcutScale = sFor('shortcuts');
          final shortcutW = 114.0 * shortcutScale;
          final shortcutH = 32.0 * shortcutScale;

          Widget place({
            required String keyName,
            required double width,
            required double height,
            required Widget child,
            Offset? overrideFrac,
          }) {
            final frac = overrideFrac ?? _layout.positionFor(keyName);
            final left = (frac.dx * area.width - width / 2)
                .clamp(0.0, math.max(0.0, area.width - width))
                .toDouble();
            final top = (frac.dy * area.height - height / 2)
                .clamp(0.0, math.max(0.0, area.height - height))
                .toDouble();

            Widget content = Opacity(opacity: op, child: child);
            if (widget.isEditing) {
              final isSelected = _selectedCluster == keyName;
              content = GestureDetector(
                key: ValueKey('touch-cluster-$keyName'),
                onTap: () => _selectCluster(keyName),
                onPanStart: (_) => _selectCluster(keyName),
                onPanUpdate: (d) => _updatePos(keyName, d.delta, area),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: Radii.mdAll,
                    border: Border.all(
                      color: isSelected
                          ? Colors.white
                          : AppColors.accent.withValues(alpha: 0.85),
                      width: isSelected ? 2.2 : 1.4,
                    ),
                    color: (isSelected ? Colors.white : AppColors.accent)
                        .withValues(alpha: isSelected ? 0.20 : 0.10),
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

          final dpadOverride = !profile.hasAnalog &&
                  isPortrait &&
                  _layout.positions['dpad'] ==
                      TouchLayoutConfig.defaultFor(isPortrait: true)
                          .positions['dpad']
              ? const Offset(0.18, 0.84)
              : null;

          return Stack(
            children: [
              if (widget.isEditing && _snapEnabled)
                const Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: TouchLayoutGridPainter()),
                  ),
                ),
              if (widget.isEditing)
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTap: () {
                      if (_selectedCluster != null) {
                        setState(() => _selectedCluster = null);
                      }
                    },
                  ),
                ),
              if (profile.hasShoulders) ...[
                place(
                  keyName: 'l',
                  width: lW,
                  height: lH,
                  child: ShoulderButton(
                    label: profile.leftShoulder,
                    isLeft: true,
                    bit: JoypadBits.l,
                    onButton: widget.onButton,
                    hapticsEnabled: widget.hapticsEnabled,
                  ),
                ),
                place(
                  keyName: 'r',
                  width: rW,
                  height: rH,
                  child: ShoulderButton(
                    label: profile.rightShoulder,
                    isLeft: false,
                    bit: JoypadBits.r,
                    onButton: widget.onButton,
                    hapticsEnabled: widget.hapticsEnabled,
                  ),
                ),
              ],
              if (profile.hasExtraTriggers) ...[
                place(
                  keyName: 'l2',
                  width: l2W,
                  height: l2H,
                  child: ShoulderButton(
                    label: profile.leftTrigger,
                    isLeft: true,
                    bit: JoypadBits.l2,
                    onButton: widget.onButton,
                    hapticsEnabled: widget.hapticsEnabled,
                  ),
                ),
                if (profile.family != GamepadFamily.n64)
                  place(
                    keyName: 'r2',
                    width: r2W,
                    height: r2H,
                    child: ShoulderButton(
                      label: profile.rightTrigger,
                      isLeft: false,
                      bit: JoypadBits.r2,
                      onButton: widget.onButton,
                      hapticsEnabled: widget.hapticsEnabled,
                    ),
                  ),
              ],
              if (showShortcutsCluster)
                place(
                  keyName: 'shortcuts',
                  width: shortcutW,
                  height: shortcutH,
                  child: _buildShortcutCluster(shortcutScale),
                ),
              place(
                keyName: 'dpad',
                width: dpadSize,
                height: dpadSize,
                overrideFrac: widget.isEditing ? null : dpadOverride,
                child: CrossDpad(
                  size: dpadSize,
                  onButton: widget.onButton,
                  hapticsEnabled: widget.hapticsEnabled,
                ),
              ),
              if (profile.hasAnalog)
                place(
                  keyName: 'stick',
                  width: stickSize,
                  height: stickSize,
                  child: CirclePadStick(
                    size: stickSize,
                    onButton: widget.onButton,
                    hapticsEnabled: widget.hapticsEnabled,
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
                width: profile.showSelect
                    ? (sysSize * 2 + 16 * centerScale)
                    : sysSize,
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
                        hapticsEnabled: widget.hapticsEnabled,
                      ),
                    SystemCircleButton(
                      label: profile.startLabel,
                      size: sysSize,
                      bit: JoypadBits.start,
                      baseColor: _btnBase,
                      pressedColor: _btnPressed,
                      glyphColor: _glyphDark,
                      onButton: widget.onButton,
                      hapticsEnabled: widget.hapticsEnabled,
                    ),
                  ],
                ),
              ),
              if (widget.isEditing)
                TouchLayoutEditorOverlay(
                  isPortrait: isPortrait,
                  config: _layout,
                  selectedCluster: _selectedCluster,
                  snapEnabled: _snapEnabled,
                  hapticsEnabled: widget.hapticsEnabled,
                  onClearSelection: () =>
                      setState(() => _selectedCluster = null),
                  onScaleChanged: _handleScaleChanged,
                  onOpacityChanged: _handleOpacityChanged,
                  onToggleSnap: (v) => setState(() => _snapEnabled = v),
                  onResetDefault: () => _resetLayout(isPortrait),
                  onSave: () => _saveAndExit(isPortrait),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ShortcutPillButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final double height;
  final bool active;
  final bool locked;
  final Color accentColor;
  final bool hapticsEnabled;
  final VoidCallback? onTap;

  const _ShortcutPillButton({
    super.key,
    required this.icon,
    required this.label,
    required this.height,
    this.active = false,
    this.locked = false,
    required this.accentColor,
    required this.hapticsEnabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = locked
        ? const Color(0xFF2B2D34).withValues(alpha: 0.72)
        : active
            ? accentColor.withValues(alpha: 0.88)
            : const Color(0xFF23252C).withValues(alpha: 0.78);
    final borderColor = locked
        ? const Color(0xFF565963).withValues(alpha: 0.65)
        : active
            ? Colors.white.withValues(alpha: 0.85)
            : const Color(0xFF84878E).withValues(alpha: 0.65);
    final fgColor = locked
        ? const Color(0xFF9A9DA5)
        : active
            ? Colors.white
            : const Color(0xFFE5E7EB);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap == null
          ? null
          : () {
              if (hapticsEnabled) {
                HapticFeedback.selectionClick();
              }
              onTap!();
            },
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: Radii.pillAll,
          border: Border.all(color: borderColor, width: 1.1),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 13, color: fgColor),
              const SizedBox(width: 3),
              Text(
                label,
                style: AppTypography.mono.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: fgColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
