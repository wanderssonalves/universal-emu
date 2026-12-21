part of '../settings_screen.dart';

extension _SettingsControlsTab on _SettingsScreenState {
  Widget _buildControlsTab() {
    final gamepadActive = NativeBridge.instance.pollUiGamepad() != 0;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(Spacing.lg),
            decoration: AppTheme.cardDecoration(radius: Radii.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: Spacing.sm,
                  runSpacing: Spacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Icon(
                      Icons.groups_outlined,
                      size: 20,
                      color: AppColors.accent,
                    ),
                    Text(
                      'Multiplayer & Controles Locais (Local Pads)',
                      style:
                          AppTypography.title.copyWith(color: AppColors.text),
                    ),
                    StatusBadge(
                      label: gamepadActive
                          ? 'Gamepad XInput ativo'
                          : 'Teclado + XInput pronto',
                      variant: gamepadActive
                          ? BadgeVariant.success
                          : BadgeVariant.neutral,
                    ),
                  ],
                ),
                const SizedBox(height: Spacing.xs),
                Text(
                  'Até 4 jogadores locais via XInput (Xbox/DualSense via DS4Windows) e teclado no Jogador 1.',
                  style: AppTypography.caption
                      .copyWith(color: AppColors.textMuted),
                ),
                const SizedBox(height: Spacing.md),
                const Wrap(
                  spacing: Spacing.sm,
                  runSpacing: Spacing.sm,
                  children: [
                    _LocalPadChip(
                      slot: 'P1',
                      device: 'Teclado + XInput 0',
                      active: true,
                    ),
                    _LocalPadChip(
                      slot: 'P2',
                      device: 'XInput 1 (Automático)',
                      active: false,
                    ),
                    _LocalPadChip(
                      slot: 'P3',
                      device: 'XInput 2 (Automático)',
                      active: false,
                    ),
                    _LocalPadChip(
                      slot: 'P4',
                      device: 'XInput 3 (Automático)',
                      active: false,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: Spacing.md),
          RyujinxControllerConfig(
            initialBindings: _bindings,
            onSaveBindings: (updated) async {
              _updateState(() => _bindings = updated);
              await _saveSettings();
            },
          ),
        ],
      ),
    );
  }
}

class _LocalPadChip extends StatelessWidget {
  final String slot;
  final String device;
  final bool active;

  const _LocalPadChip({
    required this.slot,
    required this.device,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Spacing.md,
        vertical: Spacing.xs,
      ),
      decoration: BoxDecoration(
        color: active ? AppColors.accentSoft : AppColors.surfaceAlt,
        borderRadius: Radii.smAll,
        border: Border.all(
          color: active ? AppColors.accent : AppColors.borderSubtle,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            slot,
            style: AppTypography.mono.copyWith(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: active ? AppColors.accent : AppColors.textMuted,
            ),
          ),
          const SizedBox(width: Spacing.xs),
          Flexible(
            child: Text(
              device,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.caption.copyWith(
                color: active ? AppColors.text : AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
