import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// Marca oficial do Universal Emu ("Gamepad Orbital").
///
/// Usa `assets/brand/ue_mark.svg` (02B — Dark UI) por padrão e
/// `assets/brand/ue_mark_mono.svg` quando [mono] é true.
/// O SVG já traz o tile squircle arredondado, sem necessidade de ClipRRect.
class BrandMark extends StatelessWidget {
  final double size;
  final bool mono;

  const BrandMark({super.key, this.size = 28, this.mono = false});

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      mono ? 'assets/brand/ue_mark_mono.svg' : 'assets/brand/ue_mark.svg',
      width: size,
      height: size,
      semanticsLabel: 'Universal Emu',
    );
  }
}

/// Marca + wordmark, com tagline opcional.
class BrandLockup extends StatelessWidget {
  final double markSize;
  final String? tagline;

  const BrandLockup({
    super.key,
    this.markSize = 34,
    this.tagline,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        BrandMark(size: markSize),
        const SizedBox(width: Spacing.md),
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'Universal '),
                  TextSpan(
                    text: 'Emu',
                    style: const TextStyle(color: AppColors.accent),
                  ),
                ],
              ),
              style: AppTypography.h3.copyWith(
                fontSize: 17,
                letterSpacing: -0.2,
                color: AppColors.text,
              ),
            ),
            if (tagline != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  tagline!.toUpperCase(),
                  style: AppTypography.label.copyWith(
                    fontSize: 9,
                    letterSpacing: 1.2,
                    color: AppColors.accentBright,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
