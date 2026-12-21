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
          _buildTouchControlsPrefsCard(),
          const SizedBox(height: Spacing.md),
          _buildBindingProfileCard(),
          const SizedBox(height: Spacing.md),
          RyujinxControllerConfig(
            key: ValueKey(
              'ctrl_${_selectedBindingProfile}_$_bindingProfileVersion',
            ),
            initialBindings: _activeProfileBindings(),
            onSaveBindings: (updated) async {
              if (_selectedBindingProfile ==
                  ConsoleBindingsResolver.globalProfileId) {
                _updateState(() => _bindings = Map<String, String>.from(updated));
              } else {
                final overrides = ConsoleBindingsResolver.computeOverrides(
                  edited: updated,
                  globalBindings: _bindings,
                  defaults: _SettingsScreenState._defaultBindings,
                );
                _updateState(() {
                  if (overrides.isEmpty) {
                    _consoleBindings = ConsoleBindingsResolver.clearOverrides(
                      _consoleBindings,
                      _selectedBindingProfile,
                    );
                  } else {
                    _consoleBindings = <String, Map<String, String>>{
                      ..._consoleBindings,
                      _selectedBindingProfile: overrides,
                    };
                  }
                });
              }
              await _saveSettings();
            },
          ),
        ],
      ),
    );
  }

  Map<String, String> _activeProfileBindings() {
    if (_selectedBindingProfile == ConsoleBindingsResolver.globalProfileId) {
      return Map<String, String>.from(_bindings);
    }
    return ConsoleBindingsResolver.resolve(
      coreId: _selectedBindingProfile,
      globalBindings: _bindings,
      consoleBindings: _consoleBindings,
      defaults: _SettingsScreenState._defaultBindings,
    );
  }

  Widget _buildTouchControlsPrefsCard() {
    return Container(
      padding: const EdgeInsets.all(Spacing.lg),
      decoration: AppTheme.cardDecoration(radius: Radii.md),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: Spacing.sm,
              runSpacing: Spacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Icon(
                  Icons.touch_app_rounded,
                  size: 18,
                  color: AppColors.accent,
                ),
                Text(
                  'Controles Virtuais & Feedback Tátil',
                  style: AppTypography.title.copyWith(color: AppColors.text),
                ),
              ],
            ),
            const SizedBox(height: Spacing.xs),
            SwitchListTile(
              key: const ValueKey('toggle-touch-haptics'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Vibração tátil nos botões virtuais'),
              subtitle: Text(
                'Aplica feedback tátil ao tocar no D-Pad, botões de ação, ombros e atalhos na tela.',
                style:
                    AppTypography.caption.copyWith(color: AppColors.textMuted),
              ),
              value: _touchHapticsEnabled,
              onChanged: (v) async {
                _updateState(() => _touchHapticsEnabled = v);
                await _saveSettings();
              },
            ),
            const Divider(
              height: Spacing.md,
              color: AppColors.borderSubtle,
            ),
            SwitchListTile(
              key: const ValueKey('toggle-auto-hide-touch'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Ocultar controles virtuais com controle físico'),
              subtitle: Text(
                'Esconde os botões virtuais automaticamente quando um gamepad USB/Bluetooth estiver conectado.',
                style:
                    AppTypography.caption.copyWith(color: AppColors.textMuted),
              ),
              value: _hideTouchWithGamepad,
              onChanged: (v) async {
                _updateState(() => _hideTouchWithGamepad = v);
                await _saveSettings();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBindingProfileCard() {
    final isGlobal =
        _selectedBindingProfile == ConsoleBindingsResolver.globalProfileId;
    final hasOverrides = ConsoleBindingsResolver.hasOverrides(
      _consoleBindings,
      _selectedBindingProfile,
    );

    final dropdown = DropdownButtonFormField<String>(
      key: const ValueKey('binding-profile-dropdown'),
      initialValue: _selectedBindingProfile,
      isExpanded: true,
      dropdownColor: AppColors.surface,
      decoration: InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: Spacing.md,
          vertical: Spacing.sm,
        ),
        filled: true,
        fillColor: AppColors.surfaceAlt,
        border: OutlineInputBorder(
          borderRadius: Radii.smAll,
          borderSide: const BorderSide(color: AppColors.borderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: Radii.smAll,
          borderSide: const BorderSide(color: AppColors.borderSubtle),
        ),
      ),
      items: [
        for (final profile in ConsoleBindingsResolver.supportedProfiles)
          DropdownMenuItem<String>(
            value: profile.coreId,
            child: Text(
              profile.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.body.copyWith(
                fontSize: 13,
                color: AppColors.text,
              ),
            ),
          ),
      ],
      onChanged: (value) {
        if (value == null || value == _selectedBindingProfile) return;
        _updateState(() {
          _selectedBindingProfile = value;
          _bindingProfileVersion++;
        });
      },
    );

    final restoreButton = OutlinedButton.icon(
      key: const ValueKey('restore-global-bindings-button'),
      onPressed: hasOverrides
          ? () async {
              _updateState(() {
                _consoleBindings = ConsoleBindingsResolver.clearOverrides(
                  _consoleBindings,
                  _selectedBindingProfile,
                );
                _bindingProfileVersion++;
              });
              await _saveSettings();
            }
          : null,
      icon: const Icon(Icons.restore_rounded, size: 16),
      label: const Text('Restaurar para Global'),
    );

    return Container(
      padding: const EdgeInsets.all(Spacing.lg),
      decoration: AppTheme.cardDecoration(radius: Radii.md),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 480;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: Spacing.sm,
                runSpacing: Spacing.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Icon(
                    Icons.tune_rounded,
                    size: 18,
                    color: AppColors.accent,
                  ),
                  Text(
                    'Perfil de Mapeamento',
                    style: AppTypography.title.copyWith(color: AppColors.text),
                  ),
                  StatusBadge(
                    label: isGlobal
                        ? 'Global'
                        : (hasOverrides ? 'Personalizado' : 'Herdando Global'),
                    variant: hasOverrides
                        ? BadgeVariant.info
                        : BadgeVariant.neutral,
                  ),
                ],
              ),
              const SizedBox(height: Spacing.xs),
              Text(
                isGlobal
                    ? 'Define o mapeamento padrão usado por todos os consoles sem perfil próprio.'
                    : 'Sobrescreve apenas os botões alterados para este console; os demais herdam o Global.',
                style: AppTypography.caption.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: Spacing.md),
              if (narrow) ...[
                dropdown,
                const SizedBox(height: Spacing.sm),
                SizedBox(width: double.infinity, child: restoreButton),
              ] else
                Row(
                  children: [
                    Expanded(child: dropdown),
                    const SizedBox(width: Spacing.md),
                    restoreButton,
                  ],
                ),
            ],
          );
        },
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
