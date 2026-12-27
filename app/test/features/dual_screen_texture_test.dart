import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/core/theme/console_branding.dart';
import 'package:universal_emu/features/player/player_session_controller.dart';
import 'package:universal_emu/features/player/shader_pipeline.dart';
import 'package:universal_emu/features/player/video_texture_controller.dart';
import 'package:universal_emu/features/player/widgets/dual_screen_viewport.dart';

void main() {
  group('DualScreenViewport zero-copy Texture UV cropping', () {
    testWidgets(
      'renders Texture widgets for top and bottom 3DS screens with frame: null and 0 layout overflows',
      (tester) async {
        for (final mode in const <DualScreenLayoutMode>[
          DualScreenLayoutMode.hybridLandscape,
          DualScreenLayoutMode.topBottom,
          DualScreenLayoutMode.sideBySide,
          DualScreenLayoutMode.custom,
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: SizedBox(
                  width: 800,
                  height: 360,
                  child: DualScreenViewport(
                    textureId: 7,
                    frameWidth: 400,
                    frameHeight: 480,
                    profile: DualScreenProfile.n3ds,
                    mode: mode,
                    shaderPreset: VideoShaderPreset.none,
                    frame: null,
                    brand: ConsoleBranding.of('citra'),
                  ),
                ),
              ),
            ),
          );

          expect(tester.takeException(), isNull);

          final topScreen = find.byKey(const ValueKey('dual-screen-top'));
          final bottomScreen = find.byKey(const ValueKey('dual-screen-bottom'));
          expect(topScreen, findsOneWidget);
          expect(bottomScreen, findsOneWidget);

          final topTextureFinder = find.descendant(
            of: topScreen,
            matching: find.byType(Texture),
          );
          final bottomTextureFinder = find.descendant(
            of: bottomScreen,
            matching: find.byType(Texture),
          );
          expect(topTextureFinder, findsOneWidget);
          expect(bottomTextureFinder, findsOneWidget);

          final topTexture = tester.widget<Texture>(topTextureFinder);
          final bottomTexture = tester.widget<Texture>(bottomTextureFinder);
          expect(topTexture.textureId, 7);
          expect(bottomTexture.textureId, 7);

          // Verify UV sub-rectangle mapping:
          // 3DS topUv = (0.0, 0.0, 1.0, 0.5) -> fullW = topW, fullH = topH * 2
          final topRect = tester.getRect(topScreen);
          final topTexRect = tester.getRect(topTextureFinder);
          expect(topTexRect.left, closeTo(topRect.left, 0.5));
          expect(topTexRect.top, closeTo(topRect.top, 0.5));
          expect(topTexRect.width, closeTo(topRect.width, 0.5));
          expect(topTexRect.height, closeTo(topRect.height * 2.0, 0.5));

          // 3DS bottomUv = (0.10, 0.5, 0.80, 0.5) -> crops 10% left/right bars and top half
          final bottomRect = tester.getRect(bottomScreen);
          final bottomTexRect = tester.getRect(bottomTextureFinder);
          final expectedFullW = bottomRect.width / 0.80;
          final expectedFullH = bottomRect.height / 0.50;
          expect(bottomTexRect.width, closeTo(expectedFullW, 0.5));
          expect(bottomTexRect.height, closeTo(expectedFullH, 0.5));
          expect(
            bottomTexRect.left,
            closeTo(bottomRect.left - 0.10 * expectedFullW, 0.5),
          );
          expect(
            bottomTexRect.top,
            closeTo(bottomRect.top - 0.50 * expectedFullH, 0.5),
          );
        }
      },
    );

    testWidgets(
      'supports bottomLeftOrigin flip on DualScreenViewport Texture without layout overflows',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 360,
                height: 800,
                child: DualScreenViewport(
                  textureId: 7,
                  frameWidth: 400,
                  frameHeight: 480,
                  bottomLeftOrigin: true,
                  profile: DualScreenProfile.n3ds,
                  mode: DualScreenLayoutMode.topBottom,
                  shaderPreset: VideoShaderPreset.none,
                  frame: null,
                  brand: ConsoleBranding.of('citra'),
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        expect(find.byType(Texture), findsNWidgets(2));
      },
    );

    test('PlayerSessionController does not decode ui.Image on 3DS when zero-copy pullFromBridge is active', () async {
      const channel = MethodChannel(VideoTextureController.channelName);
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
        calls.add(call.method);
        if (call.method == 'createTexture') {
          return 7;
        }
        if (call.method == 'pullFromBridge') {
          return <String, Object>{
            'updated': true,
            'frameId': 1,
            'width': 400,
            'height': 480,
            'bottomLeft': false,
          };
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final session = PlayerSessionController(
        gameTitle: 'Pokemon X',
        system: '3ds',
        coreId: 'citra',
        forceZeroCopyPullForTest: true,
      );
      addTearDown(session.dispose);

      await session.videoTexture.createTexture();
      expect(session.useNativeTexture, isTrue);

      session.onFrameTick();
      await Future<void>.delayed(Duration.zero);

      expect(calls, contains('pullFromBridge'));
      expect(session.hasTextureFrame, isTrue);
      expect(session.frameWidth, 400);
      expect(session.frameHeight, 480);
      expect(session.currentFrame, isNull);
    });
  });

  group('PlayerSessionController.statePath platform separator handling', () {
    test('uses Platform.pathSeparator without double separators or hardcoded backslashes on POSIX', () {
      final controller = PlayerSessionController(
        gameTitle: 'Pokemon X',
        system: '3ds',
        coreId: 'citra',
      );
      addTearDown(controller.dispose);

      final path = controller.statePath(1);
      final thumb = controller.thumbPath(1);
      final sep = Platform.pathSeparator;

      expect(path.endsWith('${sep}Pokemon_X_slot1.state'), isTrue);
      expect(thumb.endsWith('${sep}Pokemon_X_slot1.png'), isTrue);

      // Verify no double separators anywhere after any leading UNC prefix.
      final body = path.length > 2 ? path.substring(2) : path;
      expect(body.contains('//'), isFalse);
      expect(body.contains(r'\\'), isFalse);

      if (!Platform.isWindows) {
        expect(path.contains(r'\'), isFalse);
        expect(thumb.contains(r'\'), isFalse);
      }
    });

    test('produces clean POSIX paths on Android without backslashes or double slashes', () {
      final androidController = PlayerSessionController(
        gameTitle: 'Mario Kart 7',
        system: '3ds',
        coreId: 'citra',
        savesDirOverride:
            '/data/user/0/io.github.wanderssonalves.universal_emu/files/UniversalEmu/saves/',
        pathSeparatorOverride: '/',
      );
      addTearDown(androidController.dispose);

      final state = androidController.statePath(1);
      final thumb = androidController.thumbPath(1);

      expect(
        state,
        '/data/user/0/io.github.wanderssonalves.universal_emu/files/UniversalEmu/saves/Mario_Kart_7_slot1.state',
      );
      expect(
        thumb,
        '/data/user/0/io.github.wanderssonalves.universal_emu/files/UniversalEmu/saves/Mario_Kart_7_slot1.png',
      );
      expect(state.contains(r'\'), isFalse);
      expect(state.contains('//'), isFalse);
    });
  });
}
