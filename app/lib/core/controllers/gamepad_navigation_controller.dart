import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../bridge/native_bridge.dart';
import '../widgets/app_layout.dart';

/// Controller responsible for UI gamepad polling, D-pad/stick focus traversal,
/// and keyboard shortcut dispatch in Big Picture / desktop shell mode.
class GamepadNavigationController extends ChangeNotifier {
  /// Set to true while an active emulation player screen is open so the UI
  /// gamepad poller does not intercept gameplay inputs.
  static bool isPlayerActive = false;

  /// Optional callback registered by a secondary route (e.g. GameDetailScreen)
  /// to cycle tabs when L1/R1 is pressed off the root route.
  static void Function(int delta)? onSecondaryCycleTab;

  /// Optional callback registered by a secondary route (e.g. GameDetailScreen)
  /// to start playback when Start is pressed off the root route.
  static VoidCallback? onSecondaryStartPlay;
  final BuildContext? Function() contextProvider;
  final VoidCallback onToggleQuickMenu;
  final VoidCallback onCycleSection;
  final ValueChanged<int> onCycleTabs;
  final bool Function() isQuickMenuOpen;
  final VoidCallback onCloseQuickMenu;
  final AppSection Function() getSection;
  final VoidCallback onSelectLibrarySection;
  final VoidCallback onToggleFullscreen;

  final FocusScopeNode rootFocusScope = FocusScopeNode();
  bool controllerConnected = false;

  Timer? _gamepadTimer;
  int _prevGamepadState = 0;
  DateTime? _dirHoldStart;
  DateTime? _lastDirRepeat;
  int _heldDirBits = 0;
  bool _disposed = false;

  GamepadNavigationController({
    required this.contextProvider,
    required this.onToggleQuickMenu,
    required this.onCycleSection,
    required this.onCycleTabs,
    required this.isQuickMenuOpen,
    required this.onCloseQuickMenu,
    required this.getSection,
    required this.onSelectLibrarySection,
    required this.onToggleFullscreen,
  });

  void start() {
    _gamepadTimer?.cancel();
    _gamepadTimer =
        Timer.periodic(const Duration(milliseconds: 25), _pollGamepad);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed && contextProvider() != null) {
        focusFirst();
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _gamepadTimer?.cancel();
    rootFocusScope.dispose();
    super.dispose();
  }

  void _pollGamepad(Timer _) {
    final ctx = contextProvider();
    if (_disposed || ctx == null) return;

    final state = NativeBridge.instance.pollUiGamepad();
    final connected = (state & (1 << 31)) != 0;
    if (connected != controllerConnected) {
      controllerConnected = connected;
      notifyListeners();
    }

    // Não intercepta navegação da UI enquanto PlayerScreen estiver aberto.
    // Em rotas empilhadas como GameDetailScreen e diálogos, continua navegando!
    if (isPlayerActive) {
      _prevGamepadState = state;
      return;
    }

    final isRootRoute = ModalRoute.of(ctx)?.isCurrent ?? true;

    bool edge(int bit) =>
        ((state & (1 << bit)) != 0) && ((_prevGamepadState & (1 << bit)) == 0);

    final l1Edge = edge(10);
    final r1Edge = edge(11);
    final selectEdge = edge(2);
    final startEdge = edge(3);
    final upEdge = edge(4);
    final downEdge = edge(5);
    final leftEdge = edge(6);
    final rightEdge = edge(7);
    final confirmEdge = edge(0); // South: Xbox A / PS Cruz
    final backEdge = edge(8); // East: Xbox B / PS Círculo

    final dirBits = state & ((1 << 4) | (1 << 5) | (1 << 6) | (1 << 7));
    final now = DateTime.now();
    bool repeatDir(int bit) {
      if ((state & (1 << bit)) == 0) return false;
      if (_dirHoldStart == null) return false;
      if (now.difference(_dirHoldStart!) < const Duration(milliseconds: 280)) {
        return false;
      }
      if (_lastDirRepeat != null &&
          now.difference(_lastDirRepeat!) < const Duration(milliseconds: 120)) {
        return false;
      }
      _lastDirRepeat = now;
      return true;
    }

    if (dirBits == 0 || dirBits != _heldDirBits) {
      _heldDirBits = dirBits;
      _dirHoldStart = dirBits != 0 ? now : null;
      _lastDirRepeat = null;
    }

    _prevGamepadState = state;

    if (startEdge) {
      if (isRootRoute) {
        onToggleQuickMenu();
      } else {
        onSecondaryStartPlay?.call();
      }
      return;
    }
    if (selectEdge && isRootRoute) {
      onCycleSection();
      return;
    }
    if (l1Edge) {
      if (isRootRoute) {
        onCycleTabs(-1);
      } else {
        onSecondaryCycleTab?.call(-1);
      }
    }
    if (r1Edge) {
      if (isRootRoute) {
        onCycleTabs(1);
      } else {
        onSecondaryCycleTab?.call(1);
      }
    }
    if (upEdge || repeatDir(4)) moveFocus(TraversalDirection.up);
    if (downEdge || repeatDir(5)) moveFocus(TraversalDirection.down);
    if (leftEdge || repeatDir(6)) moveFocus(TraversalDirection.left);
    if (rightEdge || repeatDir(7)) moveFocus(TraversalDirection.right);
    if (confirmEdge) activateFocused();
    if (backEdge) navigateBack();
  }

  FocusScopeNode get activeFocusScope {
    final primary = FocusManager.instance.primaryFocus;
    if (primary is FocusScopeNode) return primary;
    return primary?.enclosingScope ?? rootFocusScope;
  }

  /// Move o foco para o primeiro item navegável da rota ativa quando nada está focado.
  void focusFirst() {
    final scope = activeFocusScope;
    if (scope.hasFocus || scope.hasPrimaryFocus) {
      scope.nextFocus();
    } else {
      scope.requestFocus();
      scope.nextFocus();
    }
  }

  void activateFocused() {
    final primary = FocusManager.instance.primaryFocus;
    if (primary == null ||
        primary == rootFocusScope ||
        primary is FocusScopeNode) {
      focusFirst();
      return;
    }
    final ctx = primary.context;
    if (ctx != null) {
      Actions.maybeInvoke(ctx, const ActivateIntent());
    }
  }

  void navigateBack() {
    final ctx = contextProvider();
    if (ctx == null) return;
    final navigator = Navigator.of(ctx);
    if (navigator.canPop()) {
      navigator.maybePop();
      return;
    }
    if (isQuickMenuOpen()) {
      onCloseQuickMenu();
      return;
    }
    if (getSection() != AppSection.library) {
      onSelectLibrarySection();
      return;
    }
  }

  /// Verdadeiro quando o foco está dentro de um campo de texto. Nesse caso os
  /// atalhos de navegação não podem interceptar setas/Enter/espaço.
  bool get isEditingText {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText ||
        ctx.findAncestorStateOfType<EditableTextState>() != null;
  }

  KeyEventResult handleRootKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (isEditingText) return KeyEventResult.ignored;

    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.bracketLeft) {
      onCycleTabs(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.bracketRight) {
      onCycleTabs(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.f11) {
      onToggleFullscreen();
      return KeyEventResult.handled;
    }

    TraversalDirection? direction;
    if (key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.keyW) {
      direction = TraversalDirection.up;
    } else if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.keyS) {
      direction = TraversalDirection.down;
    } else if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.keyA) {
      direction = TraversalDirection.left;
    } else if (key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.keyD) {
      direction = TraversalDirection.right;
    }
    if (direction != null) {
      moveFocus(direction);
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space) {
      activateFocused();
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.escape ||
        key == LogicalKeyboardKey.backspace) {
      navigateBack();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  void moveFocus(TraversalDirection dir) {
    final primary = FocusManager.instance.primaryFocus;
    final scope = activeFocusScope;
    bool moved = false;
    if (primary != null && primary != scope && primary is! FocusScopeNode) {
      moved = primary.focusInDirection(dir);
    }
    if (!moved) {
      if (dir == TraversalDirection.left || dir == TraversalDirection.up) {
        scope.previousFocus();
      } else {
        scope.nextFocus();
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = FocusManager.instance.primaryFocus?.context;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 150),
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      }
    });
  }
}
