import 'package:flutter/material.dart';

import '../../../core/bios/bios_catalog.dart';
import '../../../core/models/core_item.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/console_branding.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/status_badge.dart';

class EmulatorCard extends StatefulWidget {
  final CoreItem core;
  final ConsoleBrand brand;
  final String displayTitle;
  final Color signalColor;
  final bool installed;
  final bool busy;
  final bool isAndroid;
  final BiosRequirementTier biosTier;
  final bool biosMissing;
  final VoidCallback? onOpenBiosSettings;
  final VoidCallback onInstallOrUpdate;
  final VoidCallback onRemove;

  const EmulatorCard({
    super.key,
    required this.core,
    required this.brand,
    required this.displayTitle,
    required this.signalColor,
    required this.installed,
    required this.busy,
    this.isAndroid = false,
    this.biosTier = BiosRequirementTier.none,
    this.biosMissing = false,
    this.onOpenBiosSettings,
    required this.onInstallOrUpdate,
    required this.onRemove,
  });

  @override
  State<EmulatorCard> createState() => _EmulatorCardState();
}

class _EmulatorCardState extends State<EmulatorCard> {
  bool _hovered = false;

  Widget _buildBiosBadge() {
    switch (widget.biosTier) {
      case BiosRequirementTier.none:
        return const StatusBadge(
          label: 'Sem BIOS',
          variant: BadgeVariant.success,
        );
      case BiosRequirementTier.optional:
        return const StatusBadge(
          label: 'BIOS Opcional',
          variant: BadgeVariant.warning,
        );
      case BiosRequirementTier.required:
        return const StatusBadge(
          label: 'Requer BIOS',
          variant: BadgeVariant.danger,
          icon: Icons.memory_rounded,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 760;
    final isNarrow = MediaQuery.sizeOf(context).width < 520;
    final engineName = (widget.isAndroid && widget.core.id == 'pcsx2')
        ? 'Play! (PS2 Android)'
        : widget.core.name;

    final biosShortcut = widget.biosMissing && widget.onOpenBiosSettings != null
        ? FocusableButton(
            onPressed: widget.onOpenBiosSettings,
            backgroundColor: AppColors.warning.withValues(alpha: 0.16),
            borderColor: AppColors.warning.withValues(alpha: 0.55),
            foregroundColor: AppColors.warning,
            borderRadius: Radii.sm,
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.sm,
              vertical: 5,
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.upload_file_rounded,
                    size: 14, color: AppColors.warning),
                SizedBox(width: 4),
                Text(
                  'Importar BIOS',
                  style: TextStyle(fontSize: 11.5, color: AppColors.warning),
                ),
              ],
            ),
          )
        : null;

    final androidBundledBadge = widget.isAndroid && widget.installed
        ? const StatusBadge(
            label: 'Integrado no APK · Pronto',
            variant: BadgeVariant.success,
            icon: Icons.verified_rounded,
          )
        : null;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: Motion.medium,
        curve: Motion.standard,
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.lg,
          vertical: Spacing.md,
        ),
        decoration: AppTheme.cardDecoration(
          focused: _hovered,
          radius: Radii.md,
          backgroundColor: _hovered ? AppColors.surfaceAlt : AppColors.surface,
        ),
        child: Row(
          children: [
            Container(
              width: 3,
              height: 36,
              decoration: BoxDecoration(
                color: widget.signalColor,
                borderRadius: Radii.xsAll,
              ),
            ),
            const SizedBox(width: Spacing.md),
            ConsoleLogo(brand: widget.brand, size: 44),
            const SizedBox(width: Spacing.lg),
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.title.copyWith(
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: Spacing.xs),
                  Text(
                    '$engineName • ${widget.core.extensions.join(", ")}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.mono.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: Spacing.xs),
                  Wrap(
                    spacing: Spacing.xs,
                    runSpacing: Spacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (androidBundledBadge != null && !isWide)
                        androidBundledBadge,
                      _buildBiosBadge(),
                      if (biosShortcut != null) biosShortcut,
                    ],
                  ),
                  if (isNarrow && androidBundledBadge == null) ...[
                    const SizedBox(height: Spacing.sm),
                    Wrap(
                      spacing: Spacing.sm,
                      runSpacing: Spacing.xs,
                      children: [
                        if (widget.installed) ...[
                          FocusableButton(
                            onPressed:
                                widget.busy ? null : widget.onInstallOrUpdate,
                            backgroundColor: AppColors.surfaceAlt,
                            borderColor: AppColors.border,
                            foregroundColor: AppColors.text,
                            borderRadius: Radii.sm,
                            padding: const EdgeInsets.symmetric(
                              horizontal: Spacing.md,
                              vertical: Spacing.xs,
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.refresh_rounded,
                                    size: 15, color: AppColors.text),
                                SizedBox(width: 5),
                                Text('Atualizar',
                                    style: TextStyle(fontSize: 12)),
                              ],
                            ),
                          ),
                          FocusableButton(
                            onPressed: widget.busy ? null : widget.onRemove,
                            backgroundColor:
                                AppColors.danger.withValues(alpha: 0.14),
                            borderColor:
                                AppColors.danger.withValues(alpha: 0.55),
                            foregroundColor: AppColors.danger,
                            borderRadius: Radii.sm,
                            padding: const EdgeInsets.symmetric(
                              horizontal: Spacing.md,
                              vertical: Spacing.xs,
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.delete_outline_rounded,
                                    size: 15, color: AppColors.danger),
                                SizedBox(width: 5),
                                Text('Remover',
                                    style: TextStyle(
                                        fontSize: 12, color: AppColors.danger)),
                              ],
                            ),
                          ),
                        ] else
                          FocusableButton(
                            onPressed:
                                widget.busy ? null : widget.onInstallOrUpdate,
                            backgroundColor: AppColors.accent,
                            borderColor: AppColors.accent,
                            foregroundColor: AppColors.onAccent,
                            borderRadius: Radii.sm,
                            padding: const EdgeInsets.symmetric(
                              horizontal: Spacing.md,
                              vertical: Spacing.xs,
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.download_rounded,
                                    size: 16, color: AppColors.onAccent),
                                SizedBox(width: 5),
                                Text('Instalar',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.onAccent)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (isWide) ...[
              const SizedBox(width: Spacing.lg),
              Expanded(
                flex: 2,
                child: Row(
                  children: [
                    if (widget.busy) ...[
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.accent,
                        ),
                      ),
                      const SizedBox(width: Spacing.sm),
                      Text(
                        'Processando...',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ] else if (androidBundledBadge != null) ...[
                      androidBundledBadge,
                    ] else if (widget.installed) ...[
                      StatusBadge(
                        label: 'Instalado • ${widget.core.version}',
                        variant: BadgeVariant.success,
                        icon: Icons.check_circle_outline_rounded,
                      ),
                    ] else ...[
                      const StatusBadge(
                        label: 'Não instalado',
                        variant: BadgeVariant.neutral,
                        icon: Icons.schedule_rounded,
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (!isNarrow && androidBundledBadge == null) ...[
              const SizedBox(width: Spacing.md),
              if (widget.installed) ...[
                FocusableButton(
                  onPressed: widget.busy ? null : widget.onInstallOrUpdate,
                  backgroundColor: AppColors.surfaceAlt,
                  borderColor: AppColors.border,
                  foregroundColor: AppColors.text,
                  borderRadius: Radii.sm,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.md,
                    vertical: Spacing.sm,
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.refresh_rounded,
                          size: 16, color: AppColors.text),
                      SizedBox(width: 6),
                      Text('Atualizar'),
                    ],
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                FocusableButton(
                  onPressed: widget.busy ? null : widget.onRemove,
                  backgroundColor: AppColors.danger.withValues(alpha: 0.14),
                  borderColor: AppColors.danger.withValues(alpha: 0.55),
                  foregroundColor: AppColors.danger,
                  borderRadius: Radii.sm,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.md,
                    vertical: Spacing.sm,
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.delete_outline_rounded,
                          size: 16, color: AppColors.danger),
                      SizedBox(width: 6),
                      Text('Remover',
                          style: TextStyle(color: AppColors.danger)),
                    ],
                  ),
                ),
              ] else
                FocusableButton(
                  onPressed: widget.busy ? null : widget.onInstallOrUpdate,
                  backgroundColor: AppColors.accent,
                  borderColor: AppColors.accent,
                  foregroundColor: AppColors.onAccent,
                  borderRadius: Radii.sm,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Spacing.lg,
                    vertical: Spacing.sm,
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.download_rounded,
                          size: 17, color: AppColors.onAccent),
                      SizedBox(width: 6),
                      Text('Instalar',
                          style: TextStyle(color: AppColors.onAccent)),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
