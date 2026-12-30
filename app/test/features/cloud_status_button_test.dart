import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/core/cloud/cloud_sync_manifest.dart';
import 'package:universal_emu/core/cloud/cloud_sync_service.dart';
import 'package:universal_emu/core/cloud/google_drive_client.dart';
import 'package:universal_emu/core/theme/app_theme.dart';
import 'package:universal_emu/core/widgets/cloud/cloud_status_sheet.dart';
import 'package:universal_emu/l10n/app_localizations.dart';

class _ControllableDriveApi implements CloudDriveApi {
  Completer<void>? syncBlocker;
  bool offline = false;
  final Map<String, Uint8List> files = <String, Uint8List>{};

  void _checkOnline() {
    if (offline) {
      throw const CloudDriveException('Offline', isNetworkError: true);
    }
  }

  @override
  Future<String> ensureFolderPath(List<String> segments) async {
    if (syncBlocker != null) {
      await syncBlocker!.future;
    }
    _checkOnline();
    return segments.join('/');
  }

  @override
  Future<List<CloudDriveFile>> listFiles(String folderId) async {
    _checkOnline();
    if (folderId == 'UniversalEmu/Saves/mgba' && files.containsKey('conflict')) {
      final bytes = files['conflict']!;
      return <CloudDriveFile>[
        CloudDriveFile(
          id: 'rem_1',
          name: 'mario.srm',
          sizeBytes: bytes.length,
          modifiedTimeUtc: DateTime.now().toUtc(),
          appProperties: <String, String>{
            'ue_sha256': sha256Hex(bytes),
            'ue_device': 'other-pc',
          },
          mimeType: 'application/octet-stream',
          parentId: folderId,
        ),
      ];
    }
    return const <CloudDriveFile>[];
  }

  @override
  Future<Uint8List> downloadFile(String fileId) async {
    _checkOnline();
    return files['conflict'] ?? Uint8List(0);
  }

  @override
  Future<CloudDriveFile> uploadFile({
    required String parentFolderId,
    required String name,
    required Uint8List bytes,
    Map<String, String> appProperties = const <String, String>{},
  }) async {
    _checkOnline();
    return CloudDriveFile(
      id: 'up_1',
      name: name,
      sizeBytes: bytes.length,
      modifiedTimeUtc: DateTime.now().toUtc(),
      appProperties: appProperties,
      mimeType: 'application/octet-stream',
      parentId: parentFolderId,
    );
  }

  @override
  Future<CloudDriveFile> updateFile({
    required String fileId,
    required Uint8List bytes,
    Map<String, String> appProperties = const <String, String>{},
  }) async {
    _checkOnline();
    return CloudDriveFile(
      id: fileId,
      name: 'mario.srm',
      sizeBytes: bytes.length,
      modifiedTimeUtc: DateTime.now().toUtc(),
      appProperties: appProperties,
      mimeType: 'application/octet-stream',
    );
  }

  @override
  Future<void> deleteFile(String fileId) async {
    _checkOnline();
  }
}

void main() {
  late Directory tempRoot;
  late Directory savesDir;
  late Directory dataDir;
  late _ControllableDriveApi api;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('ue_cloud_btn_test_');
    savesDir = Directory('${tempRoot.path}${Platform.pathSeparator}saves')
      ..createSync(recursive: true);
    dataDir = Directory('${tempRoot.path}${Platform.pathSeparator}data')
      ..createSync(recursive: true);
    api = _ControllableDriveApi();
  });

  tearDown(() async {
    if (tempRoot.existsSync()) {
      await tempRoot.delete(recursive: true);
    }
  });

  Widget buildTestHeader({
    required CloudSyncService service,
    required bool mobile,
  }) {
    return MaterialApp(
      theme: AppTheme.dark(),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('pt'),
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                const Expanded(
                  child: SizedBox(
                    height: 40,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Buscar jogos ou consoles...',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                CloudStatusButton(
                  service: service,
                  compactMobile: mobile,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  for (final viewport in const <(String, Size, bool)>[
    ('Mobile 360x800', Size(360, 800), true),
    ('Desktop 1280x720', Size(1280, 720), false),
  ]) {
    testWidgets(
        'CloudStatusButton renders all 4 states and opens CloudStatusSheet cleanly on ${viewport.$1}',
        (tester) async {
      tester.view.physicalSize = viewport.$2;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // 1. Disconnected state
      final disconnectedSvc = CloudSyncService.forTest(
        api: api,
        savesDir: savesDir.path,
        dataRootDir: dataDir.path,
        isConnected: false,
      );
      await tester.runAsync(() => disconnectedSvc.initialize());

      await tester.pumpWidget(
        buildTestHeader(service: disconnectedSvc, mobile: viewport.$3),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('cloud-status-disconnected')),
        findsOneWidget,
      );

      // Tap opens quick sheet with Connect button
      await tester.tap(
        find.byKey(const ValueKey<String>('cloud-status-button')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        find.byKey(const ValueKey<String>('cloud-sheet-connect-btn')),
        findsOneWidget,
      );
      Navigator.of(tester.element(find.byType(CloudStatusSheet))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // 2. Synced state
      final connectedSvc = CloudSyncService.forTest(
        api: api,
        savesDir: savesDir.path,
        dataRootDir: dataDir.path,
        isConnected: true,
      );
      await tester.runAsync(() => connectedSvc.initialize());

      await tester.pumpWidget(
        buildTestHeader(service: connectedSvc, mobile: viewport.$3),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('cloud-status-synced')),
        findsOneWidget,
      );

      // 3. Syncing state (uses pure in-memory Completer before any File I/O,
      // then completes inside runAsync so manifest File.writeAsString finishes)
      api.syncBlocker = Completer<void>();
      late Future<CloudSyncSummary> syncFuture;
      await tester.runAsync(() async {
        syncFuture = connectedSvc.syncNow();
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        find.byKey(const ValueKey<String>('cloud-status-syncing')),
        findsOneWidget,
      );
      await tester.runAsync(() async {
        api.syncBlocker!.complete();
        await syncFuture;
        api.syncBlocker = null;
      });
      await tester.pump();

      // 4. Conflict / Pending Alert state (real File I/O wrapped in runAsync)
      await tester.runAsync(() async {
        final mgbaDir =
            Directory('${savesDir.path}${Platform.pathSeparator}mgba')
              ..createSync(recursive: true);
        File('${mgbaDir.path}${Platform.pathSeparator}mario.srm')
            .writeAsBytesSync(<int>[1, 2, 3]);
        api.files['conflict'] = Uint8List.fromList(<int>[7, 8, 9]);
        await connectedSvc.syncAfterSession('mgba');
      });
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('cloud-status-alert')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('cloud-status-alert-dot')),
        findsOneWidget,
      );

      // Tap opens quick sheet with Resolve Conflict(s), Sync Now, and Auto-Sync switch
      await tester.tap(
        find.byKey(const ValueKey<String>('cloud-status-button')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(
        find.byKey(const ValueKey<String>('cloud-sheet-resolve-btn')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('cloud-sheet-sync-now-btn')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('cloud-sheet-autosync-switch')),
        findsOneWidget,
      );
    });
  }
}
