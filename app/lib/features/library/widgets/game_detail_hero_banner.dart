import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/models/game_item.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/console_branding.dart';
import '../../../core/theme/tokens.dart';

class GameDetailHeroBanner extends StatelessWidget {
  final GameItem game;
  final ConsoleBrand brand;
  final bool hasCover;
  final VoidCallback onBack;

  const GameDetailHeroBanner({
    super.key,
    required this.game,
    required this.brand,
    required this.hasCover,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 300,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (hasCover)
            Image.file(
              File(game.coverPath!),
              fit: BoxFit.cover,
              alignment: const Alignment(0, -0.25),
            )
          else
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    brand.primary.withValues(alpha: 0.25),
                    AppColors.surfaceAlt,
                    AppColors.bg,
                  ],
                ),
              ),
              alignment: Alignment.center,
              child: ConsoleLogo(brand: brand, size: 92, showCode: true),
            ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.0, 0.52, 1.0],
                colors: [
                  AppColors.bg.withValues(alpha: 0.32),
                  AppColors.bg.withValues(alpha: 0.55),
                  AppColors.bg,
                ],
              ),
            ),
          ),
          // Botão Voltar no topo esquerdo
          Positioned(
            top: Spacing.lg,
            left: Spacing.xl,
            child: Material(
              color: AppColors.surface.withValues(alpha: 0.85),
              borderRadius: Radii.pillAll,
              child: InkWell(
                borderRadius: Radii.pillAll,
                onTap: onBack,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.md,
                    vertical: Spacing.sm,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: Radii.pillAll,
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.arrow_back_rounded,
                        size: 17,
                        color: AppColors.text,
                      ),
                      const SizedBox(width: Spacing.xs),
                      Text(
                        'Voltar',
                        style: AppTypography.caption.copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppColors.text,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Cartaz completo + Título + Sistema no rodapé do Hero
          Positioned(
            left: Spacing.xxl,
            right: Spacing.xxl,
            bottom: Spacing.lg,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (hasCover) ...[
                  Container(
                    width: 140,
                    height: 188,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: Radii.mdAll,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.16),
                      ),
                      boxShadow: Elevation.level3,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Image.file(
                      File(game.coverPath!),
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: Spacing.xl),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Spacing.sm,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surface.withValues(alpha: 0.85),
                          borderRadius: Radii.xsAll,
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(
                          '${brand.deviceCode} • ${brand.deviceName}',
                          style: AppTypography.mono.copyWith(
                            fontSize: 10.5,
                            color: AppColors.accent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: Spacing.sm),
                      Text(
                        game.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.h1.copyWith(
                          fontSize: 32,
                          height: 1.1,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
