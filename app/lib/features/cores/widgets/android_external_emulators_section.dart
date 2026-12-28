import 'package:flutter/material.dart';

import '../../../core/bridge/android_external_launcher.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/console_branding.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../l10n/app_localizations.dart';

Future<String?> showCustomExternalPackageDialog(
  BuildContext context, {
  required String consoleName,
  required String initialValue,
}) async {
  final l10n = AppLocalizations.of(context);
  final controller = TextEditingController(text: initialValue);
  final saved = await showDialog<String>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      backgroundColor: AppColors.surface,
      title: Text(
        l10n?.externalLauncherCustomPackage ?? 'Definir pacote customizado',
        style: AppTypography.title.copyWith(color: AppColors.text),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            consoleName,
            style: AppTypography.caption.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: Spacing.sm),
          TextField(
            controller: controller,
            autofocus: true,
            style: AppTypography.mono.copyWith(color: AppColors.text),
            decoration: InputDecoration(
              hintText: l10n?.externalLauncherCustomPackageHint ??
                  'Ex.: dev.eden.eden_emulator',
              hintStyle: AppTypography.mono.copyWith(
                color: AppColors.textMuted,
              ),
              filled: true,
              fillColor: AppColors.bg,
              border: OutlineInputBorder(
                borderRadius: Radii.smAll,
                borderSide: const BorderSide(color: AppColors.border),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogCtx).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogCtx).pop(controller.text.trim()),
          child: const Text('Salvar'),
        ),
      ],
    ),
  );
  controller.dispose();
  return saved;
}

class AndroidExternalEmulatorsSection extends StatelessWidget {
  final Map<String, List<ExternalEmulatorInfo>> externalByCore;
  final Map<String, String> preferredExternalPackages;
  final void Function(String coreId, String packageName) onSelectPreferred;
  final ValueChanged<ExternalEmulatorInfo> onOpenApp;
  final ValueChanged<String> onDownloadOfficial;
  final void Function(String coreId, String consoleName)
      onConfigureCustomPackage;

  const AndroidExternalEmulatorsSection({
    super.key,
    required this.externalByCore,
    required this.preferredExternalPackages,
    required this.onSelectPreferred,
    required this.onOpenApp,
    required this.onDownloadOfficial,
    required this.onConfigureCustomPackage,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.open_in_new_rounded,
              size: 18,
              color: AppColors.accent,
            ),
            const SizedBox(width: Spacing.sm),
            Expanded(
              child: Text(
                l10n?.externalLauncherSectionTitle ??
                    'Emuladores Externos Android (App Launcher)',
                style: AppTypography.title.copyWith(
                  color: AppColors.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Spacing.xxs),
        Text(
          l10n?.externalLauncherSectionSubtitle ??
              'Abra jogos de consoles modernos diretamente em emuladores Android instalados. O Universal_Emu registra tempo de jogo e XP ao retornar.',
          style: AppTypography.caption.copyWith(
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: Spacing.md),
        for (final entry in externalByCore.entries) ...[
          _ExternalEmulatorCard(
            coreId: entry.key,
            brand: ConsoleBranding.of(entry.key),
            emulators: entry.value,
            preferredPackageName: preferredExternalPackages[entry.key],
            onSelectPreferred: (pkg) => onSelectPreferred(entry.key, pkg),
            onOpenApp: onOpenApp,
            onDownloadOfficial: onDownloadOfficial,
            onConfigureCustomPackage: () => onConfigureCustomPackage(
              entry.key,
              ConsoleBranding.of(entry.key).deviceName,
            ),
          ),
          const SizedBox(height: Spacing.sm),
        ],
      ],
    );
  }
}

class _ExternalEmulatorCard extends StatelessWidget {
  final String coreId;
  final ConsoleBrand brand;
  final List<ExternalEmulatorInfo> emulators;
  final String? preferredPackageName;
  final ValueChanged<String> onSelectPreferred;
  final ValueChanged<ExternalEmulatorInfo> onOpenApp;
  final ValueChanged<String> onDownloadOfficial;
  final VoidCallback onConfigureCustomPackage;

  const _ExternalEmulatorCard({
    required this.coreId,
    required this.brand,
    required this.emulators,
    required this.preferredPackageName,
    required this.onSelectPreferred,
    required this.onOpenApp,
    required this.onDownloadOfficial,
    required this.onConfigureCustomPackage,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final installedApps =
        emulators.where((e) => e.installed).toList(growable: false);

    ExternalEmulatorInfo? preferredInstalledApp;
    if (installedApps.isNotEmpty &&
        preferredPackageName != null &&
        preferredPackageName!.isNotEmpty) {
      for (final app in installedApps) {
        if (app.packageName == preferredPackageName) {
          preferredInstalledApp = app;
          break;
        }
      }
    }

    final ExternalEmulatorInfo? activeApp = preferredInstalledApp ??
        (installedApps.isNotEmpty ? installedApps.first : null);

    final primaryCatalogApp = emulators.first;
    final isInstalled = activeApp != null;
    final isOptionalPs2 = coreId == 'pcsx2';
    final isOptional3ds = coreId == 'citra';
    final isOptionalCore = isOptionalPs2 ||
        isOptional3ds ||
        AndroidExternalLauncher.optionalExternalCoreIds.contains(coreId);
    final title = isOptional3ds
        ? '${brand.deviceName} (Azahar / Lime3DS · Vulkan)'
        : isOptionalPs2
            ? '${brand.deviceName} (NetherSX2 / AetherSX2)'
            : brand.deviceName;
    final connectedPrefix =
        l10n?.externalLauncherConnectedPrefix ?? 'Conectado';
    final externalBadge = l10n?.externalLauncherExternalBadge ?? 'App Externo';
    final openAppLabel = l10n?.externalLauncherOpenApp ?? 'Abrir App';
    final downloadLabel = l10n?.externalLauncherDownloadOfficial ??
        'Baixar no GitHub/Site Oficial';
    final customPackageLabel =
        l10n?.externalLauncherCustomPackage ?? 'Definir pacote customizado';
    final preferredLabel =
        l10n?.externalLauncherPreferredApp ?? 'App preferido';
    final compatibleNames = emulators
        .map((e) => e.displayName)
        .toSet()
        .join(' · ');
    final subtitleText = isOptional3ds
        ? 'Opcional · Alternativa Vulkan + Async Shaders ao Citra integrado (ideal para GPUs Mali/intermediárias)'
        : isOptionalPs2
            ? (l10n?.externalLauncherPs2OptionalNote ??
                'Opcional · Alternativa externa ao Play! integrado')
            : compatibleNames;
    final showSelectorDropdown = (isOptionalCore && installedApps.isNotEmpty) ||
        installedApps.length > 1;
    final selectedDropdownValue = isOptionalCore
        ? (preferredInstalledApp?.packageName ?? '')
        : (activeApp?.packageName ?? '');

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: Spacing.md,
      ),
      decoration: AppTheme.cardDecoration(
        radius: Radii.md,
        backgroundColor: AppColors.surface,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 3,
                height: 36,
                decoration: BoxDecoration(
                  color: brand.primary,
                  borderRadius: Radii.xsAll,
                ),
              ),
              const SizedBox(width: Spacing.sm),
              ConsoleLogo(brand: brand, size: 40),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.title.copyWith(
                        fontSize: 14,
                        color: AppColors.text,
                      ),
                    ),
                    const SizedBox(height: Spacing.xs),
                    Wrap(
                      spacing: Spacing.xs,
                      runSpacing: Spacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (isInstalled)
                          StatusBadge(
                            label: '$connectedPrefix · ${activeApp.displayName}',
                            variant: BadgeVariant.success,
                            icon: Icons.check_circle_rounded,
                          )
                        else
                          StatusBadge(
                            label: externalBadge,
                            variant: BadgeVariant.info,
                            icon: Icons.open_in_new_rounded,
                          ),
                        if (isInstalled &&
                            activeApp.versionName != null &&
                            activeApp.versionName!.isNotEmpty)
                          StatusBadge(
                            label: 'v${activeApp.versionName}',
                            variant: BadgeVariant.neutral,
                          ),
                      ],
                    ),
                    const SizedBox(height: Spacing.xs),
                    Text(
                      subtitleText,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.caption.copyWith(
                        fontSize: 11.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (showSelectorDropdown) ...[
            const SizedBox(height: Spacing.sm),
            Wrap(
              spacing: Spacing.sm,
              runSpacing: Spacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '$preferredLabel:',
                  style: AppTypography.caption.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.sm,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceAlt,
                    borderRadius: Radii.smAll,
                    border: Border.all(color: AppColors.border),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: selectedDropdownValue,
                      isDense: true,
                      dropdownColor: AppColors.surfaceAlt,
                      style: AppTypography.caption.copyWith(
                        color: AppColors.text,
                        fontWeight: FontWeight.w600,
                      ),
                      items: [
                        if (isOptionalCore)
                          DropdownMenuItem<String>(
                            value: '',
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 220),
                              child: const Text(
                                'Motor integrado (Libretro)',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        for (final app in installedApps)
                          DropdownMenuItem<String>(
                            value: app.packageName,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 220),
                              child: Text(
                                app.displayName,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          onSelectPreferred(value);
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: Spacing.sm),
          Wrap(
            spacing: Spacing.sm,
            runSpacing: Spacing.xs,
            children: [
              if (activeApp != null)
                FocusableButton(
                  onPressed: () => onOpenApp(activeApp),
                  backgroundColor: AppColors.accent,
                  borderColor: AppColors.accent,
                  foregroundColor: AppColors.onAccent,
                  borderRadius: Radii.sm,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.md,
                    vertical: Spacing.xs,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.launch_rounded,
                        size: 15,
                        color: AppColors.onAccent,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          openAppLabel,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.onAccent,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                FocusableButton(
                  onPressed: () =>
                      onDownloadOfficial(primaryCatalogApp.officialUrl),
                  backgroundColor: AppColors.accent,
                  borderColor: AppColors.accent,
                  foregroundColor: AppColors.onAccent,
                  borderRadius: Radii.sm,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.md,
                    vertical: Spacing.xs,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.download_rounded,
                        size: 15,
                        color: AppColors.onAccent,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          downloadLabel,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.onAccent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              FocusableButton(
                onPressed: onConfigureCustomPackage,
                backgroundColor: AppColors.surfaceAlt,
                borderColor: AppColors.border,
                foregroundColor: AppColors.text,
                borderRadius: Radii.sm,
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.md,
                  vertical: Spacing.xs,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.edit_rounded,
                      size: 14,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        customPackageLabel,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
