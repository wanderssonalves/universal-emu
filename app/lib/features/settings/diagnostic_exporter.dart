import 'dart:convert';
import 'dart:io';

class DiagnosticExporter {
  static final RegExp _winUserPath = RegExp(
    r'[A-Za-z]:[\\/]Users[\\/][^\\/\s"'"'"']+',
    caseSensitive: false,
  );
  static final RegExp _unixUserPath = RegExp(
    r'/(?:home|Users)/[^/\s"'"'"']+',
  );
  static final RegExp _jsonSecretField = RegExp(
    r'"(token|password|pass|secret|api_?key|raToken|auth|authorization|prod_?keys|title_?keys)"\s*:\s*"[^"]*"',
    caseSensitive: false,
  );
  static final RegExp _kvSecretField = RegExp(
    r'\b(token|password|pass|secret|api_?key|authorization|bearer)\s*[:=]\s*(?:Bearer\s+)?\S+',
    caseSensitive: false,
  );

  /// Removes usernames, personal home paths, tokens, passwords, and key strings.
  static String sanitizeText(
    String input, {
    String? username,
    String? homeDir,
  }) {
    var out = input;

    if (homeDir != null && homeDir.trim().isNotEmpty) {
      out = out.replaceAll(homeDir, '<USER_HOME>');
      out = out.replaceAll(homeDir.replaceAll('\\', '/'), '<USER_HOME>');
    }

    out = out.replaceAll(_winUserPath, '<USER_HOME>');
    out = out.replaceAll(_unixUserPath, '<USER_HOME>');

    out = out.replaceAllMapped(
      _jsonSecretField,
      (m) => '"${m.group(1)}": "<REDACTED>"',
    );
    out = out.replaceAllMapped(
      _kvSecretField,
      (m) => '${m.group(1)}=<REDACTED>',
    );

    final user = username?.trim();
    if (user != null && user.length >= 3) {
      out = out.replaceAll(
        RegExp(RegExp.escape(user), caseSensitive: false),
        '<USER>',
      );
    }

    return out;
  }

  /// Builds a sanitized diagnostic report suitable for preview and export.
  static String buildSanitizedReport({
    required bool bridgeAvailable,
    required String logLevel,
    required String globalAspect,
    required String globalFilter,
    required bool autoSaveLoad,
    required bool vsyncEnabled,
    required bool rewindEnabled,
    required bool hardwareAccel,
    required int audioLatencyMs,
    required int audioSampleRate,
    required String switchBackend,
    required int switchResWidth,
    required int switchResHeight,
    required bool switchDocked,
    required bool switchMotorReady,
    required String? switchFwVersion,
    required bool hasProdKeys,
    required bool hasTitleKeys,
    required Map<String, String> biosStatuses,
    required int romFolderCount,
    String? osName,
    String? osVersion,
    int? processors,
    String? usernameOverride,
    String? homeDirOverride,
  }) {
    final env = Platform.environment;
    final detectedUser = usernameOverride ??
        env['USERNAME'] ??
        env['USER'] ??
        '';
    final detectedHome = homeDirOverride ??
        env['USERPROFILE'] ??
        env['HOME'] ??
        '';

    final payload = <String, dynamic>{
      'app': 'Universal_Emu',
      'generatedAtUtc': DateTime.now().toUtc().toIso8601String(),
      'system': {
        'os': osName ?? Platform.operatingSystem,
        'osVersion': osVersion ?? Platform.operatingSystemVersion,
        'processors': processors ?? Platform.numberOfProcessors,
        'bridgeAvailable': bridgeAvailable,
      },
      'settings': {
        'logLevel': logLevel,
        'globalAspect': globalAspect,
        'globalFilter': globalFilter,
        'autoSaveLoad': autoSaveLoad,
        'vsyncEnabled': vsyncEnabled,
        'rewindEnabled': rewindEnabled,
        'hardwareAccel': hardwareAccel,
        'audioLatencyMs': audioLatencyMs,
        'audioSampleRate': audioSampleRate,
        'romFolderCount': romFolderCount,
      },
      'switch': {
        'motorReady': switchMotorReady,
        'firmwareVersion': switchFwVersion ?? 'ausente',
        'prodKeysPresent': hasProdKeys,
        'titleKeysPresent': hasTitleKeys,
        'graphicsBackend': switchBackend,
        'resolution': '${switchResWidth}x$switchResHeight',
        'docked': switchDocked,
      },
      'biosStatus': biosStatuses,
    };

    const encoder = JsonEncoder.withIndent('  ');
    final raw = encoder.convert(payload);
    return sanitizeText(
      raw,
      username: detectedUser,
      homeDir: detectedHome,
    );
  }
}
