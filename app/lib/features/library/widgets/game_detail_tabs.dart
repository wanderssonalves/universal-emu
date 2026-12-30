import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/cloud/game_save_porter.dart';
import '../../../core/models/game_item.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/console_branding.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/cloud/cloud_sync_formatters.dart';
import '../../../core/widgets/status_badge.dart';

class GameDetailTabBar extends StatelessWidget {
  final int selectedTab;
  final ValueChanged<int> onSelectTab;

  const GameDetailTabBar({
    super.key,
    required this.selectedTab,
    required this.onSelectTab,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: Spacing.md),
        child: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: Radii.pillAll,
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _DetailTabPill(
                label: 'VISÃO GERAL',
                selected: selectedTab == 0,
                onTap: () => onSelectTab(0),
              ),
              _DetailTabPill(
                label: 'SAVES',
                selected: selectedTab == 1,
                onTap: () => onSelectTab(1),
              ),
              _DetailTabPill(
                label: 'CONQUISTAS',
                selected: selectedTab == 2,
                onTap: () => onSelectTab(2),
              ),
              _DetailTabPill(
                label: 'INFORMAÇÕES',
                selected: selectedTab == 3,
                onTap: () => onSelectTab(3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class GameDetailOverviewTab extends StatelessWidget {
  final GameItem game;
  final ConsoleBrand brand;
  final bool coreReady;
  final int selectedDiscIndex;
  final ValueChanged<int> onSelectDisc;
  final bool hasPerGameOverride;
  final VoidCallback onOpenPerGameSettings;

  const GameDetailOverviewTab({
    super.key,
    required this.game,
    required this.brand,
    required this.coreReady,
    required this.selectedDiscIndex,
    required this.onSelectDisc,
    required this.hasPerGameOverride,
    required this.onOpenPerGameSettings,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (game.discs.length > 1) ...[
          Text(
            'Discos disponíveis',
            style: AppTypography.title.copyWith(fontSize: 15),
          ),
          const SizedBox(height: Spacing.sm),
          Wrap(
            spacing: Spacing.sm,
            runSpacing: Spacing.sm,
            children: [
              for (int i = 0; i < game.discs.length; i++)
                ChoiceChip(
                  label: Text(game.discs[i]),
                  selected: selectedDiscIndex == i,
                  onSelected: (_) => onSelectDisc(i),
                ),
            ],
          ),
          const SizedBox(height: Spacing.xl),
        ],
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(Spacing.lg),
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: Row(
            children: [
              ConsoleLogo(brand: brand, size: 40),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      coreReady
                          ? 'Motor ${game.coreName} pronto para executar'
                          : 'Motor ${game.coreName} será baixado ao iniciar',
                      style: AppTypography.title.copyWith(fontSize: 14.5),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Inicia automaticamente em tela cheia. Use ESC ou Start durante o jogo para abrir o menu rápido.',
                      style: AppTypography.caption.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Spacing.md),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(Spacing.lg),
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: Wrap(
            spacing: Spacing.md,
            runSpacing: Spacing.sm,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: Spacing.sm,
                runSpacing: Spacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Icon(
                    Icons.settings_applications_outlined,
                    size: 18,
                    color: AppColors.accent,
                  ),
                  Text(
                    'Configurações deste Jogo',
                    style: AppTypography.title.copyWith(fontSize: 14),
                  ),
                  StatusBadge(
                    label:
                        hasPerGameOverride ? 'Personalizado' : 'Usando Global',
                    variant: hasPerGameOverride
                        ? BadgeVariant.info
                        : BadgeVariant.neutral,
                  ),
                ],
              ),
              OutlinedButton.icon(
                onPressed: onOpenPerGameSettings,
                icon: const Icon(Icons.tune_rounded, size: 16),
                label: const Text('Configurar'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class GameDetailSavesTab extends StatelessWidget {
  final String Function(int slot) statePathForSlot;
  final String Function(int slot) thumbPathForSlot;
  final ValueChanged<int> onSelectSlot;
  final List<DiscoveredGameSave> gameSaves;
  final VoidCallback? onImportSave;
  final ValueChanged<DiscoveredGameSave>? onExportSave;
  final bool busy;

  const GameDetailSavesTab({
    super.key,
    required this.statePathForSlot,
    required this.thumbPathForSlot,
    required this.onSelectSlot,
    this.gameSaves = const <DiscoveredGameSave>[],
    this.onImportSave,
    this.onExportSave,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.sizeOf(context).width < 680;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(Spacing.lg),
          decoration: AppTheme.cardDecoration(radius: Radii.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: Spacing.md,
                runSpacing: Spacing.sm,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Importar & Exportar Saves do Jogo',
                        style: AppTypography.title.copyWith(fontSize: 14.5),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Aceita .srm, .sav, .mcr, .eep, .fla, .dsv ou .state (com backup automático).',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  if (onImportSave != null)
                    FilledButton.icon(
                      key: const ValueKey<String>('game-detail-import-save-btn'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        foregroundColor: AppColors.onAccent,
                      ),
                      onPressed: busy ? null : onImportSave,
                      icon: busy
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.onAccent,
                              ),
                            )
                          : const Icon(Icons.file_download_outlined, size: 17),
                      label: const Text('Importar Save'),
                    ),
                ],
              ),
              const SizedBox(height: Spacing.md),
              if (gameSaves.isEmpty)
                Text(
                  'Nenhum arquivo de save encontrado ainda para este jogo.',
                  style: AppTypography.caption.copyWith(
                    color: AppColors.textMuted,
                  ),
                )
              else
                Column(
                  children: [
                    for (final save in gameSaves) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: Spacing.xs),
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
                            Icon(
                              save.isSaveState
                                  ? Icons.bookmarks_outlined
                                  : Icons.save_outlined,
                              size: 16,
                              color: save.isSaveState
                                  ? AppColors.textMuted
                                  : AppColors.accent,
                            ),
                            const SizedBox(width: Spacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    save.fileName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.body.copyWith(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '${save.isSaveState ? 'Save State' : 'Save Interno'} · ${CloudSyncFormatters.formatBytes(save.sizeBytes)}',
                                    style: AppTypography.mono.copyWith(
                                      fontSize: 11,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (onExportSave != null)
                              OutlinedButton.icon(
                                key: ValueKey<String>(
                                  'game-detail-export-${save.fileName}',
                                ),
                                onPressed:
                                    busy ? null : () => onExportSave!(save),
                                icon: const Icon(
                                  Icons.file_upload_outlined,
                                  size: 15,
                                ),
                                label: const Text('Exportar'),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: Spacing.lg),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: isMobile ? 2 : 4,
            crossAxisSpacing: Spacing.md,
            mainAxisSpacing: Spacing.md,
            childAspectRatio: isMobile ? 1.35 : 1.45,
          ),
          itemCount: 4,
          itemBuilder: (context, i) {
            final slot = i + 1;
            final stateExists =
                !kIsWeb && File(statePathForSlot(slot)).existsSync();
            final thumbFile = File(thumbPathForSlot(slot));
            final thumbExists = !kIsWeb && thumbFile.existsSync();

            return InkWell(
              borderRadius: Radii.mdAll,
              onTap: () => onSelectSlot(slot),
              child: Container(
                padding: const EdgeInsets.all(Spacing.md),
                decoration: AppTheme.cardDecoration(
                  focused: stateExists,
                  radius: Radii.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Slot $slot',
                          style: AppTypography.title.copyWith(fontSize: 14),
                        ),
                        Icon(
                          stateExists
                              ? Icons.bookmark_added_rounded
                              : Icons.bookmark_border_rounded,
                          size: 16,
                          color: stateExists
                              ? AppColors.accent
                              : AppColors.textMuted,
                        ),
                      ],
                    ),
                    const SizedBox(height: Spacing.sm),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: Radii.xsAll,
                        child: thumbExists
                            ? Image.file(
                                thumbFile,
                                width: double.infinity,
                                fit: BoxFit.cover,
                              )
                            : Container(
                                width: double.infinity,
                                color: AppColors.surfaceAlt,
                                alignment: Alignment.center,
                                child: Text(
                                  stateExists ? 'Save salvo' : 'Vazio',
                                  style: AppTypography.caption.copyWith(
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class GameDetailAchievementsTab extends StatelessWidget {
  final bool raConnected;
  final bool loading;
  final String? error;
  final Map<String, dynamic>? summary;

  const GameDetailAchievementsTab({
    super.key,
    required this.raConnected,
    required this.loading,
    required this.error,
    required this.summary,
  });

  @override
  Widget build(BuildContext context) {
    if (!raConnected) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Spacing.xl),
        decoration: AppTheme.cardDecoration(radius: Radii.md),
        child: Text(
          'Conecte sua conta RetroAchievements em Ajustes para visualizar e desbloquear conquistas neste jogo.',
          style: AppTypography.body.copyWith(color: AppColors.textMuted),
        ),
      );
    }
    if (loading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(Spacing.xl),
          child: CircularProgressIndicator(color: AppColors.accent),
        ),
      );
    }
    if (error != null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Spacing.lg),
        decoration: AppTheme.cardDecoration(radius: Radii.md),
        child: Text(
          error!,
          style: AppTypography.body.copyWith(color: AppColors.textMuted),
        ),
      );
    }
    final list = (summary?['achievements'] as List<dynamic>?) ?? const [];
    if (list.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Spacing.xl),
        decoration: AppTheme.cardDecoration(radius: Radii.md),
        child: Text(
          'Nenhuma conquista encontrada para esta ROM.',
          style: AppTypography.body.copyWith(color: AppColors.textMuted),
        ),
      );
    }
    return Column(
      children: [
        for (final item in list.take(20).whereType<Map<String, dynamic>>())
          Container(
            margin: const EdgeInsets.only(bottom: Spacing.sm),
            padding: const EdgeInsets.all(Spacing.md),
            decoration: AppTheme.cardDecoration(radius: Radii.sm),
            child: Row(
              children: [
                Icon(
                  (item['unlocked'] == true)
                      ? Icons.emoji_events_rounded
                      : Icons.lock_outline_rounded,
                  size: 18,
                  color: (item['unlocked'] == true)
                      ? AppColors.accent
                      : AppColors.textMuted,
                ),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (item['title'] ?? '').toString(),
                        style: AppTypography.title.copyWith(fontSize: 13.5),
                      ),
                      if ((item['description'] ?? '').toString().isNotEmpty)
                        Text(
                          item['description'].toString(),
                          style: AppTypography.caption.copyWith(
                            color: AppColors.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
                Text(
                  '${item['points'] ?? 0} PTS',
                  style: AppTypography.mono.copyWith(
                    fontSize: 11,
                    color: AppColors.accent,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class GameDetailInfoTab extends StatelessWidget {
  final GameItem game;

  const GameDetailInfoTab({super.key, required this.game});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Spacing.lg),
      decoration: AppTheme.cardDecoration(radius: Radii.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _InfoLine(label: 'Sistema', value: game.system),
          const SizedBox(height: Spacing.sm),
          _InfoLine(label: 'Motor', value: '${game.coreName} (${game.coreId})'),
          const SizedBox(height: Spacing.sm),
          _InfoLine(label: 'Gênero', value: game.genre),
          const SizedBox(height: Spacing.sm),
          _InfoLine(label: 'Arquivo', value: game.romPath ?? '—'),
        ],
      ),
    );
  }
}

class _DetailTabPill extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _DetailTabPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_DetailTabPill> createState() => _DetailTabPillState();
}

class _DetailTabPillState extends State<_DetailTabPill> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: Radii.pillAll,
        onTap: widget.onTap,
        onFocusChange: (f) => setState(() => _focused = f),
        child: AnimatedContainer(
          duration: Motion.fast,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          decoration: BoxDecoration(
            color: widget.selected ? AppColors.surfaceAlt : Colors.transparent,
            borderRadius: Radii.pillAll,
            border: Border.all(
              color: _focused
                  ? AppColors.accent
                  : (widget.selected ? AppColors.border : Colors.transparent),
              width: _focused ? 1.6 : 1.0,
            ),
          ),
          child: Text(
            widget.label,
            style: AppTypography.mono.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: _focused
                  ? AppColors.accent
                  : (widget.selected ? AppColors.text : AppColors.textMuted),
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  final String label;
  final String value;

  const _InfoLine({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(
            label,
            style: AppTypography.caption.copyWith(color: AppColors.textMuted),
          ),
        ),
        Expanded(
          child: SelectableText(
            value,
            style: AppTypography.mono.copyWith(fontSize: 12),
          ),
        ),
      ],
    );
  }
}
