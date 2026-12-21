import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/bridge/native_bridge.dart';
import '../../../core/input/console_bindings.dart';
import '../../../core/profile/player_profile.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/console_branding.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/status_badge.dart';
import 'diagnostic_exporter.dart';
import 'tabs/cloud_sync_card.dart';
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
  bool _hwAccelN64Psp = false;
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

  List<BiosEntry> _biosEntries = <BiosEntry>[
    const BiosEntry(
      fileName: 'gba_bios.bin',
      system: 'Game Boy Advance',
      expectedMd5: 'a860e8c0b6d573d191e4ec7db1b1e4f6',
      requiredFile: false,
      status: BiosValidationStatus.missing,
    ),
    const BiosEntry(
      fileName: 'scph5501.bin',
      system: 'PlayStation 1 (NTSC-U)',
      expectedMd5: '490f666e1afb15b7362b406ed1cea246',
      requiredFile: true,
      status: BiosValidationStatus.missing,
    ),
    const BiosEntry(
      fileName: 'scph5500.bin',
      system: 'PlayStation 1 (NTSC-J)',
      expectedMd5: '8dd7d5296a650fac7319bce665a6a53c',
      requiredFile: true,
      status: BiosValidationStatus.missing,
    ),
    const BiosEntry(
      fileName: 'scph5502.bin',
      system: 'PlayStation 1 (PAL)',
      expectedMd5: '32736f17079d0b2b7024407c39bd3050',
      requiredFile: true,
      status: BiosValidationStatus.missing,
    ),
  ];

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

  static const String _currentAppVersion = '0.1.0';
  static const String _androidReleaseApiUrl =
      'https://api.github.com/repos/wanderssonalves/universal-emu/releases/tags/mobile-latest';
  static const String _androidApkDownloadUrl =
      'https://github.com/wanderssonalves/universal-emu/releases/download/mobile-latest/UniversalEmu-Android-arm64.apk';

  bool get _isAndroid => !kIsWeb && Platform.isAndroid;

  bool _checkingUpdates = false;
  String? _latestReleaseVersion;
  String? _latestReleaseUrl;
  String? _updateStatusMessage;
  bool _updateAvailable = false;

  void _updateState(VoidCallback fn) => setState(fn);

  static bool _isNewerVersion(String latest, String current) {
    List<int> parse(String v) {
      final clean =
          v.trim().replaceFirst(RegExp(r'^[vV]'), '').split('-').first;
      final parts = clean.split('.');
      return [
        for (var i = 0; i < 3; i++)
          i < parts.length ? (int.tryParse(parts[i]) ?? 0) : 0,
      ];
    }

    final a = parse(latest);
    final b = parse(current);
    for (var i = 0; i < 3; i++) {
      if (a[i] > b[i]) return true;
      if (a[i] < b[i]) return false;
    }
    return false;
  }

  Future<void> _checkForUpdates() async {
    if (_checkingUpdates || kIsWeb) return;
    setState(() {
      _checkingUpdates = true;
      _updateStatusMessage = null;
    });
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6);
    try {
      final isAndroid = _isAndroid;
      final uri = Uri.parse(
        isAndroid
            ? _androidReleaseApiUrl
            : 'https://api.github.com/repos/wanderssonalves/universal-emu/releases/latest',
      );
      final req = await client.getUrl(uri);
      req.headers
          .set(HttpHeaders.userAgentHeader, 'UniversalEmu/$_currentAppVersion');
      req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      final res = await req.close().timeout(const Duration(seconds: 6));
      final body = await res.transform(utf8.decoder).join();
      if (!mounted) return;
      if (res.statusCode == 200) {
        final data = jsonDecode(body);
        if (data is Map<String, dynamic>) {
          final tag = (data['tag_name'] as String?)?.trim() ?? '';
          final releaseName = (data['name'] as String?)?.trim() ?? '';
          final url = isAndroid
              ? _androidApkDownloadUrl
              : ((data['html_url'] as String?)?.trim() ??
                  'https://github.com/wanderssonalves/universal-emu/releases');
          final newer = isAndroid
              ? (tag.isNotEmpty &&
                  (tag == 'mobile-latest' ||
                      _isNewerVersion(tag, _currentAppVersion)))
              : (tag.isNotEmpty && _isNewerVersion(tag, _currentAppVersion));
          final displayTag =
              isAndroid && releaseName.isNotEmpty ? releaseName : tag;
          setState(() {
            _latestReleaseVersion = displayTag;
            _latestReleaseUrl = url;
            _updateAvailable = newer;
            _updateStatusMessage = newer
                ? (isAndroid
                    ? 'Build Android disponível: $displayTag (atual: v$_currentAppVersion)'
                    : 'Nova versão disponível: $displayTag (atual: v$_currentAppVersion)')
                : 'Você já está na versão mais recente (v$_currentAppVersion).';
          });
          return;
        }
      }
      setState(() {
        _updateAvailable = false;
        _updateStatusMessage = res.statusCode == 404
            ? 'Nenhuma release publicada ainda (v$_currentAppVersion).'
            : 'Não foi possível verificar atualizações (HTTP ${res.statusCode}).';
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _updateAvailable = false;
          _updateStatusMessage =
              'Sem conexão para verificar atualizações no momento.';
        });
      }
    } finally {
      client.close(force: true);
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
          _hwAccelN64Psp = (map['hwAccelN64Psp'] as bool?) ?? false;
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
                    'Ajustes',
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
