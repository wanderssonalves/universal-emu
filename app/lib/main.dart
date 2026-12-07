import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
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

  static const _catalog = <CoreItem>[
    CoreItem(id: 'fceumm', name: 'FCEUmm', system: 'NES', extensions: ['nes', 'fds', 'zip'], requiresBios: false),
    CoreItem(id: 'snes9x', name: 'Snes9x', system: 'Super Nintendo', extensions: ['sfc', 'smc', 'zip'], requiresBios: false),
    CoreItem(id: 'gambatte', name: 'Gambatte', system: 'Game Boy / Color', extensions: ['gb', 'gbc', 'zip'], requiresBios: false),
    CoreItem(id: 'mgba', name: 'mGBA', system: 'Game Boy Advance', extensions: ['gba', 'gb', 'gbc', 'zip'], requiresBios: false),
    CoreItem(id: 'mednafen_vb', name: 'Beetle VB', system: 'Virtual Boy', extensions: ['vb', 'vboy'], requiresBios: false),
    CoreItem(id: 'mupen64plus_next', name: 'Mupen64Plus-Next', system: 'Nintendo 64', extensions: ['z64', 'n64', 'v64'], requiresBios: false),
    CoreItem(id: 'melonds', name: 'melonDS', system: 'Nintendo DS', extensions: ['nds', 'dsi'], requiresBios: false),
    CoreItem(id: 'citra', name: 'Citra / Azahar', system: 'Nintendo 3DS', extensions: ['3ds', 'cia', 'cci'], requiresBios: false),
    CoreItem(id: 'dolphin', name: 'Dolphin', system: 'GameCube / Wii', extensions: ['iso', 'rvz', 'gcm', 'wbfs'], requiresBios: false),
    CoreItem(id: 'genesis_plus_gx', name: 'Genesis Plus GX', system: 'Mega Drive / Master System / Sega CD', extensions: ['md', 'gen', 'sms', 'gg', 'chd'], requiresBios: false),
    CoreItem(id: 'picodrive', name: 'PicoDrive', system: 'Sega 32X', extensions: ['32x', 'md', 'bin'], requiresBios: false),
    CoreItem(id: 'mednafen_saturn', name: 'Beetle Saturn', system: 'Sega Saturn', extensions: ['chd', 'cue', 'm3u'], requiresBios: true),
    CoreItem(id: 'flycast', name: 'Flycast', system: 'Sega Dreamcast', extensions: ['chd', 'cdi', 'gdi'], requiresBios: false),
    CoreItem(id: 'swanstation', name: 'SwanStation', system: 'PlayStation 1', extensions: ['chd', 'cue', 'bin', 'iso', 'm3u'], requiresBios: true),
    CoreItem(id: 'pcsx2', name: 'LRPS2 / PCSX2', system: 'PlayStation 2', extensions: ['iso', 'chd', 'cso'], requiresBios: true),
    CoreItem(id: 'ppsspp', name: 'PPSSPP', system: 'PlayStation Portable (PSP)', extensions: ['iso', 'cso', 'pbp'], requiresBios: false),
    CoreItem(id: 'stella', name: 'Stella', system: 'Atari 2600', extensions: ['a26', 'bin'], requiresBios: false),
    CoreItem(id: 'prosystem', name: 'ProSystem', system: 'Atari 7800', extensions: ['a78', 'bin'], requiresBios: false),
    CoreItem(id: 'handy', name: 'Handy', system: 'Atari Lynx', extensions: ['lnx', 'o'], requiresBios: true),
    CoreItem(id: 'mednafen_pce_fast', name: 'Beetle PCE Fast', system: 'PC Engine / TurboGrafx-16', extensions: ['pce', 'chd', 'cue'], requiresBios: false),
    CoreItem(id: 'mednafen_ngp', name: 'Beetle NeoPop', system: 'Neo Geo Pocket / Color', extensions: ['ngp', 'ngc'], requiresBios: false),
    CoreItem(id: 'mednafen_wswan', name: 'Beetle WonderSwan', system: 'WonderSwan / Color', extensions: ['ws', 'wsc'], requiresBios: false),
    CoreItem(id: 'fbneo', name: 'FinalBurn Neo', system: 'Arcade / Neo Geo', extensions: ['zip', '7z'], requiresBios: false),
    CoreItem(id: 'rpcs3', name: 'RPCS3 (Launcher)', system: 'PlayStation 3', extensions: ['iso', 'pkg'], requiresBios: true),
    CoreItem(id: 'vita3k', name: 'Vita3K (Launcher)', system: 'PlayStation Vita', extensions: ['vpk', 'zip'], requiresBios: true),
    CoreItem(id: 'cemu', name: 'Cemu (Launcher)', system: 'Wii U', extensions: ['wua', 'wux', 'rpx'], requiresBios: false),
    CoreItem(id: 'ryujinx', name: 'Ryujinx (Launcher)', system: 'Nintendo Switch', extensions: ['nsp', 'xci'], requiresBios: true),
  ];

  /// Cores instalados automaticamente nos bastidores (sem poluir a tela inicial).
  final Set<String> _readyCoreIds = <String>{'mgba'};

  /// Biblioteca focada 100% em jogos na página inicial (HUD estilo Steam/Epic/Roblox).
  final List<GameItem> _games = <GameItem>[
    const GameItem(
      id: 'sample-switch',
      title: 'Aventura Híbrida (Exemplo)',
      system: 'Nintendo Switch',
      coreId: 'ryujinx',
      coreName: 'Ryujinx (Launcher)',
      genre: 'Aventura',
      playTime: '12h 40m',
      accent: Color(0xFFE11D48),
      favorite: true,
    ),
    const GameItem(
      id: 'sample-ps1',
      title: 'RPG 32-bit (Multi-Disco)',
      system: 'PlayStation 1',
      coreId: 'swanstation',
      coreName: 'SwanStation',
      genre: 'RPG',
      playTime: '8h 15m',
      discs: ['Disco 1', 'Disco 2', 'Disco 3'],
      accent: Color(0xFF14B8A6),
    ),
    const GameItem(
      id: 'sample-gba',
      title: 'Aventura Portátil (Exemplo)',
      system: 'Game Boy Advance',
      coreId: 'mgba',
      coreName: 'mGBA',
      genre: 'Plataforma',
      playTime: '4h 10m',
      accent: Color(0xFF3B82F6),
    ),
    const GameItem(
      id: 'sample-snes',
      title: 'Clássico 16-bit (Exemplo)',
      system: 'Super Nintendo',
      coreId: 'snes9x',
      coreName: 'Snes9x',
      genre: 'Ação',
      playTime: '2h 05m',
      accent: Color(0xFF8B5CF6),
    ),
    const GameItem(
      id: 'sample-psp',
      title: 'Corrida Portátil (Exemplo)',
      system: 'PlayStation Portable (PSP)',
      coreId: 'ppsspp',
      coreName: 'PPSSPP',
      genre: 'Corrida',
      playTime: '1h 30m',
      accent: Color(0xFFF59E0B),
    ),
  ];

  /// Prepara o emulador daquele jogo automaticamente em segundo plano ao clicar em Jogar.
  Future<void> _ensureCoreReady(String coreId, String systemName) async {
    if (_readyCoreIds.contains(coreId)) return;
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (mounted) {
      setState(() => _readyCoreIds.add(coreId));
    }
  }

  void _toggleCore(String coreId) {
    setState(() {
      if (_readyCoreIds.contains(coreId)) {
        _readyCoreIds.remove(coreId);
      } else {
        _readyCoreIds.add(coreId);
      }
    });
  }

  Future<void> _showAddGameDialog() async {
    final titleController = TextEditingController();
    CoreItem selectedCore = _catalog.first;

    final created = await showDialog<GameItem>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Adicionar jogo à biblioteca'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Nome do jogo',
                  hintText: 'Ex: Chrono Trigger',
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<CoreItem>(
                initialValue: selectedCore,
                decoration: const InputDecoration(labelText: 'Console'),
                items: _catalog
                    .map(
                      (c) => DropdownMenuItem<CoreItem>(
                        value: c,
                        child: Text(c.system),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => selectedCore = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final title = titleController.text.trim();
                if (title.isEmpty) return;
                Navigator.of(context).pop(
                  GameItem(
                    id: 'game-${DateTime.now().millisecondsSinceEpoch}',
                    title: title,
                    system: selectedCore.system,
                    coreId: selectedCore.id,
                    coreName: selectedCore.name,
                  ),
                );
              },
              child: const Text('Adicionar'),
            ),
          ],
        ),
      ),
    );
    titleController.dispose();

    if (created != null && mounted) {
      setState(() => _games.insert(0, created));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.sizeOf(context).width >= 800;

    final pages = <Widget>[
      LibraryScreen(
        games: _games,
        readyCoreIds: _readyCoreIds,
        onEnsureCoreReady: _ensureCoreReady,
        onAddGame: _showAddGameDialog,
      ),
      DefaultTabController(
        length: 2,
        child: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(icon: Icon(Icons.tune), text: 'Geral & BIOS'),
                Tab(icon: Icon(Icons.memory), text: 'Motores em 2º Plano'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  const SettingsScreen(),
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
