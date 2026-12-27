import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/features/settings/diagnostic_exporter.dart';

void main() {
  group('DiagnosticExporter', () {
    test('remove caminhos pessoais, nome de usuário, tokens e chaves', () {
      const raw = r'''
      user=wande
      path=C:\Users\wande\Documents\Universal Emu\roms\game.nsp
      unix=/home/wande/.local/share/emu
      {"token": "secret-ra-token-123", "password": "my-password", "prod_keys": "deadbeef"}
      authorization=Bearer abcdef123456
      ''';

      final sanitized = DiagnosticExporter.sanitizeText(
        raw,
        username: 'wande',
        homeDir: r'C:\Users\wande',
      );

      expect(sanitized, isNot(contains('wande')));
      expect(sanitized, isNot(contains('secret-ra-token-123')));
      expect(sanitized, isNot(contains('my-password')));
      expect(sanitized, isNot(contains('deadbeef')));
      expect(sanitized, isNot(contains('abcdef123456')));
      expect(sanitized, contains('<USER_HOME>'));
      expect(sanitized, contains('<REDACTED>'));
    });

    test('gera relatório sanitizado sem vazar username ou caminhos pessoais', () {
      final report = DiagnosticExporter.buildSanitizedReport(
        bridgeAvailable: true,
        logLevel: 'info',
        globalAspect: 'original',
        globalFilter: 'crisp',
        autoSaveLoad: true,
        vsyncEnabled: true,
        rewindEnabled: false,
        hardwareAccel: true,
        audioLatencyMs: 64,
        audioSampleRate: 48000,
        switchBackend: 'vulkan',
        switchResWidth: 1280,
        switchResHeight: 720,
        switchDocked: true,
        switchMotorReady: true,
        switchFwVersion: '19.0.1',
        hasProdKeys: true,
        hasTitleKeys: false,
        biosStatuses: const {'scph5501.bin': 'valid'},
        romFolderCount: 2,
        usernameOverride: 'wande',
        homeDirOverride: r'C:\Users\wande',
      );

      expect(report, contains('"app": "Universal_Emu"'));
      expect(report, contains('"prodKeysPresent": true'));
      expect(report, isNot(contains('wande')));
      expect(report, isNot(contains(r'C:\Users\')));
    });
  });
}
