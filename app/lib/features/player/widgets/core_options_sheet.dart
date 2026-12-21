import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../core/bridge/native_bridge.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';

class _CoreOptionChoice {
  final String value;
  final String label;

  const _CoreOptionChoice({required this.value, required this.label});
}

class _CoreOptionItem {
  final String key;
  final String desc;
  final String? info;
  final String? category;
  final List<_CoreOptionChoice> values;
  final String defaultValue;
  String currentValue;

  _CoreOptionItem({
    required this.key,
    required this.desc,
    this.info,
    this.category,
    required this.values,
    required this.defaultValue,
    required this.currentValue,
  });

  bool get isBooleanPair {
    if (values.length != 2) return false;
    final lower = values.map((v) => v.value.trim().toLowerCase()).toSet();
    const pairs = <Set<String>>[
      {'enabled', 'disabled'},
      {'on', 'off'},
      {'true', 'false'},
      {'yes', 'no'},
    ];
    return pairs.any((pair) => pair.containsAll(lower));
  }

  String get _truthyValue {
    for (final v in values) {
      final l = v.value.trim().toLowerCase();
      if (l == 'enabled' || l == 'on' || l == 'true' || l == 'yes') {
        return v.value;
      }
    }
    return values.first.value;
  }

  String get _falsyValue {
    for (final v in values) {
      final l = v.value.trim().toLowerCase();
      if (l == 'disabled' || l == 'off' || l == 'false' || l == 'no') {
        return v.value;
      }
    }
    return values.last.value;
  }

  bool get boolValue =>
      currentValue.trim().toLowerCase() == _truthyValue.trim().toLowerCase();

  String valueForBool(bool enabled) => enabled ? _truthyValue : _falsyValue;
}

/// Modal dinâmico para editar opções Libretro (`RETRO_ENVIRONMENT_SET_VARIABLES` / v1 / v2).
class CoreOptionsSheet extends StatefulWidget {
  final String coreName;
  final String? Function()? optionsJsonLoader;
  final bool Function(String key, String value)? onSetCoreOption;

  const CoreOptionsSheet({
    super.key,
    required this.coreName,
    this.optionsJsonLoader,
    this.onSetCoreOption,
  });

  static Future<void> show(
    BuildContext context, {
    required String coreName,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CoreOptionsSheet(coreName: coreName),
    );
  }

  @override
  State<CoreOptionsSheet> createState() => _CoreOptionsSheetState();
}

class _CoreOptionsSheetState extends State<CoreOptionsSheet> {
  List<_CoreOptionItem> _options = <_CoreOptionItem>[];
  String? _statusNote;

  @override
  void initState() {
    super.initState();
    _loadOptions();
  }

  void _loadOptions() {
    final raw = widget.optionsJsonLoader != null
        ? widget.optionsJsonLoader!()
        : NativeBridge.instance.getCoreOptionsJson();
    final parsed = _parseOptionsJson(raw);
    setState(() {
      _options = parsed;
      _statusNote = null;
    });
  }

  static List<_CoreOptionItem> _parseOptionsJson(String? raw) {
    if (raw == null || raw.trim().isEmpty) return <_CoreOptionItem>[];
    try {
      final decoded = jsonDecode(raw);
      final List<dynamic> list;
      if (decoded is List<dynamic>) {
        list = decoded;
      } else if (decoded is Map<String, dynamic> &&
          decoded['options'] is List<dynamic>) {
        list = decoded['options'] as List<dynamic>;
      } else {
        return <_CoreOptionItem>[];
      }

      final items = <_CoreOptionItem>[];
      for (final entry in list.whereType<Map<String, dynamic>>()) {
        final key = (entry['key'] ?? '').toString().trim();
        if (key.isEmpty) continue;
        final desc = (entry['desc'] ?? key).toString().trim();
        final info = entry['info']?.toString().trim();
        final category = entry['category']?.toString().trim();

        final choices = <_CoreOptionChoice>[];
        final rawValues = entry['values'];
        if (rawValues is List) {
          for (final v in rawValues) {
            if (v is Map) {
              final val = (v['value'] ?? '').toString();
              final lbl = (v['label'] ?? val).toString();
              if (val.isNotEmpty) {
                choices.add(_CoreOptionChoice(value: val, label: lbl));
              }
            } else if (v != null) {
              final str = v.toString();
              if (str.isNotEmpty) {
                choices.add(_CoreOptionChoice(value: str, label: str));
              }
            }
          }
        }
        if (choices.isEmpty) continue;

        final defaultVal = (entry['default_value'] ??
                entry['defaultValue'] ??
                choices.first.value)
            .toString();
        var currentVal = (entry['current_value'] ??
                entry['currentValue'] ??
                defaultVal)
            .toString();
        if (!choices.any((c) => c.value == currentVal)) {
          currentVal = choices.first.value;
        }

        items.add(
          _CoreOptionItem(
            key: key,
            desc: desc.isEmpty ? key : desc,
            info: (info != null && info.isNotEmpty) ? info : null,
            category:
                (category != null && category.isNotEmpty) ? category : null,
            values: choices,
            defaultValue: choices.any((c) => c.value == defaultVal)
                ? defaultVal
                : choices.first.value,
            currentValue: currentVal,
          ),
        );
      }
      return items;
    } catch (_) {
      return <_CoreOptionItem>[];
    }
  }

  void _updateOption(_CoreOptionItem opt, String value) {
    final setter =
        widget.onSetCoreOption ?? NativeBridge.instance.setCoreOption;
    final ok = setter(opt.key, value);
    setState(() {
      opt.currentValue = value;
      _statusNote = ok
          ? 'Opção "${opt.desc}" atualizada.'
          : 'Opção salva localmente (motor inativo).';
    });
  }

  void _restoreDefaults() {
    final setter =
        widget.onSetCoreOption ?? NativeBridge.instance.setCoreOption;
    for (final opt in _options) {
      setter(opt.key, opt.defaultValue);
      opt.currentValue = opt.defaultValue;
    }
    setState(() {
      _statusNote = 'Padrões do motor restaurados.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.sizeOf(context).height * 0.85;
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 620, maxHeight: maxH),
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
                        Icons.tune_rounded,
                        color: AppColors.accent,
                        size: 20,
                      ),
                      const SizedBox(width: Spacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Opções do Motor',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.title,
                            ),
                            Text(
                              widget.coreName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.caption,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Recarregar',
                        onPressed: _loadOptions,
                        icon: const Icon(
                          Icons.refresh_rounded,
                          size: 18,
                          color: AppColors.textMuted,
                        ),
                      ),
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
                if (_statusNote != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: Spacing.lg,
                      vertical: Spacing.xs,
                    ),
                    color: AppColors.accentSoft.withValues(alpha: 0.55),
                    child: Text(
                      _statusNote!,
                      style: AppTypography.caption.copyWith(
                        color: AppColors.accentBright,
                      ),
                    ),
                  ),
                Flexible(
                  child: _options.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(Spacing.xl),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.settings_suggest_outlined,
                                size: 36,
                                color: AppColors.textMuted,
                              ),
                              const SizedBox(height: Spacing.sm),
                              Text(
                                'Nenhuma opção dinâmica disponível',
                                textAlign: TextAlign.center,
                                style: AppTypography.title.copyWith(
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: Spacing.xs),
                              Text(
                                'Este motor não expôs variáveis Libretro nesta sessão ou ainda não foi iniciado.',
                                textAlign: TextAlign.center,
                                style: AppTypography.caption,
                              ),
                            ],
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.all(Spacing.lg),
                          itemCount: _options.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: Spacing.sm),
                          itemBuilder: (context, index) =>
                              _buildOptionTile(_options[index]),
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
                        onPressed: _options.isEmpty ? null : _restoreDefaults,
                        icon: const Icon(Icons.restore_rounded, size: 16),
                        label: const Text('Restaurar Padrões do Motor'),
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

  Widget _buildOptionTile(_CoreOptionItem opt) {
    final isModified = opt.currentValue != opt.defaultValue;
    return Container(
      padding: const EdgeInsets.all(Spacing.md),
      decoration: AppTheme.cardDecoration(
        focused: isModified,
        radius: Radii.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (opt.category != null) ...[
            Text(
              opt.category!.toUpperCase(),
              style: AppTypography.label.copyWith(
                fontSize: 9.5,
                color: AppColors.accent,
              ),
            ),
            const SizedBox(height: 2),
          ],
          if (opt.isBooleanPair)
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        opt.desc,
                        style: AppTypography.title.copyWith(fontSize: 13.5),
                      ),
                      if (opt.info != null) ...[
                        const SizedBox(height: 2),
                        Text(opt.info!, style: AppTypography.caption),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: Spacing.sm),
                Switch(
                  value: opt.boolValue,
                  activeThumbColor: AppColors.accent,
                  onChanged: (v) => _updateOption(opt, opt.valueForBool(v)),
                ),
              ],
            )
          else ...[
            Text(
              opt.desc,
              style: AppTypography.title.copyWith(fontSize: 13.5),
            ),
            if (opt.info != null) ...[
              const SizedBox(height: 2),
              Text(opt.info!, style: AppTypography.caption),
            ],
            const SizedBox(height: Spacing.sm),
            DropdownButtonFormField<String>(
              initialValue: opt.currentValue,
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
              items: [
                for (final choice in opt.values)
                  DropdownMenuItem<String>(
                    value: choice.value,
                    child: Text(
                      choice.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.body.copyWith(fontSize: 13),
                    ),
                  ),
              ],
              onChanged: (val) {
                if (val == null) return;
                _updateOption(opt, val);
              },
            ),
          ],
        ],
      ),
    );
  }
}
