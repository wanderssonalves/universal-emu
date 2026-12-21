import 'package:flutter/material.dart';

import '../../../core/settings/per_game_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/status_badge.dart';

/// Modal "Configurações deste Jogo" para editar overrides de `aspectMode`,
/// `shaderPreset` e `rewindEnabled` com fallback para configuração global.
class PerGameSettingsSheet extends StatefulWidget {
  final String gameId;
  final String gameTitle;
  final PerGameSettingsStore? store;
  final ValueChanged<PerGameOverride?>? onChanged;

  const PerGameSettingsSheet({
    super.key,
    required this.gameId,
    required this.gameTitle,
    this.store,
    this.onChanged,
  });

  static Future<void> show(
    BuildContext context, {
    required String gameId,
    required String gameTitle,
    PerGameSettingsStore? store,
    ValueChanged<PerGameOverride?>? onChanged,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PerGameSettingsSheet(
        gameId: gameId,
        gameTitle: gameTitle,
        store: store,
        onChanged: onChanged,
      ),
    );
  }

  @override
  State<PerGameSettingsSheet> createState() => _PerGameSettingsSheetState();
}

class _PerGameSettingsSheetState extends State<PerGameSettingsSheet> {
  static const String _globalSentinel = '__global__';

  PerGameOverride _override = const PerGameOverride();
  bool _loading = true;

  PerGameSettingsStore get _store =>
      widget.store ?? PerGameSettingsStore.instance;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    if (!_store.isLoaded) {
      await _store.load();
    }
    if (!mounted) return;
    setState(() {
      _override = _store.getOverride(widget.gameId) ?? const PerGameOverride();
      _loading = false;
    });
  }

  Future<void> _saveOverride(PerGameOverride next) async {
    setState(() => _override = next);
    await _store.setOverride(widget.gameId, next);
    widget.onChanged?.call(next.hasOverrides ? next : null);
  }

  Future<void> _clearAll() async {
    setState(() => _override = const PerGameOverride());
    await _store.clearOverride(widget.gameId);
    widget.onChanged?.call(null);
  }

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.sizeOf(context).height * 0.85;
    final hasCustom = _override.hasOverrides;

    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 560, maxHeight: maxH),
          child: Container(
            margin: const EdgeInsets.all(Spacing.md),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: Radii.mdAll,
              border: Border.all(color: AppColors.border),
              boxShadow: Elevation.level3,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Spacing.lg,
                    Spacing.md,
                    Spacing.sm,
                    Spacing.sm,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.settings_applications_outlined,
                        color: AppColors.accent,
                        size: 20,
                      ),
                      const SizedBox(width: Spacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Configurações deste Jogo',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.title,
                            ),
                            Text(
                              widget.gameTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.caption,
                            ),
                          ],
                        ),
                      ),
                      StatusBadge(
                        label: hasCustom ? 'Personalizado' : 'Usando Global',
                        variant: hasCustom
                            ? BadgeVariant.info
                            : BadgeVariant.neutral,
                      ),
                      const SizedBox(width: Spacing.xs),
                      IconButton(
                        tooltip: 'Fechar',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: AppColors.borderSubtle),
                Flexible(
                  child: _loading
                      ? const Padding(
                          padding: EdgeInsets.all(Spacing.xl),
                          child: Center(
                            child: CircularProgressIndicator(
                              color: AppColors.accent,
                            ),
                          ),
                        )
                      : ListView(
                          shrinkWrap: true,
                          padding: const EdgeInsets.all(Spacing.lg),
                          children: [
                            Text(
                              'Os ajustes definidos aqui têm prioridade sobre o perfil do console e as configurações globais.',
                              style: AppTypography.caption,
                            ),
                            const SizedBox(height: Spacing.md),
                            _buildDropdownCard(
                              title: 'Proporção de Tela (Aspect Ratio)',
                              value: _override.aspectMode ?? _globalSentinel,
                              items: const [
                                DropdownMenuItem(
                                  value: _globalSentinel,
                                  child: Text('Usar Global (Padrão)'),
                                ),
                                DropdownMenuItem(
                                  value: 'original',
                                  child: Text('Original (4:3)'),
                                ),
                                DropdownMenuItem(
                                  value: 'widescreen',
                                  child: Text('Widescreen (16:9)'),
                                ),
                                DropdownMenuItem(
                                  value: 'pixelPerfect',
                                  child: Text('Pixel Perfect'),
                                ),
                              ],
                              onChanged: (v) {
                                if (v == null) return;
                                final next = v == _globalSentinel
                                    ? _override.copyWith(clearAspectMode: true)
                                    : _override.copyWith(aspectMode: v);
                                _saveOverride(next);
                              },
                            ),
                            const SizedBox(height: Spacing.sm),
                            _buildDropdownCard(
                              title: 'Shader / Filtro Visual',
                              value: _override.shaderPreset ?? _globalSentinel,
                              items: const [
                                DropdownMenuItem(
                                  value: _globalSentinel,
                                  child: Text('Usar Global (Padrão)'),
                                ),
                                DropdownMenuItem(
                                  value: 'crisp',
                                  child: Text('Nítido (Nearest)'),
                                ),
                                DropdownMenuItem(
                                  value: 'crtScanlines',
                                  child: Text('CRT Scanlines'),
                                ),
                                DropdownMenuItem(
                                  value: 'lcdGrid',
                                  child: Text('LCD Grid'),
                                ),
                              ],
                              onChanged: (v) {
                                if (v == null) return;
                                final next = v == _globalSentinel
                                    ? _override.copyWith(
                                        clearShaderPreset: true,
                                      )
                                    : _override.copyWith(shaderPreset: v);
                                _saveOverride(next);
                              },
                            ),
                            const SizedBox(height: Spacing.sm),
                            _buildDropdownCard(
                              title: 'Rebobinar (Rewind)',
                              value: _override.rewindEnabled == null
                                  ? _globalSentinel
                                  : (_override.rewindEnabled!
                                      ? 'enabled'
                                      : 'disabled'),
                              items: const [
                                DropdownMenuItem(
                                  value: _globalSentinel,
                                  child: Text('Usar Global (Padrão)'),
                                ),
                                DropdownMenuItem(
                                  value: 'enabled',
                                  child: Text('Ativado'),
                                ),
                                DropdownMenuItem(
                                  value: 'disabled',
                                  child: Text('Desativado'),
                                ),
                              ],
                              onChanged: (v) {
                                if (v == null) return;
                                final next = v == _globalSentinel
                                    ? _override.copyWith(
                                        clearRewindEnabled: true,
                                      )
                                    : _override.copyWith(
                                        rewindEnabled: v == 'enabled',
                                      );
                                _saveOverride(next);
                              },
                            ),
                          ],
                        ),
                ),
                const Divider(height: 1, color: AppColors.borderSubtle),
                Padding(
                  padding: const EdgeInsets.all(Spacing.md),
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: Spacing.sm,
                    runSpacing: Spacing.sm,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: hasCustom
                              ? AppColors.danger
                              : AppColors.textDisabled,
                          side: BorderSide(
                            color: hasCustom
                                ? AppColors.danger.withValues(alpha: 0.7)
                                : AppColors.border,
                          ),
                        ),
                        onPressed: hasCustom ? _clearAll : null,
                        icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                        label: const Text('Limpar Overrides do Jogo'),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          foregroundColor: AppColors.onAccent,
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Concluir'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDropdownCard({
    required String title,
    required String value,
    required List<DropdownMenuItem<String>> items,
    required ValueChanged<String?> onChanged,
  }) {
    final isCustom = value != _globalSentinel;
    return Container(
      padding: const EdgeInsets.all(Spacing.md),
      decoration: AppTheme.cardDecoration(
        focused: isCustom,
        radius: Radii.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: AppTypography.title.copyWith(fontSize: 13.5),
                ),
              ),
              if (isCustom)
                Text(
                  'OVERRIDE',
                  style: AppTypography.label.copyWith(
                    fontSize: 9.5,
                    color: AppColors.accent,
                  ),
                ),
            ],
          ),
          const SizedBox(height: Spacing.sm),
          DropdownButtonFormField<String>(
            initialValue: value,
            isExpanded: true,
            dropdownColor: AppColors.surfaceAlt,
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: AppColors.bg,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: Spacing.md,
                vertical: Spacing.sm,
              ),
              border: OutlineInputBorder(
                borderRadius: Radii.smAll,
                borderSide: const BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: Radii.smAll,
                borderSide: const BorderSide(color: AppColors.border),
              ),
            ),
            items: items,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
