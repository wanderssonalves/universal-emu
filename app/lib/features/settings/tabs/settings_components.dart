part of '../settings_screen.dart';

enum BiosValidationStatus { valid, missing, invalid }

class BiosEntry {
  final BiosFileSpec spec;
  final BiosValidationStatus status;

  const BiosEntry({
    required this.spec,
    required this.status,
  });

  String get fileName => spec.fileName;
  String get relativeTargetPath => spec.relativeTargetPath;
  String get system => spec.system;
  String get expectedMd5 => spec.expectedMd5;
  bool get requiredFile => spec.tier == BiosRequirementTier.required;
  BiosRequirementTier get tier => spec.tier;
  String get note => spec.note;

  BiosEntry copyWith({BiosValidationStatus? status}) {
    return BiosEntry(
      spec: spec,
      status: status ?? this.status,
    );
  }
}

class SettingsTabs extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  const SettingsTabs({
    super.key,
    required this.selectedIndex,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    const items = <(IconData, String)>[
      (Icons.tune_rounded, 'Geral'),
      (Icons.folder_outlined, 'Pastas'),
      (Icons.sports_esports_outlined, 'Controles'),
      (Icons.emoji_events_outlined, 'Conquistas'),
      (Icons.image_outlined, 'Gráficos'),
      (Icons.memory_rounded, 'Sistema'),
    ];

    final isMobile = MediaQuery.sizeOf(context).width < 680;
    Widget buildTab(int i) {
      return InkWell(
        onTap: () => onSelect(i),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isMobile ? 14 : 6,
                vertical: 11,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    items[i].$1,
                    size: 17,
                    color: selectedIndex == i
                        ? AppColors.accent
                        : AppColors.textMuted,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    items[i].$2,
                    style: AppTypography.caption.copyWith(
                      fontSize: 13,
                      fontWeight: selectedIndex == i
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: selectedIndex == i
                          ? AppColors.text
                          : AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            AnimatedContainer(
              duration: Motion.fast,
              height: 2.5,
              width: selectedIndex == i ? 48 : 0,
              decoration: BoxDecoration(
                color: AppColors.accent,
                borderRadius: Radii.pillAll,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
      ),
      child: isMobile
          ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [for (int i = 0; i < items.length; i++) buildTab(i)],
              ),
            )
          : Row(
              children: [
                for (int i = 0; i < items.length; i++)
                  Expanded(child: buildTab(i)),
              ],
            ),
    );
  }
}

class _EdenSectionHeader extends StatelessWidget {
  final String title;
  const _EdenSectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: AppTypography.title.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: AppColors.text,
      ),
    );
  }
}

class _EdenDropdownRow<T> extends StatelessWidget {
  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;

  const _EdenDropdownRow({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final dropdown = Container(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: Radii.smAll,
        border: Border.all(color: AppColors.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          dropdownColor: AppColors.surface,
          style: AppTypography.body.copyWith(fontSize: 13.5),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
    final isNarrow = MediaQuery.sizeOf(context).width < 640;
    if (isNarrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTypography.body.copyWith(
              fontSize: 13.5,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: Spacing.xs),
          SizedBox(width: double.infinity, child: dropdown),
        ],
      );
    }
    return Row(
      children: [
        SizedBox(
          width: 260,
          child: Text(
            label,
            style: AppTypography.body.copyWith(
              fontSize: 13.5,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        SizedBox(width: 320, child: dropdown),
      ],
    );
  }
}

class _EdenCheckRow extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _EdenCheckRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: Radii.xsAll,
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Checkbox(
              value: value,
              activeColor: AppColors.accent,
              checkColor: AppColors.bg,
              onChanged: (v) => onChanged(v ?? false),
            ),
            const SizedBox(width: Spacing.xs),
            Expanded(
              child: Text(
                label,
                style: AppTypography.body.copyWith(fontSize: 13.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RomFolderCard extends StatelessWidget {
  final String path;
  final int? gameCount;
  final VoidCallback onRescan;
  final VoidCallback onRemove;

  const RomFolderCard({
    super.key,
    required this.path,
    this.gameCount,
    required this.onRescan,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: Spacing.md,
      ),
      decoration: AppTheme.cardDecoration(radius: Radii.md),
      child: Row(
        children: [
          const Icon(Icons.folder_rounded, color: AppColors.accent, size: 28),
          const SizedBox(width: Spacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  path,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.title.copyWith(
                    fontSize: 13,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: Spacing.xxs),
                Text(
                  gameCount != null
                      ? '$gameCount jogos encontrados'
                      : 'Diretório configurado',
                  style: AppTypography.mono.copyWith(
                    fontSize: 11.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Reescanear',
            icon: const Icon(
              Icons.refresh_rounded,
              size: 18,
              color: AppColors.textMuted,
            ),
            onPressed: onRescan,
          ),
          IconButton(
            tooltip: 'Remover pasta',
            icon: const Icon(
              Icons.delete_outline_rounded,
              size: 19,
              color: AppColors.danger,
            ),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}

class BiosCard extends StatelessWidget {
  final BiosEntry entry;
  final VoidCallback onImport;
  final VoidCallback onRevalidate;

  const BiosCard({
    super.key,
    required this.entry,
    required this.onImport,
    required this.onRevalidate,
  });

  @override
  Widget build(BuildContext context) {
    final (BadgeVariant variant, String label, IconData icon) =
        switch (entry.status) {
      BiosValidationStatus.valid => (
          BadgeVariant.success,
          'Válida (OK)',
          Icons.check_circle_rounded,
        ),
      BiosValidationStatus.invalid => (
          BadgeVariant.danger,
          'MD5 divergente',
          Icons.error_rounded,
        ),
      BiosValidationStatus.missing => (
          entry.requiredFile ? BadgeVariant.danger : BadgeVariant.neutral,
          entry.requiredFile ? 'Ausente' : 'Não instalada',
          entry.requiredFile
              ? Icons.warning_amber_rounded
              : Icons.info_outline_rounded,
        ),
    };

    final (BadgeVariant tierVariant, String tierLabel) = switch (entry.tier) {
      BiosRequirementTier.required => (BadgeVariant.danger, 'Obrigatória'),
      BiosRequirementTier.optional => (BadgeVariant.warning, 'Opcional'),
      BiosRequirementTier.none => (BadgeVariant.success, 'Sem BIOS'),
    };

    final isNarrow = MediaQuery.sizeOf(context).width < 520;
    final badge = StatusBadge(label: label, variant: variant, icon: icon);
    final tierBadge = StatusBadge(label: tierLabel, variant: tierVariant);
    final actionButton = FocusableButton(
      onPressed: onImport,
      backgroundColor: entry.status == BiosValidationStatus.valid
          ? AppColors.surface
          : AppColors.accent,
      borderColor: entry.status == BiosValidationStatus.valid
          ? AppColors.border
          : AppColors.accent,
      foregroundColor: entry.status == BiosValidationStatus.valid
          ? AppColors.text
          : AppColors.onAccent,
      borderRadius: Radii.sm,
      padding: EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: isNarrow ? 6 : 7,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            entry.status == BiosValidationStatus.valid
                ? Icons.swap_horiz_rounded
                : Icons.upload_file_rounded,
            size: 15,
            color: entry.status == BiosValidationStatus.valid
                ? AppColors.text
                : AppColors.onAccent,
          ),
          const SizedBox(width: 5),
          Text(
            entry.status == BiosValidationStatus.valid
                ? 'Substituir'
                : 'Importar BIOS',
            style: TextStyle(
              fontSize: 12,
              color: entry.status == BiosValidationStatus.valid
                  ? AppColors.text
                  : AppColors.onAccent,
            ),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: Spacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: Radii.smAll,
        border: Border.all(
          color: entry.requiredFile &&
                  entry.status == BiosValidationStatus.missing
              ? AppColors.danger.withValues(alpha: 0.45)
              : AppColors.borderSubtle,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              Icons.memory_rounded,
              size: 20,
              color: entry.requiredFile ? AppColors.danger : AppColors.warning,
            ),
          ),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: Spacing.xs,
                  runSpacing: Spacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      entry.system,
                      style: AppTypography.title.copyWith(
                        fontSize: 13,
                        color: AppColors.text,
                      ),
                    ),
                    tierBadge,
                    if (!isNarrow) badge,
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  'bios/${entry.relativeTargetPath}'
                  '${entry.spec.hasFixedMd5 ? ' • MD5: ${entry.expectedMd5.substring(0, 8).toUpperCase()}…' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.mono.copyWith(
                    fontSize: 10.5,
                    color: AppColors.textMuted,
                  ),
                ),
                if (entry.note.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    entry.note,
                    style: AppTypography.caption.copyWith(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
                if (isNarrow) ...[
                  const SizedBox(height: Spacing.sm),
                  Wrap(
                    spacing: Spacing.sm,
                    runSpacing: Spacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [badge, actionButton],
                  ),
                ],
              ],
            ),
          ),
          if (!isNarrow) ...[
            const SizedBox(width: Spacing.sm),
            actionButton,
          ],
        ],
      ),
    );
  }
}

class _NextGenFirmwareRow extends StatelessWidget {
  final ConsoleBrand brand;
  final String title;
  final String requirement;
  final bool motorReady;
  final bool firmwareReady;
  final VoidCallback onImport;
  final VoidCallback onOpenFolder;

  const _NextGenFirmwareRow({
    required this.brand,
    required this.title,
    required this.requirement,
    required this.motorReady,
    required this.firmwareReady,
    required this.onImport,
    required this.onOpenFolder,
  });

  @override
  Widget build(BuildContext context) {
    final (BadgeVariant variant, String statusLabel, IconData icon) =
        !motorReady
            ? (
                BadgeVariant.warning,
                'Motor ausente',
                Icons.extension_off_outlined,
              )
            : firmwareReady
                ? (BadgeVariant.success, 'Pronto', Icons.check_circle_rounded)
                : (
                    BadgeVariant.danger,
                    'Firmware ausente',
                    Icons.warning_amber_rounded,
                  );

    final isNarrow = MediaQuery.sizeOf(context).width < 600;
    final badge = StatusBadge(label: statusLabel, variant: variant, icon: icon);
    final folderBtn = IconButton(
      tooltip: 'Abrir pasta de BIOS',
      icon: const Icon(
        Icons.folder_open_rounded,
        size: 16,
        color: AppColors.textMuted,
      ),
      onPressed: onOpenFolder,
    );
    final importBtn = FocusableButton(
      onPressed: onImport,
      backgroundColor: firmwareReady ? AppColors.surface : AppColors.accent,
      borderColor: firmwareReady ? AppColors.border : AppColors.accent,
      foregroundColor: firmwareReady ? AppColors.text : AppColors.onAccent,
      borderRadius: Radii.sm,
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: 7,
      ),
      child: Text(
        firmwareReady ? 'Atualizar .PUP' : 'Importar .PUP',
        style: TextStyle(
          fontSize: 12,
          color: firmwareReady ? AppColors.text : AppColors.onAccent,
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: Spacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: Radii.smAll,
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Row(
        children: [
          ConsoleLogo(brand: brand, size: 28),
          const SizedBox(width: Spacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.title.copyWith(
                    fontSize: 12.5,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: Spacing.xxs),
                Text(
                  '$requirement • Motor: ${motorReady ? "OK" : "Não instalado"}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.mono.copyWith(
                    fontSize: 10.5,
                    color: AppColors.textMuted,
                  ),
                ),
                if (isNarrow) ...[
                  const SizedBox(height: Spacing.sm),
                  Wrap(
                    spacing: Spacing.xs,
                    runSpacing: Spacing.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [badge, folderBtn, importBtn],
                  ),
                ],
              ],
            ),
          ),
          if (!isNarrow) ...[
            const SizedBox(width: Spacing.sm),
            badge,
            const SizedBox(width: Spacing.xs),
            folderBtn,
            importBtn,
          ],
        ],
      ),
    );
  }
}
