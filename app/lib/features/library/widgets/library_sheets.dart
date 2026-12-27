import 'package:flutter/material.dart';

import '../../../core/bridge/android_external_launcher.dart';
import '../../../core/models/game_item.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/console_branding.dart';
import '../../../core/theme/tokens.dart';
import '../../../l10n/app_localizations.dart';

Future<void> showInstallExternalEmulatorSheet(
  BuildContext context, {
  required ConsoleBrand brand,
  required List<ExternalEmulatorInfo> emulators,
}) async {
  final l10n = AppLocalizations.of(context);
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.lg)),
      side: BorderSide(color: AppColors.border),
    ),
    builder: (sheetCtx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          Spacing.lg,
          Spacing.md,
          Spacing.lg,
          Spacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ConsoleLogo(brand: brand, size: 36),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n?.externalLauncherInstallSheetTitle ??
                            'Emulador Android necessário',
                        style: AppTypography.title.copyWith(
                          fontSize: 15,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        brand.deviceName,
                        style: AppTypography.caption.copyWith(
                          color: AppColors.accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Spacing.sm),
            Text(
              l10n?.externalLauncherInstallSheetSubtitle ??
                  'Instale um dos emuladores oficiais abaixo para abrir este jogo diretamente pelo Universal_Emu.',
              style: AppTypography.caption.copyWith(
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: Spacing.md),
            const Divider(height: 1, color: AppColors.borderSubtle),
            const SizedBox(height: Spacing.xs),
            for (final emu in emulators)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.open_in_new_rounded,
                  color: AppColors.accent,
                ),
                title: Text(
                  emu.displayName,
                  style: AppTypography.title.copyWith(
                    fontSize: 14,
                    color: AppColors.text,
                  ),
                ),
                subtitle: Text(
                  emu.packageName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.mono.copyWith(
                    fontSize: 11.5,
                    color: AppColors.textMuted,
                  ),
                ),
                trailing: FilledButton.tonal(
                  onPressed: () {
                    Navigator.of(sheetCtx).pop();
                    AndroidExternalLauncher.openOfficialUrl(emu.officialUrl);
                  },
                  child: Text(
                    l10n?.externalLauncherDownloadOfficial ??
                        'Baixar no GitHub/Site Oficial',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

void showGameActionsSheet(
  BuildContext context, {
  required GameItem game,
  required VoidCallback onOpenDetails,
  VoidCallback? onToggleFavorite,
  VoidCallback? onPickCustomCover,
  VoidCallback? onRemoveGame,
}) {
  final brand = ConsoleBranding.of(game.coreId);
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.lg)),
      side: BorderSide(color: AppColors.border),
    ),
    builder: (sheetCtx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Spacing.lg,
          Spacing.md,
          Spacing.lg,
          Spacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ConsoleLogo(brand: brand, size: 32),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        game.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.title.copyWith(fontSize: 15),
                      ),
                      Text(
                        brand.deviceName,
                        style: AppTypography.caption,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Spacing.md),
            const Divider(height: 1, color: AppColors.borderSubtle),
            const SizedBox(height: Spacing.xs),
            ListTile(
              leading: const Icon(
                Icons.info_outline_rounded,
                color: AppColors.accent,
              ),
              title: const Text('Detalhes & Saves'),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                onOpenDetails();
              },
            ),
            ListTile(
              leading: Icon(
                game.favorite ? Icons.star_rounded : Icons.star_border_rounded,
                color: AppColors.warning,
              ),
              title: Text(game.favorite ? 'Desfavoritar' : 'Favoritar'),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                onToggleFavorite?.call();
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.image_outlined,
                color: AppColors.text,
              ),
              title: const Text('Alterar capa manualmente'),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                onPickCustomCover?.call();
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.delete_outline_rounded,
                color: AppColors.danger,
              ),
              title: const Text(
                'Remover da biblioteca',
                style: TextStyle(color: AppColors.danger),
              ),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                onRemoveGame?.call();
              },
            ),
          ],
        ),
      ),
    ),
  );
}
