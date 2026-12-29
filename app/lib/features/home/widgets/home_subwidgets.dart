part of '../home_screen.dart';

class _SeeMoreCard extends StatefulWidget {
  final VoidCallback onTap;

  const _SeeMoreCard({required this.onTap});

  @override
  State<_SeeMoreCard> createState() => _SeeMoreCardState();
}

class _SeeMoreCardState extends State<_SeeMoreCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final active = _hovered || _focused;
    return FocusableActionDetector(
      onShowHoverHighlight: (v) => setState(() => _hovered = v),
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap();
            return null;
          },
        ),
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onTap,
          child: Align(
            alignment: Alignment.topCenter,
            child: AnimatedContainer(
              duration: Motion.fast,
              width: 196,
              height: 276,
              padding: const EdgeInsets.all(Spacing.md),
              decoration: BoxDecoration(
                color: active ? AppColors.surfaceAlt : AppColors.surface,
                borderRadius: Radii.smAll,
                border: Border.all(
                  strokeAlign: BorderSide.strokeAlignOutside,
                  color: active ? AppColors.accent : AppColors.borderSubtle,
                  width: active ? 2 : 1,
                ),
              ),
              child: Center(
                child: Text(
                  'Veja mais na sua biblioteca',
                  textAlign: TextAlign.center,
                  style: AppTypography.body.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: active ? AppColors.text : AppColors.textMuted,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SubTabPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SubTabPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: AnimatedContainer(
          duration: Motion.fast,
          curve: Motion.standard,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? AppColors.surfaceAlt : Colors.transparent,
            borderRadius: Radii.pillAll,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: AppTypography.mono.copyWith(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: selected ? AppColors.text : AppColors.textMuted,
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 6),
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.accent,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _WideHighlightCard extends StatefulWidget {
  final GameItem game;
  final String tag;
  final String subtitle;
  final VoidCallback onTap;

  const _WideHighlightCard({
    required this.game,
    required this.tag,
    required this.subtitle,
    required this.onTap,
  });

  @override
  State<_WideHighlightCard> createState() => _WideHighlightCardState();
}

class _WideHighlightCardState extends State<_WideHighlightCard>
    with _CoverSize<_WideHighlightCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final active = _hovered || _focused;
    final brand = ConsoleBranding.of(widget.game.coreId);
    final hasCover = !kIsWeb &&
        widget.game.coverPath != null &&
        File(widget.game.coverPath!).existsSync();

    return FocusableActionDetector(
      onShowHoverHighlight: (v) => setState(() => _hovered = v),
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap();
            return null;
          },
        ),
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onTap,
          child: SizedBox(
            width: hasCover ? coverWidth(widget.game.coverPath!, 158) : 158,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.tag.toUpperCase(),
                  style: AppTypography.caption.copyWith(
                    color: AppColors.textMuted,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 4),
                AnimatedContainer(
                  duration: Motion.fast,
                  height: 158,
                  width:
                      hasCover ? coverWidth(widget.game.coverPath!, 158) : 158,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceAlt,
                    borderRadius: Radii.smAll,
                    border: Border.all(
                      strokeAlign: BorderSide.strokeAlignOutside,
                      color: active ? AppColors.accent : AppColors.borderSubtle,
                      width: active ? 2 : 1,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: hasCover
                      ? Image.file(
                          File(widget.game.coverPath!),
                          fit: BoxFit.cover,
                          alignment: Alignment.topCenter,
                        )
                      : Center(
                          child: ConsoleLogo(brand: brand, size: 42),
                        ),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.game.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.body.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

mixin _CoverSize<T extends StatefulWidget> on State<T> {
  ImageStream? _stream;
  String? _path;
  double _ratio = 0.72;
  late final _listener = ImageStreamListener((image, synchronous) {
    final ratio = image.image.width / image.image.height;
    image.dispose();
    if (!mounted || ratio == _ratio) return;
    if (synchronous) {
      _ratio = ratio;
    } else {
      setState(() => _ratio = ratio);
    }
  }, onError: (Object error, StackTrace? stack) {});

  double coverWidth(String path, double height) {
    if (_path != path) {
      _stream?.removeListener(_listener);
      _path = path;
      _ratio = 0.72;
      _stream = FileImage(File(path)).resolve(ImageConfiguration.empty)
        ..addListener(_listener);
    }
    return height * _ratio;
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }
}
