import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/bios/bios_catalog.dart';
import '../../../core/bridge/native_bridge.dart';
import '../../../core/input/console_bindings.dart';
import '../../../core/l10n/locale_controller.dart';
import '../../../core/performance/device_capabilities.dart';
import '../../../core/performance/memory_thermal_managers.dart';
import '../../../core/performance/performance_profiler.dart';
import '../../../core/profile/player_profile.dart';
import '../../../core/settings/performance_profile.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/console_branding.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/update/app_updater.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../l10n/app_localizations.dart';
import 'diagnostic_exporter.dart';
import 'tabs/cloud_sync_card.dart';
import 'widgets/credits_licenses_screen.dart';
import 'widgets/diagnostic_export_dialog.dart';
import 'widgets/log_viewer_dialog.dart';
import 'widgets/ryujinx_controller_config.dart';

part 'tabs/achievements_tab.dart';
part 'tabs/controls_tab.dart';
part 'tabs/general_tab.dart';
part 'tabs/graphics_tab.dart';
part 'tabs/paths_bios_tab.dart';
part 'tabs/settings_components.dart';
part 'tabs/system_tab.dart';

class SettingsScreen extends StatefulWidget {
  final int selectedTab;
  final ValueChanged<int> onTabChanged;
  final Future<int> Function(String folderPath)? onScanRomFolder;
  final void Function(Map<String, String> standalonePaths)? onStandaloneChanged;

  const SettingsScreen({
    super.key,
    required this.selectedTab,
    required this.onTabChanged,
    this.onScanRomFolder,
    this.onStandaloneChanged,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final List<String> _romFolders = <String>[];
  final Map<String, int> _folderCounts = <String, int>{};
  final Map<String, String> _standaloneExes = <String, String>{};
  bool _hideTouchWithGamepad = true;
  bool _touchHapticsEnabled = true;
  bool _autoSaveLoad = true;
  bool _hwAccelN64Psp = true;
  final Map<String, int> _coreResolutions = <String, int>{
    'dolphin': 2,
    'ppsspp': 2,
    'citra': 2,
    'flycast': 2,
    'mupen64plus_next': 2,
  };
  static const List<({String coreId, String label})> _res3dConsoles = [
    (coreId: 'dolphin', label: 'GameCube / Wii (Dolphin)'),
    (coreId: 'ppsspp', label: 'PlayStation Portable (PPSSPP)'),
    (coreId: 'citra', label: 'Nintendo 3DS (Citra)'),
    (coreId: 'flycast', label: 'Sega Dreamcast (Flycast)'),
    (coreId: 'mupen64plus_next', label: 'Nintendo 64 (Mupen64Plus-Next)'),
  ];
  String _globalAspect = 'original';
  String _globalFilter = 'crisp';
  bool _showBezel = true;
  bool _backingUpSaves = false;
  double _masterVolume = 1.0;
  double _fastForwardSpeed = 2.0;
  int _audioLatencyMs = 64;
  int _audioSampleRate = 48000;
  bool _vsyncEnabled = true;
  bool _rewindEnabled = false;
  bool _hardwareAccel = true;
  bool _showPerformanceHud = false;
  PerformanceProfileId _performanceProfile = PerformanceProfileId.automatico;
  DeviceCapabilities? _detectedHardware;
  bool _recalibratingHardware = false;
  String _logLevel = 'info';
  final TextEditingController _raUserCtrl = TextEditingController();
  final TextEditingController _raPassCtrl = TextEditingController();
  final TextEditingController _displayNameCtrl = TextEditingController();

  static const Map<String, String> _defaultBindings = {
    'LT': 'Ação Secundária (Q)',
    'LB': 'Alternar Aba / L',
    'L': 'Movimento (WASD)',
    'D-Pad': 'Navegar (Setas)',
    'RT': 'Ação Principal (E)',
    'RB': 'Menu Rápido / R',
    'Y': 'Opções / Ação Extra (C)',
    'B': 'Voltar / Cancelar (Z)',
    'A': 'Confirmar / Jogar (X)',
    'X': 'Abrir Menu (V)',
  };

  late Map<String, String> _bindings;
  Map<String, Map<String, String>> _consoleBindings =
      <String, Map<String, String>>{};
  String _selectedBindingProfile = ConsoleBindingsResolver.globalProfileId;
  int _bindingProfileVersion = 0;

  BiosRequirementTier? _biosTierFilter;
  List<BiosEntry> _biosEntries = <BiosEntry>[];

  String? _switchFwVersion;
  bool _installingSwitchFw = false;
  bool _hasProdKeys = false;
  bool _hasTitleKeys = false;
  bool _switchMotorReady = false;
  bool _ps3MotorReady = false;
  bool _ps3FirmwareReady = false;
  String? _rpcs3Path;
  bool _vitaMotorReady = false;
  bool _vitaFirmwareReady = false;

  static const String _currentAppVersion = '1.1.0';

  bool get _isAndroid => !kIsWeb && Platform.isAndroid;

  bool _checkingUpdates = false;
  String? _latestReleaseVersion;
  String? _latestReleaseUrl;
  String? _latestReleaseChangelog;
  String? _updateStatusMessage;
  bool _updateAvailable = false;

  void _updateState(VoidCallback fn) => setState(fn);

  Future<void> _checkForUpdates() async {
    if (_checkingUpdates || kIsWeb) return;
    setState(() {
      _checkingUpdates = true;
      _updateStatusMessage = null;
    });
    try {
      final result = await AppUpdater.instance.checkForUpdates(
        currentVersion: _currentAppVersion,
        isAndroid: _isAndroid,
        isWindows: !kIsWeb && Platform.isWindows,
      );
      if (!mounted) return;
      final release = result.latestRelease;
      final l10n = AppLocalizations.of(context);
      switch (result.status) {
        case UpdateCheckStatus.updateAvailable:
          final displayTag = release?.name.isNotEmpty == true
              ? release!.name
              : (release?.tagName ?? '');
          setState(() {
            _latestReleaseVersion = displayTag;
            _latestReleaseUrl = release?.bestActionUrl ??
                AppUpdater.releasesWebUrl;
            _latestReleaseChangelog = release?.changelog;
            _updateAvailable = true;
            _updateStatusMessage = _isAndroid
                ? 'Build Android disponível: $displayTag (atual: v$_currentAppVersion)'
                : '${l10n?.settingsUpdateAvailable ?? 'Nova versão disponível'}: $displayTag (v$_currentAppVersion)';
          });
        case UpdateCheckStatus.upToDate:
          setState(() {
            _latestReleaseVersion = release?.tagName;
            _latestReleaseUrl = release?.bestActionUrl;
            _latestReleaseChangelog = null;
            _updateAvailable = false;
            _updateStatusMessage =
                '${l10n?.settingsUpToDate ?? 'Você já está na versão mais recente.'} (v$_currentAppVersion)';
          });
        case UpdateCheckStatus.noReleases:
          setState(() {
            _latestReleaseChangelog = null;
            _updateAvailable = false;
            _updateStatusMessage =
                'Nenhuma release publicada ainda (v$_currentAppVersion).';
          });
        case UpdateCheckStatus.error:
          setState(() {
            _latestReleaseChangelog = null;
            _updateAvailable = false;
            _updateStatusMessage = result.statusCode != null
                ? '${l10n?.errorUpdateCheckFailed ?? 'Não foi possível verificar atualizações.'} (HTTP ${result.statusCode})'
                : (l10n?.errorNetwork ??
                    'Sem conexão para verificar atualizações no momento.');
          });
      }
    } catch (_) {
      if (mounted) {
        final l10n = AppLocalizations.of(context);
        setState(() {
          _latestReleaseChangelog = null;
          _updateAvailable = false;
          _updateStatusMessage = l10n?.errorNetwork ??
              'Sem conexão para verificar atualizações no momento.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _checkingUpdates = false);
      }
    }
  }

  Future<void> _openReleaseUrl(String url) async {
    if (kIsWeb) return;
    try {
      if (Platform.isWindows) {
        await Process.start('cmd', ['/c', 'start', '', url], runInShell: true);
      } else if (Platform.isMacOS) {
        await Process.start('open', [url]);
      } else if (Platform.isAndroid) {
        await Process.start(
          'am',
          ['start', '-a', 'android.intent.action.VIEW', '-d', url],
        );
      } else {
        await Process.start('xdg-open', [url]);
      }
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    _bindings = Map<String, String>.from(_defaultBindings);
    _loadSettings();
    _loadHardwareCapabilities();
    _refreshBiosStatuses();
    if (!_isAndroid) {
      _loadSwitchConfigAndStatus();
      _refreshNextGenFirmwareStatus();
    }
  }

  @override
  void dispose() {
    _raUserCtrl.dispose();
    _raPassCtrl.dispose();
    _displayNameCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadHardwareCapabilities() async {
    try {
      final caps = await HardwareDetector.instance.detect();
      if (mounted) {
        setState(() => _detectedHardware = caps);
      }
    } catch (_) {}
  }

  Future<void> _recalibrateHardware() async {
    if (_recalibratingHardware) return;
    setState(() => _recalibratingHardware = true);
    try {
      final caps = await HardwareDetector.instance.detect(forceRefresh: true);
      final profiler = PerformanceProfiler(
        dataRootDir: NativeBridge.instance.dataRootDir,
      );
      final cal = await profiler.calibrate(caps, force: true);
      if (cal != null) {
        HardwareDetector.instance.updateCalibrationScore(cal.score);
      }
      final updated = HardwareDetector.instance.current;
      MemoryPressureManager.instance.applyBudgetForCapabilities(updated);
      LowResourceUiMode.evaluate(
        capabilities: updated,
        forceLowResourceProfile:
            _performanceProfile == PerformanceProfileId.celularFraco ||
                _performanceProfile == PerformanceProfileId.economico,
      );
      if (mounted) {
        setState(() => _detectedHardware = updated);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Hardware calibrado: ${updated.classifyTier().label}'
              '${cal != null ? ' (score ${cal.score.toStringAsFixed(0)}/100)' : ''}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _recalibratingHardware = false);
      }
    }
  }

  Future<void> _restoreAutomaticPerformanceDefaults() async {
    final caps = _detectedHardware ?? await HardwareDetector.instance.detect();
    const profile = PerformanceProfileId.automatico;
    final spec = PerformanceProfiles.specFor(profile);
    setState(() {
      _performanceProfile = profile;
      _hardwareAccel = spec.hwAccel;
      _hwAccelN64Psp = spec.hwAccel;
      _globalFilter = 'crisp';
      for (final c in _SettingsScreenState._res3dConsoles) {
        final resolved = PerformanceProfiles.resolveForCore(
          profile: profile,
          coreId: c.coreId,
          capabilities: caps,
        );
        _coreResolutions[c.coreId] = resolved.scale;
        NativeBridge.instance.setCoreResolution(c.coreId, resolved.scale);
      }
    });
    NativeBridge.instance.setHwAccel(spec.hwAccel);
    LowResourceUiMode.evaluate(
      capabilities: caps,
      forceLowResourceProfile: false,
    );
    await _saveSettings();
  }

  Future<void> _loadSettings() async {
    final raw = await NativeBridge.instance.loadSettingsJson();
    if (raw == null || raw.isEmpty) return;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final folders =
          (map['romFolders'] as List<dynamic>?)?.cast<String>() ?? [];
      final counts = (map['folderCounts'] as Map<String, dynamic>?)?.map(
            (k, v) => MapEntry(k, (v as num).toInt()),
          ) ??
          {};
      final standalones =
          (map['standaloneExes'] as Map<String, dynamic>?)?.map(
                (k, v) => MapEntry(k, v.toString()),
              ) ??
              {};
      final savedBindings =
          ConsoleBindingsResolver.parseGlobalBindings(map['bindings']);
      final savedConsoleBindings =
          ConsoleBindingsResolver.parseConsoleBindings(map['consoleBindings']);
      final hideTouch = (map['autoHideTouchWithGamepad'] as bool?) ??
          (map['hideTouchWithGamepad'] as bool?) ??
          true;
      final touchHaptics = (map['touchHapticsEnabled'] as bool?) ?? true;
      final autoSaveLoad = (map['autoSaveLoad'] as bool?) ?? true;
      final globalAspect = (map['globalAspect'] as String?) ?? 'original';
      final globalFilter = (map['globalFilter'] as String?) ?? 'crisp';
      final showBezel = (map['showBezel'] as bool?) ?? true;
      if (mounted) {
        setState(() {
          _romFolders
            ..clear()
            ..addAll(folders);
          _folderCounts
            ..clear()
            ..addAll(counts);
          _standaloneExes
            ..clear()
            ..addAll(standalones);
          if (savedBindings.isNotEmpty) {
            _bindings = Map<String, String>.from(savedBindings);
          }
          _consoleBindings = savedConsoleBindings;
          _bindingProfileVersion++;
          _hideTouchWithGamepad = hideTouch;
          _touchHapticsEnabled = touchHaptics;
          _autoSaveLoad = autoSaveLoad;
          _globalAspect = switch (globalAspect) {
            'widescreen' => 'widescreen',
            'pixel' || 'pixelPerfect' => 'pixelPerfect',
            _ => 'original',
          };
          _globalFilter = switch (globalFilter) {
            'crt' || 'crtScanlines' => 'crtScanlines',
            'lcd' || 'lcdGrid' => 'lcdGrid',
            _ => 'crisp',
          };
          _showBezel = showBezel;
          _masterVolume = ((map['masterVolume'] as num?)?.toDouble() ?? 1.0)
              .clamp(0.0, 1.0);
          _fastForwardSpeed =
              ((map['fastForwardSpeed'] as num?)?.toDouble() ?? 2.0)
                  .clamp(1.5, 8.0);
          _audioLatencyMs = (map['audioLatencyMs'] as int?) ?? 64;
          _audioSampleRate = (map['audioSampleRate'] as int?) ?? 48000;
          _vsyncEnabled = (map['vsyncEnabled'] as bool?) ?? true;
          _rewindEnabled = (map['rewindEnabled'] as bool?) ?? false;
          _hardwareAccel = (map['hardwareAccel'] as bool?) ?? true;
          _showPerformanceHud = (map['showPerformanceHud'] as bool?) ?? false;
          _performanceProfile = PerformanceProfiles.fromWire(
            map['performanceProfile'] as String?,
          );
          _hwAccelN64Psp = (map['hwAccelN64Psp'] as bool?) ?? true;
          NativeBridge.instance.setHwAccel(_hwAccelN64Psp);
          final savedRes = map['coreResolutions'];
          if (savedRes is Map) {
            savedRes.forEach((k, v) {
              if (v is num) {
                final scale = v.toInt().clamp(1, 3);
                _coreResolutions[k.toString()] = scale;
                NativeBridge.instance.setCoreResolution(k.toString(), scale);
              }
            });
          }
          _logLevel = (map['logLevel'] as String?) ?? 'info';
        });
        widget.onStandaloneChanged
            ?.call(Map<String, String>.from(_standaloneExes));
      }
    } catch (_) {}
  }

  Future<void> _saveSettings() async {
    Map<String, dynamic> existing = <String, dynamic>{};
    try {
      final raw = await NativeBridge.instance.loadSettingsJson();
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          existing = Map<String, dynamic>.from(decoded);
        }
      }
    } catch (_) {}

    existing.addAll(<String, dynamic>{
      'romFolders': _romFolders,
      'folderCounts': _folderCounts,
      'standaloneExes': _standaloneExes,
      'bindings': _bindings,
      'consoleBindings': ConsoleBindingsResolver.toJson(_consoleBindings),
      'hideTouchWithGamepad': _hideTouchWithGamepad,
      'autoHideTouchWithGamepad': _hideTouchWithGamepad,
      'touchHapticsEnabled': _touchHapticsEnabled,
      'autoSaveLoad': _autoSaveLoad,
      'hwAccelN64Psp': _hwAccelN64Psp,
      'coreResolutions': _coreResolutions,
      'globalAspect': _globalAspect,
      'globalFilter': _globalFilter,
      'showBezel': _showBezel,
      'masterVolume': _masterVolume,
      'fastForwardSpeed': _fastForwardSpeed,
      'audioLatencyMs': _audioLatencyMs,
      'audioSampleRate': _audioSampleRate,
      'vsyncEnabled': _vsyncEnabled,
      'rewindEnabled': _rewindEnabled,
      'hardwareAccel': _hardwareAccel,
      'showPerformanceHud': _showPerformanceHud,
      'performanceProfile': _performanceProfile.name,
      'logLevel': _logLevel,
    });
    await NativeBridge.instance.saveSettingsJson(jsonEncode(existing));
    widget.onStandaloneChanged?.call(Map<String, String>.from(_standaloneExes));
  }

  Future<void> _backupSavesZip() async {
    if (_backingUpSaves) return;
    setState(() => _backingUpSaves = true);
    final zipPath = await NativeBridge.instance.backupSavesZip();
    if (mounted) {
      setState(() => _backingUpSaves = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            zipPath != null
                ? 'Backup salvo em: $zipPath'
                : 'Nenhum save encontrado ou falha ao gerar backup .zip.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.xl,
            Spacing.lg,
            Spacing.xl,
            Spacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.settings_rounded,
                    size: 22,
                    color: AppColors.accent,
                  ),
                  const SizedBox(width: Spacing.sm),
                  Text(
                    AppLocalizations.of(context)?.settingsTitle ?? 'Ajustes',
                    style: AppTypography.h3.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.text,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Spacing.md),
              SettingsTabs(
                selectedIndex: widget.selectedTab,
                onSelect: widget.onTabChanged,
              ),
            ],
          ),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: Motion.fast,
            child: KeyedSubtree(
              key: ValueKey<int>(widget.selectedTab),
              child: switch (widget.selectedTab) {
                0 => _buildGeneralTab(),
                1 => _buildFoldersAndBiosTab(),
                2 => _buildControlsTab(),
                3 => _buildRetroAchievementsTab(),
                4 => _buildGraphicsTab(),
                _ => _buildTechnicalTab(),
              },
            ),
          ),
        ),
      ],
    );
  }
}
