import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/features/library/rom_archive.dart';
import 'package:universal_emu/features/library/rom_inspector.dart';

void main() {
  late Directory temp;

  setUp(() async => temp = await Directory.systemTemp.createTemp('ue-import-'));
  tearDown(() async => temp.delete(recursive: true));

  File file(String name) => File('${temp.path}${Platform.pathSeparator}$name');

  test('rejects an HTML page and a wrong archive signature', () async {
    final html =
        await file('Sonic R.7z').writeAsString('\ufeff <!DOCTYPE HTML>');
    final invalid = await file('renamed.rar').writeAsString('ordinary text');
    await expectLater(RomInspector.inspect(html.path), throwsFormatException);
    await expectLater(
        RomInspector.inspect(invalid.path), throwsFormatException);
  });

  test('routes NKit images by their disc headers', () async {
    final gameCube = Uint8List(2048)..setAll(0x1c, [0xc2, 0x33, 0x9f, 0x3d]);
    final wii = Uint8List(2048)..setAll(0x18, [0x5d, 0x1c, 0x9e, 0xa3]);
    for (final disc in [gameCube, wii]) {
      final image = await file('game.nkit.iso').writeAsBytes(disc);
      expect((await RomInspector.inspect(image.path)).coreId, 'dolphin');
    }
  });

  test('distinguishes PSP, PS2 DVD, and PS3 ISO; rejects zero-filled ISO',
      () async {
    final image = file('game.iso');
    final prefix = Uint8List(65536);
    await image.writeAsBytes(prefix);
    await expectLater(RomInspector.inspect(image.path), throwsFormatException);

    const descriptor = 16 * 2048;
    prefix[descriptor] = 1;
    prefix.setAll(descriptor + 1, 'CD001'.codeUnits);
    prefix.setAll(descriptor + 8, 'PSP GAME'.codeUnits);
    final volume = ByteData.sublistView(prefix, descriptor)
      ..setUint32(80, 32, Endian.little)
      ..setUint32(84, 32)
      ..setUint16(128, 2048, Endian.little)
      ..setUint16(130, 2048);
    await image.writeAsBytes(Uint8List.sublistView(prefix, 0, 31 * 2048));
    await expectLater(RomInspector.inspect(image.path), throwsFormatException);
    volume.setUint32(84, 31);
    await image.writeAsBytes(prefix);
    await expectLater(RomInspector.inspect(image.path), throwsFormatException);
    volume.setUint32(84, 32);
    await image.writeAsBytes(prefix);
    expect((await RomInspector.inspect(image.path)).coreId, 'ppsspp');

    prefix.setAll(descriptor + 8, 'PLAYSTATION'.codeUnits);
    prefix.setAll(descriptor + 2049, 'BEA01'.codeUnits);
    await image.writeAsBytes(prefix);
    expect((await RomInspector.inspect(image.path)).coreId, 'pcsx2');

    prefix.setAll(descriptor + 40, 'PS3VOLUME'.codeUnits);
    await image.writeAsBytes(prefix);
    expect((await RomInspector.inspect(image.path)).coreId, 'ue_ps3');
  });

  test('requires each Dreamcast track to exist and have whole sectors',
      () async {
    final descriptor = await file('game.gdi').writeAsString('2\n'
        '1 0 4 2352 "Track One.bin" 0\n'
        '2 45000 4 2352 Track Two.bin 0\n');
    await file('Track One.bin').writeAsBytes(Uint8List(2352));
    await expectLater(
        RomInspector.inspect(descriptor.path), throwsFormatException);
    await file('Track Two.bin').writeAsBytes(Uint8List(2351));
    await expectLater(
        RomInspector.inspect(descriptor.path), throwsFormatException);
    await file('Track Two.bin').writeAsBytes(Uint8List(2352));
    final inspection = await RomInspector.inspect(descriptor.path);
    expect(inspection.coreId, 'flycast');
    expect(inspection.tracks.map((entry) => RomInspector.fileName(entry.path)),
        ['Track One.bin', 'Track Two.bin']);
  });

  test('rejects missing CUE tracks and records valid dependencies', () async {
    final descriptor =
        await file('game.cue').writeAsString('FILE "Disc.bin" BINARY\n'
            '  TRACK 01 MODE2/2352\n    INDEX 01 00:00:00\n');
    await expectLater(
        RomInspector.inspect(descriptor.path), throwsFormatException);
    final track = await file('Disc.bin').writeAsBytes(Uint8List(2352));
    expect((await RomInspector.inspect(descriptor.path)).tracks.single.path,
        track.path);
    for (final entry in {
      'SEGA SEGAKATANA': 'flycast',
      'SEGA SEGASATURN': 'mednafen_saturn',
    }.entries) {
      await track.writeAsBytes(Uint8List(2352)..setAll(16, entry.key.codeUnits));
      expect((await RomInspector.inspect(descriptor.path)).coreId, entry.value);
    }
  });

  test('requires Wii U TMD contents and ticket before selecting Cemu',
      () async {
    final metadata = Uint8List(0xb04 + 0x30)
      ..setAll(0, [0, 1, 0, 4])
      ..[0x1df] = 1
      ..[0xb07] = 1
      ..[0xb0b] = 2;
    final tmd = await file('title.tmd').writeAsBytes(metadata);
    await expectLater(RomInspector.inspect(tmd.path), throwsFormatException);
    await file('title.tik').writeAsBytes([1]);
    await file('00000001.app').writeAsBytes([1]);
    await expectLater(RomInspector.inspect(tmd.path), throwsFormatException);
    await file('00000001.h3').writeAsBytes([1]);
    expect((await RomInspector.inspect(tmd.path)).coreId, 'ue_wiiu');
  });

  test('compares complete files for duplicate detection', () async {
    final original = await file('original.bin').writeAsBytes(Uint8List(300000));
    final copy = await original.copy(file('copy.bin').path);
    expect(await RomInspector.sameContent(original.path, copy.path), isTrue);
    final writer = await copy.open(mode: FileMode.append);
    try {
      await writer.setPosition(299999);
      await writer.writeByte(1);
    } finally {
      await writer.close();
    }
    expect(await RomInspector.sameContent(original.path, copy.path), isFalse);
  });

  test('keeps the ZIP original and rejects CRC errors', () async {
    // Stored ZIP with one member, game.nes, whose payload begins at byte 38.
    final zip = base64Decode(
        'UEsDBBQAAAAAAAAAAACrXx8VCAAAAAgAAAAIAAAAZ2FtZS5uZXNORVMaQUJDRFBLAQIUABQAAAAA'
        'AAAAAACrXx8VCAAAAAgAAAAIAAAAAAAAAAAAAAAAAAAAAABnYW1lLm5lc1BLBQYAAAAAAQABADYAAAAuAAAAAAA=');
    final archive = await file('test.zip').writeAsBytes(zip);
    final storage = Directory('${temp.path}${Platform.pathSeparator}roms');
    final destination =
        await RomArchiveExtraction().extract(archive.path, storage);
    final game = File('${destination.path}${Platform.pathSeparator}game.nes');
    expect(await game.readAsBytes(), [78, 69, 83, 26, 65, 66, 67, 68]);
    expect(await archive.readAsBytes(), zip);

    zip[38] ^= 1;
    final corrupt = await file('corrupt.zip').writeAsBytes(zip);
    await expectLater(RomArchiveExtraction().extract(corrupt.path, storage),
        throwsFormatException);
    expect(await storage.list().length, 1);
  }, skip: !Platform.isWindows);

  test('cancellation leaves the original untouched', () async {
    final archive = await file('cancel.zip').writeAsBytes([0x50, 0x4b, 3, 4]);
    final extraction = RomArchiveExtraction()..cancel();
    final storage = Directory('${temp.path}${Platform.pathSeparator}roms');
    await expectLater(extraction.extract(archive.path, storage),
        throwsA(isA<RomArchiveCancelled>()));
    expect(await archive.exists(), isTrue);
    expect(await storage.exists(), isFalse);
  });
}
