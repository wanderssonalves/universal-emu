import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:universal_emu/core/bridge/native_bridge.dart';
import 'package:universal_emu/core/theme/app_theme.dart';
import 'package:universal_emu/features/cores/cores_screen.dart';
import 'package:universal_emu/features/library/library_screen.dart';

/// Fake in-memory bridge for deterministic widget and unit tests without FFI.
class FakeNativeBridge {
  bool available;
  bool rewindEnabled;
  int rewindStepsTaken = 0;
  double fastForwardMultiplier = 1.0;
  double volume = 1.0;
  bool importSavesZipResult;
  SaveStateResult saveStateResult;
  SaveStateResult loadStateResult;
  final List<String> importedSaveZips = <String>[];

  FakeNativeBridge({
    this.available = true,
    this.rewindEnabled = true,
    this.importSavesZipResult = true,
    this.saveStateResult = const SaveStateResult(
      status: SaveStateStatus.ok,
      sessionId: 1,
      opId: 1,
      message: '',
    ),
    this.loadStateResult = const SaveStateResult(
      status: SaveStateStatus.ok,
      sessionId: 1,
      opId: 2,
      message: '',
    ),
  });

  bool rewindStep() {
    if (!available || !rewindEnabled) return false;
    rewindStepsTaken++;
    return true;
  }

  bool setRewindEnabled(bool enabled) {
    if (!available) return false;
    rewindEnabled = enabled;
    return true;
  }

  void setFastForward(double multiplier) {
    fastForwardMultiplier = multiplier;
  }

  void setVolume(double value) {
    volume = value;
  }

  Future<bool> importSavesZip(String zipPath) async {
    importedSaveZips.add(zipPath);
    return importSavesZipResult;
  }

  Future<SaveStateResult> saveStateConfirmed(
    String path, {
    int expectedSessionId = 0,
  }) async =>
      saveStateResult;

  Future<SaveStateResult> loadStateConfirmed(
    String path, {
    int expectedSessionId = 0,
  }) async =>
      loadStateResult;
}

/// Shared fixtures and viewport helpers for responsive widget tests.
class TestFixtures {
  TestFixtures._();

  static const Size desktopViewport = Size(1280, 720);
  static const Size mobileViewport = Size(360, 800);

  static const List<CoreItem> sampleCores = <CoreItem>[
    CoreItem(
      id: 'mgba',
      name: 'mGBA',
      system: 'Game Boy Advance',
      extensions: ['gba'],
      requiresBios: false,
      version: 'v0.10.5',
    ),
    CoreItem(
      id: 'snes9x',
      name: 'Snes9x',
      system: 'Super Nintendo',
      extensions: ['sfc', 'smc'],
      requiresBios: false,
      version: 'v1.62',
    ),
    CoreItem(
      id: 'pcsx_rearmed',
      name: 'PCSX ReARMed',
      system: 'PlayStation 1',
      extensions: ['chd', 'cue', 'bin'],
      requiresBios: true,
      version: 'r23',
    ),
    CoreItem(
      id: 'melonds',
      name: 'melonDS',
      system: 'Nintendo DS',
      extensions: ['nds'],
      requiresBios: false,
      version: 'v0.9.5',
    ),
  ];

  static const List<GameItem> sampleGames = <GameItem>[
    GameItem(
      id: 'g1',
      title: 'Pokemon Emerald Version (PT-BR)',
      system: 'Game Boy Advance',
      coreId: 'mgba',
      coreName: 'mGBA',
      romPath: '/fake/emerald.gba',
      genre: 'RPG',
      playSeconds: 7200,
      accent: Color(0xFF4F6EF7),
      favorite: true,
    ),
    GameItem(
      id: 'g2',
      title: 'Super Mario World',
      system: 'Super Nintendo',
      coreId: 'snes9x',
      coreName: 'Snes9x',
      romPath: '/fake/smw.sfc',
      genre: 'Plataforma',
      playSeconds: 1800,
      accent: Color(0xFF8B5CF6),
    ),
    GameItem(
      id: 'g3',
      title: 'Final Fantasy VII',
      system: 'PlayStation 1',
      coreId: 'pcsx_rearmed',
      coreName: 'PCSX ReARMed',
      romPath: '/fake/ff7.m3u',
      genre: 'JRPG',
      playSeconds: 36000,
      discs: ['Disco 1', 'Disco 2', 'Disco 3'],
      accent: Color(0xFF10B981),
    ),
  ];

  /// Pumps [child] inside a dark-themed [MaterialApp] at [size] and collects
  /// any [FlutterError] (including RenderFlex overflow errors).
  static Future<List<String>> pumpAtViewport(
    WidgetTester tester,
    Widget child, {
    required Size size,
    bool wrapInScaffold = true,
  }) async {
    final errors = <String>[];
    final prevHandler = FlutterError.onError;
    FlutterError.onError = (details) {
      errors.add(details.exceptionAsString());
    };
    try {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: wrapInScaffold ? Scaffold(body: child) : child,
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
    } finally {
      FlutterError.onError = prevHandler;
    }
    return errors;
  }
}
