import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/bridge/native_bridge.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/console_branding.dart';
import 'features/cores/cores_screen.dart';
import 'features/library/library_screen.dart';
import 'features/settings/settings_screen.dart';

void main() {
  runApp(const UniversalEmuApp());
}

class UniversalEmuApp extends StatelessWidget {
  const UniversalEmuApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Universal Emu',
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
  int _selectedIndex = 0;
  String _catalogJson = '';
  Map<String, String> _standaloneExes = <String, String>{};

  static const _catalog = <CoreItem>[
    CoreItem(id: 'fceumm', name: 'FCEUmm', system: 'NES', extensions: ['nes', 'fds'], requiresBios: false),
    CoreItem(id: 'snes9x', name: 'Snes9x', system: 'Super Nintendo', extensions: ['sfc', 'smc'], requiresBios: false),
    CoreItem(id: 'gambatte', name: 'Gambatte', system: 'Game Boy / Color', extensions: ['gb', 'gbc'], requiresBios: false),
    CoreItem(id: 'mgba', name: 'mGBA', system: 'Game Boy Advance', extensions: ['gba'], requiresBios: false),
    CoreItem(id: 'mednafen_vb', name: 'Beetle VB', system: 'Virtual Boy', extensions: ['vb', 'vboy'], requiresBios: false),
    CoreItem(id: 'mupen64plus_next', name: 'Mupen64Plus-Next', system: 'Nintendo 64', extensions: ['z64', 'n64', 'v64'], requiresBios: false),
    CoreItem(id: 'melonds', name: 'melonDS', system: 'Nintendo DS', extensions: ['nds', 'dsi'], requiresBios: false),
    CoreItem(id: 'citra', name: 'Citra / Azahar', system: 'Nintendo 3DS', extensions: ['3ds', 'cia', 'cci'], requiresBios: false),
    CoreItem(id: 'dolphin', name: 'Dolphin', system: 'GameCube / Wii', extensions: ['rvz', 'gcm', 'wbfs'], requiresBios: false),
    CoreItem(id: 'genesis_plus_gx', name: 'Genesis Plus GX', system: 'Mega Drive / Master System', extensions: ['md', 'gen', 'sms', 'gg'], requiresBios: false),
    CoreItem(id: 'picodrive', name: 'PicoDrive', system: 'Sega 32X', extensions: ['32x'], requiresBios: false),
    CoreItem(id: 'mednafen_saturn', name: 'Beetle Saturn', system: 'Sega Saturn', extensions: ['ccd'], requiresBios: true),
    CoreItem(id: 'flycast', name: 'Flycast', system: 'Sega Dreamcast', extensions: ['cdi', 'gdi'], requiresBios: false),
    CoreItem(id: 'swanstation', name: 'SwanStation', system: 'PlayStation 1', extensions: ['chd', 'cue', 'bin', 'm3u'], requiresBios: true),
    CoreItem(id: 'pcsx2', name: 'LRPS2 / PCSX2', system: 'PlayStation 2', extensions: ['gz'], requiresBios: true),
    CoreItem(id: 'ppsspp', name: 'PPSSPP', system: 'PlayStation Portable (PSP)', extensions: ['iso', 'cso', 'pbp'], requiresBios: false),
    CoreItem(id: 'stella', name: 'Stella', system: 'Atari 2600', extensions: ['a26'], requiresBios: false),
    CoreItem(id: 'prosystem', name: 'ProSystem', system: 'Atari 7800', extensions: ['a78'], requiresBios: false),
    CoreItem(id: 'handy', name: 'Handy', system: 'Atari Lynx', extensions: ['lnx', 'o'], requiresBios: true),
    CoreItem(id: 'mednafen_pce_fast', name: 'Beetle PCE Fast', system: 'PC Engine / TurboGrafx-16', extensions: ['pce'], requiresBios: false),
    CoreItem(id: 'mednafen_ngp', name: 'Beetle NeoPop', system: 'Neo Geo Pocket / Color', extensions: ['ngp', 'ngc'], requiresBios: false),
    CoreItem(id: 'mednafen_wswan', name: 'Beetle WonderSwan', system: 'WonderSwan / Color', extensions: ['ws', 'wsc'], requiresBios: false),
    CoreItem(id: 'fbneo', name: 'FinalBurn Neo', system: 'Arcade / Neo Geo', extensions: ['zip', '7z'], requiresBios: false),
    CoreItem(id: 'rpcs3', name: 'RPCS3 (Launcher)', system: 'PlayStation 3', extensions: ['pkg'], requiresBios: true),
    CoreItem(id: 'vita3k', name: 'Vita3K (Launcher)', system: 'PlayStation Vita', extensions: ['vpk'], requiresBios: true),
    CoreItem(id: 'cemu', name: 'Cemu (Launcher)', system: 'Wii U', extensions: ['wua', 'wux', 'rpx'], requiresBios: false),
    CoreItem(id: 'ryujinx', name: 'Ryujinx (Launcher)', system: 'Nintendo Switch', extensions: ['nsp', 'xci'], requiresBios: true),
  ];

  final Set<String> _readyCoreIds = <String>{};
  final List<GameItem> _games = <GameItem>[];

  Set<String> get _allAllowedExtensions =>
      _catalog.expand((c) => c.extensions).toSet();

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _initData() async {
    try {
      _catalogJson = await rootBundle.loadString('assets/cores_catalog.json');
    } catch (_) {}

    final installed = <String>{};
    for (final c in _catalog) {
      if (NativeBridge.instance.isCoreInstalled(c.id)) {
        installed.add(c.id);
      }
    }

    final settingsRaw = await NativeBridge.instance.loadSettingsJson();
    if (settingsRaw != null && settingsRaw.isNotEmpty) {
      try {
        final map = jsonDecode(settingsRaw) as Map<String, dynamic>;
        final standalones =
            (map['standaloneExes'] as Map<String, dynamic>?)?.map(
                  (k, v) => MapEntry(k, v.toString()),
                ) ??
                {};
        _standaloneExes = Map<String, String>.from(standalones);
      } catch (_) {}
    }

    final savedJson = await NativeBridge.instance.loadLibraryJson();
    final loadedGames = <GameItem>[];
    if (savedJson != null && savedJson.isNotEmpty) {
      try {
        final list = jsonDecode(savedJson) as List<dynamic>;
        for (final item in list) {
          loadedGames.add(GameItem.fromJson(item as Map<String, dynamic>));
        }
      } catch (_) {}
    }

    if (loadedGames.isEmpty) {
      loadedGames.add(
        const GameItem(
          id: 'sample-gba',
          title: 'Clique em "+ Adicionar Jogo" para importar suas ROMs',
          system: 'Game Boy Advance',
          coreId: 'mgba',
          coreName: 'mGBA',
          genre: 'Guia Rápido',
          accent: Color(0xFF5C6BC0),
        ),
      );
    }

    if (mounted) {
      setState(() {
        _readyCoreIds
          ..clear()
          ..addAll(installed);
        _games
          ..clear()
          ..addAll(loadedGames);
      });
    }
  }

  Future<void> _persistGames() async {
    final realGames = _games.where((g) => g.romPath != null).toList();
    final encoded = jsonEncode(realGames.map((g) => g.toJson()).toList());
    await NativeBridge.instance.saveLibraryJson(encoded);
  }

  CoreItem _detectCoreForFile(String path) {
    final lower = path.toLowerCase();
    final dot = lower.lastIndexOf('.');
    final ext = dot >= 0 ? lower.substring(dot + 1) : '';
    for (final core in _catalog) {
      if (core.extensions.contains(ext)) {
        return core;
      }
    }
    return _catalog.firstWhere((c) => c.id == 'mgba');
  }

  String _cleanTitleFromPath(String path) {
    final sep = path.replaceAll('/', '\\');
    final fileName = sep.split('\\').last;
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

  Future<void> _importPaths(List<String> paths) async {
    if (paths.isEmpty) return;

    final added = <GameItem>[];
    for (final path in paths) {
      final core = _detectCoreForFile(path);
      final brand = ConsoleBranding.of(core.id);
      final title = _cleanTitleFromPath(path);
      added.add(
        GameItem(
          id: 'rom-${path.hashCode.abs()}',
          title: title,
          system: core.system,
          coreId: core.id,
          coreName: core.name,
          romPath: path,
          genre: brand.deviceCode,
          accent: brand.primary,
        ),
      );
    }

    setState(() {
      _games.removeWhere((g) => g.romPath == null);
      for (final g in added) {
        _games.removeWhere((existing) => existing.romPath == g.romPath);
        _games.insert(0, g);
      }
    });
    await _persistGames();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            added.length == 1
                ? '"${added.first.title}" adicionado! Buscando capa oficial...'
                : '${added.length} jogos adicionados! Buscando capas oficiais...',
          ),
        ),
      );
    }

    // Baixa as capas oficiais em segundo plano sem travar a interface
    _fetchCoversInBackground(added);
  }

  Future<void> _scanFolder(String folderPath) async {
    final paths = await NativeBridge.instance.scanFolderForRoms(
      folderPath,
      _allAllowedExtensions,
    );
    await _importPaths(paths);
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

  Future<void> _toggleCore(String coreId) async {
    if (_readyCoreIds.contains(coreId)) {
      NativeBridge.instance.removeCore(coreId);
      setState(() => _readyCoreIds.remove(coreId));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Baixando motor $coreId...'),
        ),
      );
      final ok = await _ensureCoreReady(coreId, coreId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
                ok ? 'Motor $coreId instalado!' : 'Falha ao instalar $coreId'),
          ),
        );
      }
    }
  }

  Future<void> _pickAndAddRomFiles() async {
    final paths = await NativeBridge.instance.pickRomFiles();
    await _importPaths(paths);
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width >= 800;

    final pages = <Widget>[
      LibraryScreen(
        games: _games,
        readyCoreIds: _readyCoreIds,
        standaloneExes: _standaloneExes,
        onEnsureCoreReady: _ensureCoreReady,
        onSessionFinished: _onSessionFinished,
        onAddGame: _pickAndAddRomFiles,
      ),
      DefaultTabController(
        length: 2,
        child: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(icon: Icon(Icons.tune), text: 'Geral, BIOS & Launcher'),
                Tab(icon: Icon(Icons.memory), text: 'Motores em 2º Plano'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  SettingsScreen(
                    onScanRomFolder: _scanFolder,
                    onStandaloneChanged: (map) =>
                        setState(() => _standaloneExes = map),
                  ),
                  CoresScreen(
                    catalog: _catalog,
                    installedIds: _readyCoreIds,
                    onToggleInstall: _toggleCore,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ];

    if (isDesktop) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (i) => setState(() => _selectedIndex = i),
              labelType: NavigationRailLabelType.all,
              destinations: const [
                NavigationRailDestination(
                  icon: Icon(Icons.sports_esports_outlined),
                  selectedIcon: Icon(Icons.sports_esports),
                  label: Text('Jogos'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.settings_outlined),
                  selectedIcon: Icon(Icons.settings),
                  label: Text('Ajustes'),
                ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: pages[_selectedIndex]),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Universal Emu')),
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (i) => setState(() => _selectedIndex = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.sports_esports_outlined),
            selectedIcon: Icon(Icons.sports_esports),
            label: 'Jogos',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Ajustes',
          ),
        ],
      ),
    );
  }
}
