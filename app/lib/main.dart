import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/bridge/native_bridge.dart';
import 'core/cloud/cloud_sync_service.dart';
import 'core/controllers/gamepad_navigation_controller.dart';
import 'core/controllers/library_controller.dart';
import 'core/l10n/locale_controller.dart';
import 'core/performance/device_capabilities.dart';
import 'core/performance/memory_thermal_managers.dart';
import 'core/performance/performance_profiler.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/app_layout.dart';
import 'features/cores/cores_screen.dart';
import 'features/home/home_screen.dart';
import 'features/library/library_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/profile/profile_screen.dart';
import 'features/settings/settings_screen.dart';
import 'l10n/app_localizations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NativeBridge.instance.initPlatformStorage();
  runApp(const UniversalEmuApp());
}

class UniversalEmuApp extends StatefulWidget {
  final LocaleController? localeController;

  const UniversalEmuApp({super.key, this.localeController});

  @override
  State<UniversalEmuApp> createState() => _UniversalEmuAppState();
}

class _UniversalEmuAppState extends State<UniversalEmuApp> {
  late final LocaleController _localeController;

  @override
  void initState() {
    super.initState();
    _localeController = widget.localeController ?? LocaleController.instance;
    if (!_localeController.isLoaded) {
      _localeController.load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _localeController,
      builder: (context, _) {
        return MaterialApp(
          title: 'Universal_Emu',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.dark(),
          locale: _localeController.locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const HomeShell(),
        );
      },
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  final TextEditingController _searchController = TextEditingController();
  late final LibraryController _library;
  late final GamepadNavigationController _gamepadNav;

  AppSection _section = AppSection.home;
  String _searchQuery = '';
  bool _isGridView = true;
  String _selectedCategory = 'Todos';
  int _settingsTab = 1; // Pastas & BIOS como aba principal de referência
  bool _quickMenuOpen = false;
  Color? _ambientColor;
  String? _ambientCoverPath;

  static const MethodChannel _dropChannel =
      MethodChannel('universal_emu/drop');
  static const MethodChannel _windowChannel =
      MethodChannel('universal_emu/window');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(CloudSyncService.instance.syncOnAppStart());
    unawaited(_initHardwareAndMemory());
    _library = LibraryController(
      contextProvider: () => mounted ? context : null,
    )..addListener(_onControllerChanged);

    _gamepadNav = GamepadNavigationController(
      contextProvider: () => mounted ? context : null,
      onToggleQuickMenu: () => setState(() => _quickMenuOpen = !_quickMenuOpen),
      onCycleSection: () {
        final next = (_section.index + 1) % AppSection.values.length;
        setState(() {
          _quickMenuOpen = false;
          _section = AppSection.values[next];
        });
      },
      onCycleTabs: _cycleTabs,
      isQuickMenuOpen: () => _quickMenuOpen,
      onCloseQuickMenu: () => setState(() => _quickMenuOpen = false),
      getSection: () => _section,
      onSelectLibrarySection: () =>
          setState(() => _section = AppSection.library),
      onToggleFullscreen: () =>
          _windowChannel.invokeMethod<bool>('toggleFullscreen'),
    )..addListener(_onControllerChanged);

    _library.initData();
    _gamepadNav.start();

    _dropChannel.setMethodCallHandler((call) async {
      if (call.method == 'onFilesDropped') {
        final raw = call.arguments as List<dynamic>?;
        if (raw != null && raw.isNotEmpty) {
          final paths = raw.map((e) => e.toString()).toList();
          await _library.importPaths(paths);
        }
      }
    });
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _initHardwareAndMemory() async {
    try {
      MemoryPressureManager.instance.startListening();
      final caps = await HardwareDetector.instance.detect();
      MemoryPressureManager.instance.applyBudgetForCapabilities(caps);
      LowResourceUiMode.evaluate(
        capabilities: caps,
        forceLowResourceProfile: false,
      );
      final dataRoot = NativeBridge.instance.dataRootDir;
      if (dataRoot.isEmpty) return;
      final profiler = PerformanceProfiler(dataRootDir: dataRoot);
      final cal = await profiler.calibrate(caps);
      if (cal != null) {
        HardwareDetector.instance.updateCalibrationScore(cal.score);
        final updated = HardwareDetector.instance.current;
        MemoryPressureManager.instance.applyBudgetForCapabilities(updated);
        LowResourceUiMode.evaluate(
          capabilities: updated,
          forceLowResourceProfile: false,
        );
      }
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(CloudSyncService.instance.flushPendingOnResume());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _dropChannel.setMethodCallHandler(null);
    _gamepadNav
      ..removeListener(_onControllerChanged)
      ..dispose();
    _library
      ..removeListener(_onControllerChanged)
      ..dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _cycleTabs(int delta) {
    if (_section == AppSection.library) {
      final tabs = <String>{'Todos'};
      for (final g in _library.games) {
        if (g.romPath != null) {
          tabs.add(g.shortSystem);
        }
      }
      final list = tabs.toList();
      final idx = list.indexOf(_selectedCategory);
      final safeIdx = idx < 0 ? 0 : idx;
      final next = (safeIdx + delta) % list.length;
      setState(
        () => _selectedCategory = list[next < 0 ? list.length - 1 : next],
      );
    } else if (_section == AppSection.settings) {
      setState(() => _settingsTab = (_settingsTab + delta) % 6);
      if (_settingsTab < 0) setState(() => _settingsTab = 5);
    }
  }

  void _onSelectedGameChanged(GameItem? g) {
    if (g != null &&
        (g.accent != _ambientColor || g.coverPath != _ambientCoverPath)) {
      setState(() {
        _ambientColor = g.accent;
        _ambientCoverPath = g.coverPath;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_library.showOnboarding) {
      return OnboardingScreen(
        onComplete: _library.completeOnboarding,
        cores: _library.catalog,
        readyCoreIds: _library.readyCoreIds,
        onInstallCore: _library.installCoreQuiet,
      );
    }
    final l10n = AppLocalizations.of(context);
    final (String l1r1, String? yLabel, bool showTopbar, bool showViewToggle) =
        switch (_section) {
      AppSection.home => (
          l10n?.footerSwitchTab ?? 'Alternar aba',
          l10n?.footerDetails ?? 'Detalhes',
          true,
          false,
        ),
      AppSection.library => (
          l10n?.footerSwitchCategory ?? 'Alternar categoria',
          l10n?.footerOptions ?? 'Opções',
          true,
          true,
        ),
      AppSection.engines => (
          l10n?.footerBrowseSystems ?? 'Navegar sistemas',
          null,
          true,
          false,
        ),
      AppSection.profile => (
          l10n?.footerSwitchSection ?? 'Alternar seção',
          null,
          false,
          false,
        ),
      AppSection.settings => (
          l10n?.footerSwitchTab ?? 'Alternar aba',
          l10n?.footerRestoreDefaults ?? 'Restaurar Padrão',
          false,
          false,
        ),
    };

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _gamepadNav.handleRootKey,
      child: FocusScope(
        node: _gamepadNav.rootFocusScope,
        autofocus: true,
        child: AppLayout(
          activeSection: _section,
          onSelectSection: (s) => setState(() => _section = s),
          searchController: _searchController,
          onSearchChanged: (q) => setState(() => _searchQuery = q),
          onAddGame: _library.pickAndAddRomFiles,
          onOpenFilters: () => _cycleTabs(1),
          isGridView: _isGridView,
          onToggleViewMode: () => setState(() => _isGridView = !_isGridView),
          showTopbar: showTopbar,
          showViewToggle: showViewToggle,
          controllerConnected: _gamepadNav.controllerConnected,
          footerL1R1Label: l1r1,
          footerYLabel: yLabel,
          ambientColor: _ambientColor ??
              (_library.games.isNotEmpty ? _library.games.first.accent : null),
          ambientCoverPath: _ambientCoverPath ??
              (_library.games.isNotEmpty
                  ? _library.games.first.coverPath
                  : null),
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
                games: _library.games,
                onPlayGame: (g) => LibraryScreen.launchGame(
                  context,
                  game: g,
                  standaloneExes: _library.standaloneExes,
                  readyCoreIds: _library.readyCoreIds,
                  onEnsureCoreReady: _library.ensureCoreReady,
                  onSessionFinished: _library.onSessionFinished,
                ),
                onOpenDetails: (g) => LibraryScreen.openDetails(
                  context,
                  game: g,
                  standaloneExes: _library.standaloneExes,
                  readyCoreIds: _library.readyCoreIds,
                  onEnsureCoreReady: _library.ensureCoreReady,
                  onSessionFinished: _library.onSessionFinished,
                  onToggleFavorite: () => _library.toggleFavorite(g.id),
                  onPickCustomCover: () => _library.pickCustomCover(g.id),
                  onRemoveGame: () => _library.removeGame(g.id),
                ),
                onOpenLibrary: () =>
                    setState(() => _section = AppSection.library),
                onAddGame: _library.pickAndAddRomFiles,
                onSelectedGameChanged: _onSelectedGameChanged,
              ),
            AppSection.library => LibraryScreen(
                games: _library.games,
                readyCoreIds: _library.readyCoreIds,
                standaloneExes: _library.standaloneExes,
                searchQuery: _searchQuery,
                isGridView: _isGridView,
                selectedCategory: _selectedCategory,
                onCategoryChanged: (c) => setState(() => _selectedCategory = c),
                onEnsureCoreReady: _library.ensureCoreReady,
                onSessionFinished: _library.onSessionFinished,
                onAddGame: _library.pickAndAddRomFiles,
                controllerConnected: _gamepadNav.controllerConnected,
                onToggleFavorite: _library.toggleFavorite,
                onRemoveGame: _library.removeGame,
                onPickCustomCover: _library.pickCustomCover,
                onSelectedGameChanged: _onSelectedGameChanged,
              ),
            AppSection.engines => CoresScreen(
                catalog: _library.catalog,
                installedIds: _library.readyCoreIds,
                searchQuery: _searchQuery,
                onInstallOrUpdate: _library.installOrUpdateCore,
                onRemove: _library.removeCore,
                onOpenBiosSettings: () => setState(() {
                  _section = AppSection.settings;
                  _settingsTab = 1;
                }),
              ),
            AppSection.profile => ProfileScreen(
                totalGames:
                    _library.games.where((g) => g.romPath != null).length,
                totalPlaySeconds: _library.games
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
                onScanRomFolder: _library.scanFolder,
                onStandaloneChanged: _library.setStandaloneExes,
              ),
          },
        ),
      ),
    );
  }
}
