import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/bridge/native_bridge.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/console_branding.dart';
import '../../core/theme/tokens.dart';
import 'player_screen.dart';

/// Console-specific virtual gamepad profile so each system gets its authentic
/// button geometry, labels, and triggers (Sony, Nintendo, GBA, NES, Sega, N64, Dreamcast).
enum _GamepadFamily {
  playstation,
  psp,
  nintendo4, // SNES, NDS, 3DS, Switch, GameCube, Wii
  gba,
  gbNes, // GB, GBC, NES, Master System, Atari
  sega6, // Mega Drive / Genesis / Saturn / 32X
  n64,
  dreamcast,
}

class _ConsoleGamepadProfile {
  final _GamepadFamily family;
  final bool hasAnalog;
  final bool hasShoulders;
  final bool hasExtraTriggers;
  final String leftShoulder;
  final String rightShoulder;
  final String leftTrigger;
  final String rightTrigger;
  final String selectLabel;
  final String startLabel;
  final bool showSelect;

  const _ConsoleGamepadProfile({
    required this.family,
    required this.hasAnalog,
    required this.hasShoulders,
    required this.hasExtraTriggers,
    this.leftShoulder = 'L',
    this.rightShoulder = 'R',
    this.leftTrigger = 'L2',
    this.rightTrigger = 'R2',
    this.selectLabel = 'SELECT',
    this.startLabel = 'START',
    this.showSelect = true,
  });

  static _ConsoleGamepadProfile resolve(String coreId, String system) {
    final c = coreId.toLowerCase();
    final s = system.toLowerCase();

    if (c.contains('psp') || s.contains('psp') || s.contains('portable')) {
      return const _ConsoleGamepadProfile(
        family: _GamepadFamily.psp,
        hasAnalog: true,
        hasShoulders: true,
        hasExtraTriggers: false,
        leftShoulder: 'L',
        rightShoulder: 'R',
      );
    }
    if (c.contains('pcsx') ||
        c.contains('psx') ||
        c.contains('duckstation') ||
        c.contains('swanstation') ||
        c.contains('vita') ||
        c.contains('ps3') ||
        s.contains('playstation')) {
      return const _ConsoleGamepadProfile(
        family: _GamepadFamily.playstation,
        hasAnalog: true,
        hasShoulders: true,
        hasExtraTriggers: true,
        leftShoulder: 'L1',
        rightShoulder: 'R1',
        leftTrigger: 'L2',
        rightTrigger: 'R2',
      );
    }
    if (c.contains('mupen') || c.contains('parallel') || s.contains('64')) {
      return const _ConsoleGamepadProfile(
        family: _GamepadFamily.n64,
        hasAnalog: true,
        hasShoulders: true,
        hasExtraTriggers: true,
        leftShoulder: 'L',
        rightShoulder: 'R',
        leftTrigger: 'Z',
        rightTrigger: 'R',
        showSelect: false,
      );
    }
    if (c.contains('flycast') || s.contains('dreamcast')) {
      return const _ConsoleGamepadProfile(
        family: _GamepadFamily.dreamcast,
        hasAnalog: true,
        hasShoulders: true,
        hasExtraTriggers: false,
        leftShoulder: 'L',
        rightShoulder: 'R',
        showSelect: false,
      );
    }
    if (c.contains('genesis') ||
        c.contains('picodrive') ||
        c.contains('saturn') ||
        s.contains('mega drive') ||
        s.contains('genesis') ||
        s.contains('saturn') ||
        s.contains('32x')) {
      return const _ConsoleGamepadProfile(
        family: _GamepadFamily.sega6,
        hasAnalog: false,
        hasShoulders: false,
        hasExtraTriggers: false,
        selectLabel: 'MODE',
        startLabel: 'START',
      );
    }
    if (c.contains('mgba') || s.contains('advance')) {
      return const _ConsoleGamepadProfile(
        family: _GamepadFamily.gba,
        hasAnalog: false,
        hasShoulders: true,
        hasExtraTriggers: false,
        leftShoulder: 'L',
        rightShoulder: 'R',
      );
    }
    if (c.contains('gambatte') ||
        c.contains('fceumm') ||
        c.contains('stella') ||
        c.contains('prosystem') ||
        c.contains('handy') ||
        c.contains('ngp') ||
        s.contains('game boy') ||
        s == 'nes' ||
        s.contains('atari')) {
      return const _ConsoleGamepadProfile(
        family: _GamepadFamily.gbNes,
        hasAnalog: false,
        hasShoulders: false,
        hasExtraTriggers: false,
      );
    }
    // Nintendo 4-button (SNES, NDS, 3DS, Switch, GameCube, Wii)
    final isModernNintendo = c.contains('citra') ||
        c.contains('azahar') ||
        c.contains('dolphin') ||
        c.contains('switch') ||
        c.contains('cemu') ||
        s.contains('3ds') ||
        s.contains('switch') ||
        s.contains('gamecube') ||
        s.contains('wii');
    final isSwitch = c.contains('switch') || s.contains('switch') || s.contains('wii');
    return _ConsoleGamepadProfile(
      family: _GamepadFamily.nintendo4,
      hasAnalog: isModernNintendo,
      hasShoulders: true,
      hasExtraTriggers: isModernNintendo,
      leftShoulder: 'L',
      rightShoulder: 'R',
      leftTrigger: 'ZL',
      rightTrigger: 'ZR',
      selectLabel: isSwitch ? '-' : 'SELECT',
      startLabel: isSwitch ? '+' : 'START',
    );
  }
}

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
          'abxy': Offset(0.79, 0.86),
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
        'abxy': Offset(0.87, 0.72),
        'center': Offset(0.50, 0.90),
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
      _ConsoleGamepadProfile.resolve(coreId, system).hasAnalog;

  @override
  State<MobileTouchControls> createState() => _MobileTouchControlsState();
}

class _MobileTouchControlsState extends State<MobileTouchControls> {
  static const Color _btnBase = Color(0xFF84878E);
  static const Color _btnPressed = Color(0xFFB4B8C0);
  static const Color _glyphDark = Color(0xFF141519);

  bool? _loadedPortrait;
  TouchControlLayout _layout = TouchControlLayout.defaultFor(isPortrait: true);

  _ConsoleGamepadProfile get _profile =>
      _ConsoleGamepadProfile.resolve(widget.coreId, widget.system);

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
        () => _layout = TouchControlLayout.defaultFor(isPortrait: isPortrait));
  }

  Widget _buildFaceCluster(
    _ConsoleGamepadProfile profile,
    double clusterSize,
  ) {
    return switch (profile.family) {
      _GamepadFamily.playstation || _GamepadFamily.psp => _PlayStationDiamond(
          size: clusterSize,
          baseColor: _btnBase,
          pressedColor: _btnPressed,
          onButton: widget.onButton,
        ),
      _GamepadFamily.gba || _GamepadFamily.gbNes => _TwoButtonCluster(
          size: clusterSize,
          baseColor: _btnBase,
          pressedColor: _btnPressed,
          glyphColor: _glyphDark,
          onButton: widget.onButton,
        ),
      _GamepadFamily.sega6 => _SegaSixButtonCluster(
          size: clusterSize,
          baseColor: _btnBase,
          pressedColor: _btnPressed,
          glyphColor: _glyphDark,
          onButton: widget.onButton,
        ),
      _GamepadFamily.n64 => _N64ButtonCluster(
          size: clusterSize,
          baseColor: _btnBase,
          pressedColor: _btnPressed,
          glyphColor: _glyphDark,
          onButton: widget.onButton,
        ),
      _GamepadFamily.dreamcast => _AbxyDiamond(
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
      _GamepadFamily.nintendo4 => _AbxyDiamond(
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
          final abxySize = (profile.family == _GamepadFamily.sega6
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

          // When a 2D handheld has no analog stick, center the D-Pad slightly lower
          final dpadOverride = !profile.hasAnalog && isPortrait
              ? const Offset(0.18, 0.84)
              : null;

          return Stack(
            children: [
              // Contoured L / R shoulders
              if (profile.hasShoulders) ...[
                place(
                  keyName: 'l',
                  width: shoulderW,
                  height: shoulderH,
                  child: _ShoulderButton(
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
                  child: _ShoulderButton(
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
                  child: _ShoulderButton(
                    label: profile.leftTrigger,
                    isLeft: true,
                    bit: JoypadBits.l2,
                    onButton: widget.onButton,
                  ),
                ),
                if (profile.family != _GamepadFamily.n64)
                  place(
                    keyName: 'r2',
                    width: shoulderW * 0.85,
                    height: shoulderH * 0.88,
                    child: _ShoulderButton(
                      label: profile.rightTrigger,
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
                overrideFrac: widget.isEditing ? null : dpadOverride,
                child: _CrossDpad(
                  size: dpadSize,
                  onButton: widget.onButton,
                ),
              ),
              // Recessed Circle Pad analog stick (only on consoles with analog)
              if (profile.hasAnalog)
                place(
                  keyName: 'stick',
                  width: stickSize,
                  height: stickSize,
                  child: _CirclePadStick(
                    size: stickSize,
                    onButton: widget.onButton,
                  ),
                ),
              // Console-specific face buttons (Sony △○✕□, Nintendo XYAB, GBA BA, Sega 6-btn, N64)
              place(
                keyName: 'abxy',
                width: abxySize,
                height: abxySize,
                child: _buildFaceCluster(profile, abxySize),
              ),
              // Compact circular SELECT / START (or - / +, or START only on N64/DC)
              place(
                keyName: 'center',
                width: profile.showSelect ? (sysSize * 2 + 16 * s) : sysSize,
                height: sysSize,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (profile.showSelect)
                      _SystemCircleButton(
                        label: profile.selectLabel,
                        size: sysSize,
                        bit: JoypadBits.select,
                        baseColor: _btnBase,
                        pressedColor: _btnPressed,
                        glyphColor: _glyphDark,
                        onButton: widget.onButton,
                      ),
                    _SystemCircleButton(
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

/// Sony PlayStation vector diamond: △ (Triangle), ○ (Circle), ✕ (Cross), □ (Square)
/// painted purely with CustomPainter (zero emojis).
enum _PsSymbol { triangle, circle, cross, square }

class _PlayStationDiamond extends StatelessWidget {
  final double size;
  final Color baseColor;
  final Color pressedColor;
  final void Function(int bit, bool pressed) onButton;

  const _PlayStationDiamond({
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
              symbol: _PsSymbol.triangle,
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
              symbol: _PsSymbol.circle,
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
              symbol: _PsSymbol.cross,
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
              symbol: _PsSymbol.square,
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
  final _PsSymbol symbol;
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
  final _PsSymbol symbol;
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
      case _PsSymbol.triangle:
        final path = Path()
          ..moveTo(c.dx, c.dy - r)
          ..lineTo(c.dx + r * 0.95, c.dy + r * 0.8)
          ..lineTo(c.dx - r * 0.95, c.dy + r * 0.8)
          ..close();
        canvas.drawPath(path, paint);
      case _PsSymbol.circle:
        canvas.drawCircle(c, r * 0.92, paint);
      case _PsSymbol.cross:
        final d = r * 0.82;
        canvas.drawLine(Offset(c.dx - d, c.dy - d), Offset(c.dx + d, c.dy + d), paint);
        canvas.drawLine(Offset(c.dx + d, c.dy - d), Offset(c.dx - d, c.dy + d), paint);
      case _PsSymbol.square:
        final d = r * 0.82;
        canvas.drawRect(Rect.fromLTRB(c.dx - d, c.dy - d, c.dx + d, c.dy + d), paint);
    }
  }

  @override
  bool shouldRepaint(_PsSymbolPainter old) =>
      old.symbol != symbol || old.color != color;
}

/// Classic 2-button ergonomic diagonal cluster for GBA, GB/GBC, NES, Atari.
class _TwoButtonCluster extends StatelessWidget {
  final double size;
  final Color baseColor;
  final Color pressedColor;
  final Color glyphColor;
  final void Function(int bit, bool pressed) onButton;

  const _TwoButtonCluster({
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
            alignment: const Alignment(0.85, -0.35),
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

/// Authentic Sega 6-button layout (X/Y/Z top row + A/B/C bottom row).
class _SegaSixButtonCluster extends StatelessWidget {
  final double size;
  final Color baseColor;
  final Color pressedColor;
  final Color glyphColor;
  final void Function(int bit, bool pressed) onButton;

  const _SegaSixButtonCluster({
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
              _FaceCircleButton(
                label: 'X',
                size: smallBtn,
                bit: JoypadBits.l,
                baseColor: baseColor,
                pressedColor: pressedColor,
                glyphColor: glyphColor,
                onButton: onButton,
              ),
              _FaceCircleButton(
                label: 'Y',
                size: smallBtn,
                bit: JoypadBits.x,
                baseColor: baseColor,
                pressedColor: pressedColor,
                glyphColor: glyphColor,
                onButton: onButton,
              ),
              _FaceCircleButton(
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
              _FaceCircleButton(
                label: 'A',
                size: mainBtn,
                bit: JoypadBits.y,
                baseColor: baseColor,
                pressedColor: pressedColor,
                glyphColor: glyphColor,
                onButton: onButton,
              ),
              _FaceCircleButton(
                label: 'B',
                size: mainBtn,
                bit: JoypadBits.b,
                baseColor: baseColor,
                pressedColor: pressedColor,
                glyphColor: glyphColor,
                onButton: onButton,
              ),
              _FaceCircleButton(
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
class _N64ButtonCluster extends StatelessWidget {
  final double size;
  final Color baseColor;
  final Color pressedColor;
  final Color glyphColor;
  final void Function(int bit, bool pressed) onButton;

  const _N64ButtonCluster({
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
            child: _FaceCircleButton(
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
            child: _FaceCircleButton(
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
            child: _FaceCircleButton(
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
            child: _FaceCircleButton(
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
class _AbxyDiamond extends StatelessWidget {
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

  const _AbxyDiamond({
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
            child: _FaceCircleButton(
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
            child: _FaceCircleButton(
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
            child: _FaceCircleButton(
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
            child: _FaceCircleButton(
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
            fontSize: (widget.size * 0.44).clamp(14.0, 24.0),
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
