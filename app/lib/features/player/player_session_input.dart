part of 'player_session_controller.dart';

/// Input bindings, keyboard/gamepad handling, and player preference persistence
/// for [PlayerSessionController].
extension PlayerSessionInputExtension on PlayerSessionController {
  Future<void> _loadCustomBindings() async {
    try {
      final raw = await NativeBridge.instance.loadSettingsJson();
      if (raw == null || raw.isEmpty || _disposed) return;
      final map = jsonDecode(raw) as Map<String, dynamic>;

      final autoSaveLoad = map['autoSaveLoad'] as bool?;
      final globalAspect = map['globalAspect'] as String?;
      final globalFilter = map['globalFilter'] as String?;
      final playerVolume = (map['playerVolume'] as num?)?.toDouble();
      final rewindEnabled = map['rewindEnabled'] as bool?;
      if (rewindEnabled != null) {
        NativeBridge.instance.setRewindEnabled(rewindEnabled);
      }

      final globalBindings =
          ConsoleBindingsResolver.parseGlobalBindings(map['bindings']);
      final consoleBindings =
          ConsoleBindingsResolver.parseConsoleBindings(map['consoleBindings']);
      final resolved = ConsoleBindingsResolver.resolve(
        coreId: coreId,
        globalBindings: globalBindings,
        consoleBindings: consoleBindings,
        defaults: const <String, String>{},
      );

      final parsed = <LogicalKeyboardKey, int>{};
      for (final entry in resolved.entries) {
        final bit = _buttonNameToBit(entry.key);
        if (bit == null) continue;
        final key = _parseBindingKey(entry.value);
        if (key != null) {
          parsed[key] = bit;
        }
      }

      if (_disposed) return;
      if (autoSaveLoad != null) _autoSaveLoad = autoSaveLoad;
      if (globalAspect != null) {
        _aspect = switch (globalAspect) {
          'widescreen' => AspectMode.widescreen,
          'pixelPerfect' => AspectMode.pixelPerfect,
          _ => AspectMode.original,
        };
      }
      if (globalFilter != null) {
        _filter = switch (globalFilter) {
          'crtScanlines' => FilterMode.crtScanlines,
          'lcdGrid' => FilterMode.lcdGrid,
          _ => FilterMode.crisp,
        };
        if (shaderPreset != VideoShaderPreset.none) {
          unawaited(ShaderPipeline.load(shaderPreset));
        }
      }
      if (playerVolume != null) {
        _volume = playerVolume.clamp(0.0, 1.0);
        NativeBridge.instance.setVolume(_volume);
      }
      if (parsed.isNotEmpty) {
        _customKeyMap
          ..clear()
          ..addAll(parsed);
      }
      _safeNotify();
    } catch (_) {}
  }

  Future<void> savePlayerPreferences() async {
    try {
      final raw = await NativeBridge.instance.loadSettingsJson();
      final map = (raw != null && raw.isNotEmpty)
          ? (jsonDecode(raw) as Map<String, dynamic>)
          : <String, dynamic>{};
      map['globalAspect'] = switch (_aspect) {
        AspectMode.widescreen => 'widescreen',
        AspectMode.pixelPerfect => 'pixelPerfect',
        AspectMode.original => 'original',
      };
      map['globalFilter'] = switch (_filter) {
        FilterMode.crtScanlines => 'crtScanlines',
        FilterMode.lcdGrid => 'lcdGrid',
        FilterMode.crisp => 'crisp',
      };
      map['playerVolume'] = _volume;
      await NativeBridge.instance.saveSettingsJson(jsonEncode(map));
    } catch (_) {}
  }

  int? _buttonNameToBit(String name) {
    switch (name.trim().toUpperCase()) {
      case 'A':
        return JoypadBits.a;
      case 'B':
        return JoypadBits.b;
      case 'X':
        return JoypadBits.x;
      case 'Y':
        return JoypadBits.y;
      case 'LT':
      case 'LB':
        return JoypadBits.l;
      case 'RT':
      case 'RB':
      case 'R':
        return JoypadBits.r;
      case 'UP':
        return JoypadBits.up;
      case 'DOWN':
        return JoypadBits.down;
      case 'LEFT':
        return JoypadBits.left;
      case 'RIGHT':
        return JoypadBits.right;
      case 'START':
        return JoypadBits.start;
      case 'SELECT':
        return JoypadBits.select;
      default:
        return null;
    }
  }

  LogicalKeyboardKey? _parseBindingKey(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final parenMatch = RegExp(r'\(([^()]+)\)').allMatches(trimmed).lastOrNull;
    final token = (parenMatch?.group(1) ?? trimmed).trim().toUpperCase();
    if (token.length == 1) {
      final code = token.codeUnitAt(0);
      if (code >= 65 && code <= 90) {
        return LogicalKeyboardKey(token.toLowerCase().codeUnitAt(0));
      }
      if (code >= 48 && code <= 57) {
        return LogicalKeyboardKey(code);
      }
    }
    switch (token) {
      case 'ENTER':
      case 'RETURN':
        return LogicalKeyboardKey.enter;
      case 'SPACE':
      case 'ESPAÇO':
        return LogicalKeyboardKey.space;
      case 'SHIFT':
      case 'RSHIFT':
        return LogicalKeyboardKey.shiftRight;
      case 'LSHIFT':
        return LogicalKeyboardKey.shiftLeft;
      case 'TAB':
        return LogicalKeyboardKey.tab;
      case 'BACKSPACE':
        return LogicalKeyboardKey.backspace;
      case 'UP':
      case 'ARROWUP':
        return LogicalKeyboardKey.arrowUp;
      case 'DOWN':
      case 'ARROWDOWN':
        return LogicalKeyboardKey.arrowDown;
      case 'LEFT':
      case 'ARROWLEFT':
        return LogicalKeyboardKey.arrowLeft;
      case 'RIGHT':
      case 'ARROWRIGHT':
        return LogicalKeyboardKey.arrowRight;
      default:
        return null;
    }
  }

  void setButton(int bit, bool pressed) {
    final next = pressed ? (_inputBitmask | bit) : (_inputBitmask & ~bit);
    if (next != _inputBitmask) {
      _inputBitmask = next;
      NativeBridge.instance.sendInput(0, _inputBitmask);
    }
  }

  bool handleGameplayKey(KeyEvent event, {required bool showMenu}) {
    final pressed = event is KeyDownEvent || event is KeyRepeatEvent;
    final released = event is KeyUpEvent;
    if (!pressed && !released) return false;

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.f7 && event is KeyDownEvent) {
      triggerShakeOrTouch();
      return true;
    }
    if (key == LogicalKeyboardKey.backspace &&
        !showMenu &&
        !_paused &&
        pressed &&
        !_customKeyMap.containsKey(LogicalKeyboardKey.backspace)) {
      final rewound = NativeBridge.instance.rewindStep();
      showToast(rewound ? 'Rewind' : 'Rewind indisponível');
      return true;
    }

    final customBit = _customKeyMap[key];
    if (customBit != null) {
      setButton(customBit, pressed);
      return true;
    }

    if (coreId == 'ue_wiiu' && key == LogicalKeyboardKey.f6) {
      setButton(JoypadBits.select | (1 << 15), pressed);
      return true;
    } else if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.keyW) {
      setButton(JoypadBits.up, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.keyS) {
      setButton(JoypadBits.down, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.keyA) {
      setButton(JoypadBits.left, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.keyD) {
      setButton(JoypadBits.right, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.keyZ) {
      setButton(JoypadBits.b, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.keyX) {
      setButton(JoypadBits.a, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.keyC) {
      setButton(JoypadBits.y, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.keyV) {
      setButton(JoypadBits.x, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.keyQ) {
      setButton(JoypadBits.l, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.keyE) {
      setButton(JoypadBits.r, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.enter) {
      setButton(JoypadBits.start, pressed);
      return true;
    } else if (key == LogicalKeyboardKey.shiftRight) {
      setButton(JoypadBits.select, pressed);
      return true;
    }
    return false;
  }

  /// Updates continuous Stylus / Touchscreen pointer state (`x, y` in `-32767..+32767`).
  void setPointer(bool pressed, int x, int y) {
    NativeBridge.instance.setPointer(pressed: pressed, x: x, y: y);
  }

  /// Toggles DS/3DS Lid (Hinge) via `RETRO_DEVICE_ID_JOYPAD_L2`.
  void setLidClosed(bool closed) {
    setButton(JoypadBits.l2, closed);
  }

  /// Holds/releases DS/3DS Microphone blow noise via `RETRO_DEVICE_ID_JOYPAD_L3`.
  void setMicBlow(bool active) {
    setButton(JoypadBits.l3, active);
  }

  /// Polls connected controller state and menu combo shortcuts (Select+Start / L3+R3).
  void pollGamepadShortcuts({
    required bool showMenu,
    required VoidCallback onToggleMenu,
    required VoidCallback onCloseMenu,
    required FocusScopeNode menuFocusScope,
    VoidCallback? onSwapDualScreen,
  }) {
    if (_disposed) return;
    _controllerPollCounter++;
    if (_controllerPollCounter >= 40) {
      _controllerPollCounter = 0;
      final connected = NativeBridge.instance.listInputDevices().isNotEmpty;
      if (connected != _physicalControllerConnected) {
        _physicalControllerConnected = connected;
        _safeNotify();
      }
    }

    final state = NativeBridge.instance.pollUiGamepad();
    final selectStart = ((state & (1 << 2)) != 0) && ((state & (1 << 3)) != 0);
    final l3R3 = ((state & (1 << 14)) != 0) && ((state & (1 << 15)) != 0);
    final comboNow = selectStart || l3R3;

    if (comboNow && !_comboHeld) {
      _comboHeld = true;
      _prevPadState = state;
      onToggleMenu();
      return;
    }
    if (!comboNow) {
      _comboHeld = false;
    }
    if (!showMenu) {
      final r3Edge = ((state & JoypadBits.r3) != 0) &&
          ((_prevPadState & JoypadBits.r3) == 0);
      if (r3Edge && !comboNow && onSwapDualScreen != null) {
        onSwapDualScreen();
      }
      _prevPadState = state;
      return;
    }

    bool edge(int bit) =>
        ((state & (1 << bit)) != 0) && ((_prevPadState & (1 << bit)) == 0);
    final up = edge(4);
    final down = edge(5);
    final left = edge(6);
    final right = edge(7);
    final confirm = edge(0);
    final back = edge(8);
    _prevPadState = state;

    if (back) {
      onCloseMenu();
      return;
    }
    if (confirm) {
      final ctx = FocusManager.instance.primaryFocus?.context;
      if (ctx != null) Actions.maybeInvoke(ctx, const ActivateIntent());
      return;
    }
    if (up) menuFocusScope.previousFocus();
    if (down) menuFocusScope.nextFocus();
    if (left) menuFocusScope.focusInDirection(TraversalDirection.left);
    if (right) menuFocusScope.focusInDirection(TraversalDirection.right);
  }
}
