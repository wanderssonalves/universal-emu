import 'package:flutter/material.dart';

import '../../core/bridge/native_bridge.dart';
import '../../core/profile/player_profile.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/console_branding.dart';
import '../../core/theme/tokens.dart';

class SaveStateSlot {
  final int index;
  final bool occupied;
  final String? updatedAt;

  const SaveStateSlot({
    required this.index,
    required this.occupied,
    this.updatedAt,
  });
}

class GameDetailSheet extends StatefulWidget {
  final String title;
  final String system;
  final String rawSystem;
  final String? coreId;
  final String coreName;
  final String? romPath;
  final List<String> discs;
  final List<SaveStateSlot> saveSlots;
  final void Function(int selectedDiscIndex, int? selectedSaveSlot) onPlay;

  const GameDetailSheet({
    super.key,
    required this.title,
    required this.system,
    this.rawSystem = '',
    this.coreId,
    required this.coreName,
    this.romPath,
    required this.onPlay,
    this.discs = const <String>['Disco 1'],
    this.saveSlots = const <SaveStateSlot>[
      SaveStateSlot(index: 1, occupied: true, updatedAt: 'Hoje, 14:20'),
      SaveStateSlot(index: 2, occupied: false),
      SaveStateSlot(index: 3, occupied: false),
      SaveStateSlot(index: 4, occupied: false),
    ],
  });

  @override
  State<GameDetailSheet> createState() => _GameDetailSheetState();
}

class _GameDetailSheetState extends State<GameDetailSheet> {
  int _selectedDiscIndex = 0;
  int? _selectedSaveSlot;
  bool _loadingRa = false;
  Map<String, dynamic>? _raSummary;
  String? _raError;

  @override
  void initState() {
    super.initState();
    if (PlayerProfileStore.instance.raConnected &&
        widget.romPath != null &&
        widget.rawSystem.isNotEmpty) {
      _loadAchievements();
    }
  }

  Future<void> _loadAchievements() async {
    if (widget.romPath == null || widget.rawSystem.isEmpty) return;
    setState(() {
      _loadingRa = true;
      _raError = null;
    });
    final res = await NativeBridge.instance.raPreviewGame(
      widget.rawSystem,
      widget.romPath!,
    );
    if (!mounted) return;
    setState(() {
      _loadingRa = false;
      _raSummary = res.summary;
      _raError = res.error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final hasMultipleDiscs = widget.discs.length > 1;
    final brand =
        widget.coreId != null ? ConsoleBranding.of(widget.coreId!) : null;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Spacing.xl,
          Spacing.md,
          Spacing.xl,
          Spacing.xl,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: Spacing.lg),
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: Radii.pillAll,
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                    width: 56,
                    height: 68,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceAlt,
                      borderRadius: Radii.smAll,
                      border: Border.all(
                        color: brand != null
                            ? brand.primary.withValues(alpha: 0.65)
                            : AppColors.border,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: brand != null
                        ? ConsoleLogo(brand: brand, size: 36)
                        : const Icon(
                            Icons.videogame_asset_outlined,
                            size: 26,
                            color: AppColors.textMuted,
                          ),
                  ),
                  const SizedBox(width: Spacing.md + 2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: AppTypography.h3.copyWith(fontSize: 20),
                        ),
                        const SizedBox(height: Spacing.xs),
                        Text(
                          '${widget.system} • Core ${widget.coreName}',
                          style: AppTypography.mono.copyWith(fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (hasMultipleDiscs) ...[
                const SizedBox(height: Spacing.xl),
                Text(
                  'Selecionar disco',
                  style: AppTypography.title.copyWith(fontSize: 14),
                ),
                const SizedBox(height: Spacing.sm),
                Wrap(
                  spacing: Spacing.sm,
                  runSpacing: Spacing.sm,
                  children: [
                    for (int i = 0; i < widget.discs.length; i++)
                      _ArchiveChoiceChip(
                        label: widget.discs[i],
                        selected: _selectedDiscIndex == i,
                        onTap: () => setState(() => _selectedDiscIndex = i),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: Spacing.xl),
              Text(
                'Slots de Save State',
                style: AppTypography.title.copyWith(fontSize: 14),
              ),
              const SizedBox(height: Spacing.sm),
              Wrap(
                spacing: Spacing.sm,
                runSpacing: Spacing.sm,
                children: [
                  _ArchiveChoiceChip(
                    label: 'Início normal',
                    selected: _selectedSaveSlot == null,
                    onTap: () => setState(() => _selectedSaveSlot = null),
                  ),
                  for (final slot in widget.saveSlots)
                    _ArchiveChoiceChip(
                      label: slot.occupied
                          ? 'Slot ${slot.index} (${slot.updatedAt ?? 'Salvo'})'
                          : 'Slot ${slot.index} (Vazio)',
                      selected: _selectedSaveSlot == slot.index,
                      enabled: slot.occupied,
                      onTap: slot.occupied
                          ? () => setState(() => _selectedSaveSlot = slot.index)
                          : null,
                    ),
                ],
              ),
              const SizedBox(height: Spacing.xl),
              FilledButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onPlay(_selectedDiscIndex, _selectedSaveSlot);
                },
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(
                  _selectedSaveSlot != null
                      ? 'Jogar (Carregar Slot $_selectedSaveSlot)'
                      : 'Jogar',
                ),
              ),
              if (widget.romPath != null) ...[
                const SizedBox(height: Spacing.xl),
                Container(
                  padding: const EdgeInsets.all(Spacing.md + 2),
                  decoration: AppTheme.cardDecoration(
                    radius: Radii.md,
                    backgroundColor: AppColors.surfaceAlt,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.emoji_events_outlined,
                            size: 18,
                            color: AppColors.accent,
                          ),
                          const SizedBox(width: Spacing.sm),
                          Text(
                            'Conquistas RetroAchievements',
                            style: AppTypography.title.copyWith(fontSize: 14),
                          ),
                          const Spacer(),
                          if (_raSummary != null)
                            Text(
                              '${_raSummary!['unlockedAchievements']}/${_raSummary!['totalAchievements']} • ${_raSummary!['pointsUnlocked']}/${_raSummary!['pointsAvailable']} pts',
                              style: AppTypography.mono.copyWith(
                                fontSize: 11.5,
                                color: AppColors.accent,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: Spacing.sm),
                      if (!PlayerProfileStore.instance.raConnected)
                        const Text(
                          'Conecte sua conta RetroAchievements em Ajustes para ver e desbloquear conquistas.',
                          style: AppTypography.caption,
                        )
                      else if (_loadingRa)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: Spacing.md),
                          child: Center(
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      else if (_raError != null)
                        Text(
                          _raError!,
                          style: AppTypography.caption,
                        )
                      else if (_raSummary != null)
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 210),
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount:
                                ((_raSummary!['achievements'] as List<dynamic>?) ??
                                        const [])
                                    .length,
                            separatorBuilder: (_, __) => const Divider(
                              height: Spacing.sm + 2,
                              color: AppColors.borderSubtle,
                            ),
                            itemBuilder: (_, i) {
                              final a = ((_raSummary!['achievements']
                                  as List<dynamic>)[i]) as Map<String, dynamic>;
                              final unlocked = (a['unlocked'] as bool?) ?? false;
                              return Row(
                                children: [
                                  Icon(
                                    unlocked
                                        ? Icons.emoji_events_rounded
                                        : Icons.lock_outline_rounded,
                                    size: 18,
                                    color: unlocked
                                        ? AppColors.accent
                                        : AppColors.textDisabled,
                                  ),
                                  const SizedBox(width: Spacing.sm),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          (a['title'] as String?) ?? '',
                                          style: AppTypography.body.copyWith(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: unlocked
                                                ? AppColors.text
                                                : AppColors.textMuted,
                                          ),
                                        ),
                                        Text(
                                          (a['description'] as String?) ?? '',
                                          style: AppTypography.caption.copyWith(
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    '${a['points']} pts',
                                    style: AppTypography.mono.copyWith(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: unlocked
                                          ? AppColors.success
                                          : AppColors.textDisabled,
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ArchiveChoiceChip extends StatefulWidget {
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback? onTap;

  const _ArchiveChoiceChip({
    required this.label,
    required this.selected,
    this.enabled = true,
    this.onTap,
  });

  @override
  State<_ArchiveChoiceChip> createState() => _ArchiveChoiceChipState();
}

class _ArchiveChoiceChipState extends State<_ArchiveChoiceChip> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      enabled: widget.enabled,
      onShowHoverHighlight: (v) => setState(() => _hovered = v),
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap?.call();
            return null;
          },
        ),
      },
      child: MouseRegion(
        cursor: widget.enabled
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        child: GestureDetector(
          onTap: widget.enabled ? widget.onTap : null,
          child: AnimatedContainer(
            duration: Motion.fast,
            curve: Motion.standard,
            padding: const EdgeInsets.symmetric(
              horizontal: Spacing.md,
              vertical: Spacing.sm,
            ),
            decoration: BoxDecoration(
              color: !widget.enabled
                  ? AppColors.surface
                  : (widget.selected
                      ? AppColors.accentSoft
                      : (_hovered || _focused
                          ? AppColors.surfaceAlt
                          : AppColors.surface)),
              borderRadius: Radii.smAll,
              border: Border.all(
                color: _focused
                    ? AppColors.accent
                    : (widget.selected
                        ? AppColors.accent.withValues(alpha: 0.7)
                        : AppColors.border),
                width: _focused ? 2 : 1,
              ),
              boxShadow: _focused ? AppTheme.focusRing() : null,
            ),
            child: Text(
              widget.label,
              style: AppTypography.mono.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: !widget.enabled
                    ? AppColors.textDisabled
                    : (widget.selected ? AppColors.accent : AppColors.text),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
