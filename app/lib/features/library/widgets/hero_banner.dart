import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/console_branding.dart';
import '../../../core/widgets/status_badge.dart';
import '../library_screen.dart';

class HeroBanner extends StatelessWidget {
  final GameItem game;
  final VoidCallback onPlay;
  final VoidCallback onDetails;

  const HeroBanner({
    super.key,
    required this.game,
    required this.onPlay,
    required this.onDetails,
  });

  @override
  Widget build(BuildContext context) {
    final brand = ConsoleBranding.of(game.coreId);
    final hasCover = !kIsWeb &&
        game.coverPath != null &&
        File(game.coverPath!).existsSync();

    return Container(
      height: 226,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.bluePrimary.withValues(alpha: 0.45),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.bluePrimary.withValues(alpha: 0.16),
            blurRadius: 24,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Background art
          if (hasCover)
            Image.file(
              File(game.coverPath!),
              fit: BoxFit.cover,
              alignment: Alignment.centerRight,
            )
          else
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    const Color(0xFF151C2E),
                    brand.secondary.withValues(alpha: 0.55),
                    brand.primary.withValues(alpha: 0.7),
                  ],
                ),
              ),
            ),

          // Atmospheric dark left-to-right scrim for crisp text legibility
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                stops: const [0.0, 0.52, 1.0],
                colors: [
                  const Color(0xF00B0E14),
                  const Color(0xCC0E1420),
                  Colors.black.withValues(alpha: 0.18),
                ],
              ),
            ),
          ),

          // Decorative console emblem on right when no custom cover
          if (!hasCover)
            Positioned(
              right: 30,
              top: 0,
              bottom: 0,
              child: Center(
                child: Opacity(
                  opacity: 0.9,
                  child: ConsoleLogo(brand: brand, size: 112, showCode: true),
                ),
              ),
            ),

          // Foreground content
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                // Console badge
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xAA161B2E),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.8),
                    ),
                  ),
                  child: Text(
                    brand.deviceName.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),

                // Title & availability
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: Text(
                        game.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 28,
                          height: 1.12,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppColors.greenAction,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          game.romPath != null
                              ? 'ROM Local • Pronto para iniciar'
                              : 'Pronto para iniciar • ${brand.deviceCode}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w500,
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
                      backgroundColor: AppColors.greenAction,
                      glowColor: AppColors.greenAction,
                      borderColor: const Color(0xFF86EFAC),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 22, vertical: 11),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.play_arrow_rounded,
                              size: 20, color: Colors.white),
                          SizedBox(width: 6),
                          Text(
                            'JOGAR AGORA',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    FocusableButton(
                      onPressed: onDetails,
                      backgroundColor:
                          AppColors.cardSurface.withValues(alpha: 0.85),
                      borderColor: AppColors.bluePrimary,
                      glowColor: AppColors.bluePrimary,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 11),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.save_outlined,
                              size: 17, color: AppColors.textPrimary),
                          SizedBox(width: 8),
                          Text('Detalhes & Saves'),
                        ],
                      ),
                    ),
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
          const Row(
            children: [
              Icon(Icons.history_rounded,
                  size: 18, color: AppColors.textSecondary),
              SizedBox(width: 8),
              Text(
                'Continuar Jogando',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: recent.isEmpty
                ? Container(
                    decoration: AppTheme.neonCardDecoration(),
                    alignment: Alignment.center,
                    child: const Text(
                      'Nenhum jogo recente',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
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
                          const SizedBox(height: 10),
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

  @override
  Widget build(BuildContext context) {
    final brand = ConsoleBranding.of(widget.game.coreId);
    final hasCover = !kIsWeb &&
        widget.game.coverPath != null &&
        File(widget.game.coverPath!).existsSync();

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(10),
          decoration: AppTheme.neonCardDecoration(
            focused: _hovered,
            radius: 12,
            backgroundColor: _hovered
                ? AppColors.cardSurfaceHover
                : AppColors.cardSurface,
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 56,
                  height: double.infinity,
                  child: hasCover
                      ? Image.file(
                          File(widget.game.coverPath!),
                          fit: BoxFit.cover,
                        )
                      : Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [brand.primary, brand.secondary],
                            ),
                          ),
                          alignment: Alignment.center,
                          child: ConsoleLogo(brand: brand, size: 34),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      widget.game.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${brand.deviceCode.replaceFirst("UE-", "")} • ${widget.game.playTime}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: widget.onPlay,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _hovered
                        ? AppColors.bluePrimary.withValues(alpha: 0.25)
                        : Colors.transparent,
                    border: Border.all(
                      color: _hovered
                          ? AppColors.blueAccent
                          : AppColors.border,
                      width: 1.4,
                    ),
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    size: 20,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
