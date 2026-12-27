import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'rom_inspector.dart';

class RomArchiveExtraction {
  Process? _process;
  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
    _process?.kill();
  }

  Future<Directory> extract(String path, Directory storage) async {
    _checkCancelled();
    await RomInspector.inspect(path);
    _checkCancelled();
    await storage.create(recursive: true);
    final archive = File(path).absolute;
    final stat = await archive.stat();
    final identity = await RomInspector.pathKey(archive.path);
    var key = 0x811c9dc5;
    for (final unit in identity.codeUnits) {
      key = ((key ^ unit) * 0x01000193) & 0xffffffff;
    }
    final destination = Directory('${storage.path}${Platform.pathSeparator}'
        '${key.toRadixString(16)}-${stat.size}-${stat.modified.millisecondsSinceEpoch}');
    if (await destination.exists()) return destination;

    final staging = await storage.createTemp('.import-');
    try {
      final (executable, arguments) = await _command(archive, staging);
      final process = await Process.start(executable, arguments);
      _process = process;
      if (_cancelled) process.kill();
      final error = StringBuffer();
      Future<void> readDiagnostics(Stream<List<int>> stream) => stream
              .transform(const Utf8Decoder(allowMalformed: true))
              .forEach((chunk) {
            if (error.length < 400) error.write(chunk);
          });
      var tailWarning = false;
      var extracted = false;
      final diagnostics = Future.wait([
        process.stdout
            .transform(const Utf8Decoder(allowMalformed: true))
            .transform(const LineSplitter())
            .forEach((line) {
          if (line == 'There are data after the end of archive') {
            tailWarning = true;
          }
          if (line == 'Everything is Ok') extracted = true;
        }),
        readDiagnostics(process.stderr),
      ]);
      final exit = await process.exitCode;
      await diagnostics;
      _checkCancelled();
      final trailingDataOnly = exit == 1 &&
          executable.toLowerCase().endsWith(r'\7z.exe') &&
          tailWarning &&
          extracted &&
          error.isEmpty;
      if (exit != 0 && !trailingDataOnly) {
        final detail = error.toString().trim();
        throw FormatException('Falha na extração (código $exit). '
            'Verifique a integridade do arquivo e o espaço livre. '
            '${detail.contains('codec is unsupported') ? 'Instale o 7-Zip para este formato. ' : ''}'
            '$detail');
      }
      await for (final entry
          in staging.list(recursive: true, followLinks: false)) {
        _checkCancelled();
        if (entry is Link) {
          throw const FormatException('O pacote contém links simbólicos.');
        }
      }
      return await staging.rename(destination.path);
    } on ProcessException {
      throw const FormatException(
          'O extrator bsdtar (libarchive) não está disponível.');
    } finally {
      _process = null;
      if (await staging.exists()) await staging.delete(recursive: true);
    }
  }

  Future<(String, List<String>)> _command(
      File archive, Directory staging) async {
    final extension = RomInspector.extension(archive.path);
    if (Platform.isWindows && (extension == '7z' || extension == 'rar')) {
      final locations = {
        for (final key in ['ProgramFiles', 'ProgramW6432', 'ProgramFiles(x86)'])
          if (Platform.environment[key] case final String path) path,
        r'C:\Program Files',
      };
      for (final location in locations) {
        final executable = File('$location\\7-Zip\\7z.exe');
        if (!await executable.exists()) continue;
        return (
          executable.path,
          [
            'x',
            '-y',
            '-bso1',
            '-bsp0',
            '-sccUTF-8',
            '-o${staging.absolute.path}',
            '--',
            archive.path,
          ]
        );
      }
    }
    // The Windows libarchive build supports ZIP and some 7z/RAR codecs.
    final executable = Platform.isWindows
        ? '${Platform.environment['SystemRoot'] ?? r'C:\Windows'}\\System32\\tar.exe'
        : 'bsdtar';
    return (
      executable,
      [
        '-xf',
        archive.path,
        '-C',
        staging.absolute.path,
        '--no-same-owner',
        '--no-same-permissions',
      ]
    );
  }

  void _checkCancelled() {
    if (_cancelled) throw const RomArchiveCancelled();
  }
}

class RomArchiveCancelled implements Exception {
  const RomArchiveCancelled();
}
