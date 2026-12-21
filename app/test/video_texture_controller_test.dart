import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:universal_emu/features/player/video_texture_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel channel =
      MethodChannel(VideoTextureController.channelName);

  late List<MethodCall> calls;

  setUp(() {
    calls = <MethodCall>[];
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  void setMockHandler(Future<Object?>? Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
      calls.add(call);
      return handler(call);
    });
  }

  group('VideoTextureController.createTexture', () {
    test('registers texture and caches textureId', () async {
      setMockHandler((MethodCall call) async {
        if (call.method == 'createTexture') {
          return 42;
        }
        return null;
      });

      final controller = VideoTextureController();
      expect(controller.isAvailable, isFalse);
      expect(controller.textureId, isNull);

      final firstId = await controller.createTexture();
      final secondId = await controller.createTexture();

      expect(firstId, 42);
      expect(secondId, 42);
      expect(controller.textureId, 42);
      expect(controller.isAvailable, isTrue);
      expect(controller.isPullFromBridgeAvailable, isTrue);
      expect(calls.where((c) => c.method == 'createTexture').length, 1);
    });

    test('returns null gracefully on MissingPluginException', () async {
      // No mock handler registered -> MissingPluginException.
      final controller = VideoTextureController();
      final id = await controller.createTexture();

      expect(id, isNull);
      expect(controller.isAvailable, isFalse);
      expect(controller.textureId, isNull);
    });

    test('returns null gracefully on PlatformException', () async {
      setMockHandler((MethodCall call) async {
        throw PlatformException(code: 'UNAVAILABLE', message: 'No registrar');
      });

      final controller = VideoTextureController();
      final id = await controller.createTexture();

      expect(id, isNull);
      expect(controller.isAvailable, isFalse);
    });
  });

  group('VideoTextureController.pullFromBridge', () {
    test('returns PulledFrameMeta when bridge reports an updated frame',
        () async {
      setMockHandler((MethodCall call) async {
        if (call.method == 'createTexture') {
          return 7;
        }
        if (call.method == 'pullFromBridge') {
          final args = call.arguments as Map<Object?, Object?>;
          expect(args['textureId'], 7);
          expect(args['lastFrameId'], 10);
          expect(args.containsKey('rgba'), isFalse);
          return <String, Object>{
            'updated': true,
            'frameId': 11,
            'width': 320,
            'height': 240,
            'bottomLeft': true,
          };
        }
        return null;
      });

      final controller = VideoTextureController();
      await controller.createTexture();

      final meta = await controller.pullFromBridge(10);
      expect(meta, isNotNull);
      expect(meta!.frameId, 11);
      expect(meta.width, 320);
      expect(meta.height, 240);
      expect(meta.bottomLeft, isTrue);
    });

    test('returns null when frame is unchanged', () async {
      setMockHandler((MethodCall call) async {
        if (call.method == 'createTexture') {
          return 9;
        }
        if (call.method == 'pullFromBridge') {
          return <String, Object>{'updated': false};
        }
        return null;
      });

      final controller = VideoTextureController();
      await controller.createTexture();

      final meta = await controller.pullFromBridge(11);
      expect(meta, isNull);
      expect(controller.isPullFromBridgeAvailable, isTrue);
    });

    test('falls back cleanly on MissingPluginException and disables retries',
        () async {
      setMockHandler((MethodCall call) async {
        if (call.method == 'createTexture') {
          return 12;
        }
        if (call.method == 'pullFromBridge') {
          throw MissingPluginException('pullFromBridge not implemented');
        }
        return null;
      });

      final controller = VideoTextureController();
      await controller.createTexture();
      expect(controller.isPullFromBridgeAvailable, isTrue);

      final first = await controller.pullFromBridge(0);
      expect(first, isNull);
      expect(controller.isPullFromBridgeAvailable, isFalse);

      // Subsequent call short-circuits without invoking the channel again.
      final second = await controller.pullFromBridge(0);
      expect(second, isNull);
      expect(calls.where((c) => c.method == 'pullFromBridge').length, 1);
    });

    test('returns null on PlatformException without throwing', () async {
      setMockHandler((MethodCall call) async {
        if (call.method == 'createTexture') {
          return 15;
        }
        if (call.method == 'pullFromBridge') {
          throw PlatformException(
            code: 'BRIDGE_UNAVAILABLE',
            message: 'bridge.dll not loaded',
          );
        }
        return null;
      });

      final controller = VideoTextureController();
      await controller.createTexture();

      final meta = await controller.pullFromBridge(0);
      expect(meta, isNull);
    });

    test('returns null when texture has not been created', () async {
      setMockHandler((MethodCall call) async => <String, Object>{
            'updated': true,
            'frameId': 1,
            'width': 16,
            'height': 16,
            'bottomLeft': false,
          });

      final controller = VideoTextureController();
      final meta = await controller.pullFromBridge(0);

      expect(meta, isNull);
      expect(calls, isEmpty);
    });
  });

  group('VideoTextureController.pushFrame', () {
    test('uploads RGBA frame and returns true when accepted', () async {
      setMockHandler((MethodCall call) async {
        if (call.method == 'createTexture') {
          return 5;
        }
        if (call.method == 'pushFrame') {
          final args = call.arguments as Map<Object?, Object?>;
          expect(args['textureId'], 5);
          expect(args['width'], 2);
          expect(args['height'], 2);
          expect((args['rgba'] as Uint8List).length, 16);
          return true;
        }
        return null;
      });

      final controller = VideoTextureController();
      await controller.createTexture();

      final rgba = Uint8List(2 * 2 * 4);
      final accepted = await controller.pushFrame(rgba, 2, 2);
      expect(accepted, isTrue);
    });

    test('rejects invalid dimensions or undersized buffer without channel call',
        () async {
      setMockHandler((MethodCall call) async {
        if (call.method == 'createTexture') {
          return 5;
        }
        return true;
      });

      final controller = VideoTextureController();
      await controller.createTexture();
      calls.clear();

      expect(await controller.pushFrame(Uint8List(16), 0, 2), isFalse);
      expect(await controller.pushFrame(Uint8List(16), 2, -1), isFalse);
      expect(await controller.pushFrame(Uint8List(8), 2, 2), isFalse);
      expect(calls, isEmpty);
    });

    test('returns false on MissingPluginException', () async {
      setMockHandler((MethodCall call) async {
        if (call.method == 'createTexture') {
          return 5;
        }
        if (call.method == 'pushFrame') {
          throw MissingPluginException('pushFrame unavailable');
        }
        return null;
      });

      final controller = VideoTextureController();
      await controller.createTexture();

      final ok = await controller.pushFrame(Uint8List(4), 1, 1);
      expect(ok, isFalse);
    });
  });

  group('VideoTextureController.dispose', () {
    test('disposes native texture once and prevents further operations',
        () async {
      setMockHandler((MethodCall call) async {
        if (call.method == 'createTexture') {
          return 99;
        }
        if (call.method == 'disposeTexture') {
          final args = call.arguments as Map<Object?, Object?>;
          expect(args['textureId'], 99);
          return true;
        }
        return null;
      });

      final controller = VideoTextureController();
      await controller.createTexture();
      expect(controller.isAvailable, isTrue);

      await controller.dispose();
      await controller.dispose();

      expect(controller.isDisposed, isTrue);
      expect(controller.isAvailable, isFalse);
      expect(controller.textureId, isNull);
      expect(calls.where((c) => c.method == 'disposeTexture').length, 1);

      calls.clear();
      expect(await controller.createTexture(), isNull);
      expect(await controller.pullFromBridge(0), isNull);
      expect(await controller.pushFrame(Uint8List(4), 1, 1), isFalse);
      expect(calls, isEmpty);
    });
  });
}
