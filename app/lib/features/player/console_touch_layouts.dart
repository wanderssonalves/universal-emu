import 'dart:convert';
import 'dart:ui' show Offset;

import '../../core/bridge/native_bridge.dart';
export 'touch_layout_editor.dart' show GamepadInputMath, TouchLayoutConfig;

/// Console-specific virtual gamepad profile so each system gets its authentic
/// button geometry, labels, and triggers (Sony, Nintendo, GBA, NES, Sega, N64, Dreamcast).
enum GamepadFamily {
  playstation,
  psp,
  nintendo4, // SNES, NDS, 3DS, Switch, GameCube, Wii
  gba,
  gbNes, // GB, GBC, NES, Master System, Atari
  sega6, // Mega Drive / Genesis / Saturn / 32X
  n64,
  dreamcast,
}

class ConsoleGamepadProfile {
  final GamepadFamily family;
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

  const ConsoleGamepadProfile({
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

  static ConsoleGamepadProfile resolve(String coreId, String system) {
    final c = coreId.toLowerCase();
    final s = system.toLowerCase();

    if (c.contains('psp') || s.contains('psp') || s.contains('portable')) {
      return const ConsoleGamepadProfile(
        family: GamepadFamily.psp,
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
      return const ConsoleGamepadProfile(
        family: GamepadFamily.playstation,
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
      return const ConsoleGamepadProfile(
        family: GamepadFamily.n64,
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
      return const ConsoleGamepadProfile(
        family: GamepadFamily.dreamcast,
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
      return const ConsoleGamepadProfile(
        family: GamepadFamily.sega6,
        hasAnalog: false,
        hasShoulders: false,
        hasExtraTriggers: false,
        selectLabel: 'MODE',
        startLabel: 'START',
      );
    }
    if (c.contains('mgba') || s.contains('advance')) {
      return const ConsoleGamepadProfile(
        family: GamepadFamily.gba,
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
      return const ConsoleGamepadProfile(
        family: GamepadFamily.gbNes,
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
    final isSwitch =
        c.contains('switch') || s.contains('switch') || s.contains('wii');
    return ConsoleGamepadProfile(
      family: GamepadFamily.nintendo4,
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
