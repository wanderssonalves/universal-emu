import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/theme/console_branding.dart';
import '../shader_pipeline.dart';

/// Supported Dual-Screen hardware profiles.
enum DualScreenSystemType {
  nds,
  n3ds,
}

/// Available layout modes for Dual-Screen consoles (Nintendo DS / 3DS).
enum DualScreenLayoutMode {
  hybridLandscape,
  topBottom,
  sideBySide,
  singleScreen,
  custom,
}

extension DualScreenLayoutModeCodec on DualScreenLayoutMode {
  String get wireName => switch (this) {
        DualScreenLayoutMode.hybridLandscape => 'hybridLandscape',
        DualScreenLayoutMode.topBottom => 'topBottom',
        DualScreenLayoutMode.sideBySide => 'sideBySide',
        DualScreenLayoutMode.singleScreen => 'singleScreen',
        DualScreenLayoutMode.custom => 'custom',
      };

  static DualScreenLayoutMode? fromWireName(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    for (final mode in DualScreenLayoutMode.values) {
      if (mode.wireName == raw) return mode;
    }
    return null;
  }

  /// Cycles through the 4 quick-toggle layouts (excluding custom).
  DualScreenLayoutMode get nextQuickMode => switch (this) {
        DualScreenLayoutMode.hybridLandscape => DualScreenLayoutMode.sideBySide,
        DualScreenLayoutMode.sideBySide => DualScreenLayoutMode.topBottom,
        DualScreenLayoutMode.topBottom => DualScreenLayoutMode.singleScreen,
        DualScreenLayoutMode.singleScreen =>
          DualScreenLayoutMode.hybridLandscape,
        DualScreenLayoutMode.custom => DualScreenLayoutMode.hybridLandscape,
      };
}

/// Normalized UV sub-rectangles and native aspect ratios for a Dual-Screen core's
/// vertically stacked framebuffer (`Top/Bottom`, 0px gap).
class DualScreenProfile {
  final DualScreenSystemType type;
  final Rect topUv;
  final Rect bottomUv;
  final double topAspect;
  final double bottomAspect;

  const DualScreenProfile({
    required this.type,
    required this.topUv,
    required this.bottomUv,
    required this.topAspect,
    required this.bottomAspect,
  });

  /// Nintendo DS (`melonds`, `256x384` native stacked): both screens 4:3.
  static const DualScreenProfile nds = DualScreenProfile(
    type: DualScreenSystemType.nds,
    topUv: Rect.fromLTWH(0.0, 0.0, 1.0, 0.5),
    bottomUv: Rect.fromLTWH(0.0, 0.5, 1.0, 0.5),
    topAspect: 4.0 / 3.0,
    bottomAspect: 4.0 / 3.0,
  );

  /// Nintendo 3DS (`citra`, `400x480` * scale): top 5:3, bottom 4:3 centered
  /// (cropping the 10% left/right black bars around the bottom screen).
  static const DualScreenProfile n3ds = DualScreenProfile(
    type: DualScreenSystemType.n3ds,
    topUv: Rect.fromLTWH(0.0, 0.0, 1.0, 0.5),
    bottomUv: Rect.fromLTWH(0.10, 0.5, 0.80, 0.5),
    topAspect: 5.0 / 3.0,
    bottomAspect: 4.0 / 3.0,
  );

  /// Returns the matching [DualScreenProfile] if [coreId] or [system] is Dual-Screen,
  /// or `null` for single-screen consoles.
  static DualScreenProfile? resolve({
    required String coreId,
    String system = '',
  }) {
    final c = coreId.trim().toLowerCase();
    final s = system.trim().toLowerCase();

    if (c.contains('citra') ||
        c.contains('azahar') ||
        s == '3ds' ||
        s == 'nintendo 3ds' ||
        s == 'n3ds') {
      return DualScreenProfile.n3ds;
    }
    if (c.contains('melonds') ||
        c.contains('desmume') ||
        s == 'nds' ||
        s == 'ds' ||
        s == 'nintendo ds') {
      return DualScreenProfile.nds;
    }
    return null;
  }
}

/// Returns `true` when [coreId]/[system] belongs to a Dual-Screen console (DS/3DS).
bool isDualScreenConsole({required String coreId, String system = ''}) =>
    DualScreenProfile.resolve(coreId: coreId, system: system) != null;

/// Computed on-screen rectangles for the Top Screen and Bottom (Touch) Screen.
///
/// Either rectangle may be `null` in [DualScreenLayoutMode.singleScreen].
class DualScreenGeometry {
  final Rect? topRect;
  final Rect? bottomRect;

  const DualScreenGeometry({
    required this.topRect,
    required this.bottomRect,
  });
}

/// Normalized (`0.0..1.0`) custom screen placement for [DualScreenLayoutMode.custom].
class DualScreenCustomRects {
  final Rect primaryNormalized;
  final Rect secondaryNormalized;

  const DualScreenCustomRects({
    this.primaryNormalized = const Rect.fromLTWH(0.02, 0.06, 0.64, 0.88),
    this.secondaryNormalized = const Rect.fromLTWH(0.68, 0.06, 0.30, 0.42),
  });

  DualScreenCustomRects copyWith({
    Rect? primaryNormalized,
    Rect? secondaryNormalized,
  }) {
    return DualScreenCustomRects(
      primaryNormalized: primaryNormalized ?? this.primaryNormalized,
      secondaryNormalized: secondaryNormalized ?? this.secondaryNormalized,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'p': <double>[
          primaryNormalized.left,
          primaryNormalized.top,
          primaryNormalized.width,
          primaryNormalized.height,
        ],
        's': <double>[
          secondaryNormalized.left,
          secondaryNormalized.top,
          secondaryNormalized.width,
          secondaryNormalized.height,
        ],
      };

  factory DualScreenCustomRects.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const DualScreenCustomRects();
    Rect parseRect(dynamic raw, Rect fallback) {
      if (raw is List && raw.length == 4) {
        final l = (raw[0] as num?)?.toDouble();
        final t = (raw[1] as num?)?.toDouble();
        final w = (raw[2] as num?)?.toDouble();
        final h = (raw[3] as num?)?.toDouble();
        if (l != null && t != null && w != null && h != null) {
          final cw = w.clamp(0.15, 1.0);
          final ch = h.clamp(0.15, 1.0);
          final cl = l.clamp(0.0, 1.0 - cw);
          final ct = t.clamp(0.0, 1.0 - ch);
          return Rect.fromLTWH(cl, ct, cw, ch);
        }
      }
      return fallback;
    }

    const defaults = DualScreenCustomRects();
    return DualScreenCustomRects(
      primaryNormalized: parseRect(json['p'], defaults.primaryNormalized),
      secondaryNormalized: parseRect(json['s'], defaults.secondaryNormalized),
    );
  }
}

/// Fits a box of [aspect] inside [bounds], aligned according to [alignment].
Rect _fitAspectInRect(
  Rect bounds,
  double aspect, {
  Alignment alignment = Alignment.center,
}) {
  if (bounds.width <= 0 || bounds.height <= 0 || aspect <= 0) {
    return Rect.fromLTWH(bounds.left, bounds.top, 0, 0);
  }
  double w = bounds.width;
  double h = w / aspect;
  if (h > bounds.height) {
    h = bounds.height;
    w = h * aspect;
  }
  final dx = bounds.left + (bounds.width - w) * ((alignment.x + 1.0) * 0.5);
  final dy = bounds.top + (bounds.height - h) * ((alignment.y + 1.0) * 0.5);
  return Rect.fromLTWH(dx, dy, w, h);
}

Rect _clampRectToSize(Rect rect, Size container) {
  final w = rect.width.clamp(0.0, container.width).toDouble();
  final h = rect.height.clamp(0.0, container.height).toDouble();
  final l = rect.left.clamp(0.0, math.max(0.0, container.width - w)).toDouble();
  final t = rect.top.clamp(0.0, math.max(0.0, container.height - h)).toDouble();
  return Rect.fromLTWH(l, t, w, h);
}

/// Computes exact, overflow-free rectangles for the Top and Bottom screens in all
/// 5 [DualScreenLayoutMode] modes, respecting [swapScreens], [primaryRatio], and
/// [primaryOnRight].
DualScreenGeometry computeDualScreenRects({
  required Size containerSize,
  required DualScreenProfile profile,
  required DualScreenLayoutMode mode,
  bool swapScreens = false,
  double primaryRatio = 0.68,
  bool primaryOnRight = false,
  DualScreenCustomRects customRects = const DualScreenCustomRects(),
  double gap = 4.0,
}) {
  final width = containerSize.width;
  final height = containerSize.height;
  if (width <= 0 || height <= 0) {
    return const DualScreenGeometry(topRect: null, bottomRect: null);
  }

  final clampedRatio = primaryRatio.clamp(0.55, 0.80);
  final primaryAspect = swapScreens ? profile.bottomAspect : profile.topAspect;
  final secondaryAspect =
      swapScreens ? profile.topAspect : profile.bottomAspect;

  Rect? primaryRect;
  Rect? secondaryRect;

  switch (mode) {
    case DualScreenLayoutMode.hybridLandscape:
      // Primary screen takes full height in its side slot; secondary sits in the
      // upper opposite corner so the lower opposite quadrant stays clean for ABXY.
      final usableW = math.max(0.0, width - gap);
      final primarySlotW = usableW * clampedRatio;
      final secondarySlotW = usableW - primarySlotW;
      if (!primaryOnRight) {
        final primaryBounds = Rect.fromLTWH(0, 0, primarySlotW, height);
        primaryRect = _fitAspectInRect(
          primaryBounds,
          primaryAspect,
          alignment: Alignment.centerRight,
        );
        final secondaryBounds = Rect.fromLTWH(
          primaryRect.right + gap,
          0,
          math.max(0.0, width - (primaryRect.right + gap)),
          height,
        );
        secondaryRect = _fitAspectInRect(
          secondaryBounds,
          secondaryAspect,
          alignment: Alignment.topLeft,
        );
      } else {
        final primaryBounds = Rect.fromLTWH(
          secondarySlotW + gap,
          0,
          primarySlotW,
          height,
        );
        primaryRect = _fitAspectInRect(
          primaryBounds,
          primaryAspect,
          alignment: Alignment.centerLeft,
        );
        final secondaryBounds = Rect.fromLTWH(
          0,
          0,
          math.max(0.0, primaryRect.left - gap),
          height,
        );
        secondaryRect = _fitAspectInRect(
          secondaryBounds,
          secondaryAspect,
          alignment: Alignment.topRight,
        );
      }

    case DualScreenLayoutMode.topBottom:
      // Stack both screens preserving native aspect ratios.
      // Combined normalized height at width W is W/primaryAspect + W/secondaryAspect.
      final availableH = math.max(0.0, height - gap);
      final maxWByHeight = availableH /
          ((1.0 / primaryAspect) + (1.0 / secondaryAspect));
      final stackW = math.min(width, maxWByHeight);
      final primaryH = stackW / primaryAspect;
      final secondaryH = stackW / secondaryAspect;
      final totalH = primaryH + gap + secondaryH;
      final isPortrait = height > width;
      // In portrait, align near top (leaving lower area for virtual controls);
      // in landscape, center vertically.
      final startY = isPortrait
          ? math.min(12.0, math.max(0.0, (height - totalH) * 0.12))
          : math.max(0.0, (height - totalH) * 0.5);
      final startX = (width - stackW) * 0.5;
      primaryRect = Rect.fromLTWH(startX, startY, stackW, primaryH);
      secondaryRect = Rect.fromLTWH(
        startX,
        startY + primaryH + gap,
        stackW,
        secondaryH,
      );

    case DualScreenLayoutMode.sideBySide:
      final halfW = math.max(0.0, (width - gap) * 0.5);
      final leftBounds = Rect.fromLTWH(0, 0, halfW, height);
      final rightBounds = Rect.fromLTWH(halfW + gap, 0, halfW, height);
      if (!primaryOnRight) {
        primaryRect = _fitAspectInRect(
          leftBounds,
          primaryAspect,
          alignment: Alignment.centerRight,
        );
        secondaryRect = _fitAspectInRect(
          rightBounds,
          secondaryAspect,
          alignment: Alignment.centerLeft,
        );
      } else {
        primaryRect = _fitAspectInRect(
          rightBounds,
          primaryAspect,
          alignment: Alignment.centerLeft,
        );
        secondaryRect = _fitAspectInRect(
          leftBounds,
          secondaryAspect,
          alignment: Alignment.centerRight,
        );
      }

    case DualScreenLayoutMode.singleScreen:
      primaryRect = _fitAspectInRect(
        Rect.fromLTWH(0, 0, width, height),
        primaryAspect,
        alignment: Alignment.center,
      );
      secondaryRect = null;

    case DualScreenLayoutMode.custom:
      final pNorm = customRects.primaryNormalized;
      final sNorm = customRects.secondaryNormalized;
      primaryRect = _fitAspectInRect(
        Rect.fromLTWH(
          pNorm.left * width,
          pNorm.top * height,
          pNorm.width * width,
          pNorm.height * height,
        ),
        primaryAspect,
        alignment: Alignment.center,
      );
      secondaryRect = _fitAspectInRect(
        Rect.fromLTWH(
          sNorm.left * width,
          sNorm.top * height,
          sNorm.width * width,
          sNorm.height * height,
        ),
        secondaryAspect,
        alignment: Alignment.center,
      );
  }

  final clampedPrimary = _clampRectToSize(primaryRect, containerSize);
  final clampedSecondary = secondaryRect != null
      ? _clampRectToSize(secondaryRect, containerSize)
      : null;

  if (!swapScreens) {
    return DualScreenGeometry(
      topRect: clampedPrimary,
      bottomRect: clampedSecondary,
    );
  } else {
    return DualScreenGeometry(
      topRect: clampedSecondary,
      bottomRect: clampedPrimary,
    );
  }
}

/// Converts a pointer position `(localPos)` inside the rendered **Bottom Screen**
/// rectangle of size [bottomScreenSize] into Libretro `RETRO_DEVICE_POINTER`
/// coordinates `(-32767..+32767)` mapped to the full stacked core framebuffer.
({int x, int y}) mapLocalToLibretroPointer({
  required Offset localPos,
  required Size bottomScreenSize,
  required DualScreenProfile profile,
}) {
  if (bottomScreenSize.width <= 0 || bottomScreenSize.height <= 0) {
    return (x: 0, y: 0);
  }
  final u = (localPos.dx / bottomScreenSize.width).clamp(0.0, 1.0);
  final v = (localPos.dy / bottomScreenSize.height).clamp(0.0, 1.0);
  final fbX = profile.bottomUv.left + u * profile.bottomUv.width;
  final fbY = profile.bottomUv.top + v * profile.bottomUv.height;
  final ptrX = ((fbX * 2.0 - 1.0) * 32767.0).round().clamp(-32767, 32767);
  final ptrY = ((fbY * 2.0 - 1.0) * 32767.0).round().clamp(-32767, 32767);
  return (x: ptrX, y: ptrY);
}

/// Interactive Dual-Screen viewport supporting zero-copy [Texture] UV slicing,
/// [ui.Image] / GLSL shader rendering, 5 layout modes, instant screen swapping,
/// custom screen drag/resize, and multi-touch Stylus pointer mapping on the
/// Bottom Screen.
class DualScreenViewport extends StatefulWidget {
  final DualScreenProfile profile;
  final DualScreenLayoutMode mode;
  final bool swapScreens;
  final double primaryRatio;
  final bool primaryOnRight;
  final DualScreenCustomRects customRects;
  final bool isEditingCustomLayout;
  final ValueChanged<DualScreenCustomRects>? onCustomRectsChanged;
  final ConsoleBrand brand;

  /// Video source: either zero-copy native [textureId] or decoded [image]/[frame].
  final int? textureId;
  final int frameWidth;
  final int frameHeight;
  final bool? useNativeTexture;
  final bool bottomLeftOrigin;
  final ui.Image? image;
  final ui.Image? frame;
  final VideoShaderPreset shaderPreset;
  final FilterQuality filterQuality;
  final double shaderTime;
  final Widget? placeholder;

  /// Stylus pointer callback (`pressed`, `x`, `y` in `-32767..+32767`).
  final void Function(bool pressed, int x, int y)? onPointerChanged;

  /// Optional tap callback on the non-touch Top Screen (e.g. toggle menu on desktop).
  final VoidCallback? onTopScreenTap;

  const DualScreenViewport({
    super.key,
    required this.profile,
    this.mode = DualScreenLayoutMode.hybridLandscape,
    this.swapScreens = false,
    this.primaryRatio = 0.68,
    this.primaryOnRight = false,
    this.customRects = const DualScreenCustomRects(),
    ConsoleBrand? brand,
    this.onPointerChanged,
    this.isEditingCustomLayout = false,
    this.onCustomRectsChanged,
    this.textureId,
    this.frameWidth = 0,
    this.frameHeight = 0,
    this.useNativeTexture,
    this.bottomLeftOrigin = false,
    this.image,
    this.frame,
    this.shaderPreset = VideoShaderPreset.none,
    this.filterQuality = FilterQuality.none,
    this.shaderTime = 0.0,
    this.placeholder,
    this.onTopScreenTap,
  }) : brand = brand ??
            const ConsoleBrand(
              coreId: 'citra',
              deviceCode: '3DS',
              deviceName: 'Nintendo 3DS',
              primary: Color(0xFFE60012),
              secondary: Color(0xFF1F232A),
              glyph: ConsoleGlyph.dualScreen,
            );

  @override
  State<DualScreenViewport> createState() => _DualScreenViewportState();
}

class _DualScreenViewportState extends State<DualScreenViewport> {
  int? _activePointerId;
  Offset? _stylusLocalPos;

  void _handleStylusEvent({
    required int pointerId,
    required Offset localPos,
    required Size bottomSize,
    required bool pressed,
  }) {
    if (pressed) {
      if (_activePointerId != null && _activePointerId != pointerId) return;
      _activePointerId = pointerId;
    } else {
      if (_activePointerId != null && _activePointerId != pointerId) return;
      _activePointerId = null;
    }

    final mapped = mapLocalToLibretroPointer(
      localPos: localPos,
      bottomScreenSize: bottomSize,
      profile: widget.profile,
    );
    widget.onPointerChanged?.call(pressed, mapped.x, mapped.y);

    if (mounted) {
      setState(() {
        _stylusLocalPos = pressed ? localPos : null;
      });
    }
  }

  ui.Image? get _resolvedImage => widget.image ?? widget.frame;

  Widget _buildCroppedTexture({
    required int textureId,
    required Rect uv,
    required Size targetSize,
  }) {
    if (uv.width <= 0 ||
        uv.height <= 0 ||
        targetSize.width <= 0 ||
        targetSize.height <= 0) {
      return const SizedBox.shrink();
    }
    final fullW = targetSize.width / uv.width;
    final fullH = targetSize.height / uv.height;
    final dx = -uv.left * fullW;
    final dy = -uv.top * fullH;

    Widget tex = Texture(
      textureId: textureId,
      filterQuality: widget.filterQuality,
    );
    if (widget.frameWidth > 0 && widget.frameHeight > 0) {
      tex = FittedBox(
        fit: BoxFit.fill,
        child: SizedBox(
          width: widget.frameWidth.toDouble(),
          height: widget.frameHeight.toDouble(),
          child: tex,
        ),
      );
    }
    if (widget.bottomLeftOrigin) {
      tex = Transform.scale(scaleY: -1.0, child: tex);
    }

    return ClipRect(
      child: SizedBox(
        width: targetSize.width,
        height: targetSize.height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: dx,
              top: dy,
              width: fullW,
              height: fullH,
              child: tex,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCroppedFrame({
    required Rect uv,
    required Size targetSize,
  }) {
    final allowNativeTexture =
        (widget.useNativeTexture ?? true) &&
        widget.textureId != null &&
        widget.shaderPreset == VideoShaderPreset.none;
    if (allowNativeTexture) {
      return _buildCroppedTexture(
        textureId: widget.textureId!,
        uv: uv,
        targetSize: targetSize,
      );
    }

    final img = _resolvedImage;
    if (img != null) {
      if (widget.shaderPreset == VideoShaderPreset.none) {
        return CustomPaint(
          size: targetSize,
          painter: _CroppedImagePainter(
            image: img,
            uv: uv,
            filterQuality: widget.filterQuality,
          ),
        );
      }
      final fullW = targetSize.width / uv.width;
      final fullH = targetSize.height / uv.height;
      final dx = -uv.left * fullW;
      final dy = -uv.top * fullH;
      return ClipRect(
        child: SizedBox(
          width: targetSize.width,
          height: targetSize.height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: dx,
                top: dy,
                width: fullW,
                height: fullH,
                child: VideoShaderView(
                  image: img,
                  preset: widget.shaderPreset,
                  fit: BoxFit.fill,
                  filterQuality: widget.filterQuality,
                  time: widget.shaderTime,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Keep displaying the live native Texture during transition to a custom
    // GLSL shader until the first decoded ui.Image frame arrives.
    if (widget.textureId != null) {
      return _buildCroppedTexture(
        textureId: widget.textureId!,
        uv: uv,
        targetSize: targetSize,
      );
    }

    return Container(
      color: Colors.black,
      alignment: Alignment.center,
      child: widget.placeholder,
    );
  }

  Widget _wrapCustomEditHandle({
    required Widget child,
    required bool isPrimary,
    required Size containerSize,
    required String label,
  }) {
    if (!widget.isEditingCustomLayout ||
        widget.mode != DualScreenLayoutMode.custom) {
      return child;
    }

    void updateRect(Offset delta, {bool resize = false}) {
      if (widget.onCustomRectsChanged == null ||
          containerSize.width <= 0 ||
          containerSize.height <= 0) {
        return;
      }
      final current = isPrimary
          ? widget.customRects.primaryNormalized
          : widget.customRects.secondaryNormalized;
      final dx = delta.dx / containerSize.width;
      final dy = delta.dy / containerSize.height;
      Rect next;
      if (resize) {
        final nw = (current.width + dx).clamp(0.18, 1.0 - current.left);
        final nh = (current.height + dy).clamp(0.18, 1.0 - current.top);
        next = Rect.fromLTWH(current.left, current.top, nw, nh);
      } else {
        final nl = (current.left + dx).clamp(0.0, 1.0 - current.width);
        final nt = (current.top + dy).clamp(0.0, 1.0 - current.height);
        next = Rect.fromLTWH(nl, nt, current.width, current.height);
      }
      widget.onCustomRectsChanged!(
        isPrimary
            ? widget.customRects.copyWith(primaryNormalized: next)
            : widget.customRects.copyWith(secondaryNormalized: next),
      );
    }

    return GestureDetector(
      onPanUpdate: (d) => updateRect(d.delta, resize: false),
      child: Stack(
        fit: StackFit.expand,
        children: [
          child,
          IgnorePointer(
            child: Container(
              decoration: BoxDecoration(
                border: Border.all(color: widget.brand.primary, width: 2),
                color: widget.brand.primary.withValues(alpha: 0.12),
              ),
              alignment: Alignment.topLeft,
              padding: const EdgeInsets.all(6),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: GestureDetector(
              onPanUpdate: (d) => updateRect(d.delta, resize: true),
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: widget.brand.primary,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(6),
                  ),
                ),
                child: const Icon(
                  Icons.open_in_full_rounded,
                  size: 16,
                  color: Colors.black,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(constraints.maxWidth, constraints.maxHeight);
          final geometry = computeDualScreenRects(
            containerSize: size,
            profile: widget.profile,
            mode: widget.mode,
            swapScreens: widget.swapScreens,
            primaryRatio: widget.primaryRatio,
            primaryOnRight: widget.primaryOnRight,
            customRects: widget.customRects,
          );

          final topRect = geometry.topRect;
          final bottomRect = geometry.bottomRect;

          return Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: Colors.black),
              if (topRect != null && topRect.width > 0 && topRect.height > 0)
                Positioned.fromRect(
                  key: const ValueKey('dual-screen-top'),
                  rect: topRect,
                  child: _wrapCustomEditHandle(
                    isPrimary: !widget.swapScreens,
                    containerSize: size,
                    label: 'Tela 1',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: widget.isEditingCustomLayout
                          ? null
                          : widget.onTopScreenTap,
                      child: _buildCroppedFrame(
                        uv: widget.profile.topUv,
                        targetSize: topRect.size,
                      ),
                    ),
                  ),
                ),
              if (bottomRect != null &&
                  bottomRect.width > 0 &&
                  bottomRect.height > 0)
                Positioned.fromRect(
                  key: const ValueKey('dual-screen-bottom'),
                  rect: bottomRect,
                  child: _wrapCustomEditHandle(
                    isPrimary: widget.swapScreens,
                    containerSize: size,
                    label: 'Tela 2 (Touch)',
                    child: Listener(
                      key: const ValueKey('dual-screen-stylus-listener'),
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: widget.isEditingCustomLayout
                          ? null
                          : (e) => _handleStylusEvent(
                                pointerId: e.pointer,
                                localPos: e.localPosition,
                                bottomSize: bottomRect.size,
                                pressed: true,
                              ),
                      onPointerMove: widget.isEditingCustomLayout
                          ? null
                          : (e) => _handleStylusEvent(
                                pointerId: e.pointer,
                                localPos: e.localPosition,
                                bottomSize: bottomRect.size,
                                pressed: true,
                              ),
                      onPointerUp: widget.isEditingCustomLayout
                          ? null
                          : (e) => _handleStylusEvent(
                                pointerId: e.pointer,
                                localPos: e.localPosition,
                                bottomSize: bottomRect.size,
                                pressed: false,
                              ),
                      onPointerCancel: widget.isEditingCustomLayout
                          ? null
                          : (e) => _handleStylusEvent(
                                pointerId: e.pointer,
                                localPos: e.localPosition,
                                bottomSize: bottomRect.size,
                                pressed: false,
                              ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _buildCroppedFrame(
                            uv: widget.profile.bottomUv,
                            targetSize: bottomRect.size,
                          ),
                          if (_stylusLocalPos != null)
                            Positioned(
                              left: _stylusLocalPos!.dx - 12,
                              top: _stylusLocalPos!.dy - 12,
                              child: IgnorePointer(
                                child: Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: widget.brand.primary
                                          .withValues(alpha: 0.9),
                                      width: 2,
                                    ),
                                    color: widget.brand.primary
                                        .withValues(alpha: 0.25),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _CroppedImagePainter extends CustomPainter {
  final ui.Image image;
  final Rect uv;
  final FilterQuality filterQuality;

  const _CroppedImagePainter({
    required this.image,
    required this.uv,
    required this.filterQuality,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final src = Rect.fromLTWH(
      uv.left * image.width,
      uv.top * image.height,
      uv.width * image.width,
      uv.height * image.height,
    );
    final dst = Offset.zero & size;
    final paint = Paint()..filterQuality = filterQuality;
    canvas.drawImageRect(image, src, dst, paint);
  }

  @override
  bool shouldRepaint(covariant _CroppedImagePainter oldDelegate) =>
      oldDelegate.image != image ||
      oldDelegate.uv != uv ||
      oldDelegate.filterQuality != filterQuality;
}
