import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/performance/memory_thermal_managers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/console_branding.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/status_badge.dart';
import '../library_screen.dart';

class HeroBanner extends StatelessWidget {
  final GameItem game;
  final VoidCallback onPlay;
  final VoidCallback onDetails;
  final VoidCallback? onToggleFavorite;
  final bool showControllerHints;

  const HeroBanner({
    super.key,
    required this.game,
    required this.onPlay,
    required this.onDetails,
    this.onToggleFavorite,
    this.showControllerHints = false,
  });

  @override
  Widget build(BuildContext context) {
    final brand = ConsoleBranding.of(game.coreId);
    final hasCover = !kIsWeb &&
        game.coverPath != null &&
        File(game.coverPath!).existsSync();

    return Container(
      height: 272,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: Radii.lgAll,
        border: Border.all(color: AppColors.border, width: 1),
        boxShadow: Elevation.level2,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Background art or disciplined charcoal archive surface
          if (hasCover)
            Image.file(
              File(game.coverPath!),
              fit: BoxFit.cover,
              cacheWidth: (MemoryPressureManager.instance.coverDecodeWidth * 2)
                  .clamp(240, 720),
              filterQuality: LowResourceUiMode.enabled.value
                  ? FilterQuality.low
                  : FilterQuality.medium,
              alignment: Alignment.centerRight,
            )
          else
            Container(
              color: AppColors.surfaceAlt,
            ),

          // Left-to-right charcoal scrim for editorial legibility
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                stops: const [0.0, 0.56, 1.0],
                colors: [
                  AppColors.bg.withValues(alpha: 0.96),
                  AppColors.surface.withValues(alpha: hasCover ? 0.84 : 0.92),
                  hasCover
                      ? AppColors.bg.withValues(alpha: 0.25)
                      : AppColors.surfaceAlt.withValues(alpha: 0.65),
                ],
              ),
            ),
          ),

          // Subtle top console signal line (2px)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 2,
            child: ColoredBox(color: brand.primary.withValues(alpha: 0.75)),
          ),

          // Console emblem on right when no custom cover
          if (!hasCover)
            Positioned(
              right: Spacing.xxl,
              top: 0,
              bottom: 0,
              child: Center(
                child: ConsoleLogo(brand: brand, size: 104, showCode: true),
              ),
            ),

          // Foreground content
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.xl,
              Spacing.lg,
              Spacing.xl,
              Spacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Console badge + playtime
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Spacing.md,
                        vertical: Spacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceAlt,
                        borderRadius: Radii.xsAll,
                        border: Border.all(
                          color: brand.primary.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: brand.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: Spacing.sm),
                          Text(
                            brand.deviceName.toUpperCase(),
                            style: AppTypography.label.copyWith(
                              color: AppColors.text,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: Spacing.sm),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Spacing.md,
                        vertical: Spacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surface.withValues(alpha: 0.85),
                        borderRadius: Radii.xsAll,
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            size: 13,
                            color: AppColors.textMuted,
                          ),
                          const SizedBox(width: Spacing.xs),
                          Text(
                            game.playTime,
                            style: AppTypography.mono.copyWith(
                              fontSize: 11,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                // Title & availability
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: Text(
                        game.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.h2.copyWith(
                          fontSize: 30,
                          height: 1.12,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: Spacing.sm),
                    Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: AppColors.success,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: Spacing.sm),
                        Text(
                          game.romPath != null
                              ? 'ROM Local • Pronto para iniciar'
                              : 'Pronto para iniciar • ${brand.deviceCode}',
                          style: AppTypography.caption.copyWith(
                            fontSize: 12.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                // Action buttons
                Row(
                  children: [
                    FocusableButton(
                      onPressed: onPlay,
                      backgroundColor: AppColors.accent,
                      foregroundColor: AppColors.onAccent,
                      borderColor: AppColors.accentBright,
                      borderRadius: Radii.sm,
                      padding: const EdgeInsets.symmetric(
                        horizontal: Spacing.xl,
                        vertical: Spacing.md,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.play_arrow_rounded,
                            size: 20,
                            color: AppColors.onAccent,
                          ),
                          const SizedBox(width: Spacing.xs),
                          Text(
                            'JOGAR',
                            style: AppTypography.title.copyWith(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                              color: AppColors.onAccent,
                            ),
                          ),
                          if (showControllerHints) ...[
                            const SizedBox(width: Spacing.sm),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.onAccent.withValues(alpha: 0.16),
                                borderRadius: Radii.xsAll,
                              ),
                              child: Text(
                                'A',
                                style: AppTypography.mono.copyWith(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.onAccent,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: Spacing.md),
                    FocusableButton(
                      onPressed: onDetails,
                      backgroundColor: AppColors.surfaceAlt,
                      foregroundColor: AppColors.text,
                      borderColor: AppColors.border,
                      borderRadius: Radii.sm,
                      padding: const EdgeInsets.symmetric(
                        horizontal: Spacing.lg,
                        vertical: Spacing.md,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.emoji_events_outlined,
                            size: 18,
                            color: AppColors.accent,
                          ),
                          const SizedBox(width: Spacing.sm),
                          Text(
                            'Detalhes & Conquistas',
                            style: AppTypography.body.copyWith(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.text,
                            ),
                          ),
                          if (showControllerHints) ...[
                            const SizedBox(width: Spacing.sm),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: Radii.xsAll,
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Text(
                                'Y',
                                style: AppTypography.mono.copyWith(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.accent,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (onToggleFavorite != null) ...[
                      const SizedBox(width: Spacing.sm),
                      _FavoriteButton(
                        favorite: game.favorite,
                        onPressed: onToggleFavorite!,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FavoriteButton extends StatefulWidget {
  final bool favorite;
  final VoidCallback onPressed;

  const _FavoriteButton({
    required this.favorite,
    required this.onPressed,
  });

  @override
  State<_FavoriteButton> createState() => _FavoriteButtonState();
}

class _FavoriteButtonState extends State<_FavoriteButton> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.favorite ? 'Remover dos favoritos' : 'Favoritar',
      child: FocusableActionDetector(
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed();
              return null;
            },
          ),
        },
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: widget.onPressed,
            child: AnimatedContainer(
              duration: Motion.medium,
              curve: Motion.standard,
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: _hovered || _focused
                    ? AppColors.surfaceAlt
                    : AppColors.surface,
                borderRadius: Radii.smAll,
                border: Border.all(
                  color: _focused ? AppColors.accent : AppColors.border,
                  width: _focused ? 2 : 1,
                ),
                boxShadow: _focused ? AppTheme.focusRing() : null,
              ),
              child: Icon(
                widget.favorite ? Icons.star_rounded : Icons.star_outline_rounded,
                size: 20,
                color: widget.favorite ? AppColors.warning : AppColors.textMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ContinuePlaying extends StatelessWidget {
  final List<GameItem> games;
  final ValueChanged<GameItem> onPlay;
  final ValueChanged<GameItem> onSelect;

  const ContinuePlaying({
    super.key,
    required this.games,
    required this.onPlay,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final recent = games.take(2).toList();

    return SizedBox(
      height: 226,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.history_rounded,
                size: 18,
                color: AppColors.accent,
              ),
              const SizedBox(width: Spacing.sm),
              Text(
                'Continuar Jogando',
                style: AppTypography.title.copyWith(fontSize: 15),
              ),
            ],
          ),
          const SizedBox(height: Spacing.md),
          Expanded(
            child: recent.isEmpty
                ? Container(
                    decoration: AppTheme.cardDecoration(),
                    alignment: Alignment.center,
                    child: const Text(
                      'Nenhum jogo recente',
                      style: AppTypography.caption,
                    ),
                  )
                : Column(
                    children: [
                      for (int i = 0; i < recent.length; i++) ...[
                        Expanded(
                          child: _ContinueRowCard(
                            game: recent[i],
                            onPlay: () => onPlay(recent[i]),
                            onTap: () => onSelect(recent[i]),
                          ),
                        ),
                        if (i == 0 && recent.length > 1)
                          const SizedBox(height: Spacing.sm),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _ContinueRowCard extends StatefulWidget {
  final GameItem game;
  final VoidCallback onPlay;
  final VoidCallback onTap;

  const _ContinueRowCard({
    required this.game,
    required this.onPlay,
    required this.onTap,
  });

  @override
  State<_ContinueRowCard> createState() => _ContinueRowCardState();
}

class _ContinueRowCardState extends State<_ContinueRowCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final brand = ConsoleBranding.of(widget.game.coreId);
    final hasCover = !kIsWeb &&
        widget.game.coverPath != null &&
        File(widget.game.coverPath!).existsSync();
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
          child: AnimatedContainer(
            duration: Motion.medium,
            curve: Motion.standard,
            padding: const EdgeInsets.all(Spacing.sm),
            decoration: AppTheme.cardDecoration(
              focused: _focused,
              radius: Radii.md,
              backgroundColor:
                  active ? AppColors.surfaceAlt : AppColors.surface,
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: Radii.smAll,
                  child: SizedBox(
                    width: 56,
                    height: double.infinity,
                    child: hasCover
                        ? Image.file(
                            File(widget.game.coverPath!),
                            fit: BoxFit.cover,
                            cacheWidth:
                                MemoryPressureManager.instance.coverDecodeWidth,
                            filterQuality: LowResourceUiMode.enabled.value
                                ? FilterQuality.low
                                : FilterQuality.medium,
                          )
                        : Container(
                            decoration: BoxDecoration(
                              color: AppColors.surfaceAlt,
                              borderRadius: Radii.smAll,
                              border: Border.all(
                                color: brand.primary.withValues(alpha: 0.45),
                              ),
                            ),
                            alignment: Alignment.center,
                            child: ConsoleLogo(brand: brand, size: 32),
                          ),
                  ),
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        widget.game.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.title.copyWith(fontSize: 13.5),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${brand.deviceCode.replaceFirst("UE-", "")} • ${widget.game.playTime}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.mono.copyWith(fontSize: 11),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                GestureDetector(
                  onTap: widget.onPlay,
                  child: AnimatedContainer(
                    duration: Motion.fast,
                    curve: Motion.standard,
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: active ? AppColors.accentSoft : Colors.transparent,
                      border: Border.all(
                        color: active ? AppColors.accent : AppColors.border,
                        width: 1.4,
                      ),
                    ),
                    child: Icon(
                      Icons.play_arrow_rounded,
                      size: 20,
                      color: active ? AppColors.accent : AppColors.text,
                    ),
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
