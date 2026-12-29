part of 'player_session_controller.dart';

/// Save-state slot management, thumbnail capture, and Quick Resume hooks for
/// [PlayerSessionController].
extension PlayerSessionSavesExtension on PlayerSessionController {
  String _joinSavePath(String fileName) {
    final sep = pathSeparatorOverride ?? Platform.pathSeparator;
    final rawDir = savesDirOverride ?? NativeBridge.instance.savesDir;
    final cleanDir = rawDir.replaceAll(RegExp(r'[/\\]+$'), '');
    if (cleanDir.isEmpty) {
      return fileName;
    }
    return '$cleanDir$sep$fileName';
  }

  String statePath(int slot) {
    final safeName = gameTitle.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return _joinSavePath('${safeName}_slot$slot.state');
  }

  String thumbPath(int slot) {
    final safeName = gameTitle.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return _joinSavePath('${safeName}_slot$slot.png');
  }

  void onAppPaused() {
    if (_emulationStarted &&
        _canSaveState &&
        _autoSaveLoad &&
        romPath != null) {
      NativeBridge.instance.saveState(statePath(0));
    }
    if (_emulationStarted && romPath != null) {
      unawaited(
        CloudSyncService.instance.syncAfterGameSaveOrExit(
          coreId: coreId,
          gameStem: gameStem,
          gameTitle: gameTitle,
        ),
      );
    }
  }

  void autoSaveQuickResume() {
    if (_autoSaveLoad &&
        _canSaveState &&
        _emulationStarted &&
        !_autoSavedOnExit &&
        romPath != null) {
      _autoSavedOnExit = true;
      NativeBridge.instance.saveState(statePath(0));
    }
  }

  String _saveStatusMessage(SaveStateResult result, {required bool isSave}) {
    final action = isSave ? 'salvar' : 'carregar';
    return switch (result.status) {
      SaveStateStatus.unsupported =>
        'Save states não são suportados por este motor. O save interno do jogo continua separado.',
      SaveStateStatus.diskError => 'Erro de disco ao $action save state.',
      SaveStateStatus.incompatibleState =>
        'Save state incompatível ou corrompido.',
      SaveStateStatus.sessionClosed => 'Sessão encerrada; operação ignorada.',
      SaveStateStatus.timeout => 'Tempo esgotado ao $action save state.',
      SaveStateStatus.coreFailed || SaveStateStatus.pending =>
        result.message.isNotEmpty
            ? 'Falha ao $action save state: ${result.message}'
            : 'Falha ao $action save state.',
      SaveStateStatus.ok => isSave ? 'Estado salvo' : 'Estado carregado',
    };
  }

  bool _isStaleSessionResponse(SaveStateResult result, int expectedSessionId) {
    if (_disposed) return true;
    if (expectedSessionId != 0 && _sessionId != expectedSessionId) return true;
    if (result.sessionId != 0 &&
        expectedSessionId != 0 &&
        result.sessionId != expectedSessionId) {
      return true;
    }
    return false;
  }

  Future<void> saveStateSlot(int slot) async {
    if (!_canSaveState) {
      showToast(
        'Save states indisponíveis neste motor. O save interno do jogo continua separado.',
      );
      return;
    }
    if (_busySlots.contains(slot)) return;

    final expectedSessionId = _sessionId;
    _busySlots.add(slot);
    _safeNotify();
    final path = statePath(slot);
    final result = onSaveStateOverride != null
        ? await onSaveStateOverride!(path, expectedSessionId)
        : await NativeBridge.instance.saveStateConfirmed(
            path,
            expectedSessionId: expectedSessionId,
          );

    if (_isStaleSessionResponse(result, expectedSessionId)) return;
    _busySlots.remove(slot);

    if (!result.isOk) {
      if (result.status == SaveStateStatus.unsupported) {
        _canSaveState = false;
      }
      _safeNotify();
      showToast(_saveStatusMessage(result, isSave: true));
      return;
    }

    _slotSavedAt[slot] = DateTime.now();
    _safeNotify();

    if (!kIsWeb && _currentFrame != null) {
      try {
        final byteData =
            await _currentFrame!.toByteData(format: ui.ImageByteFormat.png);
        if (byteData != null) {
          final file = File(thumbPath(slot));
          await file.parent.create(recursive: true);
          await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
          await FileImage(file).evict();
          if (!_disposed && _sessionId == expectedSessionId) {
            _thumbVersion++;
            _safeNotify();
          }
        }
      } catch (_) {
        // Thumbnail capture failed, but the save state itself succeeded.
      }
    }
    if (!_disposed && _sessionId == expectedSessionId) {
      showToast('Save state salvo no Slot $slot');
      if (romPath != null && CloudSyncService.instance.includeSaveStates) {
        unawaited(
          CloudSyncService.instance.syncAfterGameSaveOrExit(
            coreId: coreId,
            gameStem: gameStem,
            gameTitle: gameTitle,
          ),
        );
      }
    }
  }

  Future<void> loadStateSlot(int slot) async {
    if (!_canSaveState) {
      showToast(
        'Save states indisponíveis neste motor. O save interno do jogo continua separado.',
      );
      return;
    }
    if (_busySlots.contains(slot)) return;

    final expectedSessionId = _sessionId;
    _busySlots.add(slot);
    _safeNotify();
    final path = statePath(slot);
    final result = onLoadStateOverride != null
        ? await onLoadStateOverride!(path, expectedSessionId)
        : await NativeBridge.instance.loadStateConfirmed(
            path,
            expectedSessionId: expectedSessionId,
          );

    if (_isStaleSessionResponse(result, expectedSessionId)) return;
    _busySlots.remove(slot);

    if (!result.isOk) {
      if (result.status == SaveStateStatus.unsupported) {
        _canSaveState = false;
      }
      _safeNotify();
      showToast(_saveStatusMessage(result, isSave: false));
      return;
    }

    _safeNotify();
    showToast('Slot $slot carregado');
  }
}
