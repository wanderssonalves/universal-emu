import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/bridge/native_bridge.dart';
import 'core/profile/player_profile.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/console_branding.dart';
import 'core/widgets/app_layout.dart';
import 'features/cores/cores_screen.dart';
import 'features/home/home_screen.dart';
import 'features/library/game_detail_screen.dart';
import 'features/library/library_persistence.dart';
import 'features/library/library_screen.dart';
import 'features/library/rom_archive.dart';
import 'features/library/rom_inspector.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/player/player_screen.dart';
import 'features/profile/profile_screen.dart';
import 'features/settings/settings_screen.dart';

void main() {
  runApp(const UniversalEmuApp());
}

class UniversalEmuApp extends StatelessWidget {
  const UniversalEmuApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Universal_Emu',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: const HomeShell(),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final TextEditingController _searchController = TextEditingController();
  final FocusScopeNode _rootFocusScope = FocusScopeNode();
  AppSection _section = AppSection.home;
  String _searchQuery = '';
  bool _isGridView = true;
  String _selectedCategory = 'Todos';
  int _settingsTab = 1; // Pastas & BIOS como aba principal de referência
  String _catalogJson = '';
  Map<String, String> _standaloneExes = <String, String>{};

  static const _catalog = <CoreItem>[
    CoreItem(id: 'fceumm', name: 'FCEUmm', system: 'NES', extensions: ['nes', 'fds'], requiresBios: false, version: 'v1.0.3'),
    CoreItem(id: 'snes9x', name: 'Snes9x', system: 'Super Nintendo', extensions: ['sfc', 'smc'], requiresBios: false, version: 'v1.62'),
    CoreItem(id: 'mgba', name: 'mGBA', system: 'Game Boy Advance', extensions: ['gba'], requiresBios: false, version: 'v0.10.5'),
    CoreItem(id: 'mupen64plus_next', name: 'Mupen64Plus-Next', system: 'Nintendo 64', extensions: ['z64', 'n64', 'v64'], requiresBios: false, version: 'v2.5.0'),
    CoreItem(id: 'melonds', name: 'melonDS', system: 'Nintendo DS', extensions: ['nds', 'dsi'], requiresBios: false, version: 'v0.9.5'),
    CoreItem(id: 'pcsx_rearmed', name: 'PCSX-ReARMed (HLE)', system: 'PlayStation 1', extensions: ['chd', 'cue', 'bin', 'm3u'], requiresBios: false, version: 'v1.0.0'),
    CoreItem(id: 'gambatte', name: 'Gambatte', system: 'Game Boy / Color', extensions: ['gb', 'gbc'], requiresBios: false, version: 'v0.5.0'),
    CoreItem(id: 'citra', name: 'Citra / Azahar', system: 'Nintendo 3DS', extensions: ['3ds', 'cia', 'cci'], requiresBios: false, version: 'v2.1.0'),
    CoreItem(id: 'dolphin', name: 'Dolphin', system: 'GameCube / Wii', extensions: ['rvz', 'gcm', 'wbfs'], requiresBios: false, version: 'v5.0'),
    CoreItem(id: 'genesis_plus_gx', name: 'Genesis Plus GX', system: 'Mega Drive / Master System', extensions: ['md', 'gen', 'sms', 'gg'], requiresBios: false, version: 'v1.7.4'),
    CoreItem(id: 'picodrive', name: 'PicoDrive', system: 'Sega 32X', extensions: ['32x'], requiresBios: false, version: 'v1.99'),
    CoreItem(id: 'mednafen_saturn', name: 'Beetle Saturn', system: 'Sega Saturn', extensions: ['ccd'], requiresBios: true, version: 'v1.32'),
    CoreItem(id: 'flycast', name: 'Flycast', system: 'Sega Dreamcast', extensions: ['cdi', 'gdi'], requiresBios: false, version: 'v2.3'),
    CoreItem(id: 'pcsx2', name: 'LRPS2 / PCSX2', system: 'PlayStation 2', extensions: ['gz'], requiresBios: true, version: 'v2.0'),
    CoreItem(id: 'ppsspp', name: 'PPSSPP', system: 'PlayStation Portable (PSP)', extensions: ['iso', 'cso', 'pbp'], requiresBios: false, version: 'v1.17'),
    CoreItem(id: 'stella', name: 'Stella', system: 'Atari 2600', extensions: ['a26'], requiresBios: false, version: 'v6.7'),
    CoreItem(id: 'prosystem', name: 'ProSystem', system: 'Atari 7800', extensions: ['a78'], requiresBios: false, version: 'v1.3'),
    CoreItem(id: 'mednafen_ngp', name: 'Beetle NeoPop', system: 'Neo Geo Pocket / Color', extensions: ['ngp', 'ngc'], requiresBios: false, version: 'v1.29'),
    CoreItem(id: 'mednafen_vb', name: 'Beetle VB', system: 'Virtual Boy', extensions: ['vb', 'vboy'], requiresBios: false, version: 'v1.29'),
    CoreItem(id: 'ue_ps3', name: 'RPCS3', system: 'PlayStation 3', extensions: ['iso', 'pkg', 'bin', 'sfo', 'sfb', 'self', 'elf'], requiresBios: true, version: 'libretro'),
    CoreItem(id: 'ue_vita', name: 'Vita3K', system: 'PlayStation Vita', extensions: ['vpk', 'zip', 'pkg', 'bin'], requiresBios: true, version: 'libretro'),
    CoreItem(id: 'ue_wiiu', name: 'Cemu', system: 'Wii U', extensions: ['wua', 'wux', 'wud', 'rpx', 'tmd'], requiresBios: false, version: 'libretro'),
    CoreItem(id: 'ue_switch', name: 'Universal Switch', system: 'Nintendo Switch', extensions: ['nro', 'nsp', 'xci', 'nca'], requiresBios: true, version: 'libretro'),
  ];

  final Set<String> _readyCoreIds = <String>{};
  final List<GameItem> _games = <GameItem>[];
  bool _controllerConnected = false;
  bool _quickMenuOpen = false;
  Color? _ambientColor;
  String? _ambientCoverPath;
  Timer? _gamepadTimer;
  int _prevGamepadState = 0;
  DateTime? _dirHoldStart;
  DateTime? _lastDirRepeat;
  int _heldDirBits = 0;

  bool _importing = false;
  bool _showOnboarding = false;

  Set<String> get _allAllowedExtensions => CatalogExtensions.derive(
        catalogJson: _catalogJson,
        fallbackCatalog: _catalog,
      )..addAll(RomInspector.archiveExtensions);

  static const MethodChannel _dropChannel =
      MethodChannel('universal_emu/drop');
  static const MethodChannel _windowChannel =
      MethodChannel('universal_emu/window');

  @override
  void initState() {
    super.initState();
    _initData();
    _gamepadTimer =
        Timer.periodic(const Duration(milliseconds: 25), _pollGamepad);
    _dropChannel.setMethodCallHandler((call) async {
      if (call.method == 'onFilesDropped') {
        final raw = call.arguments as List<dynamic>?;
        if (raw != null && raw.isNotEmpty) {
          final paths = raw.map((e) => e.toString()).toList();
          await _importPaths(paths);
        }
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusFirst();
    });
  }

  @override
  void dispose() {
    _dropChannel.setMethodCallHandler(null);
    _gamepadTimer?.cancel();
    _rootFocusScope.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _pollGamepad(Timer _) {
    if (!mounted) return;
    final state = NativeBridge.instance.pollUiGamepad();
    final connected = (state & (1 << 31)) != 0;
    if (connected != _controllerConnected) {
      setState(() => _controllerConnected = connected);
    }

    // Não intercepta navegação da UI enquanto PlayerScreen estiver aberto.
    // Em rotas empilhadas como GameDetailScreen e diálogos, continua navegando!
    if (PlayerScreen.isActive) {
      _prevGamepadState = state;
      return;
    }

    final isRootRoute = ModalRoute.of(context)?.isCurrent ?? true;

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
    final backEdge = edge(8);    // East: Xbox B / PS Círculo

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
        setState(() => _quickMenuOpen = !_quickMenuOpen);
      } else {
        GameDetailScreen.activeStartPlay?.call();
      }
      return;
    }
    if (selectEdge && isRootRoute) {
      final next = (_section.index + 1) % AppSection.values.length;
      setState(() {
        _quickMenuOpen = false;
        _section = AppSection.values[next];
      });
      return;
    }
    if (l1Edge) {
      if (isRootRoute) {
        _cycleTabs(-1);
      } else {
        GameDetailScreen.activeCycleTab?.call(-1);
      }
    }
    if (r1Edge) {
      if (isRootRoute) {
        _cycleTabs(1);
      } else {
        GameDetailScreen.activeCycleTab?.call(1);
      }
    }
    if (upEdge || repeatDir(4)) _moveFocus(TraversalDirection.up);
    if (downEdge || repeatDir(5)) _moveFocus(TraversalDirection.down);
    if (leftEdge || repeatDir(6)) _moveFocus(TraversalDirection.left);
    if (rightEdge || repeatDir(7)) _moveFocus(TraversalDirection.right);
    if (confirmEdge) _activateFocused();
    if (backEdge) _navigateBack();
  }

  FocusScopeNode get _activeFocusScope {
    final primary = FocusManager.instance.primaryFocus;
    if (primary is FocusScopeNode) return primary;
    return primary?.enclosingScope ?? _rootFocusScope;
  }

  /// Move o foco para o primeiro item navegável da rota ativa quando nada está focado.
  void _focusFirst() {
    final scope = _activeFocusScope;
    if (scope.hasFocus || scope.hasPrimaryFocus) {
      scope.nextFocus();
    } else {
      scope.requestFocus();
      scope.nextFocus();
    }
  }

  void _activateFocused() {
    final primary = FocusManager.instance.primaryFocus;
    if (primary == null ||
        primary == _rootFocusScope ||
        primary is FocusScopeNode) {
      _focusFirst();
      return;
    }
    final ctx = primary.context;
    if (ctx != null) {
      Actions.maybeInvoke(ctx, const ActivateIntent());
    }
  }

  void _navigateBack() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.maybePop();
      return;
    }
    if (_quickMenuOpen) {
      setState(() => _quickMenuOpen = false);
      return;
    }
    if (_section != AppSection.library) {
      setState(() => _section = AppSection.library);
      return;
    }
  }

  /// Verdadeiro quando o foco está dentro de um campo de texto. Nesse caso os
  /// atalhos de navegação não podem interceptar setas/Enter/espaço.
  bool get _isEditingText {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText ||
        ctx.findAncestorStateOfType<EditableTextState>() != null;
  }

  KeyEventResult _handleRootKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (_isEditingText) return KeyEventResult.ignored;

    final key = event.logicalKey;

    if (key == LogicalKeyboardKey.bracketLeft) {
      _cycleTabs(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.bracketRight) {
      _cycleTabs(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.f11) {
      _windowChannel.invokeMethod<bool>('toggleFullscreen');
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
      _moveFocus(direction);
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space) {
      _activateFocused();
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.escape ||
        key == LogicalKeyboardKey.backspace) {
      _navigateBack();
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  void _moveFocus(TraversalDirection dir) {
    final primary = FocusManager.instance.primaryFocus;
    final scope = _activeFocusScope;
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

  void _autoDetectHeavyStandaloneExes() {
    if (kIsWeb || !Platform.isWindows) return;
    final sep = Platform.pathSeparator;
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final userProfile = Platform.environment['USERPROFILE'] ?? '';
    final candidates = <String, List<String>>{
      'ue_switch': [
        '$exeDir${sep}emulators${sep}ryujinx${sep}Ryujinx.exe',
        '$exeDir${sep}emulators${sep}eden${sep}eden.exe',
        if (userProfile.isNotEmpty)
          '$userProfile${sep}Downloads${sep}Pokemon_Emulacao${sep}01_Emuladores${sep}04_Switch_Ryujinx${sep}Ryujinx.exe',
      ],
      'ue_wiiu': [
        '$exeDir${sep}emulators${sep}cemu${sep}Cemu.exe',
        if (userProfile.isNotEmpty)
          '$userProfile${sep}Downloads${sep}UniversalEmu_Emuladores${sep}Cemu${sep}Cemu_2.6${sep}Cemu.exe',
      ],
      'ue_vita': [
        '$exeDir${sep}emulators${sep}vita3k${sep}Vita3K.exe',
        if (userProfile.isNotEmpty)
          '$userProfile${sep}Downloads${sep}UniversalEmu_Emuladores${sep}Vita3K${sep}Vita3K.exe',
      ],
      'ue_ps3': [
        '$exeDir${sep}emulators${sep}rpcs3${sep}rpcs3.exe',
        if (userProfile.isNotEmpty)
          '$userProfile${sep}Downloads${sep}UniversalEmu_Emuladores${sep}RPCS3${sep}rpcs3.exe',
      ],
    };

    for (final entry in candidates.entries) {
      final existing = _standaloneExes[entry.key];
      if (existing != null && existing.isNotEmpty && File(existing).existsSync()) {
        continue;
      }
      for (final path in entry.value) {
        if (File(path).existsSync()) {
          _standaloneExes[entry.key] = path;
          break;
        }
      }
    }
  }

  Future<void> _initData() async {
    await NativeBridge.instance.initPlatformStorage();
    try {
      _catalogJson = await rootBundle.loadString('assets/cores_catalog.json');
    } catch (_) {}

    await PlayerProfileStore.instance.load();

    final installed = <String>{};
    for (final c in _catalog) {
      if (NativeBridge.instance.isCoreInstalled(c.id)) {
        installed.add(c.id);
      }
    }

    bool onboardingDone = false;
    final settingsRaw = await NativeBridge.instance.loadSettingsJson();
    if (settingsRaw != null && settingsRaw.isNotEmpty) {
      try {
        final map = jsonDecode(settingsRaw) as Map<String, dynamic>;
        onboardingDone = (map['onboardingCompleted'] as bool?) ?? false;
        final standalones =
            (map['standaloneExes'] as Map<String, dynamic>?)?.map(
                  (k, v) => MapEntry(k, v.toString()),
                ) ??
                {};
        _standaloneExes = Map<String, String>.from(standalones);
        NativeBridge.instance.setHwAccel((map['hwAccelN64Psp'] as bool?) ?? false);
        final coreRes = map['coreResolutions'];
        if (coreRes is Map) {
          coreRes.forEach((k, v) {
            if (v is num) {
              NativeBridge.instance.setCoreResolution(k.toString(), v.toInt().clamp(1, 3));
            }
          });
        }
      } catch (_) {}
    }

    if (!onboardingDone && mounted) {
      setState(() => _showOnboarding = true);
    }

    _autoDetectHeavyStandaloneExes();

    final savedJson = await NativeBridge.instance.loadLibraryJson();
    final loadResult = await LibraryPersistence.loadFromJson(
      savedJson,
      dataRootDir: NativeBridge.instance.dataRootDir,
    );
    final loadedGames = loadResult.games;

    if (mounted) {
      setState(() {
        _readyCoreIds
          ..clear()
          ..addAll(installed);
        _games
          ..clear()
          ..addAll(loadedGames);
      });
      if (loadResult.status == LibraryLoadStatus.corrupt) {
        final backupInfo = loadResult.backupPath != null
            ? ' Backup preservado em ${loadResult.backupPath}.'
            : '';
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 8),
              content: Text(
                'library.json estava corrompido e não foi sobrescrito.$backupInfo',
              ),
            ),
          );
        });
      }
      // Busca automaticamente capas que ainda estiverem faltando em jogos locais já salvos
      final missingCovers =
          loadedGames.where((g) => g.romPath != null && g.coverPath == null).toList();
      if (missingCovers.isNotEmpty) {
        _fetchCoversInBackground(missingCovers);
      }
      _syncLibraryMilestones();
    }
  }

  void _syncLibraryMilestones() {
    final realGames = _games.where((g) => g.romPath != null).toList();
    final systems = realGames.map((g) => g.system).toSet();
    final totalSecs = realGames.fold<int>(0, (sum, g) => sum + g.playSeconds);
    PlayerProfileStore.instance.checkLibraryMilestones(
      realGamesCount: realGames.length,
      uniqueSystemsCount: systems.length,
      totalPlaySeconds: totalSecs,
    );
  }

  Future<void> _persistGames() async {
    final realGames = _games.where((g) => g.romPath != null).toList();
    final encoded = jsonEncode(realGames.map((g) => g.toJson()).toList());
    await NativeBridge.instance.saveLibraryJson(encoded);
  }

  Future<CoreItem?> _detectCoreForFile(String path, RomInspection inspection) async {
    final ext = RomInspector.extension(path);
    if (inspection.coreId != null) {
      return _catalog.firstWhere((core) => core.id == inspection.coreId);
    }
    final extensionsByCore = <String, Set<String>>{};
    final catalogData = _catalogJson.isEmpty ? null : jsonDecode(_catalogJson);
    if (catalogData is Map && catalogData['cores'] is List) {
      for (final entry in catalogData['cores'] as List) {
        if (entry is Map && entry['id'] is String && entry['extensions'] is List) {
          extensionsByCore[entry['id'] as String] =
              (entry['extensions'] as List).whereType<String>().toSet();
        }
      }
    }
    final matches = _catalog.where((core) => core.extensions.contains(ext) ||
        (extensionsByCore[core.id]?.contains(ext) ?? false)).toList();
    if (matches.isEmpty || !mounted) return null;
    if (matches.length == 1) return matches.single;
    return showDialog<CoreItem>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: Text('Console de ${_cleanTitleFromPath(path)}'),
        children: [
          for (final core in matches)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, core),
              child: Text(core.system == 'Nintendo Switch' ? core.name : core.system),
            ),
        ],
      ),
    );
  }

  String _cleanTitleFromPath(String path) {
    final sep = path.replaceAll('/', '\\');
    final components = sep.split('\\');
    final fileName = components.last;
    if (fileName.toLowerCase() == 'title.tmd' && components.length > 1) {
      final package = components[components.length - 2];
      return package
          .split(RegExp(r'\.(?:USA|EUR|JPN|KOR)\.', caseSensitive: false))
          .first
          .replaceAll(RegExp(r'[._]'), ' ')
          .trim();
    }
    final dot = fileName.lastIndexOf('.');
    final stem = dot > 0 ? fileName.substring(0, dot) : fileName;
    return stem.replaceAll('_', ' ').trim();
  }

  Future<void> _fetchCoversInBackground(List<GameItem> games) async {
    for (final game in games) {
      if (game.coverPath != null) continue;
      final cover = await NativeBridge.instance.fetchCover(
        game.system,
        game.title,
        game.id,
      );
      if (cover != null && mounted) {
        final idx = _games.indexWhere((g) => g.id == game.id);
        if (idx >= 0) {
          setState(() => _games[idx] = _games[idx].copyWith(coverPath: cover));
          await _persistGames();
        }
      }
    }
  }

  Future<int> _importPaths(List<String> paths) async {
    if (paths.isEmpty || _importing) return 0;
    _importing = true;
    try {
      return await _addImportPaths(paths);
    } finally {
      _importing = false;
    }
  }

  Future<int> _addImportPaths(List<String> paths) async {
    final skipped = <String>[];
    final inspected = <String, RomInspection>{};
    final trackPaths = <String>{};
    final extensions = _allAllowedExtensions;
    final storage = Directory('${NativeBridge.instance.dataRootDir}'
        '${Platform.pathSeparator}roms${Platform.pathSeparator}imported');

    Future<void> collect(String path) async {
      if (!extensions.contains(RomInspector.extension(path)) ||
          RomInspector.isSupportFile(path)) return;
      try {
        final inspection = await RomInspector.inspect(path);
        inspected[path] = inspection;
        for (final track in inspection.tracks) {
          trackPaths.add(await RomInspector.pathKey(track.path));
        }
      } on FormatException catch (error) {
        skipped.add('${RomInspector.fileName(path)}: ${error.message}');
      } on FileSystemException {
        skipped.add('${RomInspector.fileName(path)}: arquivo indisponível.');
      }
    }

    final uniquePaths = paths.toSet().toList();
    for (var i = 0; i < uniquePaths.length; i++) {
      if (!mounted) return 0;
      final path = uniquePaths[i];
      if (!RomInspector.archiveExtensions.contains(RomInspector.extension(path)) ||
          RomInspector.isSupportFile(path)) {
        await collect(path);
        continue;
      }

      final extraction = RomArchiveExtraction();
      final messenger = ScaffoldMessenger.of(context);
      messenger.removeCurrentSnackBar();
      final progress = messenger.showSnackBar(SnackBar(
        duration: const Duration(days: 1),
        content: Row(children: [
          const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 12),
          Expanded(child: Text('Extraindo ${i + 1}/${uniquePaths.length} · '
              '${RomInspector.fileName(path)}')),
        ]),
        action: SnackBarAction(label: 'Cancelar', onPressed: extraction.cancel),
      ));
      try {
        final before = inspected.length;
        final folder = await extraction.extract(path, storage);
        final extracted = await folder.list(recursive: true, followLinks: false)
            .where((entry) => entry is File).map((entry) => entry.path).toList();
        final hasVitaManifest = extracted.any((file) => file.replaceAll('\\', '/')
            .toLowerCase().endsWith('/sce_sys/param.sfo'));
        if (hasVitaManifest && RomInspector.extension(path) == 'zip') {
          inspected[path] = const RomInspection(coreId: 'ue_vita');
          continue;
        }
        for (final file in extracted) {
          if (RomInspector.archiveExtensions.contains(RomInspector.extension(file))) continue;
          await collect(file);
        }
        if (inspected.length == before) {
          final hasWiiUContents = extracted.any((file) =>
              const {'app', 'h3'}.contains(RomInspector.extension(file)));
          final reason = hasWiiUContents
              ? 'Pacote Wii U de instalação .app/.h3 sem title.tmd válido. Importe o pacote completo ou um arquivo .wua, .wud, .wux ou .rpx.'
              : 'Nenhum jogo reconhecido no pacote.';
          skipped.add('${RomInspector.fileName(path)}: $reason');
        }
      } on RomArchiveCancelled {
        break;
      } on FormatException catch (error) {
        skipped.add('${RomInspector.fileName(path)}: ${error.message}');
      } on FileSystemException {
        skipped.add('${RomInspector.fileName(path)}: verifique o espaço livre e as permissões.');
      } finally {
        if (mounted) progress.close();
      }
    }

    final existingPaths = <String>{};
    final pathsByName = <String, List<String>>{};
    Future<void> recordPath(String path, [String? key]) async {
      existingPaths.add(key ?? await RomInspector.pathKey(path));
      final name = RomInspector.fileName(path).toLowerCase();
      (pathsByName[name] ??= []).add(path);
    }

    for (final game in _games) {
      if (game.romPath case final String path) await recordPath(path);
    }
    final added = <GameItem>[];
    for (final entry in inspected.entries) {
      final path = entry.key;
      final key = await RomInspector.pathKey(path);
      if (trackPaths.contains(key) || existingPaths.contains(key)) continue;
      final name = RomInspector.fileName(path).toLowerCase();
      var duplicate = false;
      for (final previous in pathsByName[name] ?? const <String>[]) {
        if (!await RomInspector.sameContent(path, previous)) continue;
        // A byte-identical descriptor may point at different data tracks.
        if (entry.value.tracks.isNotEmpty) {
          try {
            final original = await RomInspector.inspect(previous);
            if (original.tracks.length != entry.value.tracks.length) continue;
            var matchingTracks = true;
            for (var i = 0; i < original.tracks.length; i++) {
              if (!await RomInspector.sameContent(
                  original.tracks[i].path, entry.value.tracks[i].path)) {
                matchingTracks = false;
                break;
              }
            }
            if (!matchingTracks) continue;
          } on Exception {
            continue;
          }
        }
        duplicate = true;
        break;
      }
      if (duplicate) continue;
      final core = await _detectCoreForFile(path, entry.value);
      if (!mounted) return 0;
      if (core == null) continue;
      await recordPath(path, key);
      final brand = ConsoleBranding.of(core.id);
      final title = _cleanTitleFromPath(path);
      final id = 'rom-${path.hashCode.abs()}';
      added.add(
        GameItem(
          id: id,
          title: title,
          system: core.system,
          coreId: core.id,
          coreName: core.name,
          romPath: path,
          coverPath: null,
          genre: brand.deviceCode,
          accent: brand.primary,
        ),
      );
    }

    if (!mounted) return 0;
    if (added.isNotEmpty) {
      setState(() {
        _games.removeWhere((g) => g.romPath == null);
        _games.insertAll(0, added.reversed);
      });
      // Busca capas em segundo plano sem travar a exibição dos jogos na biblioteca
      unawaited(() async {
        var changed = false;
        for (final g in added) {
          try {
            final cover = await NativeBridge.instance
                .fetchCover(g.system, g.title, g.id)
                .timeout(const Duration(seconds: 8));
            if (cover != null && cover.isNotEmpty && mounted) {
              final idx = _games.indexWhere((x) => x.id == g.id);
              if (idx >= 0) {
                setState(() {
                  _games[idx] = _games[idx].copyWith(coverPath: cover);
                });
                changed = true;
              }
            }
          } catch (_) {}
        }
        if (changed) {
          await _persistGames();
        }
      }());
      await _persistGames();
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            '${added.length} jogo(s) adicionado(s).'
            '${skipped.isEmpty ? '' : ' ${skipped.length} arquivo(s) ignorado(s): ${skipped.first}'}',
          ),
        ),
      );
    }

    if (added.isNotEmpty) {
      _fetchCoversInBackground(added);
      _syncLibraryMilestones();
    }
    return added.length;
  }

  Future<int> _scanFolder(String folderPath) async {
    final paths = await NativeBridge.instance.scanFolderForRoms(
      folderPath,
      _allAllowedExtensions,
    );
    return _importPaths(paths);
  }

  Future<void> _onSessionFinished(String gameId, int addedSeconds) async {
    final idx = _games.indexWhere((g) => g.id == gameId);
    if (idx < 0) return;
    final updated = _games[idx].copyWith(
      playSeconds: _games[idx].playSeconds + addedSeconds,
    );
    setState(() {
      _games.removeAt(idx);
      _games.insert(0, updated);
    });
    await _persistGames();
    final totalSecs = _games
        .where((g) => g.romPath != null)
        .fold<int>(0, (sum, g) => sum + g.playSeconds);
    await PlayerProfileStore.instance.awardPlaytimeXp(
      addedSeconds,
      totalPlaySeconds: totalSecs,
    );
  }

  void _toggleFavorite(String gameId) {
    final idx = _games.indexWhere((g) => g.id == gameId);
    if (idx < 0) return;
    setState(() {
      _games[idx] = _games[idx].copyWith(favorite: !_games[idx].favorite);
    });
    _persistGames();
  }

  void _removeGame(String gameId) {
    setState(() {
      _games.removeWhere((g) => g.id == gameId);
    });
    _persistGames();
  }

  Future<void> _pickCustomCover(String gameId) async {
    final path = await NativeBridge.instance.pickSingleFile(
      title: 'Selecionar capa do jogo',
    );
    if (path == null || path.isEmpty || !mounted) return;
    final idx = _games.indexWhere((g) => g.id == gameId);
    if (idx < 0) return;
    setState(() {
      _games[idx] = _games[idx].copyWith(coverPath: path);
    });
    await _persistGames();
  }

  Future<bool> _ensureCoreReady(String coreId, String systemName) async {
    if (_readyCoreIds.contains(coreId)) return true;
    if (!NativeBridge.instance.isAvailable || _catalogJson.isEmpty) {
      return false;
    }

    final ok = await NativeBridge.instance.installCore(_catalogJson, coreId);
    if (ok && mounted) {
      setState(() => _readyCoreIds.add(coreId));
    }
    return ok;
  }

  Future<void> _installOrUpdateCore(String coreId) async {
    final ok = await NativeBridge.instance.installCore(_catalogJson, coreId);
    if (mounted) {
      if (ok) {
        setState(() => _readyCoreIds.add(coreId));
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            ok
                ? 'Motor $coreId instalado/atualizado com sucesso!'
                : 'Não foi possível baixar o motor $coreId.',
          ),
        ),
      );
    }
  }

  Future<void> _removeCore(String coreId) async {
    NativeBridge.instance.removeCore(coreId);
    if (mounted) {
      setState(() => _readyCoreIds.remove(coreId));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Motor $coreId removido.'),
        ),
      );
    }
  }

  Future<void> _pickAndAddRomFiles() async {
    final paths = await NativeBridge.instance.pickRomFiles(
      allowedExtensions: _allAllowedExtensions,
    );
    await _importPaths(paths);
  }

  void _cycleTabs(int delta) {
    if (_section == AppSection.library) {
      final tabs = <String>{'Todos'};
      for (final g in _games) {
        if (g.romPath != null) {
          tabs.add(g.shortSystem);
        }
      }
      final list = tabs.toList();
      final idx = list.indexOf(_selectedCategory);
      final safeIdx = idx < 0 ? 0 : idx;
      final next = (safeIdx + delta) % list.length;
      setState(() => _selectedCategory = list[next < 0 ? list.length - 1 : next]);
    } else if (_section == AppSection.settings) {
      setState(() => _settingsTab = (_settingsTab + delta) % 6);
      if (_settingsTab < 0) setState(() => _settingsTab = 5);
    }
  }

  Future<void> _completeOnboarding() async {
    setState(() => _showOnboarding = false);
    try {
      final raw = await NativeBridge.instance.loadSettingsJson();
      final map = (raw != null && raw.isNotEmpty)
          ? Map<String, dynamic>.from(jsonDecode(raw) as Map<String, dynamic>)
          : <String, dynamic>{};
      map['onboardingCompleted'] = true;
      await NativeBridge.instance.saveSettingsJson(jsonEncode(map));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_showOnboarding) {
      return OnboardingScreen(
        onComplete: _completeOnboarding,
        cores: _catalogCores,
        readyCoreIds: _readyCoreIds,
        onInstallCore: (id) async {
          final ok = await NativeBridge.instance.installCore(_catalogJson, id);
          if (ok && mounted) {
            setState(() => _readyCoreIds.add(id));
          }
          return ok;
        },
      );
    }
    final (String l1r1, String? yLabel, bool showTopbar, bool showViewToggle) =
        switch (_section) {
      AppSection.home => ('Alternar aba', 'Detalhes', true, false),
      AppSection.library => ('Alternar categoria', 'Opções', true, true),
      AppSection.engines => ('Navegar sistemas', null, true, false),
      AppSection.profile => ('Alternar seção', null, false, false),
      AppSection.settings => ('Alternar aba', 'Restaurar Padrão', false, false),
    };

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _handleRootKey,
      child: FocusScope(
        node: _rootFocusScope,
        autofocus: true,
        child: AppLayout(
          activeSection: _section,
          onSelectSection: (s) => setState(() => _section = s),
          searchController: _searchController,
          onSearchChanged: (q) => setState(() => _searchQuery = q),
          onAddGame: _pickAndAddRomFiles,
          onOpenFilters: () => _cycleTabs(1),
          isGridView: _isGridView,
          onToggleViewMode: () => setState(() => _isGridView = !_isGridView),
          showTopbar: showTopbar,
          showViewToggle: showViewToggle,
          controllerConnected: _controllerConnected,
          footerL1R1Label: l1r1,
          footerYLabel: yLabel,
          ambientColor:
              _ambientColor ?? (_games.isNotEmpty ? _games.first.accent : null),
          ambientCoverPath: _ambientCoverPath ??
              (_games.isNotEmpty ? _games.first.coverPath : null),
          quickMenuOpen: _quickMenuOpen,
          onToggleQuickMenu: () =>
              setState(() => _quickMenuOpen = !_quickMenuOpen),
          onToggleFullscreen: () =>
              _windowChannel.invokeMethod<bool>('toggleFullscreen'),
          onOpenRetroAchievements: () => setState(() {
            _section = AppSection.settings;
            _settingsTab = 3;
          }),
          child: switch (_section) {
            AppSection.home => HomeScreen(
                games: _games,
                onPlayGame: (g) => LibraryScreen.launchGame(
                  context,
                  game: g,
                  standaloneExes: _standaloneExes,
                  readyCoreIds: _readyCoreIds,
                  onEnsureCoreReady: _ensureCoreReady,
                  onSessionFinished: _onSessionFinished,
                ),
                onOpenDetails: (g) => LibraryScreen.openDetails(
                  context,
                  game: g,
                  standaloneExes: _standaloneExes,
                  readyCoreIds: _readyCoreIds,
                  onEnsureCoreReady: _ensureCoreReady,
                  onSessionFinished: _onSessionFinished,
                  onToggleFavorite: () => _toggleFavorite(g.id),
                  onPickCustomCover: () => _pickCustomCover(g.id),
                  onRemoveGame: () => _removeGame(g.id),
                ),
                onOpenLibrary: () =>
                    setState(() => _section = AppSection.library),
                onAddGame: _pickAndAddRomFiles,
                onSelectedGameChanged: (g) {
                  if (g != null &&
                      (g.accent != _ambientColor ||
                          g.coverPath != _ambientCoverPath)) {
                    setState(() {
                      _ambientColor = g.accent;
                      _ambientCoverPath = g.coverPath;
                    });
                  }
                },
              ),
            AppSection.library => LibraryScreen(
                games: _games,
                readyCoreIds: _readyCoreIds,
                standaloneExes: _standaloneExes,
                searchQuery: _searchQuery,
                isGridView: _isGridView,
                selectedCategory: _selectedCategory,
                onCategoryChanged: (c) => setState(() => _selectedCategory = c),
                onEnsureCoreReady: _ensureCoreReady,
                onSessionFinished: _onSessionFinished,
                onAddGame: _pickAndAddRomFiles,
                controllerConnected: _controllerConnected,
                onToggleFavorite: _toggleFavorite,
                onRemoveGame: _removeGame,
                onPickCustomCover: _pickCustomCover,
                onSelectedGameChanged: (g) {
                  if (g != null &&
                      (g.accent != _ambientColor ||
                          g.coverPath != _ambientCoverPath)) {
                    setState(() {
                      _ambientColor = g.accent;
                      _ambientCoverPath = g.coverPath;
                    });
                  }
                },
              ),
            AppSection.engines => CoresScreen(
                catalog: _catalog,
                installedIds: _readyCoreIds,
                searchQuery: _searchQuery,
                onInstallOrUpdate: _installOrUpdateCore,
                onRemove: _removeCore,
              ),
            AppSection.profile => ProfileScreen(
                totalGames: _games.where((g) => g.romPath != null).length,
                totalPlaySeconds: _games
                    .where((g) => g.romPath != null)
                    .fold<int>(0, (sum, g) => sum + g.playSeconds),
                onOpenRetroSettings: () => setState(() {
                  _section = AppSection.settings;
                  _settingsTab = 3;
                }),
              ),
            AppSection.settings => SettingsScreen(
                selectedTab: _settingsTab,
                onTabChanged: (t) => setState(() => _settingsTab = t),
                onScanRomFolder: _scanFolder,
                onStandaloneChanged: (map) =>
                    setState(() => _standaloneExes = map),
              ),
          },
        ),
      ),
    );
  }
}
