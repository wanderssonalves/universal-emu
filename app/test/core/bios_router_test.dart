import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/core/bios/bios_catalog.dart';

void main() {
  group('BiosAutoRouter & BiosCatalog', () {
    test('computeMd5Hex matches RFC 1321 test vectors', () {
      expect(
        BiosAutoRouter.computeMd5Hex(Uint8List(0)),
        'd41d8cd98f00b204e9800998ecf8427e',
      );
      expect(
        BiosAutoRouter.computeMd5Hex(Uint8List.fromList(utf8.encode('abc'))),
        '900150983cd24fb0d6963f7d28e17f72',
      );
    });

    test('tierForCore classifies required, optional, and none correctly', () {
      // Required
      expect(
        BiosCatalog.tierForCore('mednafen_saturn', isAndroid: false),
        BiosRequirementTier.required,
      );
      expect(
        BiosCatalog.tierForCore('mednafen_saturn', isAndroid: true),
        BiosRequirementTier.required,
      );
      expect(
        BiosCatalog.tierForCore('pcsx2', isAndroid: false),
        BiosRequirementTier.required,
      );
      // Play! on Android runs HLE without PCSX2 BIOS
      expect(
        BiosCatalog.tierForCore('pcsx2', isAndroid: true),
        BiosRequirementTier.none,
      );

      // Optional
      for (final cid in const ['mgba', 'pcsx_rearmed', 'melonds', 'flycast']) {
        expect(
          BiosCatalog.tierForCore(cid, isAndroid: true),
          BiosRequirementTier.optional,
          reason: '$cid should be optional',
        );
      }

      // None
      for (final cid in const [
        'fceumm',
        'snes9x',
        'gambatte',
        'mupen64plus_next',
        'citra',
        'ppsspp',
        'stella',
      ]) {
        expect(
          BiosCatalog.tierForCore(cid, isAndroid: true),
          BiosRequirementTier.none,
          reason: '$cid should not require BIOS',
        );
      }
    });

    test('specsForPlatform hides PC-only BIOS on Android', () {
      final androidSpecs = BiosCatalog.specsForPlatform(isAndroid: true);
      final coreIds = androidSpecs.map((s) => s.coreId).toSet();
      expect(coreIds, isNot(contains('ue_ps3')));
      expect(coreIds, isNot(contains('ue_vita')));
      expect(coreIds, isNot(contains('ue_switch')));
      expect(coreIds, isNot(contains('pcsx2')));
      expect(coreIds, contains('mednafen_saturn'));
      expect(coreIds, contains('mgba'));
    });

    test('importAndRoute copies files into exact target subdirectories',
        () async {
      final tmp = Directory.systemTemp.createTempSync('ue_bios_router_test_');
      try {
        final srcDir = Directory('${tmp.path}${Platform.pathSeparator}src')
          ..createSync();
        final biosDir = Directory('${tmp.path}${Platform.pathSeparator}bios')
          ..createSync();

        // 1. Dreamcast -> bios/dc/dc_boot.bin (wrong MD5 -> warning)
        final dcSrc = File('${srcDir.path}${Platform.pathSeparator}dc_boot.bin')
          ..writeAsBytesSync(utf8.encode('dummy_dc_bios'));
        final dcRes = await BiosAutoRouter.importAndRoute(
          sourcePath: dcSrc.path,
          biosDir: biosDir.path,
          isAndroid: true,
        );
        expect(dcRes.outcome, BiosImportOutcome.installedMd5Mismatch);
        expect(dcRes.matchedSpec?.coreId, 'flycast');
        expect(
          File('${biosDir.path}${Platform.pathSeparator}dc${Platform.pathSeparator}dc_boot.bin')
              .existsSync(),
          isTrue,
        );
        expect(dcRes.message, contains('MD5 diferente'));

        // 2. PS2 (Desktop) -> bios/pcsx2/bios/SCPH-70012.bin (variable hash -> valid)
        final ps2Src =
            File('${srcDir.path}${Platform.pathSeparator}SCPH-70012.bin')
              ..writeAsBytesSync(utf8.encode('dummy_ps2_dump'));
        final ps2Res = await BiosAutoRouter.importAndRoute(
          sourcePath: ps2Src.path,
          biosDir: biosDir.path,
          isAndroid: false,
        );
        expect(ps2Res.outcome, BiosImportOutcome.installedValid);
        expect(ps2Res.matchedSpec?.coreId, 'pcsx2');
        expect(
          File('${biosDir.path}${Platform.pathSeparator}pcsx2${Platform.pathSeparator}bios${Platform.pathSeparator}SCPH-70012.bin')
              .existsSync(),
          isTrue,
        );

        // 3. Saturn -> bios/mpr-17933.bin
        final satSrc =
            File('${srcDir.path}${Platform.pathSeparator}mpr-17933.bin')
              ..writeAsBytesSync(utf8.encode('dummy_saturn'));
        final satRes = await BiosAutoRouter.importAndRoute(
          sourcePath: satSrc.path,
          biosDir: biosDir.path,
          isAndroid: true,
        );
        expect(satRes.outcome, BiosImportOutcome.installedMd5Mismatch);
        expect(satRes.matchedSpec?.coreId, 'mednafen_saturn');
        expect(
          File('${biosDir.path}${Platform.pathSeparator}mpr-17933.bin')
              .existsSync(),
          isTrue,
        );

        // 4. Unknown file -> unrecognized
        final unkSrc =
            File('${srcDir.path}${Platform.pathSeparator}random_file.xyz')
              ..writeAsBytesSync(utf8.encode('unknown'));
        final unkRes = await BiosAutoRouter.importAndRoute(
          sourcePath: unkSrc.path,
          biosDir: biosDir.path,
          isAndroid: true,
        );
        expect(unkRes.outcome, BiosImportOutcome.unrecognized);
      } finally {
        tmp.deleteSync(recursive: true);
      }
    });
  });
}
