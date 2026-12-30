import 'dart:io';

import '../bridge/native_bridge.dart';
import 'cloud_save_scanner.dart';
import 'cloud_sync_service.dart';

/// Represents a local save file (battery save or save state) belonging to a game.
class DiscoveredGameSave {
  final File file;
  final String fileName;
  final String relativePath;
  final bool isSaveState;
  final int sizeBytes;
  final DateTime modifiedLocal;

  const DiscoveredGameSave({
    required this.file,
    required this.fileName,
    required this.relativePath,
    required this.isSaveState,
    required this.sizeBytes,
    required this.modifiedLocal,
  });
}

/// Result of importing a save file for a specific game.
class SaveImportResult {
  final bool ok;
  final String message;
  final String? targetPath;

  const SaveImportResult({
    required this.ok,
    required this.message,
    this.targetPath,
  });
}

/// Discovers, imports, and exports per-game battery saves and save states
/// across Windows and Android with automatic pre-overwrite backups.
class GameSavePorter {
  GameSavePorter._();

  static final RegExp _stateExtPattern = RegExp(r'^\.(state[0-9]?|ppst)$');

  /// Lists all local battery saves and save states matching `(coreId, gameStem, gameTitle)`.
  static List<DiscoveredGameSave> listGameSaves({
    required String savesDir,
    required String coreId,
    required String gameStem,
    required String gameTitle,
  }) {
    final root = Directory(savesDir);
    if (!root.existsSync()) return const <DiscoveredGameSave>[];

    final stems = <String>{
      if (gameStem.trim().isNotEmpty) gameStem.trim().toLowerCase(),
      CloudSyncHooksExtension.sanitizeSaveTitle(gameTitle).toLowerCase(),
      if (gameStem.trim().isNotEmpty)
        CloudSyncHooksExtension.sanitizeSaveTitle(gameStem).toLowerCase(),
    };

    final candidateDirs = <Directory>[
      root,
      if (coreId.trim().isNotEmpty)
        Directory('$savesDir${Platform.pathSeparator}${coreId.trim()}'),
    ];

    final seenPaths = <String>{};
    final found = <DiscoveredGameSave>[];
    final rootNorm =
        root.path.replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');

    for (final dir in candidateDirs) {
      if (!dir.existsSync()) continue;
      for (final entity in dir.listSync(followLinks: false)) {
        if (entity is! File) continue;
        final norm = entity.path.replaceAll('\\', '/');
        if (!seenPaths.add(norm)) continue;

        final fileName = norm.split('/').last;
        final lower = fileName.toLowerCase();
        if (lower.startsWith('.') ||
            lower.contains('.conflict_') ||
            lower.endsWith('.bak') ||
            lower.endsWith('.sync_tmp')) {
          continue;
        }

        final dot = lower.lastIndexOf('.');
        if (dot <= 0) continue;
        final base = lower.substring(0, dot);
        final ext = lower.substring(dot);

        final isBattery = CloudSaveScanner.batterySaveExtensions.contains(ext);
        final isState = _stateExtPattern.hasMatch(ext);
        if (!isBattery && !isState) continue;

        final matches = stems.any(
          (s) => base == s || base.startsWith('${s}_slot'),
        );
        if (!matches) continue;

        final stat = entity.statSync();
        if (stat.size <= 0) continue;

        final rel = norm.startsWith('$rootNorm/')
            ? norm.substring(rootNorm.length + 1)
            : fileName;

        found.add(
          DiscoveredGameSave(
            file: entity,
            fileName: fileName,
            relativePath: rel,
            isSaveState: isState,
            sizeBytes: stat.size,
            modifiedLocal: stat.modified,
          ),
        );
      }
    }

    found.sort((a, b) {
      if (a.isSaveState != b.isSaveState) {
        return a.isSaveState ? 1 : -1;
      }
      return a.fileName.toLowerCase().compareTo(b.fileName.toLowerCase());
    });
    return found;
  }

  /// Imports an external save file (`.srm`, `.sav`, `.mcr`, `.eep`, `.fla`, `.dsv`,
  /// `.state*`, etc.) into the canonical path expected by Universal Emu for this game.
  /// Creates a safety backup in `saves/.cloud_backups/` before overwriting.
  static Future<SaveImportResult> importSaveForGame({
    required String savesDir,
    required String coreId,
    required String gameStem,
    required String gameTitle,
    required String sourcePath,
    int targetStateSlot = 1,
  }) async {
    final src = File(sourcePath);
    if (!src.existsSync()) {
      return const SaveImportResult(
        ok: false,
        message: 'Arquivo de save selecionado não foi encontrado.',
      );
    }

    final stat = await src.stat();
    if (stat.size <= 0) {
      return const SaveImportResult(
        ok: false,
        message: 'O arquivo selecionado está vazio.',
      );
    }

    final normSrc = sourcePath.replaceAll('\\', '/');
    final srcName = normSrc.split('/').last;
    final lowerName = srcName.toLowerCase();
    final dot = lowerName.lastIndexOf('.');
    final ext = dot >= 0 ? lowerName.substring(dot) : '';

    final isBattery = CloudSaveScanner.batterySaveExtensions.contains(ext);
    final isState = _stateExtPattern.hasMatch(ext);

    if (!isBattery && !isState) {
      return SaveImportResult(
        ok: false,
        message:
            'Formato "$ext" não reconhecido. Use .srm, .sav, .mcr, .eep, .fla, .dsv ou .state.',
      );
    }

    final root = Directory(savesDir);
    if (!root.existsSync()) {
      await root.create(recursive: true);
    }

    final safeStem = gameStem.trim().isNotEmpty
        ? gameStem.trim()
        : CloudSyncHooksExtension.sanitizeSaveTitle(gameTitle);
    final safeTitle = CloudSyncHooksExtension.sanitizeSaveTitle(gameTitle);

    final String targetFileName;
    if (isState) {
      targetFileName = '${safeTitle}_slot$targetStateSlot.state';
    } else {
      // Libretro cores in Universal Emu persist SRAM at `<stem>.srm`.
      targetFileName = '$safeStem.srm';
    }

    final destFile = File('$savesDir${Platform.pathSeparator}$targetFileName');

    if (destFile.existsSync()) {
      await _backupFile(savesDir, destFile, targetFileName);
    }

    final tmp = File('${destFile.path}.import_tmp');
    await src.copy(tmp.path);
    if (destFile.existsSync()) {
      await destFile.delete();
    }
    await tmp.rename(destFile.path);

    return SaveImportResult(
      ok: true,
      targetPath: destFile.path,
      message: isState
          ? 'Save State importado para o Slot $targetStateSlot ($targetFileName).'
          : 'Save importado com sucesso como $targetFileName.',
    );
  }

  /// Exports [save] to a user-chosen destination (Downloads / Save Dialog on
  /// Windows, SAF CreateDocument on Android).
  static Future<String?> exportSave(DiscoveredGameSave save) {
    return NativeBridge.instance.exportUserFile(
      sourcePath: save.file.path,
      suggestedName: save.fileName,
      title: 'Exportar Save (${save.fileName}) - Universal Emu',
    );
  }

  static Future<void> _backupFile(
    String savesDir,
    File target,
    String fileName,
  ) async {
    final backupDir = Directory(
      '$savesDir${Platform.pathSeparator}${CloudSyncService.backupsDirName}',
    );
    if (!backupDir.existsSync()) {
      await backupDir.create(recursive: true);
    }
    final ts = DateTime.now().toUtc().microsecondsSinceEpoch;
    final safeName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    await target.copy(
      '${backupDir.path}${Platform.pathSeparator}${ts}_pre_import_$safeName.bak',
    );
  }
}
