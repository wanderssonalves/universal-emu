import 'dart:async';

import 'package:flutter/services.dart';

/// Metadata returned when the native texture plugin pulls a new frame directly
/// from `bridge.dll` without copying pixel bytes across Dart.
class PulledFrameMeta {
  final int frameId;
  final int width;
  final int height;
  final bool bottomLeft;

  const PulledFrameMeta({
    required this.frameId,
    required this.width,
    required this.height,
    this.bottomLeft = false,
  });
}

/// Manages a native external video texture via `MethodChannel('universal_emu/video_texture')`.
///
/// Falls back gracefully (`textureId == null`, returning `false` from [pushFrame]
/// and `null` from [pullFromBridge]) when the native plugin is unavailable
/// (for example in widget tests or headless platforms).
class VideoTextureController {
  static const String channelName = 'universal_emu/video_texture';

  final MethodChannel _channel;
  int? _textureId;
  bool _disposed = false;
  bool _pullFromBridgeAvailable = true;

  VideoTextureController({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  /// The native Flutter external texture ID, or `null` if unavailable/disposed.
  int? get textureId => _textureId;

  /// Whether a native external texture is currently registered and active.
  bool get isAvailable => !_disposed && _textureId != null;

  /// Whether the zero-copy `pullFromBridge` path is available on this platform.
  bool get isPullFromBridgeAvailable => isAvailable && _pullFromBridgeAvailable;

  /// Whether [dispose] has been called.
  bool get isDisposed => _disposed;

  /// Registers a new native external texture and returns its ID, or `null` if
  /// the platform channel is not implemented or fails.
  Future<int?> createTexture() async {
    if (_disposed) {
      return null;
    }
    if (_textureId != null) {
      return _textureId;
    }
    try {
      final int? id = await _channel.invokeMethod<int>('createTexture');
      if (_disposed) {
        if (id != null) {
          unawaited(_disposeNativeTexture(id));
        }
        return null;
      }
      _textureId = id;
      return _textureId;
    } on MissingPluginException {
      _textureId = null;
      return null;
    } on PlatformException {
      _textureId = null;
      return null;
    }
  }

  /// Pulls the latest RGBA8888 frame directly from `bridge.dll` into the native
  /// external texture without transferring pixel bytes through Dart.
  ///
  /// Returns [PulledFrameMeta] if a newer frame was copied and marked available,
  /// or `null` if the texture/plugin is unavailable, the frame is unchanged, or
  /// the channel fails.
  Future<PulledFrameMeta?> pullFromBridge(int lastFrameId) async {
    final int? id = _textureId;
    if (_disposed || id == null || !_pullFromBridgeAvailable) {
      return null;
    }
    try {
      final Map<Object?, Object?>? result =
          await _channel.invokeMapMethod<Object?, Object?>(
        'pullFromBridge',
        <String, Object>{
          'textureId': id,
          'lastFrameId': lastFrameId,
        },
      );
      if (result == null || result['updated'] != true) {
        return null;
      }
      final int? frameId = (result['frameId'] as num?)?.toInt();
      final int? width = (result['width'] as num?)?.toInt();
      final int? height = (result['height'] as num?)?.toInt();
      if (frameId == null ||
          width == null ||
          height == null ||
          width <= 0 ||
          height <= 0) {
        return null;
      }
      final bool bottomLeft = (result['bottomLeft'] as bool?) ?? false;
      return PulledFrameMeta(
        frameId: frameId,
        width: width,
        height: height,
        bottomLeft: bottomLeft,
      );
    } on MissingPluginException {
      _pullFromBridgeAvailable = false;
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// Uploads an RGBA8888 frame buffer to the native external texture.
  ///
  /// Returns `true` if the frame was accepted and marked available, or `false`
  /// if no texture is registered, inputs are invalid, or the channel fails.
  Future<bool> pushFrame(Uint8List rgba, int width, int height) async {
    final int? id = _textureId;
    if (_disposed || id == null || width <= 0 || height <= 0) {
      return false;
    }
    if (rgba.lengthInBytes < width * height * 4) {
      return false;
    }
    try {
      final bool? ok = await _channel.invokeMethod<bool>(
        'pushFrame',
        <String, Object>{
          'textureId': id,
          'width': width,
          'height': height,
          'rgba': rgba,
        },
      );
      return ok ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Unregisters the native texture (if any) and marks this controller disposed.
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    final int? id = _textureId;
    _textureId = null;
    if (id != null) {
      await _disposeNativeTexture(id);
    }
  }

  Future<void> _disposeNativeTexture(int id) async {
    try {
      await _channel.invokeMethod<void>(
        'disposeTexture',
        <String, Object>{'textureId': id},
      );
    } on MissingPluginException {
      // Ignore in headless/test environments without native plugin.
    } on PlatformException {
      // Ignore cleanup errors during teardown.
    }
  }
}
