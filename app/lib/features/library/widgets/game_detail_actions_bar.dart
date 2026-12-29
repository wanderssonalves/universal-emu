import 'package:flutter/material.dart';

import '../../../core/models/game_item.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';

class GameDetailActionsBar extends StatelessWidget {
  final GameItem game;
  final bool coreReady;
  final bool favorite;
  final bool hasPerGameOverride;
  final String romSizeLabel;
  final FocusNode playFocusNode;
  final VoidCallback onPlay;
  final VoidCallback onToggleFavorite;
  final VoidCallback onOpenPerGameSettings;
  final VoidCallback? onPickCustomCover;
  final VoidCallback? onRemoveGame;
  final bool checkingCloud;
  final Widget? cloudStatusStrip;

  const GameDetailActionsBar({
    super.key,
    required this.game,
    required this.coreReady,
    required this.favorite,
    required this.hasPerGameOverride,
    required this.romSizeLabel,
    required this.playFocusNode,
    required this.onPlay,
    required this.onToggleFavorite,
    required this.onOpenPerGameSettings,
    this.onPickCustomCover,
    this.onRemoveGame,
    this.checkingCloud = false,
    this.cloudStatusStrip,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 760;
        final hPad = isCompact ? Spacing.lg : Spacing.xxl;
        final playButton = SizedBox(
          height: 46,
          child: FilledButton.icon(
            focusNode: playFocusNode,
            autofocus: true,
            onPressed: checkingCloud ? null : onPlay,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: AppColors.bg,
              padding: const EdgeInsets.symmetric(horizontal: 28),
              shape: RoundedRectangleBorder(
                borderRadius: Radii.smAll,
              ),
            ),
            icon: checkingCloud
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.bg,
                    ),
                  )
                : const Icon(Icons.play_arrow_rounded, size: 22),
            label: Text(
              'Jogar',
              style: AppTypography.title.copyWith(
                color: AppColors.bg,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );
        final controllerStat = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'CONTROLE',
              style: AppTypography.mono.copyWith(
                fontSize: 10,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 3),
            const Icon(
              Icons.sports_esports_rounded,
              size: 18,
              color: AppColors.text,
            ),
          ],
        );
        final metaWidgets = <Widget>[
          _MetaStat(label: 'TAMANHO', value: romSizeLabel),
          _MetaStat(
            label: 'MOTOR',
            value: coreReady ? game.coreName : '${game.coreName} (auto)',
          ),
          _MetaStat(
            label: 'TEMPO DE JOGO',
            value: game.playTime,
          ),
          controllerStat,
        ];
        final actionButtons = <Widget>[
          _SquareAction(
            tooltip: favorite ? 'Remover dos favoritos' : 'Favoritar',
            icon: favorite ? Icons.star_rounded : Icons.star_border_rounded,
            iconColor: favorite ? AppColors.accent : AppColors.text,
            onPressed: onToggleFavorite,
          ),
          _SquareAction(
            tooltip: 'Configurações deste Jogo',
            icon: Icons.tune_rounded,
            iconColor: hasPerGameOverride ? AppColors.accent : AppColors.text,
            onPressed: onOpenPerGameSettings,
          ),
          if (onPickCustomCover != null)
            _SquareAction(
              tooltip: 'Alterar capa',
              icon: Icons.image_outlined,
              onPressed: onPickCustomCover!,
            ),
          if (onRemoveGame != null)
            _SquareAction(
              tooltip: 'Remover da biblioteca',
              icon: Icons.delete_outline_rounded,
              iconColor: AppColors.danger,
              onPressed: onRemoveGame!,
            ),
        ];

        if (isCompact) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              hPad,
              Spacing.md,
              hPad,
              Spacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: Spacing.sm,
                  runSpacing: Spacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [playButton, ...actionButtons],
                ),
                if (cloudStatusStrip != null) ...[
                  const SizedBox(height: Spacing.sm),
                  cloudStatusStrip!,
                ],
                const SizedBox(height: Spacing.md),
                Wrap(
                  spacing: Spacing.lg,
                  runSpacing: Spacing.sm,
                  children: metaWidgets,
                ),
              ],
            ),
          );
        }

        return Padding(
          padding: EdgeInsets.fromLTRB(
            hPad,
            Spacing.md,
            hPad,
            Spacing.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  playButton,
                  const SizedBox(width: Spacing.xxl),
                  metaWidgets[0],
                  const SizedBox(width: Spacing.xl),
                  metaWidgets[1],
                  const SizedBox(width: Spacing.xl),
                  metaWidgets[2],
                  const SizedBox(width: Spacing.xl),
                  metaWidgets[3],
                  const Spacer(),
                  for (var i = 0; i < actionButtons.length; i++) ...[
                    if (i > 0) const SizedBox(width: Spacing.sm),
                    actionButtons[i],
                  ],
                ],
              ),
              if (cloudStatusStrip != null) ...[
                const SizedBox(height: Spacing.sm),
                cloudStatusStrip!,
              ],
            ],
          ),
        );
      },
    );
  }
}

class _MetaStat extends StatelessWidget {
  final String label;
  final String value;

  const _MetaStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.mono.copyWith(
            fontSize: 10,
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: AppTypography.title.copyWith(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _SquareAction extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final Color? iconColor;
  final VoidCallback onPressed;

  const _SquareAction({
    required this.tooltip,
    required this.icon,
    this.iconColor,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: Radii.smAll,
        onTap: onPressed,
        child: Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: Radii.smAll,
            border: Border.all(color: AppColors.border),
          ),
          child: Icon(icon, size: 19, color: iconColor ?? AppColors.text),
        ),
      ),
    );
  }
}
