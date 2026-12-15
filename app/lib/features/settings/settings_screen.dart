import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/bridge/native_bridge.dart';
import '../../../core/profile/player_profile.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/console_branding.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/status_badge.dart';
import 'diagnostic_exporter.dart';
import 'widgets/ryujinx_controller_config.dart';

enum BiosValidationStatus { valid, missing, invalid }

class BiosEntry {
  final String fileName;
  final String system;
  final String expectedMd5;
  final bool requiredFile;
  final BiosValidationStatus status;

  const BiosEntry({
    required this.fileName,
    required this.system,
    required this.expectedMd5,
    required this.requiredFile,
    required this.status,
  });

  BiosEntry copyWith({BiosValidationStatus? status}) {
    return BiosEntry(
      fileName: fileName,
      system: system,
      expectedMd5: expectedMd5,
      requiredFile: requiredFile,
      status: status ?? this.status,
    );
  }
}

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

  static bool _isNewerVersion(String latest, String current) {
    List<int> parse(String v) {
      final clean = v.trim().replaceFirst(RegExp(r'^[vV]'), '').split('-').first;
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
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final isAndroid = _isAndroid;
      final uri = Uri.parse(
        isAndroid
            ? _androidReleaseApiUrl
            : 'https://api.github.com/repos/wanderssonalves/universal-emu/releases/latest',
      );
      final req = await client.getUrl(uri);
      req.headers.set(HttpHeaders.userAgentHeader, 'UniversalEmu/$_currentAppVersion');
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

  Future<void> _loadSettings() async {
    final raw = await NativeBridge.instance.loadSettingsJson();
    if (raw == null || raw.isEmpty) return;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final folders = (map['romFolders'] as List<dynamic>?)?.cast<String>() ?? [];
      final counts = (map['folderCounts'] as Map<String, dynamic>?)?.map(
            (k, v) => MapEntry(k, (v as num).toInt()),
          ) ??
          {};
      final standalones =
          (map['standaloneExes'] as Map<String, dynamic>?)?.map(
                (k, v) => MapEntry(k, v.toString()),
              ) ??
              {};
      final savedBindings = (map['bindings'] as Map<String, dynamic>?)?.map(
        (k, v) => MapEntry(k, v.toString()),
      );
      final hideTouch = (map['hideTouchWithGamepad'] as bool?) ?? true;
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
          if (savedBindings != null && savedBindings.isNotEmpty) {
            _bindings = Map<String, String>.from(savedBindings);
          }
          _hideTouchWithGamepad = hideTouch;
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
        widget.onStandaloneChanged?.call(Map<String, String>.from(_standaloneExes));
      }
    } catch (_) {}
  }

  Future<void> _saveSettings() async {
    final json = jsonEncode({
      'romFolders': _romFolders,
      'folderCounts': _folderCounts,
      'standaloneExes': _standaloneExes,
      'bindings': _bindings,
      'hideTouchWithGamepad': _hideTouchWithGamepad,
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
    await NativeBridge.instance.saveSettingsJson(json);
    widget.onStandaloneChanged?.call(Map<String, String>.from(_standaloneExes));
  }

  void _refreshBiosStatuses() {
    final updated = <BiosEntry>[];
    for (final entry in _biosEntries) {
      if (!NativeBridge.instance.biosExists(entry.fileName)) {
        updated.add(entry.copyWith(status: BiosValidationStatus.missing));
      } else {
        final code = NativeBridge.instance.validateBios(
          NativeBridge.instance.biosFilePath(entry.fileName),
          entry.expectedMd5,
        );
        updated.add(
          entry.copyWith(
            status: code == 1
                ? BiosValidationStatus.valid
                : BiosValidationStatus.invalid,
          ),
        );
      }
    }
    setState(() => _biosEntries = updated);
  }

  Future<void> _addAndScanFolder() async {
    if (!kIsWeb && Platform.isAndroid) {
      final importedPaths = await NativeBridge.instance.pickRomFolder();
      if (importedPaths.isEmpty) return;
      final folder = File(importedPaths.first).parent.path;
      if (!_romFolders.contains(folder)) {
        setState(() => _romFolders.add(folder));
      }
      final count = await widget.onScanRomFolder?.call(folder) ?? 0;
      if (mounted) {
        setState(() => _folderCounts[folder] = count);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('$count jogo(s) importado(s) da pasta selecionada.'),
          ),
        );
      }
      await _saveSettings();
      return;
    }

    final folder = await NativeBridge.instance.pickFolder();
    if (folder == null || folder.isEmpty) return;

    if (!_romFolders.contains(folder)) {
      setState(() => _romFolders.add(folder));
    }
    final count = await widget.onScanRomFolder?.call(folder) ?? 0;
    if (mounted) {
      setState(() => _folderCounts[folder] = count);
    }
    await _saveSettings();
  }

  Future<void> _scaffoldEmuDeckFolders() async {
    final romsPath = await NativeBridge.instance.scaffoldEmuDeckFolders();
    if (romsPath == null || romsPath.isEmpty) return;
    if (!_romFolders.contains(romsPath)) {
      setState(() => _romFolders.add(romsPath));
    }
    final count = await widget.onScanRomFolder?.call(romsPath) ?? 0;
    if (mounted) {
      setState(() => _folderCounts[romsPath] = count);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Estrutura EmuDeck criada em $romsPath ($count ROMs encontradas).'),
        ),
      );
    }
    await _saveSettings();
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

  Future<void> _importRealBios(int index) async {
    final entry = _biosEntries[index];
    final source = await NativeBridge.instance.pickSingleFile(
      title: 'Selecionar ${entry.fileName} (${entry.system})',
    );
    if (source == null || source.isEmpty) return;

    final code = await NativeBridge.instance.importBiosFile(
      source,
      entry.fileName,
      entry.expectedMd5,
    );
    _refreshBiosStatuses();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            code == 1
                ? '${entry.fileName} importada e validada (MD5 Válido)!'
                : '${entry.fileName} copiada, mas o hash MD5 não confere.',
          ),
        ),
      );
    }
  }

  String get _switchRootDir =>
      '${NativeBridge.instance.biosDir}${Platform.pathSeparator}switch';

  String get _switchSavesDir =>
      '$_switchRootDir${Platform.pathSeparator}bis${Platform.pathSeparator}user${Platform.pathSeparator}save';

  Future<void> _loadSwitchConfigAndStatus() async {
    if (!kIsWeb) {
      final sep = Platform.pathSeparator;
      final prodOk = File('$_switchRootDir${sep}system${sep}prod.keys').existsSync();
      final titleOk = File('$_switchRootDir${sep}system${sep}title.keys').existsSync();
      final motorOk = NativeBridge.instance.isCoreInstalled('ue_switch');
      if (mounted) {
        setState(() {
          _hasProdKeys = prodOk;
          _hasTitleKeys = titleOk;
          _switchMotorReady = motorOk;
        });
      }
      if (motorOk) {
        final fwVer = await NativeBridge.instance.getSwitchFirmwareVersion();
        if (mounted) {
          setState(() => _switchFwVersion = fwVer);
        }
      }
    }
  }

  void _refreshNextGenFirmwareStatus() {
    var ps3Motor = NativeBridge.instance.isCoreInstalled('ue_ps3');
    final vitaMotor = NativeBridge.instance.isCoreInstalled('ue_vita');
    var ps3Fw = false;
    var vitaFw = false;
    String? detectedRpcs3;
    if (!kIsWeb) {
      final sep = Platform.pathSeparator;
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      final userProfile = Platform.environment['USERPROFILE'] ?? '';
      final rpcs3Candidates = <String>[
        if ((_standaloneExes['ue_ps3'] ?? '').isNotEmpty) _standaloneExes['ue_ps3']!,
        '$exeDir${sep}emulators${sep}rpcs3${sep}rpcs3.exe',
        if (userProfile.isNotEmpty)
          '$userProfile${sep}Downloads${sep}UniversalEmu_Emuladores${sep}RPCS3${sep}rpcs3.exe',
      ];
      for (final p in rpcs3Candidates) {
        if (File(p).existsSync()) {
          detectedRpcs3 = p;
          ps3Motor = true;
          break;
        }
      }
      final bios = NativeBridge.instance.biosDir;
      ps3Fw = File('$bios${sep}PS3UPDAT.PUP').existsSync() ||
          File('$bios${sep}rpcs3${sep}PS3UPDAT.PUP').existsSync() ||
          Directory('$bios${sep}rpcs3${sep}dev_flash').existsSync();
      vitaFw = File('$bios${sep}PSP2UPDAT.PUP').existsSync() ||
          File('$bios${sep}PSVUPDAT.PUP').existsSync() ||
          File('$bios${sep}vita3k${sep}PSP2UPDAT.PUP').existsSync() ||
          Directory('$bios${sep}vita3k${sep}vs0').existsSync() ||
          Directory('$bios${sep}vita3k${sep}os0').existsSync();
    }
    if (mounted) {
      setState(() {
        _ps3MotorReady = ps3Motor;
        _ps3FirmwareReady = ps3Fw;
        _rpcs3Path = detectedRpcs3;
        _vitaMotorReady = vitaMotor;
        _vitaFirmwareReady = vitaFw;
      });
    }
  }

  Future<void> _importNextGenFirmware({
    required String systemName,
    required String targetFileName,
  }) async {
    final source = await NativeBridge.instance.pickSingleFile(
      title: 'Selecionar $targetFileName ($systemName)',
    );
    if (source == null || source.isEmpty || kIsWeb) return;
    try {
      final biosDir = Directory(NativeBridge.instance.biosDir);
      if (!biosDir.existsSync()) biosDir.createSync(recursive: true);
      final dest = '${biosDir.path}${Platform.pathSeparator}$targetFileName';
      await File(source).copy(dest);
      _refreshNextGenFirmwareStatus();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('$targetFileName importado para $systemName!'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Falha ao importar $targetFileName: $e'),
          ),
        );
      }
    }
  }

  Future<void> _importSwitchKey(String fileName) async {
    final path = await NativeBridge.instance.pickSingleFile(
      title: 'Selecionar $fileName (Nintendo Switch)',
    );
    if (path == null || path.isEmpty) return;
    final ok = await NativeBridge.instance.importSwitchKeyFile(path, fileName);
    await _loadSwitchConfigAndStatus();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            ok
                ? '$fileName importado com sucesso.'
                : 'Não foi possível importar $fileName.',
          ),
        ),
      );
    }
  }

  Future<void> _importSwitchFirmware({required bool fromZip}) async {
    final src = fromZip
        ? await NativeBridge.instance.pickSingleFile(
            title: 'Selecionar Firmware do Nintendo Switch (.zip)',
          )
        : await NativeBridge.instance.pickFolder();
    if (src == null || src.isEmpty) return;
    setState(() => _installingSwitchFw = true);
    final res = await NativeBridge.instance.installSwitchFirmware(src);
    await _loadSwitchConfigAndStatus();
    if (mounted) {
      setState(() => _installingSwitchFw = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            res.version != null
                ? 'Firmware Switch instalado: ${res.version}'
                : (res.error ?? 'Falha ao instalar firmware do Switch.'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Header + 4 SettingsTabs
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
                  const Icon(Icons.settings_rounded,
                      size: 22, color: AppColors.accent),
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

  Widget _buildFoldersAndBiosTab() {
    final isWide = MediaQuery.sizeOf(context).width >= 960;

    final leftCol = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Pastas de ROMs',
          style: AppTypography.title.copyWith(color: AppColors.text),
        ),
        const SizedBox(height: Spacing.xs),
        Text(
          'Define onde seus jogos (ROMs) estão armazenados.',
          style: AppTypography.caption.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: Spacing.md),
        if (_romFolders.isEmpty)
          Container(
            padding: const EdgeInsets.all(Spacing.lg),
            decoration: AppTheme.cardDecoration(radius: Radii.md),
            child: Row(
              children: [
                const Icon(Icons.folder_open_rounded,
                    color: AppColors.warning, size: 28),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Text(
                    'Nenhuma pasta configurada ainda.\nAdicione uma pasta abaixo para escanear seus jogos.',
                    style: AppTypography.caption
                        .copyWith(color: AppColors.textMuted),
                  ),
                ),
              ],
            ),
          )
        else
          for (final folder in _romFolders) ...[
            RomFolderCard(
              path: folder,
              gameCount: _folderCounts[folder],
              onRescan: () async {
                final c = await widget.onScanRomFolder?.call(folder) ?? 0;
                if (mounted) {
                  setState(() => _folderCounts[folder] = c);
                  await _saveSettings();
                }
              },
              onRemove: () async {
                setState(() {
                  _romFolders.remove(folder);
                  _folderCounts.remove(folder);
                });
                await _saveSettings();
              },
            ),
            const SizedBox(height: Spacing.sm),
          ],
        const SizedBox(height: Spacing.md),
        SizedBox(
          width: double.infinity,
          child: FocusableButton(
            onPressed: _addAndScanFolder,
            backgroundColor: AppColors.accent,
            borderColor: AppColors.accent,
            foregroundColor: AppColors.onAccent,
            borderRadius: Radii.sm,
            padding: const EdgeInsets.symmetric(vertical: Spacing.md),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.add_rounded, size: 18, color: AppColors.onAccent),
                SizedBox(width: Spacing.sm),
                Flexible(
                  child: Text(
                    'Adicionar Pasta de ROMs',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.onAccent),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Spacing.sm),
        SizedBox(
          width: double.infinity,
          child: FocusableButton(
            onPressed: _scaffoldEmuDeckFolders,
            backgroundColor: AppColors.surfaceAlt,
            borderColor: AppColors.border,
            foregroundColor: AppColors.text,
            borderRadius: Radii.sm,
            padding: const EdgeInsets.symmetric(vertical: Spacing.md),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.create_new_folder_outlined,
                    size: 18, color: AppColors.accent),
                SizedBox(width: Spacing.sm),
                Flexible(
                  child: Text(
                    'Criar Estrutura de Pastas (EmuDeck)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );

    final validBiosCount = _biosEntries
        .where((e) => e.status == BiosValidationStatus.valid)
        .length;
    final missingBiosCount = _biosEntries.length - validBiosCount;
    final biosSummaryVariant = missingBiosCount == 0
        ? BadgeVariant.success
        : (validBiosCount > 0 ? BadgeVariant.warning : BadgeVariant.danger);

    final rightCol = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(Spacing.lg),
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: Spacing.sm,
                runSpacing: Spacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Icon(Icons.memory_rounded,
                      size: 18, color: AppColors.accent),
                  Text(
                    'Arquivos de BIOS',
                    style: AppTypography.title.copyWith(color: AppColors.text),
                  ),
                  StatusBadge(
                    label: '$validBiosCount/${_biosEntries.length} OK'
                        '${missingBiosCount > 0 ? ' • $missingBiosCount aus.' : ''}',
                    variant: biosSummaryVariant,
                  ),
                  IconButton(
                    tooltip: 'Abrir pasta de BIOS',
                    icon: const Icon(Icons.folder_open_rounded,
                        size: 18, color: AppColors.textMuted),
                    onPressed: () => NativeBridge.instance
                        .openFolderInExplorer(NativeBridge.instance.biosDir),
                  ),
                ],
              ),
              const SizedBox(height: Spacing.xs),
              Text(
                'Gerencie e valide os arquivos de BIOS necessários.',
                style: AppTypography.caption.copyWith(color: AppColors.textMuted),
              ),
              const SizedBox(height: Spacing.md),
              for (int i = 0; i < _biosEntries.length; i++) ...[
                BiosCard(
                  entry: _biosEntries[i],
                  onImport: () => _importRealBios(i),
                  onRevalidate: _refreshBiosStatuses,
                ),
                if (i < _biosEntries.length - 1)
                  const SizedBox(height: Spacing.sm),
              ],
            ],
          ),
        ),
        if (!_isAndroid) ...[
          const SizedBox(height: Spacing.lg),
          Container(
            padding: const EdgeInsets.all(Spacing.lg),
            decoration: AppTheme.cardDecoration(radius: Radii.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.system_update_alt_rounded,
                        size: 18, color: AppColors.accent),
                    const SizedBox(width: Spacing.sm),
                    Expanded(
                      child: Text(
                        'Firmware & Requisitos — PS3 (RPCS3) & PS Vita (Vita3K)',
                        style: AppTypography.title.copyWith(color: AppColors.text),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Reverificar status',
                      icon: const Icon(Icons.refresh_rounded,
                          size: 18, color: AppColors.textMuted),
                      onPressed: _refreshNextGenFirmwareStatus,
                    ),
                  ],
                ),
                const SizedBox(height: Spacing.xs),
                Text(
                  'Sistemas de 7ª/8ª geração exigem firmware oficial (.PUP) na pasta de BIOS além do motor correspondente.',
                  style: AppTypography.caption.copyWith(color: AppColors.textMuted),
                ),
                const SizedBox(height: Spacing.md),
                _NextGenFirmwareRow(
                  brand: ConsoleBranding.of('ue_ps3'),
                  title: 'PlayStation 3 (RPCS3)',
                  requirement: _rpcs3Path != null
                      ? 'RPCS3 detectado: $_rpcs3Path • Requer PS3UPDAT.PUP'
                      : 'Instale em emulators\\rpcs3\\rpcs3.exe • Requer PS3UPDAT.PUP',
                  motorReady: _ps3MotorReady,
                  firmwareReady: _ps3FirmwareReady,
                  onImport: () => _importNextGenFirmware(
                    systemName: 'PlayStation 3',
                    targetFileName: 'PS3UPDAT.PUP',
                  ),
                  onOpenFolder: () => NativeBridge.instance.openFolderInExplorer(
                    _rpcs3Path != null
                        ? File(_rpcs3Path!).parent.path
                        : NativeBridge.instance.biosDir,
                  ),
                ),
                const SizedBox(height: Spacing.sm),
                _NextGenFirmwareRow(
                  brand: ConsoleBranding.of('ue_vita'),
                  title: 'PlayStation Vita (vita3k)',
                  requirement:
                      'Requer PSP2UPDAT.PUP / PSVUPDAT.PUP (ou pasta vita3k/vs0)',
                  motorReady: _vitaMotorReady,
                  firmwareReady: _vitaFirmwareReady,
                  onImport: () => _importNextGenFirmware(
                    systemName: 'PlayStation Vita',
                    targetFileName: 'PSP2UPDAT.PUP',
                  ),
                  onOpenFolder: () => NativeBridge.instance
                      .openFolderInExplorer(NativeBridge.instance.biosDir),
                ),
              ],
            ),
          ),
        ],
      ],
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
      child: isWide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 4, child: leftCol),
                const SizedBox(width: 20),
                Expanded(flex: 6, child: rightCol),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                leftCol,
                const SizedBox(height: 20),
                rightCol,
              ],
            ),
    );
  }

  Widget _buildGeneralTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Spacing.xl,
        Spacing.xs,
        Spacing.xl,
        Spacing.xl,
      ),
      children: [
        Text(
          'Quick Settings Globais (estilo EmuDeck)',
          style: AppTypography.title.copyWith(color: AppColors.text),
        ),
        const SizedBox(height: Spacing.xs),
        Text(
          'Aplica automaticamente em todos os emuladores integrados ao iniciar e sair dos jogos.',
          style: AppTypography.caption.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: Spacing.md),
        Container(
          padding: const EdgeInsets.all(Spacing.lg),
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Auto-Save / Auto-Load (Quick Resume)'),
                  subtitle: Text(
                    'Salva automaticamente ao sair do jogo e retoma do mesmo ponto ao abrir.',
                    style: AppTypography.caption.copyWith(color: AppColors.textMuted),
                  ),
                  value: _autoSaveLoad,
                  onChanged: (v) async {
                    setState(() => _autoSaveLoad = v);
                    await _saveSettings();
                  },
                ),
                const Divider(height: Spacing.lg, color: AppColors.borderSubtle),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Exibir Bezel / Moldura do Console'),
                  subtitle: Text(
                    'Mostra a moldura temática do console ao redor da tela do jogo.',
                    style: AppTypography.caption.copyWith(color: AppColors.textMuted),
                  ),
                  value: _showBezel,
                  onChanged: (v) async {
                    setState(() => _showBezel = v);
                    await _saveSettings();
                  },
                ),
                const Divider(height: Spacing.lg, color: AppColors.borderSubtle),
                Text(
                  'Proporção de Tela Global',
                  style: AppTypography.caption.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: Spacing.sm),
                Wrap(
                  spacing: Spacing.sm,
                  runSpacing: Spacing.sm,
                  children: [
                    for (final (value, label) in const [
                      ('original', 'Original (4:3)'),
                      ('widescreen', 'Widescreen (16:9)'),
                      ('pixelPerfect', 'Pixel Perfect'),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        selected: _globalAspect == value,
                        selectedColor: AppColors.accentSoft,
                        side: BorderSide(
                          color: _globalAspect == value
                              ? AppColors.accent
                              : AppColors.border,
                        ),
                        onSelected: (_) async {
                          setState(() => _globalAspect = value);
                          await _saveSettings();
                        },
                      ),
                  ],
                ),
                const SizedBox(height: Spacing.md),
                Text(
                  'Filtro Visual Global (Shaders)',
                  style: AppTypography.caption.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: Spacing.sm),
                Wrap(
                  spacing: Spacing.sm,
                  runSpacing: Spacing.sm,
                  children: [
                    for (final (value, label) in const [
                      ('crisp', 'Nítido (Crisp)'),
                      ('crtScanlines', 'CRT Scanlines'),
                      ('lcdGrid', 'Grade LCD'),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        selected: _globalFilter == value,
                        selectedColor: AppColors.accentSoft,
                        side: BorderSide(
                          color: _globalFilter == value
                              ? AppColors.accent
                              : AppColors.border,
                        ),
                        onSelected: (_) async {
                          setState(() => _globalFilter = value);
                          await _saveSettings();
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Spacing.lg),
        Container(
          padding: const EdgeInsets.all(Spacing.lg),
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final info = Row(
                children: [
                  const Icon(Icons.archive_outlined,
                      size: 26, color: AppColors.accent),
                  const SizedBox(width: Spacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Backup Rápido de Saves & States',
                          style: AppTypography.title.copyWith(
                            fontSize: 14,
                            color: AppColors.text,
                          ),
                        ),
                        const SizedBox(height: Spacing.xxs),
                        Text(
                          'Compacta todos os saves em um .zip na pasta Downloads.',
                          style: AppTypography.caption
                              .copyWith(color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              );
              final actions = Wrap(
                spacing: Spacing.sm,
                runSpacing: Spacing.sm,
                children: [
                  FocusableButton(
                    onPressed: _backingUpSaves ? null : _backupSavesZip,
                    backgroundColor: AppColors.accent,
                    borderColor: AppColors.accent,
                    foregroundColor: AppColors.onAccent,
                    borderRadius: Radii.sm,
                    child: Text(
                      _backingUpSaves ? 'Compactando...' : 'Backup (.zip)',
                      style: const TextStyle(color: AppColors.onAccent),
                    ),
                  ),
                  FocusableButton(
                    onPressed: () => NativeBridge.instance
                        .openFolderInExplorer(NativeBridge.instance.savesDir),
                    backgroundColor: AppColors.surfaceAlt,
                    borderColor: AppColors.border,
                    foregroundColor: AppColors.text,
                    borderRadius: Radii.sm,
                    child: const Text('Abrir Pasta de Saves'),
                  ),
                ],
              );
              if (constraints.maxWidth < 560) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    info,
                    const SizedBox(height: Spacing.md),
                    actions,
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: info),
                  const SizedBox(width: Spacing.md),
                  actions,
                ],
              );
            },
          ),
        ),
        if (!_isAndroid) ...[
          const SizedBox(height: Spacing.xl),
          Text(
            'Nintendo Switch — Firmware, Chaves & Desempenho',
            style: AppTypography.title.copyWith(color: AppColors.text),
          ),
          const SizedBox(height: Spacing.xs),
          Text(
            'Motor integrado nativo (OpenGL 4.5 + runtime privado). Importe suas chaves e firmware para executar jogos comerciais.',
            style: AppTypography.caption.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: Spacing.md),
          Container(
            padding: const EdgeInsets.all(Spacing.lg),
            decoration: AppTheme.cardDecoration(radius: Radii.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ConsoleLogo(brand: ConsoleBranding.of('ue_switch'), size: 36),
                    const SizedBox(width: Spacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _switchMotorReady
                                ? 'Motor Switch instalado e pronto'
                                : 'Motor Switch ausente (ue_switch_libretro.dll / ue_switch)',
                            style: AppTypography.title.copyWith(fontSize: 14),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Firmware: ${(_switchFwVersion != null && _switchFwVersion!.isNotEmpty) ? _switchFwVersion! : 'Não instalado'}  •  prod.keys: ${_hasProdKeys ? 'OK' : 'Ausente'}  •  title.keys: ${_hasTitleKeys ? 'OK' : 'Opcional'}',
                            style: AppTypography.mono.copyWith(
                              fontSize: 11.5,
                              color: (_hasProdKeys && _switchFwVersion != null && _switchFwVersion!.isNotEmpty)
                                  ? AppColors.accent
                                  : AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Spacing.md),
                Wrap(
                  spacing: Spacing.sm,
                  runSpacing: Spacing.sm,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _importSwitchKey('prod.keys'),
                      icon: Icon(
                        _hasProdKeys ? Icons.check_circle_outline : Icons.vpn_key_outlined,
                        size: 16,
                      ),
                      label: Text(_hasProdKeys ? 'Atualizar prod.keys' : 'Importar prod.keys'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _importSwitchKey('title.keys'),
                      icon: Icon(
                        _hasTitleKeys ? Icons.check_circle_outline : Icons.key_outlined,
                        size: 16,
                      ),
                      label: Text(_hasTitleKeys ? 'Atualizar title.keys' : 'Importar title.keys'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: _installingSwitchFw
                          ? null
                          : () => _importSwitchFirmware(fromZip: true),
                      icon: const Icon(Icons.archive_outlined, size: 16),
                      label: Text(_installingSwitchFw ? 'Instalando...' : 'Firmware (.zip)'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _installingSwitchFw
                          ? null
                          : () => _importSwitchFirmware(fromZip: false),
                      icon: const Icon(Icons.folder_open_rounded, size: 16),
                      label: const Text('Firmware (Pasta)'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => NativeBridge.instance.openFolderInExplorer(_switchSavesDir),
                      icon: const Icon(Icons.save_outlined, size: 16),
                      label: const Text('Pasta de Saves'),
                    ),
                  ],
                ),
                const SizedBox(height: Spacing.md),
                const Divider(color: AppColors.borderSubtle),
                const SizedBox(height: Spacing.sm),
                Text(
                  'Nintendo Switch roda via Ryujinx standalone (emulators\\ryujinx\\). '
                  'Configurações gráficas, Updates/DLCs e modo Docked são gerenciados diretamente pelo Ryujinx.',
                  style: AppTypography.caption.copyWith(color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: Spacing.lg),
        Container(
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              title: const Text('Ocultar controles touch com gamepad físico'),
              subtitle: Text(
                'Esconde os botões na tela quando um controle USB/Bluetooth estiver conectado.',
                style: AppTypography.caption.copyWith(color: AppColors.textMuted),
              ),
              value: _hideTouchWithGamepad,
              onChanged: (v) async {
                setState(() => _hideTouchWithGamepad = v);
                await _saveSettings();
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildControlsTab() {
    final gamepadActive = NativeBridge.instance.pollUiGamepad() != 0;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(Spacing.lg),
            decoration: AppTheme.cardDecoration(radius: Radii.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: Spacing.sm,
                  runSpacing: Spacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Icon(Icons.groups_outlined,
                        size: 20, color: AppColors.accent),
                    Text(
                      'Multiplayer & Controles Locais (Local Pads)',
                      style: AppTypography.title.copyWith(color: AppColors.text),
                    ),
                    StatusBadge(
                      label: gamepadActive
                          ? 'Gamepad XInput ativo'
                          : 'Teclado + XInput pronto',
                      variant: gamepadActive
                          ? BadgeVariant.success
                          : BadgeVariant.neutral,
                    ),
                  ],
                ),
                const SizedBox(height: Spacing.xs),
                Text(
                  'Até 4 jogadores locais via XInput (Xbox/DualSense via DS4Windows) e teclado no Jogador 1.',
                  style: AppTypography.caption.copyWith(color: AppColors.textMuted),
                ),
                const SizedBox(height: Spacing.md),
                Wrap(
                  spacing: Spacing.sm,
                  runSpacing: Spacing.sm,
                  children: const [
                    _LocalPadChip(
                      slot: 'P1',
                      device: 'Teclado + XInput 0',
                      active: true,
                    ),
                    _LocalPadChip(
                      slot: 'P2',
                      device: 'XInput 1 (Automático)',
                      active: false,
                    ),
                    _LocalPadChip(
                      slot: 'P3',
                      device: 'XInput 2 (Automático)',
                      active: false,
                    ),
                    _LocalPadChip(
                      slot: 'P4',
                      device: 'XInput 3 (Automático)',
                      active: false,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: Spacing.md),
          RyujinxControllerConfig(
            initialBindings: _bindings,
            onSaveBindings: (updated) async {
              setState(() => _bindings = updated);
              await _saveSettings();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildRetroAchievementsTab() {
    return ListenableBuilder(
      listenable: PlayerProfileStore.instance,
      builder: (context, _) {
        final profile = PlayerProfileStore.instance;
        final lp = profile.levelProgress;
        if (_displayNameCtrl.text.isEmpty) {
          _displayNameCtrl.text = profile.displayName;
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(24, 6, 24, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(Spacing.lg),
              decoration: AppTheme.cardDecoration(radius: Radii.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.military_tech, color: AppColors.accent),
                      const SizedBox(width: Spacing.sm),
                      Expanded(
                        child: Text(
                          'Perfil & Sistema de XP • Nível ${lp.level}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.title.copyWith(color: AppColors.text),
                        ),
                      ),
                      const SizedBox(width: Spacing.sm),
                      Text(
                        '${lp.totalXp} XP total',
                        style: AppTypography.mono.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.accent,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Spacing.sm),
                  ClipRRect(
                    borderRadius: Radii.xsAll,
                    child: LinearProgressIndicator(
                      value: lp.fraction,
                      minHeight: 8,
                      backgroundColor: AppColors.border,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        AppColors.accent,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${lp.xpIntoLevel} / ${lp.xpForNextLevel} XP para o Nível ${lp.level + 1} • Ganhe XP jogando (10 XP/min), completando marcos e desbloqueando conquistas.',
                    style: AppTypography.caption
                        .copyWith(color: AppColors.textMuted),
                  ),
                  const SizedBox(height: Spacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _displayNameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nome do Jogador',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: Spacing.sm),
                      FilledButton(
                        onPressed: () async {
                          await profile.setDisplayName(_displayNameCtrl.text);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                behavior: SnackBarBehavior.floating,
                                content: Text('Nome atualizado!'),
                              ),
                            );
                          }
                        },
                        child: const Text('Salvar Nome'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: Spacing.lg),
            Container(
              padding: const EdgeInsets.all(Spacing.lg),
              decoration: AppTheme.cardDecoration(radius: Radii.md),
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.emoji_events, color: AppColors.accent),
                        const SizedBox(width: Spacing.sm),
                        Expanded(
                          child: Text(
                            'RetroAchievements',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.title.copyWith(color: AppColors.text),
                          ),
                        ),
                        const SizedBox(width: Spacing.sm),
                        StatusBadge(
                          label: profile.raConnected ? 'Conectado' : 'Desconectado',
                          variant: profile.raConnected
                              ? BadgeVariant.success
                              : BadgeVariant.neutral,
                        ),
                      ],
                    ),
                    const SizedBox(height: Spacing.sm),
                    Text(
                      'Conecte sua conta gratuita de retroachievements.org para desbloquear conquistas em tempo real durante o jogo e ganhar XP bônus.',
                      style: AppTypography.caption
                          .copyWith(color: AppColors.textMuted),
                    ),
                    const SizedBox(height: Spacing.md),
                    if (profile.raConnected) ...[
                      Container(
                        padding: const EdgeInsets.all(Spacing.md),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceAlt,
                          borderRadius: Radii.smAll,
                          border: Border.all(color: AppColors.borderSubtle),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    profile.raUsername ?? '',
                                    style: AppTypography.title.copyWith(
                                      fontSize: 15,
                                      color: AppColors.text,
                                    ),
                                  ),
                                  const SizedBox(height: Spacing.xxs),
                                  Text(
                                    '${profile.raScore} pts (Hardcore) • ${profile.raScoreCasual} pts (Softcore)',
                                    style: AppTypography.mono
                                        .copyWith(color: AppColors.textMuted),
                                  ),
                                ],
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => profile.logoutRetroAchievements(),
                              icon: const Icon(Icons.logout, size: 16),
                              label: const Text('Desconectar'),
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final userField = TextField(
                            controller: _raUserCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Usuário RetroAchievements',
                              isDense: true,
                            ),
                          );
                          final passField = TextField(
                            controller: _raPassCtrl,
                            obscureText: true,
                            decoration: const InputDecoration(
                              labelText: 'Senha',
                              isDense: true,
                            ),
                          );
                          final loginBtn = FilledButton.icon(
                            onPressed: profile.raConnecting
                                ? null
                                : () async {
                                    final err = await profile.loginRetroAchievements(
                                      _raUserCtrl.text,
                                      _raPassCtrl.text,
                                    );
                                    if (err == null) {
                                      _raPassCtrl.clear();
                                    }
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          behavior: SnackBarBehavior.floating,
                                          content: Text(
                                            err == null
                                                ? 'Conectado ao RetroAchievements!'
                                                : 'Erro: $err',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                            icon: profile.raConnecting
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.login, size: 16),
                            label: Text(
                                profile.raConnecting ? 'Conectando...' : 'Entrar'),
                          );

                          if (constraints.maxWidth < 520) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                userField,
                                const SizedBox(height: Spacing.sm),
                                passField,
                                const SizedBox(height: Spacing.sm),
                                loginBtn,
                              ],
                            );
                          }
                          return Row(
                            children: [
                              Expanded(child: userField),
                              const SizedBox(width: 10),
                              Expanded(child: passField),
                              const SizedBox(width: 10),
                              loginBtn,
                            ],
                          );
                        },
                      ),
                      if (profile.raError != null) ...[
                        const SizedBox(height: Spacing.sm),
                        Text(
                          profile.raError!,
                          style: AppTypography.caption
                              .copyWith(color: AppColors.danger),
                        ),
                      ],
                    ],
                    const SizedBox(height: Spacing.sm),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Modo Hardcore (+50% XP por conquista)'),
                      subtitle: Text(
                        'Desbloqueia conquistas no ranking Hardcore oficial do RetroAchievements.',
                        style: AppTypography.caption
                            .copyWith(color: AppColors.textMuted),
                      ),
                      value: profile.raHardcore,
                      onChanged: (v) => profile.setHardcore(v),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _clearCoverCache() async {
    if (kIsWeb) return;
    var removed = 0;
    try {
      final dir = Directory(NativeBridge.instance.coversDir);
      if (dir.existsSync()) {
        for (final entity in dir.listSync(recursive: true)) {
          if (entity is File && entity.path.toLowerCase().endsWith('.png')) {
            entity.deleteSync();
            removed++;
          }
        }
      }
    } catch (_) {}
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Cache de capas limpo ($removed arquivos removidos).'),
        ),
      );
    }
  }

  Widget _buildGraphicsTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Spacing.xl,
        Spacing.sm,
        Spacing.xl,
        Spacing.xxl,
      ),
      children: [
        _EdenSectionHeader(title: 'API Gráfica & Otimização'),
        const SizedBox(height: Spacing.md),
        _EdenDropdownRow<bool>(
          label: 'Backend Gráfico:',
          value: _hardwareAccel,
          items: const [
            DropdownMenuItem(value: true, child: Text('OpenGL 4.5 (Hardware)')),
            DropdownMenuItem(value: false, child: Text('Software (CPU)')),
          ],
          onChanged: (v) async {
            if (v == null) return;
            setState(() => _hardwareAccel = v);
            await _saveSettings();
          },
        ),
        const SizedBox(height: Spacing.sm),
        _EdenDropdownRow<bool>(
          label: 'Sincronização Vertical (VSync):',
          value: _vsyncEnabled,
          items: const [
            DropdownMenuItem(value: true, child: Text('Ativado (60 Hz)')),
            DropdownMenuItem(value: false, child: Text('Desativado')),
          ],
          onChanged: (v) async {
            if (v == null) return;
            setState(() => _vsyncEnabled = v);
            await _saveSettings();
          },
        ),
        const SizedBox(height: Spacing.lg),
        const Divider(color: AppColors.borderSubtle),
        const SizedBox(height: Spacing.md),
        _EdenSectionHeader(title: 'Resolução Interna 3D por Console'),
        const SizedBox(height: Spacing.sm),
        for (final console in _res3dConsoles) ...[
          _EdenDropdownRow<int>(
            label: '${console.label}:',
            value: (_coreResolutions[console.coreId] ?? 2).clamp(1, 3),
            items: const [
              DropdownMenuItem(value: 1, child: Text('1x Nativo')),
              DropdownMenuItem(value: 2, child: Text('2x HD')),
              DropdownMenuItem(value: 3, child: Text('3x Full HD')),
            ],
            onChanged: (v) async {
              if (v == null) return;
              setState(() => _coreResolutions[console.coreId] = v);
              NativeBridge.instance.setCoreResolution(console.coreId, v);
              await _saveSettings();
            },
          ),
          const SizedBox(height: Spacing.sm),
        ],
        const SizedBox(height: Spacing.sm),
        const Divider(color: AppColors.borderSubtle),
        const SizedBox(height: Spacing.md),
        _EdenSectionHeader(title: 'Recursos & Melhorias'),
        const SizedBox(height: Spacing.sm),
        _EdenCheckRow(
          label: 'Aceleração por Hardware & Shader Cache',
          value: _hardwareAccel,
          onChanged: (v) async {
            setState(() => _hardwareAccel = v);
            await _saveSettings();
          },
        ),
        _EdenCheckRow(
          label: 'Exibir Moldura (Bezel) ao redor da tela',
          value: _showBezel,
          onChanged: (v) async {
            setState(() => _showBezel = v);
            await _saveSettings();
          },
        ),
        _EdenCheckRow(
          label: 'Auto Save / Quick Resume ao sair do jogo',
          value: _autoSaveLoad,
          onChanged: (v) async {
            setState(() => _autoSaveLoad = v);
            await _saveSettings();
          },
        ),
        const SizedBox(height: Spacing.md),
        _EdenDropdownRow<String>(
          label: 'Filtro de Escala:',
          value: _globalFilter,
          items: const [
            DropdownMenuItem(value: 'crisp', child: Text('Nítido (Nearest)')),
            DropdownMenuItem(value: 'crtScanlines', child: Text('CRT Scanlines')),
            DropdownMenuItem(value: 'lcdGrid', child: Text('LCD Grid')),
          ],
          onChanged: (v) async {
            if (v == null) return;
            setState(() => _globalFilter = v);
            await _saveSettings();
          },
        ),
        const SizedBox(height: Spacing.sm),
        _EdenDropdownRow<String>(
          label: 'Proporção da Tela (Aspect Ratio):',
          value: _globalAspect,
          items: const [
            DropdownMenuItem(value: 'widescreen', child: Text('16:9 (Tela Cheia)')),
            DropdownMenuItem(value: 'original', child: Text('4:3 (Original)')),
            DropdownMenuItem(value: 'pixelPerfect', child: Text('Pixel Perfect')),
          ],
          onChanged: (v) async {
            if (v == null) return;
            setState(() => _globalAspect = v);
            await _saveSettings();
          },
        ),
      ],
    );
  }

  Widget _buildTechnicalTab() {
    final paths = <(String, String)>[
      ('Raiz de Dados', NativeBridge.instance.dataRootDir),
      ('Motores (Cores)', NativeBridge.instance.coresDir),
      ('BIOS / Firmware', NativeBridge.instance.biosDir),
      ('Saves & States', NativeBridge.instance.savesDir),
      ('Cache de Capas', NativeBridge.instance.coversDir),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Spacing.xl,
        Spacing.xs,
        Spacing.xl,
        Spacing.xl,
      ),
      children: [
        // Vídeo & Renderização
        Container(
          padding: const EdgeInsets.all(Spacing.lg),
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.display_settings_outlined,
                        size: 18, color: AppColors.accent),
                    const SizedBox(width: Spacing.sm),
                    Expanded(
                      child: Text(
                        'Vídeo & Renderização',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.h3,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Spacing.md),
                _EdenDropdownRow<String>(
                  label: 'Proporção de Tela Padrão',
                  value: _globalAspect,
                  items: const [
                    DropdownMenuItem(value: 'original', child: Text('Original (4:3)')),
                    DropdownMenuItem(value: 'widescreen', child: Text('Widescreen (16:9)')),
                    DropdownMenuItem(value: 'pixelPerfect', child: Text('Pixel Perfect')),
                  ],
                  onChanged: (v) async {
                    if (v == null) return;
                    setState(() => _globalAspect = v);
                    await _saveSettings();
                  },
                ),
                const SizedBox(height: Spacing.sm),
                _EdenDropdownRow<String>(
                  label: 'Shader / Filtro de Imagem',
                  value: _globalFilter,
                  items: const [
                    DropdownMenuItem(value: 'crisp', child: Text('Nítido (Nearest)')),
                    DropdownMenuItem(value: 'crtScanlines', child: Text('CRT Scanlines')),
                    DropdownMenuItem(value: 'lcdGrid', child: Text('LCD Grid')),
                  ],
                  onChanged: (v) async {
                    if (v == null) return;
                    setState(() => _globalFilter = v);
                    await _saveSettings();
                  },
                ),
                const SizedBox(height: Spacing.sm),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('V-Sync (Sincronização Vertical)'),
                  subtitle: Text(
                    'Sincroniza quadros a 60 Hz para evitar tearing.',
                    style: AppTypography.caption.copyWith(color: AppColors.textMuted),
                  ),
                  value: _vsyncEnabled,
                  onChanged: (v) async {
                    setState(() => _vsyncEnabled = v);
                    await _saveSettings();
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Aceleração de Hardware (OpenGL HW Render)'),
                  subtitle: Text(
                    _isAndroid
                        ? 'Habilita contexto OpenGL ES para cores 3D (N64, PSP, Dreamcast, 3DS).'
                        : 'Habilita contexto OpenGL offscreen para cores 3D (N64, Wii U, PS3, Vita).',
                    style: AppTypography.caption.copyWith(color: AppColors.textMuted),
                  ),
                  value: _hardwareAccel,
                  onChanged: (v) async {
                    setState(() => _hardwareAccel = v);
                    await _saveSettings();
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Aceleração Hardware (N64 / PSP — OpenGL)'),
                  subtitle: Text(
                    _hwAccelN64Psp
                        ? 'Desempenho (GLideN64 / PPSSPP Hardware OpenGL)'
                        : 'Compatibilidade máxima (Angrylion / PPSSPP Software)',
                    style: AppTypography.caption.copyWith(color: AppColors.textMuted),
                  ),
                  value: _hwAccelN64Psp,
                  onChanged: (v) async {
                    setState(() => _hwAccelN64Psp = v);
                    NativeBridge.instance.setHwAccel(v);
                    await _saveSettings();
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Spacing.lg),

        // Áudio
        Container(
          padding: const EdgeInsets.all(Spacing.lg),
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.graphic_eq, size: 18, color: AppColors.accent),
                    const SizedBox(width: Spacing.sm),
                    Text('Áudio', style: AppTypography.h3),
                  ],
                ),
                const SizedBox(height: Spacing.md),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final label = Text(
                      'Volume Master: ${(_masterVolume * 100).round()}%',
                      style: AppTypography.body.copyWith(fontSize: 13),
                    );
                    final slider = Slider(
                      value: _masterVolume,
                      min: 0.0,
                      max: 1.0,
                      divisions: 20,
                      activeColor: AppColors.accent,
                      onChanged: (v) {
                        setState(() => _masterVolume = v);
                        NativeBridge.instance.setVolume(v);
                      },
                      onChangeEnd: (_) => _saveSettings(),
                    );
                    if (constraints.maxWidth < 460) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [label, slider],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: label),
                        SizedBox(width: 240, child: slider),
                      ],
                    );
                  },
                ),
                const SizedBox(height: Spacing.sm),
                _EdenDropdownRow<int>(
                  label: 'Latência do Buffer de Áudio',
                  value: _audioLatencyMs,
                  items: const [
                    DropdownMenuItem(value: 32, child: Text('Baixa (32 ms)')),
                    DropdownMenuItem(value: 64, child: Text('Padrão (64 ms)')),
                    DropdownMenuItem(value: 128, child: Text('Segura (128 ms)')),
                  ],
                  onChanged: (v) async {
                    if (v == null) return;
                    setState(() => _audioLatencyMs = v);
                    await _saveSettings();
                  },
                ),
                const SizedBox(height: Spacing.sm),
                _EdenDropdownRow<int>(
                  label: 'Taxa de Amostragem',
                  value: _audioSampleRate,
                  items: const [
                    DropdownMenuItem(value: 44100, child: Text('44.100 Hz')),
                    DropdownMenuItem(value: 48000, child: Text('48.000 Hz')),
                  ],
                  onChanged: (v) async {
                    if (v == null) return;
                    setState(() => _audioSampleRate = v);
                    await _saveSettings();
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Spacing.lg),

        // Emulação, Logs & Diretórios Técnicos
        Container(
          padding: const EdgeInsets.all(Spacing.lg),
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: Spacing.sm,
                  runSpacing: Spacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Icon(Icons.terminal, size: 18, color: AppColors.accent),
                    Text('Sistema, Diagnóstico & Caminhos', style: AppTypography.h3),
                    StatusBadge(
                      label: NativeBridge.instance.isAvailable
                          ? (_isAndroid ? 'libbridge.so OK' : 'bridge.dll OK')
                          : 'Bridge indisponível',
                      variant: NativeBridge.instance.isAvailable
                          ? BadgeVariant.success
                          : BadgeVariant.danger,
                    ),
                  ],
                ),
                const SizedBox(height: Spacing.sm),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Rebobinar (Rewind) em memória'),
                  subtitle: Text(
                    'Permite voltar alguns segundos durante o jogo (consome RAM extra).',
                    style: AppTypography.caption.copyWith(color: AppColors.textMuted),
                  ),
                  value: _rewindEnabled,
                  onChanged: (v) async {
                    setState(() => _rewindEnabled = v);
                    await _saveSettings();
                  },
                ),
                const SizedBox(height: Spacing.sm),
                _EdenDropdownRow<String>(
                  label: 'Nível de Log do Motor',
                  value: _logLevel,
                  items: const [
                    DropdownMenuItem(value: 'error', child: Text('Apenas Erros')),
                    DropdownMenuItem(value: 'warn', child: Text('Avisos')),
                    DropdownMenuItem(value: 'info', child: Text('Info (Padrão)')),
                    DropdownMenuItem(value: 'debug', child: Text('Debug Verboso')),
                  ],
                  onChanged: (v) async {
                    if (v == null) return;
                    setState(() => _logLevel = v);
                    await _saveSettings();
                  },
                ),
                const Divider(height: 24, color: AppColors.borderSubtle),
                for (final p in paths) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Spacing.xs),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 110,
                          child: Text(
                            p.$1,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.caption.copyWith(
                              color: AppColors.textMuted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            p.$2,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.mono.copyWith(fontSize: 11.5),
                          ),
                        ),
                        const SizedBox(width: Spacing.sm),
                        TextButton.icon(
                          onPressed: () =>
                              NativeBridge.instance.openFolderInExplorer(p.$2),
                          icon: const Icon(Icons.folder_open, size: 15),
                          label: const Text('Abrir'),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: Spacing.md),
                Wrap(
                  spacing: Spacing.md,
                  runSpacing: Spacing.sm,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _clearCoverCache,
                      icon: const Icon(Icons.cleaning_services_outlined, size: 16),
                      label: const Text('Limpar Cache de Capas'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _backingUpSaves ? null : _backupSavesZip,
                      icon: const Icon(Icons.archive_outlined, size: 16),
                      label: Text(
                        _backingUpSaves ? 'Gerando .zip...' : 'Backup de Saves (.zip)',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _openDiagnosticExportDialog,
                      icon: const Icon(Icons.bug_report_outlined, size: 16),
                      label: const Text('Exportar diagnóstico'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: Spacing.lg),
        // Sobre & Atualizações (GitHub Releases)
        Container(
          padding: const EdgeInsets.all(Spacing.lg),
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.info_outline_rounded,
                      size: 18, color: AppColors.accent),
                  const SizedBox(width: Spacing.sm),
                  Expanded(
                    child: Text(
                      'Sobre o Universal Emu',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.h3,
                    ),
                  ),
                  const SizedBox(width: Spacing.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceAlt,
                      borderRadius: Radii.smAll,
                      border: Border.all(color: AppColors.borderSubtle),
                    ),
                    child: Text(
                      'v$_currentAppVersion',
                      style: AppTypography.mono.copyWith(fontSize: 12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Spacing.sm),
              Text(
                'Hub modular de emulação com libretro, RetroAchievements e emuladores standalone.',
                style: AppTypography.caption.copyWith(color: AppColors.textMuted),
              ),
              const SizedBox(height: Spacing.md),
              if (_updateAvailable && _latestReleaseUrl != null) ...[
                Container(
                  padding: const EdgeInsets.all(Spacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.12),
                    borderRadius: Radii.smAll,
                    border: Border.all(
                      color: AppColors.accent.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.system_update_alt_rounded,
                          size: 20, color: AppColors.accent),
                      const SizedBox(width: Spacing.sm),
                      Expanded(
                        child: Text(
                          _updateStatusMessage ??
                              'Nova versão ${_latestReleaseVersion ?? ''} disponível!',
                          style: AppTypography.body.copyWith(fontSize: 13),
                        ),
                      ),
                      const SizedBox(width: Spacing.sm),
                      FilledButton.icon(
                        onPressed: () => _openReleaseUrl(_latestReleaseUrl!),
                        icon: Icon(
                          _isAndroid
                              ? Icons.download_rounded
                              : Icons.open_in_new_rounded,
                          size: 15,
                        ),
                        label: Text(_isAndroid ? 'Baixar APK' : 'Abrir Release'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Spacing.sm),
              ] else if (_updateStatusMessage != null) ...[
                Text(
                  _updateStatusMessage!,
                  style: AppTypography.caption.copyWith(color: AppColors.textMuted),
                ),
                const SizedBox(height: Spacing.sm),
              ],
              OutlinedButton.icon(
                onPressed: _checkingUpdates ? null : _checkForUpdates,
                icon: _checkingUpdates
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.update_rounded, size: 16),
                label: Text(
                  _checkingUpdates
                      ? 'Verificando...'
                      : 'Verificar Atualizações',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _openDiagnosticExportDialog() async {
    final report = DiagnosticExporter.buildSanitizedReport(
      bridgeAvailable: NativeBridge.instance.isAvailable,
      logLevel: _logLevel,
      globalAspect: _globalAspect,
      globalFilter: _globalFilter,
      autoSaveLoad: _autoSaveLoad,
      vsyncEnabled: _vsyncEnabled,
      rewindEnabled: _rewindEnabled,
      hardwareAccel: _hardwareAccel,
      audioLatencyMs: _audioLatencyMs,
      audioSampleRate: _audioSampleRate,
      switchBackend: 'ryujinx',
      switchResWidth: 1280,
      switchResHeight: 720,
      switchDocked: true,
      switchMotorReady: _switchMotorReady,
      switchFwVersion: _switchFwVersion,
      hasProdKeys: _hasProdKeys,
      hasTitleKeys: _hasTitleKeys,
      biosStatuses: {
        for (final b in _biosEntries) b.fileName: b.status.name,
      },
      romFolderCount: _romFolders.length,
    );

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: Radii.mdAll,
          side: const BorderSide(color: AppColors.border),
        ),
        title: Row(
          children: [
            const Icon(Icons.bug_report_outlined, color: AppColors.accent),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: Text(
                'Exportar diagnóstico (sanitizado)',
                style: AppTypography.title.copyWith(color: AppColors.text),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 560,
          height: 380,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Prévia sem nome de usuário, caminhos pessoais, tokens ou chaves.',
                style: AppTypography.caption.copyWith(color: AppColors.textMuted),
              ),
              const SizedBox(height: Spacing.sm),
              Expanded(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(Spacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.bg,
                    borderRadius: Radii.smAll,
                    border: Border.all(color: AppColors.borderSubtle),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      report,
                      style: AppTypography.mono.copyWith(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fechar'),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: report));
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  behavior: SnackBarBehavior.floating,
                  content: Text('Diagnóstico sanitizado copiado para a área de transferência.'),
                ),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('Copiar'),
          ),
          FilledButton.icon(
            onPressed: () async {
              try {
                final ts = DateTime.now()
                    .toUtc()
                    .toIso8601String()
                    .replaceAll(':', '-')
                    .replaceAll('.', '-');
                final fileName = 'universal_emu_diagnostico_$ts.txt';
                final outFile = File(
                  '${NativeBridge.instance.dataRootDir}${Platform.pathSeparator}$fileName',
                );
                await outFile.writeAsString(report, flush: true);
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    content: Text('Diagnóstico salvo como $fileName.'),
                  ),
                );
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    content: Text('Falha ao salvar diagnóstico: $e'),
                  ),
                );
              }
            },
            icon: const Icon(Icons.save_alt_rounded, size: 16),
            label: const Text('Salvar .txt'),
          ),
        ],
      ),
    );
  }
}

class SettingsTabs extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  const SettingsTabs({
    super.key,
    required this.selectedIndex,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    const items = <(IconData, String)>[
      (Icons.tune_rounded, 'Geral'),
      (Icons.folder_outlined, 'Pastas'),
      (Icons.sports_esports_outlined, 'Controles'),
      (Icons.emoji_events_outlined, 'Conquistas'),
      (Icons.image_outlined, 'Gráficos'),
      (Icons.memory_rounded, 'Sistema'),
    ];

    final isMobile = MediaQuery.sizeOf(context).width < 680;
    Widget buildTab(int i) {
      return InkWell(
        onTap: () => onSelect(i),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isMobile ? 14 : 6,
                vertical: 11,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    items[i].$1,
                    size: 17,
                    color: selectedIndex == i
                        ? AppColors.accent
                        : AppColors.textMuted,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    items[i].$2,
                    style: AppTypography.caption.copyWith(
                      fontSize: 13,
                      fontWeight: selectedIndex == i
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: selectedIndex == i
                          ? AppColors.text
                          : AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            AnimatedContainer(
              duration: Motion.fast,
              height: 2.5,
              width: selectedIndex == i ? 48 : 0,
              decoration: BoxDecoration(
                color: AppColors.accent,
                borderRadius: Radii.pillAll,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
      ),
      child: isMobile
          ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [for (int i = 0; i < items.length; i++) buildTab(i)],
              ),
            )
          : Row(
              children: [
                for (int i = 0; i < items.length; i++)
                  Expanded(child: buildTab(i)),
              ],
            ),
    );
  }
}

class _EdenSectionHeader extends StatelessWidget {
  final String title;
  const _EdenSectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: AppTypography.title.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: AppColors.text,
      ),
    );
  }
}

class _EdenDropdownRow<T> extends StatelessWidget {
  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  const _EdenDropdownRow({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final dropdown = Container(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: Radii.smAll,
        border: Border.all(color: AppColors.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          dropdownColor: AppColors.surface,
          style: AppTypography.body.copyWith(fontSize: 13.5),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
    final isNarrow = MediaQuery.sizeOf(context).width < 640;
    if (isNarrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTypography.body.copyWith(
              fontSize: 13.5,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: Spacing.xs),
          SizedBox(width: double.infinity, child: dropdown),
        ],
      );
    }
    return Row(
      children: [
        SizedBox(
          width: 260,
          child: Text(
            label,
            style: AppTypography.body.copyWith(
              fontSize: 13.5,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        SizedBox(width: 320, child: dropdown),
      ],
    );
  }
}

class _EdenCheckRow extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _EdenCheckRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: Radii.xsAll,
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Checkbox(
              value: value,
              activeColor: AppColors.accent,
              checkColor: AppColors.bg,
              onChanged: (v) => onChanged(v ?? false),
            ),
            const SizedBox(width: Spacing.xs),
            Expanded(
              child: Text(
                label,
                style: AppTypography.body.copyWith(fontSize: 13.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RomFolderCard extends StatelessWidget {
  final String path;
  final int? gameCount;
  final VoidCallback onRescan;
  final VoidCallback onRemove;

  const RomFolderCard({
    super.key,
    required this.path,
    this.gameCount,
    required this.onRescan,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: Spacing.md,
      ),
      decoration: AppTheme.cardDecoration(radius: Radii.md),
      child: Row(
        children: [
          const Icon(Icons.folder_rounded,
              color: AppColors.accent, size: 28),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.title.copyWith(
                    fontSize: 13,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: Spacing.xxs),
                Text(
                  gameCount != null
                      ? '$gameCount jogos encontrados'
                      : 'Diretório configurado',
                  style: AppTypography.mono.copyWith(
                    fontSize: 11.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Reescanear',
            icon: const Icon(Icons.refresh_rounded,
                size: 18, color: AppColors.textMuted),
            onPressed: onRescan,
          ),
          IconButton(
            tooltip: 'Remover pasta',
            icon: const Icon(Icons.delete_outline_rounded,
                size: 19, color: AppColors.danger),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

class BiosCard extends StatelessWidget {
  final BiosEntry entry;
  final VoidCallback onImport;
  final VoidCallback onRevalidate;

  const BiosCard({
    super.key,
    required this.entry,
    required this.onImport,
    required this.onRevalidate,
  });

  @override
  Widget build(BuildContext context) {
    final (BadgeVariant variant, String label, IconData icon) =
        switch (entry.status) {
      BiosValidationStatus.valid => (
          BadgeVariant.success,
          'Válido',
          Icons.check_circle_rounded,
        ),
      BiosValidationStatus.invalid => (
          BadgeVariant.danger,
          'Inválido',
          Icons.error_rounded,
        ),
      BiosValidationStatus.missing => (
          BadgeVariant.warning,
          'Ausente',
          Icons.warning_amber_rounded,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: Spacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: Radii.smAll,
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Row(
        children: [
          const Icon(Icons.description_outlined,
              size: 22, color: AppColors.textMuted),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${entry.fileName} - ${entry.system} (${entry.requiredFile ? "Obrigatório" : "Opcional"})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.title.copyWith(
                    fontSize: 12.5,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: Spacing.xxs),
                Text(
                  'MD5: ${entry.expectedMd5.toUpperCase()}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.mono.copyWith(
                    fontSize: 10.5,
                    color: AppColors.textMuted,
                  ),
                ),
                if (MediaQuery.sizeOf(context).width < 520) ...[
                  const SizedBox(height: Spacing.sm),
                  Wrap(
                    spacing: Spacing.sm,
                    runSpacing: Spacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StatusBadge(label: label, variant: variant, icon: icon),
                      if (entry.status == BiosValidationStatus.missing)
                        FocusableButton(
                          onPressed: onImport,
                          backgroundColor: AppColors.success,
                          borderColor: AppColors.success,
                          foregroundColor: AppColors.onAccent,
                          borderRadius: Radii.sm,
                          padding: const EdgeInsets.symmetric(
                            horizontal: Spacing.md,
                            vertical: 6,
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.download_rounded,
                                  size: 15, color: AppColors.onAccent),
                              SizedBox(width: 5),
                              Text('Importar',
                                  style: TextStyle(
                                      fontSize: 12, color: AppColors.onAccent)),
                            ],
                          ),
                        )
                      else
                        FocusableButton(
                          onPressed: onRevalidate,
                          backgroundColor: AppColors.surface,
                          borderColor: AppColors.border,
                          foregroundColor: AppColors.text,
                          borderRadius: Radii.sm,
                          padding: const EdgeInsets.symmetric(
                            horizontal: Spacing.md,
                            vertical: 6,
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.refresh_rounded,
                                  size: 15, color: AppColors.text),
                              SizedBox(width: 5),
                              Text('Revalidar', style: TextStyle(fontSize: 12)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (MediaQuery.sizeOf(context).width >= 520) ...[
            const SizedBox(width: Spacing.sm),
            StatusBadge(label: label, variant: variant, icon: icon),
            const SizedBox(width: Spacing.sm),
            if (entry.status == BiosValidationStatus.missing)
              FocusableButton(
                onPressed: onImport,
                backgroundColor: AppColors.success,
                borderColor: AppColors.success,
                foregroundColor: AppColors.onAccent,
                borderRadius: Radii.sm,
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.md,
                  vertical: 7,
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.download_rounded,
                        size: 15, color: AppColors.onAccent),
                    SizedBox(width: 5),
                    Text('Importar',
                        style:
                            TextStyle(fontSize: 12, color: AppColors.onAccent)),
                  ],
                ),
              )
            else
              FocusableButton(
                onPressed: onRevalidate,
                backgroundColor: AppColors.surface,
                borderColor: AppColors.border,
                foregroundColor: AppColors.text,
                borderRadius: Radii.sm,
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.md,
                  vertical: 7,
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.refresh_rounded,
                        size: 15, color: AppColors.text),
                    SizedBox(width: 5),
                    Text('Revalidar', style: TextStyle(fontSize: 12)),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _NextGenFirmwareRow extends StatelessWidget {
  final ConsoleBrand brand;
  final String title;
  final String requirement;
  final bool motorReady;
  final bool firmwareReady;
  final VoidCallback onImport;
  final VoidCallback onOpenFolder;

  const _NextGenFirmwareRow({
    required this.brand,
    required this.title,
    required this.requirement,
    required this.motorReady,
    required this.firmwareReady,
    required this.onImport,
    required this.onOpenFolder,
  });

  @override
  Widget build(BuildContext context) {
    final (BadgeVariant variant, String statusLabel, IconData icon) =
        !motorReady
            ? (BadgeVariant.warning, 'Motor ausente', Icons.extension_off_outlined)
            : firmwareReady
                ? (BadgeVariant.success, 'Pronto', Icons.check_circle_rounded)
                : (BadgeVariant.danger, 'Firmware ausente', Icons.warning_amber_rounded);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: Spacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: Radii.smAll,
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Row(
        children: [
          ConsoleLogo(brand: brand, size: 28),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.title.copyWith(
                    fontSize: 12.5,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: Spacing.xxs),
                Text(
                  '$requirement • Motor: ${motorReady ? "OK" : "Não instalado"}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.mono.copyWith(
                    fontSize: 10.5,
                    color: AppColors.textMuted,
                  ),
                ),
                if (MediaQuery.sizeOf(context).width < 600) ...[
                  const SizedBox(height: Spacing.sm),
                  Wrap(
                    spacing: Spacing.xs,
                    runSpacing: Spacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StatusBadge(label: statusLabel, variant: variant, icon: icon),
                      IconButton(
                        tooltip: 'Abrir pasta de BIOS',
                        icon: const Icon(Icons.folder_open_rounded,
                            size: 16, color: AppColors.textMuted),
                        onPressed: onOpenFolder,
                      ),
                      FocusableButton(
                        onPressed: onImport,
                        backgroundColor:
                            firmwareReady ? AppColors.surface : AppColors.accent,
                        borderColor:
                            firmwareReady ? AppColors.border : AppColors.accent,
                        foregroundColor:
                            firmwareReady ? AppColors.text : AppColors.onAccent,
                        borderRadius: Radii.sm,
                        padding: const EdgeInsets.symmetric(
                          horizontal: Spacing.md,
                          vertical: 7,
                        ),
                        child: Text(
                          firmwareReady ? 'Atualizar .PUP' : 'Importar .PUP',
                          style: TextStyle(
                            fontSize: 12,
                            color: firmwareReady
                                ? AppColors.text
                                : AppColors.onAccent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (MediaQuery.sizeOf(context).width >= 600) ...[
            const SizedBox(width: Spacing.sm),
            StatusBadge(label: statusLabel, variant: variant, icon: icon),
            const SizedBox(width: Spacing.xs),
            IconButton(
              tooltip: 'Abrir pasta de BIOS',
              icon: const Icon(Icons.folder_open_rounded,
                  size: 16, color: AppColors.textMuted),
              onPressed: onOpenFolder,
            ),
            FocusableButton(
              onPressed: onImport,
              backgroundColor:
                  firmwareReady ? AppColors.surface : AppColors.accent,
              borderColor: firmwareReady ? AppColors.border : AppColors.accent,
              foregroundColor:
                  firmwareReady ? AppColors.text : AppColors.onAccent,
              borderRadius: Radii.sm,
              padding: const EdgeInsets.symmetric(
                horizontal: Spacing.md,
                vertical: 7,
              ),
              child: Text(
                firmwareReady ? 'Atualizar .PUP' : 'Importar .PUP',
                style: TextStyle(
                  fontSize: 12,
                  color: firmwareReady ? AppColors.text : AppColors.onAccent,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LocalPadChip extends StatelessWidget {
  final String slot;
  final String device;
  final bool active;

  const _LocalPadChip({
    required this.slot,
    required this.device,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: Spacing.xs,
      ),
      decoration: BoxDecoration(
        color: active ? AppColors.accentSoft : AppColors.surfaceAlt,
        borderRadius: Radii.smAll,
        border: Border.all(
          color: active ? AppColors.accent : AppColors.borderSubtle,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            slot,
            style: AppTypography.mono.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: active ? AppColors.accent : AppColors.textMuted,
            ),
          ),
          const SizedBox(width: Spacing.xs),
          Flexible(
            child: Text(
              device,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption.copyWith(
                color: active ? AppColors.text : AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
