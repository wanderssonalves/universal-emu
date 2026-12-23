import 'package:flutter/widgets.dart';

/// Tracks playtime for games launched in external Android emulator apps
/// (Eden, Citron, Kenji-NX, Vita3K, Cemu, RPCSX, aPS3e, NetherSX2/AetherSX2)
/// by observing [AppLifecycleState.paused] -> [AppLifecycleState.resumed].
///
/// Sessions shorter than [minSessionSeconds] (3s) are ignored to avoid
/// false positives from cancelled launches or chooser dialogs.
///
/// Playtime persistence and XP awards are delegated to the caller's
/// [onSessionFinished] hook (such as [LibraryController.onSessionFinished])
/// so XP is never double-awarded.
class ExternalSessionTracker with WidgetsBindingObserver {
  static final ExternalSessionTracker instance = ExternalSessionTracker();

  /// Minimum elapsed seconds required before a session is reported.
  static const int minSessionSeconds = 3;

  final DateTime Function() _now;
  final void Function(String gameId, int elapsedSeconds)?
      _defaultOnSessionFinished;
  final bool _autoBindObserver;

  bool _observing = false;
  String? _activeGameId;
  DateTime? _sessionStartedAt;
  DateTime? _pausedAt;
  void Function(String gameId, int elapsedSeconds)? _sessionOnFinished;

  ExternalSessionTracker({
    DateTime Function()? now,
    void Function(String gameId, int elapsedSeconds)? onSessionFinished,
    bool autoBindObserver = true,
  })  : _now = now ?? DateTime.now,
        _defaultOnSessionFinished = onSessionFinished,
        _autoBindObserver = autoBindObserver;

  bool get isTracking => _activeGameId != null;
  String? get activeGameId => _activeGameId;

  void _ensureObserverAttached() {
    if (_observing || !_autoBindObserver) return;
    try {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    } catch (_) {
      // WidgetsBinding may not be initialized in pure unit tests.
    }
  }

  /// Starts tracking an external app session for [gameId].
  void beginSession(
    String gameId, {
    void Function(String gameId, int elapsedSeconds)? onFinished,
  }) {
    _ensureObserverAttached();
    _activeGameId = gameId;
    _sessionStartedAt = _now();
    _pausedAt = null;
    _sessionOnFinished = onFinished;
  }

  /// Cancels any active tracking session without invoking the callback.
  void cancelSession() {
    _activeGameId = null;
    _sessionStartedAt = null;
    _pausedAt = null;
    _sessionOnFinished = null;
  }

  /// Detaches the lifecycle observer and clears any active session.
  void dispose() {
    cancelSession();
    if (_observing) {
      try {
        WidgetsBinding.instance.removeObserver(this);
      } catch (_) {}
      _observing = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_activeGameId == null) return;

    if (state == AppLifecycleState.paused) {
      _pausedAt ??= _now();
      return;
    }

    if (state == AppLifecycleState.resumed) {
      final gameId = _activeGameId!;
      final start = _pausedAt ?? _sessionStartedAt;
      final callback = _sessionOnFinished ?? _defaultOnSessionFinished;

      // Clear state before invoking callback so the session fires at most once.
      cancelSession();

      if (start == null) return;
      final elapsedSeconds = _now().difference(start).inSeconds;
      if (elapsedSeconds < minSessionSeconds) return;

      callback?.call(gameId, elapsedSeconds);
    }
  }
}
