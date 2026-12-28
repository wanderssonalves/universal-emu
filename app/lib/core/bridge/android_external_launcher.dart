import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'native_bridge.dart';

class ExternalEmulatorInfo {
  final String coreId; // 'ue_switch', 'citra', 'ue_vita', 'ue_wiiu', 'ue_ps3', 'pcsx2'
  final String packageName;
  final String displayName;
  final bool installed;
  final String? versionName;
  final String officialUrl;
  final bool isCustom;

  const ExternalEmulatorInfo({
    required this.coreId,
    required this.packageName,
    required this.displayName,
    required this.installed,
    this.versionName,
    required this.officialUrl,
    this.isCustom = false,
  });

  factory ExternalEmulatorInfo.fromMap(Map<dynamic, dynamic> map) {
    return ExternalEmulatorInfo(
      coreId: (map['coreId'] as String?) ?? '',
      packageName: (map['packageName'] as String?) ?? '',
      displayName: (map['displayName'] as String?) ?? '',
      installed: map['installed'] == true,
      versionName: map['versionName'] as String?,
      officialUrl: (map['officialUrl'] as String?) ?? '',
      isCustom: map['isCustom'] == true,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'coreId': coreId,
        'packageName': packageName,
        'displayName': displayName,
        'installed': installed,
        'versionName': versionName,
        'officialUrl': officialUrl,
        'isCustom': isCustom,
      };
}

class ExternalLaunchResult {
  final bool launched;
  final String mode; // 'direct' | 'app_home' | 'none'
  final String? error;

  const ExternalLaunchResult({
    required this.launched,
    required this.mode,
    this.error,
  });

  factory ExternalLaunchResult.fromMap(Map<dynamic, dynamic> map) {
    return ExternalLaunchResult(
      launched: map['launched'] == true,
      mode: (map['mode'] as String?) ?? 'none',
      error: map['error'] as String?,
    );
  }
}

class AndroidExternalLauncher {
  AndroidExternalLauncher._();

  static const MethodChannel _channel = MethodChannel('universal_emu/android');
  static const String _configFileName = 'android_external_emulators.json';

  static const Set<String> externalCoreIds = <String>{
    'ue_switch',
    'ue_vita',
    'ue_wiiu',
    'ue_ps3',
  };

  static const Set<String> optionalExternalCoreIds = <String>{
    'pcsx2',
    'citra',
  };

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<List<ExternalEmulatorInfo>> detect({
    Map<String, String> customPackages = const <String, String>{},
  }) async {
    if (!_isAndroid) {
      return _mergeDefaultsWithCustom(customPackages);
    }

    try {
      final raw = await _channel.invokeMethod<List<dynamic>>(
        'detectExternalEmulators',
        <String, dynamic>{
          'customPackages': customPackages,
        },
      );
      if (raw == null) {
        return _mergeDefaultsWithCustom(customPackages);
      }
      return raw
          .whereType<Map<dynamic, dynamic>>()
          .map(ExternalEmulatorInfo.fromMap)
          .toList(growable: false);
    } on PlatformException {
      return _mergeDefaultsWithCustom(customPackages);
    } on MissingPluginException {
      return _mergeDefaultsWithCustom(customPackages);
    }
  }

  static Future<ExternalLaunchResult> launch({
    required String packageName,
    required String coreId,
    String? romPath,
    String? safUri,
    String? titleId,
  }) async {
    if (!_isAndroid) {
      return const ExternalLaunchResult(
        launched: false,
        mode: 'none',
        error: 'External Android emulator launch is only available on Android.',
      );
    }

    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'launchExternalEmulator',
        <String, dynamic>{
          'packageName': packageName,
          'coreId': coreId,
          if (romPath != null) 'romPath': romPath,
          if (safUri != null) 'safUri': safUri,
          if (titleId != null) 'titleId': titleId,
        },
      );
      if (raw == null) {
        return const ExternalLaunchResult(
          launched: false,
          mode: 'none',
          error: 'No response from Android launcher.',
        );
      }
      return ExternalLaunchResult.fromMap(raw);
    } on PlatformException catch (e) {
      return ExternalLaunchResult(
        launched: false,
        mode: 'none',
        error: e.message ?? 'Platform error while launching external emulator.',
      );
    } on MissingPluginException {
      return const ExternalLaunchResult(
        launched: false,
        mode: 'none',
        error: 'Android external launcher channel is not registered.',
      );
    }
  }

  static Future<bool> openOfficialUrl(String url) async {
    if (!_isAndroid || url.trim().isEmpty) {
      return false;
    }

    try {
      final opened = await _channel.invokeMethod<bool>(
        'openExternalUrl',
        <String, dynamic>{'url': url.trim()},
      );
      return opened == true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<Map<String, String>> loadPreferredPackages() async {
    final data = await _readConfigFile();
    return _extractStringMap(data['preferred']);
  }

  static Future<void> savePreferredPackage(
    String coreId,
    String packageName,
  ) async {
    if (kIsWeb) return;
    final trimmedCore = coreId.trim();
    if (trimmedCore.isEmpty) return;

    final data = await _readConfigFile();
    final preferred = _extractStringMap(data['preferred']);
    final trimmedPkg = packageName.trim();
    if (trimmedPkg.isEmpty) {
      preferred.remove(trimmedCore);
    } else {
      preferred[trimmedCore] = trimmedPkg;
    }
    data['preferred'] = preferred;
    await _writeConfigFile(data);
  }

  static Future<Map<String, String>> loadCustomPackages() async {
    final data = await _readConfigFile();
    return _extractStringMap(data['custom']);
  }

  static Future<void> saveCustomPackage(
    String coreId,
    String packageName,
  ) async {
    if (kIsWeb) return;
    final trimmedCore = coreId.trim();
    if (trimmedCore.isEmpty) return;

    final data = await _readConfigFile();
    final custom = _extractStringMap(data['custom']);
    final trimmedPkg = packageName.trim();
    if (trimmedPkg.isEmpty) {
      custom.remove(trimmedCore);
    } else {
      custom[trimmedCore] = trimmedPkg;
    }
    data['custom'] = custom;
    await _writeConfigFile(data);
  }

  static List<ExternalEmulatorInfo> catalogDefaults() {
    return const <ExternalEmulatorInfo>[
      // Switch
      ExternalEmulatorInfo(
        coreId: 'ue_switch',
        packageName: 'dev.eden.eden_emulator',
        displayName: 'Eden',
        installed: false,
        officialUrl: 'https://eden-emu.dev',
      ),
      ExternalEmulatorInfo(
        coreId: 'ue_switch',
        packageName: 'org.eden.eden_emulator',
        displayName: 'Eden (Legacy)',
        installed: false,
        officialUrl: 'https://eden-emu.dev',
      ),
      ExternalEmulatorInfo(
        coreId: 'ue_switch',
        packageName: 'org.citron.citron_emu',
        displayName: 'Citron',
        installed: false,
        officialUrl: 'https://citron-emu.org',
      ),
      ExternalEmulatorInfo(
        coreId: 'ue_switch',
        packageName: 'org.kenjinx.android',
        displayName: 'Kenji-NX',
        installed: false,
        officialUrl: 'https://github.com/Kenji-NX/Android-Releases',
      ),
      ExternalEmulatorInfo(
        coreId: 'ue_switch',
        packageName: 'io.github.kenjinx.android',
        displayName: 'Kenji-NX (GitHub)',
        installed: false,
        officialUrl: 'https://github.com/Kenji-NX/Android-Releases',
      ),
      ExternalEmulatorInfo(
        coreId: 'ue_switch',
        packageName: 'org.sudachi.sudachi_emu',
        displayName: 'Sudachi',
        installed: false,
        officialUrl: 'https://sudachi.emuplace.app',
      ),
      ExternalEmulatorInfo(
        coreId: 'ue_switch',
        packageName: 'org.yuzu.yuzu_emu',
        displayName: 'Yuzu',
        installed: false,
        officialUrl: 'https://github.com/yuzu-emu/yuzu-android',
      ),
      // 3DS optional external (Vulkan + Async Shaders)
      ExternalEmulatorInfo(
        coreId: 'citra',
        packageName: 'org.azahar_emu.azahar',
        displayName: 'Azahar',
        installed: false,
        officialUrl: 'https://github.com/azahar-emu/azahar',
      ),
      ExternalEmulatorInfo(
        coreId: 'citra',
        packageName: 'io.github.azahar_emu.azahar',
        displayName: 'Azahar (GitHub)',
        installed: false,
        officialUrl: 'https://github.com/azahar-emu/azahar',
      ),
      ExternalEmulatorInfo(
        coreId: 'citra',
        packageName: 'io.github.lime3ds.android',
        displayName: 'Lime3DS',
        installed: false,
        officialUrl: 'https://github.com/Lime3DS/lime3ds-archive',
      ),
      ExternalEmulatorInfo(
        coreId: 'citra',
        packageName: 'io.github.mandarine3ds.mandarine',
        displayName: 'Mandarine',
        installed: false,
        officialUrl: 'https://github.com/mandarine3ds/mandarine',
      ),
      // PS Vita
      ExternalEmulatorInfo(
        coreId: 'ue_vita',
        packageName: 'org.vita3k.emulator',
        displayName: 'Vita3K',
        installed: false,
        officialUrl: 'https://vita3k.org',
      ),
      // Wii U
      ExternalEmulatorInfo(
        coreId: 'ue_wiiu',
        packageName: 'info.cemu.cemu',
        displayName: 'Cemu',
        installed: false,
        officialUrl: 'https://cemu.info',
      ),
      ExternalEmulatorInfo(
        coreId: 'ue_wiiu',
        packageName: 'info.cemu.Cemu',
        displayName: 'Cemu (Android)',
        installed: false,
        officialUrl: 'https://cemu.info',
      ),
      // PS3
      ExternalEmulatorInfo(
        coreId: 'ue_ps3',
        packageName: 'net.rpcsx.android',
        displayName: 'RPCSX',
        installed: false,
        officialUrl: 'https://github.com/RPCSX/rpcsx-ui-android',
      ),
      ExternalEmulatorInfo(
        coreId: 'ue_ps3',
        packageName: 'org.rpcsx.rpcsx',
        displayName: 'RPCSX (Legacy)',
        installed: false,
        officialUrl: 'https://github.com/RPCSX/rpcsx-ui-android',
      ),
      ExternalEmulatorInfo(
        coreId: 'ue_ps3',
        packageName: 'aenu.aps3e',
        displayName: 'aPS3e',
        installed: false,
        officialUrl: 'https://github.com/aenu1/aps3e',
      ),
      // PS2 optional external
      ExternalEmulatorInfo(
        coreId: 'pcsx2',
        packageName: 'xyz.aethersx2.android',
        displayName: 'NetherSX2 / AetherSX2',
        installed: false,
        officialUrl: 'https://github.com/Trixarian/NetherSX2-patch',
      ),
    ];
  }

  static List<ExternalEmulatorInfo> _mergeDefaultsWithCustom(
    Map<String, String> customPackages,
  ) {
    final list = List<ExternalEmulatorInfo>.of(catalogDefaults());
    final seen = <(String, String)>{
      for (final item in list) (item.coreId, item.packageName),
    };
    for (final entry in customPackages.entries) {
      final coreId = entry.key.trim();
      final pkg = entry.value.trim();
      if (coreId.isEmpty || pkg.isEmpty) continue;
      if (!seen.add((coreId, pkg))) continue;
      list.add(
        ExternalEmulatorInfo(
          coreId: coreId,
          packageName: pkg,
          displayName: pkg,
          installed: false,
          officialUrl: '',
          isCustom: true,
        ),
      );
    }
    return List<ExternalEmulatorInfo>.unmodifiable(list);
  }

  static File _configFile() {
    final root = NativeBridge.instance.dataRootDir;
    return File('$root${Platform.pathSeparator}$_configFileName');
  }

  static Future<Map<String, dynamic>> _readConfigFile() async {
    if (kIsWeb) return <String, dynamic>{};
    try {
      final file = _configFile();
      if (!await file.exists()) return <String, dynamic>{};
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) {
        return Map<String, dynamic>.of(decoded);
      }
      if (decoded is Map) {
        return decoded.map<String, dynamic>(
          (dynamic k, dynamic v) => MapEntry(k.toString(), v),
        );
      }
      return <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  static Future<void> _writeConfigFile(Map<String, dynamic> data) async {
    if (kIsWeb) return;
    try {
      final file = _configFile();
      if (!await file.parent.exists()) {
        await file.parent.create(recursive: true);
      }
      await file.writeAsString(jsonEncode(data), flush: true);
    } catch (_) {}
  }

  static Map<String, String> _extractStringMap(dynamic raw) {
    if (raw is! Map) return <String, String>{};
    final out = <String, String>{};
    raw.forEach((dynamic k, dynamic v) {
      final key = k?.toString().trim() ?? '';
      final val = v?.toString().trim() ?? '';
      if (key.isNotEmpty && val.isNotEmpty) {
        out[key] = val;
      }
    });
    return out;
  }
}
