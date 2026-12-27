import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class RomInspection {
  const RomInspection({this.coreId, this.tracks = const []});

  final String? coreId;
  final List<File> tracks;
}

class RomInspector {
  static const archiveExtensions = {'zip', '7z', 'rar'};

  static String extension(String path) {
    final name = fileName(path);
    final dot = name.lastIndexOf('.');
    return dot >= 0 ? name.substring(dot + 1).toLowerCase() : '';
  }

  static String fileName(String path) => path.split(RegExp(r'[/\\]')).last;

  static bool isSupportFile(String path) {
    final name = fileName(path).toLowerCase();
    return name.startsWith('scph') ||
        name.startsWith('ps3updat') ||
        name.startsWith('psvupdat') ||
        name.startsWith('psp2updat') ||
        name.contains('bios') ||
        RegExp(r'\(track \d+\)\.bin$').hasMatch(name);
  }

  static Future<String> pathKey(String path) async {
    final file = File(path);
    String canonical;
    try {
      canonical = await file.resolveSymbolicLinks();
    } on FileSystemException {
      canonical = file.absolute.uri.normalizePath().toFilePath();
    }
    return Platform.isWindows ? canonical.toLowerCase() : canonical;
  }

  static Future<bool> sameContent(String first, String second) async {
    final left = File(first);
    final right = File(second);
    try {
      if (await left.length() != await right.length()) return false;
      final a = await left.open();
      try {
        final b = await right.open();
        try {
          while (true) {
            final x = await a.read(256 * 1024);
            final y = await b.read(x.length);
            if (x.length != y.length) return false;
            if (x.isEmpty) return await b.position() == await b.length();
            for (var i = 0; i < x.length; i++) {
              if (x[i] != y[i]) return false;
            }
          }
        } finally {
          await b.close();
        }
      } finally {
        await a.close();
      }
    } on FileSystemException {
      return false;
    }
  }

  /// Reads a bounded prefix. The first sectors of a valid ISO can be zero.
  static Future<RomInspection> inspect(String path) async {
    final ext = extension(path);
    final file = File(path);
    final input = await file.open();
    final Uint8List bytes;
    try {
      bytes = await input.read(128 * 1024);
    } finally {
      await input.close();
    }
    if (bytes.isEmpty) throw const FormatException('Arquivo vazio.');
    final head = utf8
        .decode(bytes.take(512).toList(), allowMalformed: true)
        .trimLeft()
        .toLowerCase();
    if (RegExp(r'^(<!doctype\s+html\b|<html[\s>]|<head[\s>]|<body[\s>])')
        .hasMatch(head)) {
      throw const FormatException('O arquivo contém uma página HTML.');
    }

    bool has(int offset, List<int> signature) {
      if (offset + signature.length > bytes.length) return false;
      for (var i = 0; i < signature.length; i++) {
        if (bytes[offset + i] != signature[i]) return false;
      }
      return true;
    }

    bool ascii(int offset, String signature) =>
        has(offset, signature.codeUnits);

    final validSignature = switch (ext) {
      'zip' || 'vpk' => has(0, [0x50, 0x4b, 0x03, 0x04]),
      '7z' => has(0, [0x37, 0x7a, 0xbc, 0xaf, 0x27, 0x1c]),
      'rar' => has(0, [0x52, 0x61, 0x72, 0x21, 0x1a, 0x07, 0x00]) ||
          has(0, [0x52, 0x61, 0x72, 0x21, 0x1a, 0x07, 0x01, 0x00]),
      'chd' => ascii(0, 'MComprHD'),
      'cso' => ascii(0, 'CISO') || ascii(0, 'ZISO'),
      'wux' => ascii(0, 'WUX0'),
      'rpx' => has(0, [0x7f, 0x45, 0x4c, 0x46, 0x01, 0x02]),
      _ => true,
    };
    if (!validSignature) {
      throw FormatException('Assinatura inválida para .$ext.');
    }
    if (ext == 'zip' || ext == 'vpk') await _requireZipDirectory(file);

    if (ext == 'iso' || ext == 'gcm') {
      if (has(0x18, [0x5d, 0x1c, 0x9e, 0xa3]) ||
          has(0x1c, [0xc2, 0x33, 0x9f, 0x3d])) {
        return const RomInspection(coreId: 'dolphin');
      }
      // Volume descriptors can include a boot record before the primary one.
      for (var sector = 16; (sector + 1) * 2048 <= bytes.length; sector++) {
        final start = sector * 2048;
        if (!ascii(start + 1, 'CD001') || bytes[start] != 1) continue;
        // ISO 9660 stores the volume size and block size in both byte orders.
        // A truncated download can contain the whole primary descriptor.
        final volume = ByteData.sublistView(bytes, start, start + 2048);
        final blocks = volume.getUint32(80, Endian.little);
        final blockSize = volume.getUint16(128, Endian.little);
        if (blocks != volume.getUint32(84) ||
            blockSize != volume.getUint16(130) ||
            blocks == 0 ||
            blockSize == 0) {
          throw const FormatException('Tamanho de volume ISO inválido.');
        }
        if (blocks * blockSize > await file.length()) {
          throw const FormatException('Imagem ISO incompleta.');
        }
        if (ascii(start + 8, 'PSP GAME')) {
          return const RomInspection(coreId: 'ppsspp');
        }
        if (ascii(start + 40, 'PS3VOLUME')) {
          return const RomInspection(coreId: 'ue_ps3');
        }
        if (ascii(start + 8, 'PLAYSTATION') &&
            (ascii(start + 2049, 'BEA01') || ascii(start + 4097, 'BEA01'))) {
          return const RomInspection(coreId: 'pcsx2');
        }
        return const RomInspection();
      }
      final prefix = latin1.decode(bytes);
      if (prefix.contains('PS3VOLUME')) {
        return const RomInspection(coreId: 'ue_ps3');
      }
      if (ext == 'iso' &&
          (ascii(16 * 2048 + 1, 'BEA01') ||
              has(16 * 2352, [
                0,
                0xff,
                0xff,
                0xff,
                0xff,
                0xff,
                0xff,
                0xff,
                0xff,
                0xff,
                0xff,
                0
              ]))) {
        return const RomInspection();
      }
      throw const FormatException('Imagem de disco sem cabeçalho reconhecido.');
    }

    if (ext == 'gdi' || ext == 'cue') {
      if (bytes.length > 64 * 1024) {
        throw const FormatException('Descritor de disco muito grande.');
      }
      return _inspectDescriptor(
          file, ext, utf8.decode(bytes, allowMalformed: true));
    }
    if (ext == 'tmd') {
      if (fileName(path).toLowerCase() != 'title.tmd' ||
          !has(0, [0, 1, 0, 4]) ||
          bytes.length < 0xb04) {
        throw const FormatException('Metadados Wii U title.tmd inválidos.');
      }
      final entries = <String, File>{};
      await for (final entry in file.parent.list(followLinks: false)) {
        if (entry is File) entries[fileName(entry.path).toLowerCase()] = entry;
      }
      final ticket = entries['title.tik'];
      if (ticket == null || await ticket.length() == 0) {
        throw const FormatException('Pacote Wii U sem title.tik.');
      }
      final count = bytes[0x1de] * 256 + bytes[0x1df];
      if (count == 0 || 0xb04 + count * 0x30 > bytes.length) {
        throw const FormatException('Lista de conteúdo Wii U incompleta.');
      }
      final content = <File>[ticket];
      for (var i = 0; i < count; i++) {
        final start = 0xb04 + i * 0x30;
        final id = bytes
            .sublist(start, start + 4)
            .map((part) => part.toRadixString(16).padLeft(2, '0'))
            .join();
        final app = entries['$id.app'];
        final hash = entries['$id.h3'];
        final hashed = bytes[start + 7] & 0x02 != 0;
        if (app == null ||
            await app.length() == 0 ||
            (hashed && (hash == null || await hash.length() == 0))) {
          throw FormatException('Pacote Wii U sem o conteúdo obrigatório $id.');
        }
        content.add(app);
        if (hash != null) content.add(hash);
      }
      return RomInspection(coreId: 'ue_wiiu', tracks: content);
    }
    return const RomInspection();
  }

  static Future<void> _requireZipDirectory(File file) async {
    final length = await file.length();
    final count = length < 65557 ? length : 65557;
    final input = await file.open();
    try {
      await input.setPosition(length - count);
      final tail = await input.read(count);
      for (var i = tail.length - 22; i >= 0; i--) {
        if (tail[i] != 0x50 ||
            tail[i + 1] != 0x4b ||
            tail[i + 2] != 5 ||
            tail[i + 3] != 6) continue;
        final commentLength = tail[i + 20] + 256 * tail[i + 21];
        if (i + 22 + commentLength == tail.length) return;
      }
    } finally {
      await input.close();
    }
    throw const FormatException('ZIP incompleto: diretório central ausente.');
  }

  static Future<RomInspection> _inspectDescriptor(
    File source,
    String ext,
    String text,
  ) async {
    final lines = const LineSplitter()
        .convert(text)
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    final files = <File>[];
    if (ext == 'gdi') {
      final count = lines.isEmpty ? null : int.tryParse(lines.first);
      if (count == null || count <= 0 || count != lines.length - 1) {
        throw const FormatException('Quantidade de faixas GDI inválida.');
      }
      final entry = RegExp(
          r'^([0-9]+)\s+([0-9]+)\s+([04])\s+(2048|2336|2352|2448)\s+(?:"([^"]+)"|(.+?))\s+([0-9]+)$');
      var lastLba = -1;
      for (var i = 1; i <= count; i++) {
        final match = entry.firstMatch(lines[i]);
        if (match == null ||
            int.parse(match[1]!) != i ||
            int.parse(match[2]!) <= lastLba) {
          throw FormatException('Faixa $i inválida no GDI.');
        }
        lastLba = int.parse(match[2]!);
        final file = await _findTrack(source, match[5] ?? match[6]!);
        final sectorSize = int.parse(match[4]!);
        final payloadSize = await file.length() - int.parse(match[7]!);
        if (payloadSize < sectorSize || payloadSize % sectorSize != 0) {
          throw FormatException('Faixa $i do GDI está incompleta.');
        }
        files.add(file);
      }
      return RomInspection(coreId: 'flycast', tracks: files);
    }

    final entry =
        RegExp(r'^FILE\s+(?:"([^"]+)"|(\S+))\s+\S+$', caseSensitive: false);
    for (final line in lines) {
      if (!RegExp(r'^FILE\b', caseSensitive: false).hasMatch(line)) continue;
      final match = entry.firstMatch(line);
      if (match == null) {
        throw const FormatException('Linha FILE inválida no CUE.');
      }
      files.add(await _findTrack(source, match[1] ?? match[2]!));
    }
    if (files.isEmpty ||
        !lines.any((line) => RegExp(r'^TRACK\s+\d+\s+\S+', caseSensitive: false)
            .hasMatch(line))) {
      throw const FormatException('CUE sem faixas.');
    }
    final input = await files.first.open();
    try {
      final header = latin1.decode(await input.read(32));
      for (final offset in [0, 16]) {
        if (header.startsWith('SEGA SEGAKATANA', offset)) {
          return RomInspection(coreId: 'flycast', tracks: files);
        }
        if (header.startsWith('SEGA SEGASATURN', offset)) {
          return RomInspection(coreId: 'mednafen_saturn', tracks: files);
        }
      }
    } finally {
      await input.close();
    }
    return RomInspection(tracks: files);
  }

  static Future<File> _findTrack(File source, String name) async {
    final segments = name.split(RegExp(r'[/\\]'));
    if (name.contains(':') ||
        segments.any((segment) => segment.isEmpty || segment == '..')) {
      throw FormatException('Caminho inválido para a faixa $name.');
    }
    final file = File('${source.parent.path}${Platform.pathSeparator}'
        '${segments.join(Platform.pathSeparator)}');
    if (!await file.exists() || await file.length() == 0) {
      throw FormatException('Faixa ausente ou vazia: $name.');
    }
    return file;
  }
}
