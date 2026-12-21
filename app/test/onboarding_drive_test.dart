import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/core/cloud/cloud_sync_service.dart';
import 'package:universal_emu/core/cloud/google_drive_client.dart';
import 'package:universal_emu/features/onboarding/onboarding_screen.dart';

class _NoopDriveApi implements CloudDriveApi {
  @override
  Future<String> ensureFolderPath(List<String> segments) async => 'folder_1';

  @override
  Future<List<CloudDriveFile>> listFiles(String folderId) async =>
      const <CloudDriveFile>[];

  @override
  Future<CloudDriveFile> uploadFile({
    required String parentFolderId,
    required String name,
    required Uint8List bytes,
    Map<String, String> appProperties = const <String, String>{},
  }) async {
    return CloudDriveFile(
      id: 'id',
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
    return CloudDriveFile(
      id: fileId,
      name: 'save.srm',
      sizeBytes: bytes.length,
      modifiedTimeUtc: DateTime.now().toUtc(),
      appProperties: appProperties,
      mimeType: 'application/octet-stream',
      parentId: 'folder_1',
    );
  }

  @override
  Future<Uint8List> downloadFile(String fileId) async => Uint8List(0);

  @override
  Future<void> deleteFile(String fileId) async {}
}

void main() {
  testWidgets('OnboardingScreen includes optional Google Drive step',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final tmp = Directory.systemTemp.createTempSync('ue_onboard_drive_');
    addTearDown(() {
      if (tmp.existsSync()) tmp.deleteSync(recursive: true);
    });

    final service = CloudSyncService.forTest(
      api: _NoopDriveApi(),
      savesDir: tmp.path,
      dataRootDir: tmp.path,
      isConnected: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: OnboardingScreen(
          onComplete: () {},
          cloudSyncService: service,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Page 0 -> 1 -> 2 -> 3 (Google Drive)
    await tester.tap(find.text('Próximo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Próximo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar sem login'));
    await tester.pumpAndSettle();

    expect(find.text('Google Drive — Cloud Sync (Opcional)'), findsOneWidget);
    expect(find.text('Sim, conectar Google Drive'), findsOneWidget);
    expect(find.text('Não agora, configurar depois'), findsOneWidget);
    expect(find.text('Continuar sem Drive'), findsOneWidget);

    // Tapping "Não agora, configurar depois" advances to final Ready page
    await tester.tap(find.text('Não agora, configurar depois'));
    await tester.pumpAndSettle();
    expect(find.text('Tudo pronto!'), findsOneWidget);
  });
}
