import 'dart:async';

import 'package:flutter/services.dart';

/// Manages a native external video texture via `MethodChannel('universal_emu/video_texture')`.
///
/// Falls back gracefully (`textureId == null`, returning `false` from [pushFrame])
/// when the native plugin is unavailable (for example in widget tests or headless
/// platforms).
class VideoTextureController {
  static const String channelName = 'universal_emu/video_texture';

  final MethodChannel _channel;
  int? _textureId;
  bool _disposed = false;

  VideoTextureController({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  /// The native Flutter external texture ID, or `null` if unavailable/disposed.
  int? get textureId => _textureId;

  /// Whether a native external texture is currently registered and active.
  bool get isAvailable => !_disposed && _textureId != null;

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
