import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Resolves the repository root, `app/`, and `engine/` directories robustly
/// regardless of whether `flutter test` is invoked from `app/` or repo root.
({Directory repoRoot, Directory appDir, Directory engineDir}) _resolvePaths() {
  Directory dir = Directory.current.absolute;

  for (var i = 0; i < 5; i++) {
    final appCandidate = Directory('${dir.path}${Platform.pathSeparator}app');
    final engineCandidate =
        Directory('${dir.path}${Platform.pathSeparator}engine');
    if (appCandidate.existsSync() &&
        Directory('${appCandidate.path}${Platform.pathSeparator}lib')
            .existsSync() &&
        engineCandidate.existsSync()) {
      return (
        repoRoot: dir,
        appDir: appCandidate,
        engineDir: engineCandidate,
      );
    }

    if (File('${dir.path}${Platform.pathSeparator}pubspec.yaml').existsSync() &&
        Directory('${dir.path}${Platform.pathSeparator}lib').existsSync()) {
      final parent = dir.parent;
      final parentEngine =
          Directory('${parent.path}${Platform.pathSeparator}engine');
      if (parentEngine.existsSync()) {
        return (
          repoRoot: parent,
          appDir: dir,
          engineDir: parentEngine,
        );
      }
    }

    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }

  fail(
    'Could not resolve repo root (app/ and engine/) from '
    'Directory.current=${Directory.current.path}',
  );
}

String _normalize(String path) => path.replaceAll('\\', '/');

String _relativePath(Directory root, File file) {
  final rootNorm = _normalize(root.absolute.path);
  final fileNorm = _normalize(file.absolute.path);
  if (fileNorm.startsWith('$rootNorm/')) {
    return fileNorm.substring(rootNorm.length + 1);
  }
  return fileNorm;
}

void main() {
  const maxDartLines = 950;
  const maxRustLines = 1100;

  final paths = _resolvePaths();

  group('Architecture Guardrails', () {
    test('app/lib/core/ has zero imports or exports referencing features/', () {
      final coreDir = Directory(
        '${paths.appDir.path}${Platform.pathSeparator}lib${Platform.pathSeparator}core',
      );
      expect(coreDir.existsSync(), isTrue, reason: 'Missing app/lib/core/');

      final dartFiles = coreDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

      expect(dartFiles, isNotEmpty, reason: 'No .dart files found in core/');

      final directiveRegex = RegExp(
        r'''^\s*(import|export)\s+['"][^'"]*features/[^'"]*['"]''',
      );
      final violations = <String>[];

      for (final file in dartFiles) {
        final lines = file.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (directiveRegex.hasMatch(lines[i])) {
            violations.add(
              '${_relativePath(paths.repoRoot, file)}:${i + 1}: ${lines[i].trim()}',
            );
          }
        }
      }

      expect(
        violations,
        isEmpty,
        reason:
            'Layer violation: app/lib/core/ must not import or export features/:\n'
            '${violations.join('\n')}',
      );
    });

    test('every manual .dart file under app/lib/ has <= $maxDartLines lines',
        () {
      final libDir = Directory(
        '${paths.appDir.path}${Platform.pathSeparator}lib',
      );
      expect(libDir.existsSync(), isTrue, reason: 'Missing app/lib/');

      final dartFiles = libDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .where((f) {
            final norm = _normalize(f.path);
            return !norm.contains('/lib/l10n/');
          })
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

      expect(dartFiles, isNotEmpty, reason: 'No manual .dart files found');

      final violations = <String>[];
      for (final file in dartFiles) {
        final lineCount = file.readAsLinesSync().length;
        if (lineCount > maxDartLines) {
          violations.add(
            '${_relativePath(paths.repoRoot, file)}: $lineCount lines (max $maxDartLines)',
          );
        }
      }

      expect(
        violations,
        isEmpty,
        reason: 'Dart file size guardrail exceeded:\n${violations.join('\n')}',
      );
    });

    test('every manual .rs file under engine/ has <= $maxRustLines lines', () {
      expect(paths.engineDir.existsSync(), isTrue, reason: 'Missing engine/');

      final rsFiles = paths.engineDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.rs'))
          .where((f) {
            final norm = _normalize(f.path);
            return !norm.contains('/target/') &&
                !norm.contains('/third_party/');
          })
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

      expect(rsFiles, isNotEmpty, reason: 'No manual .rs files found');

      final violations = <String>[];
      for (final file in rsFiles) {
        final lineCount = file.readAsLinesSync().length;
        if (lineCount > maxRustLines) {
          violations.add(
            '${_relativePath(paths.repoRoot, file)}: $lineCount lines (max $maxRustLines)',
          );
        }
      }

      expect(
        violations,
        isEmpty,
        reason: 'Rust file size guardrail exceeded:\n${violations.join('\n')}',
      );
    });
  });
}
