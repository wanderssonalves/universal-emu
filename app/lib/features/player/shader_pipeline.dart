import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Available GLSL fragment shader presets bundled with the app.
enum VideoShaderPreset {
  none,
  crt,
  lcdGrid,
  sharpBilinear,
}

extension VideoShaderPresetAsset on VideoShaderPreset {
  /// Returns the Flutter asset path for this shader preset, or `null` for [VideoShaderPreset.none].
  String? get assetPath {
    switch (this) {
      case VideoShaderPreset.none:
        return null;
      case VideoShaderPreset.crt:
        return 'assets/shaders/crt.frag';
      case VideoShaderPreset.lcdGrid:
        return 'assets/shaders/lcd_grid.frag';
      case VideoShaderPreset.sharpBilinear:
        return 'assets/shaders/sharp_bilinear.frag';
    }
  }
}

/// Cached loader for Impeller/Skia `ui.FragmentProgram` assets.
///
/// Failures (e.g. headless test environments where shader assets cannot load)
/// are caught and cached as `null` so rendering falls back cleanly.
class ShaderPipeline {
  ShaderPipeline._();

  static final Map<VideoShaderPreset, Future<ui.FragmentProgram?>> _inFlight =
      <VideoShaderPreset, Future<ui.FragmentProgram?>>{};
  static final Map<VideoShaderPreset, ui.FragmentProgram?> _loaded =
      <VideoShaderPreset, ui.FragmentProgram?>{};

  /// Synchronously returns a previously loaded program if available.
  static ui.FragmentProgram? getCached(VideoShaderPreset preset) {
    return _loaded[preset];
  }

  /// Loads and caches the [ui.FragmentProgram] for [preset].
  /// Returns `null` for [VideoShaderPreset.none] or if loading fails.
  static Future<ui.FragmentProgram?> load(VideoShaderPreset preset) {
    final String? path = preset.assetPath;
    if (path == null) {
      return Future<ui.FragmentProgram?>.value(null);
    }
    if (_loaded.containsKey(preset)) {
      return Future<ui.FragmentProgram?>.value(_loaded[preset]);
    }
    return _inFlight.putIfAbsent(preset, () async {
      try {
        final ui.FragmentProgram program =
            await ui.FragmentProgram.fromAsset(path);
        _loaded[preset] = program;
        return program;
      } catch (_) {
        _loaded[preset] = null;
        return null;
      } finally {
        _inFlight.remove(preset);
      }
    });
  }

  /// Preloads all bundled shader presets concurrently.
  static Future<void> warmUpAll() async {
    await Future.wait(<Future<ui.FragmentProgram?>>[
      load(VideoShaderPreset.crt),
      load(VideoShaderPreset.lcdGrid),
      load(VideoShaderPreset.sharpBilinear),
    ]);
  }

  /// Clears cached shader programs (useful in tests).
  @visibleForTesting
  static void clearCache() {
    _inFlight.clear();
    _loaded.clear();
  }
}

/// Renders a [ui.Image] frame through the selected GLSL [VideoShaderPreset],
/// falling back cleanly to [RawImage] if the shader is [VideoShaderPreset.none]
/// or cannot be loaded (such as in headless widget tests).
class VideoShaderView extends StatefulWidget {
  final ui.Image? image;
  final VideoShaderPreset preset;
  final BoxFit fit;
  final FilterQuality filterQuality;
  final double time;
  final Widget? fallback;

  const VideoShaderView({
    super.key,
    required this.image,
    this.preset = VideoShaderPreset.none,
    this.fit = BoxFit.contain,
    this.filterQuality = FilterQuality.none,
    this.time = 0.0,
    this.fallback,
  });

  @override
  State<VideoShaderView> createState() => _VideoShaderViewState();
}

class _VideoShaderViewState extends State<VideoShaderView> {
  ui.FragmentProgram? _program;
  VideoShaderPreset _loadedPreset = VideoShaderPreset.none;

  @override
  void initState() {
    super.initState();
    _syncProgram();
  }

  @override
  void didUpdateWidget(covariant VideoShaderView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.preset != widget.preset) {
      _syncProgram();
    }
  }

  void _syncProgram() {
    final VideoShaderPreset target = widget.preset;
    if (target == VideoShaderPreset.none) {
      _program = null;
      _loadedPreset = VideoShaderPreset.none;
      return;
    }

    final ui.FragmentProgram? cached = ShaderPipeline.getCached(target);
    if (cached != null) {
      _program = cached;
      _loadedPreset = target;
      return;
    }

    _program = null;
    _loadedPreset = VideoShaderPreset.none;
    ShaderPipeline.load(target).then((ui.FragmentProgram? program) {
      if (!mounted || widget.preset != target) {
        return;
      }
      if (program != null) {
        setState(() {
          _program = program;
          _loadedPreset = target;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ui.Image? img = widget.image;
    if (img == null) {
      return widget.fallback ?? const SizedBox.shrink();
    }

    final ui.FragmentProgram? program =
        _loadedPreset == widget.preset ? _program : null;
    if (widget.preset == VideoShaderPreset.none || program == null) {
      return RawImage(
        image: img,
        fit: widget.fit,
        filterQuality: widget.filterQuality,
      );
    }

    return CustomPaint(
      painter: _ShaderVideoPainter(
        image: img,
        program: program,
        preset: widget.preset,
        fit: widget.fit,
        filterQuality: widget.filterQuality,
        time: widget.time,
      ),
      size: Size.infinite,
    );
  }
}

class _ShaderVideoPainter extends CustomPainter {
  final ui.Image image;
  final ui.FragmentProgram program;
  final VideoShaderPreset preset;
  final BoxFit fit;
  final FilterQuality filterQuality;
  final double time;

  const _ShaderVideoPainter({
    required this.image,
    required this.program,
    required this.preset,
    required this.fit,
    required this.filterQuality,
    required this.time,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || image.width <= 0 || image.height <= 0) {
      return;
    }

    final Size sourceSize =
        Size(image.width.toDouble(), image.height.toDouble());
    final FittedSizes fitted = applyBoxFit(fit, sourceSize, size);
    final Rect srcRect = Alignment.center.inscribe(
      fitted.source,
      Offset.zero & sourceSize,
    );
    final Rect dstRect = Alignment.center.inscribe(
      fitted.destination,
      Offset.zero & size,
    );

    try {
      final ui.FragmentShader shader = program.fragmentShader();
      shader.setFloat(0, dstRect.width);
      shader.setFloat(1, dstRect.height);

      switch (preset) {
        case VideoShaderPreset.crt:
          shader.setFloat(2, time);
        case VideoShaderPreset.lcdGrid:
        case VideoShaderPreset.sharpBilinear:
          shader.setFloat(2, sourceSize.width);
          shader.setFloat(3, sourceSize.height);
        case VideoShaderPreset.none:
          break;
      }

      shader.setImageSampler(0, image);

      canvas.save();
      canvas.translate(dstRect.left, dstRect.top);
      canvas.drawRect(
        Rect.fromLTWH(0, 0, dstRect.width, dstRect.height),
        Paint()..shader = shader,
      );
      canvas.restore();
    } catch (_) {
      canvas.drawImageRect(
        image,
        srcRect,
        dstRect,
        Paint()..filterQuality = filterQuality,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ShaderVideoPainter oldDelegate) {
    return oldDelegate.image != image ||
        oldDelegate.program != program ||
        oldDelegate.preset != preset ||
        oldDelegate.fit != fit ||
        oldDelegate.filterQuality != filterQuality ||
        (preset == VideoShaderPreset.crt && oldDelegate.time != time);
  }
}
