import 'package:flutter/material.dart';

import '../../../core/bridge/native_bridge.dart';
import '../../../core/profile/player_profile.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';
import '../cheats_manager.dart';

/// Modal de gerenciamento de Cheats (`.cht` + edição manual) com bloqueio RA Hardcore.
class CheatsSheet extends StatefulWidget {
  final String gameSlug;
  final String gameTitle;
  final CheatsManager? manager;
  final bool? hardcoreOverride;
  final Future<String?> Function()? onPickChtFile;

  const CheatsSheet({
    super.key,
    required this.gameSlug,
    required this.gameTitle,
    this.manager,
    this.hardcoreOverride,
    this.onPickChtFile,
  });

  static Future<void> show(
    BuildContext context, {
    required String gameSlug,
    required String gameTitle,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CheatsSheet(
        gameSlug: gameSlug,
        gameTitle: gameTitle,
      ),
    );
  }

  @override
  State<CheatsSheet> createState() => _CheatsSheetState();
}

class _CheatsSheetState extends State<CheatsSheet> {
  List<CheatEntry> _cheats = <CheatEntry>[];
  bool _loading = true;
  bool _nativeHardcoreLocked = false;
  String? _feedback;

  CheatsManager get _manager => widget.manager ?? CheatsManager.instance;

  bool get _isHardcoreLocked {
    if (widget.hardcoreOverride != null) {
      return widget.hardcoreOverride! || _nativeHardcoreLocked;
    }
    return (PlayerProfileStore.instance.raConnected &&
            PlayerProfileStore.instance.raHardcore) ||
        _nativeHardcoreLocked;
  }

  @override
  void initState() {
    super.initState();
    _loadCheats();
  }

  Future<void> _loadCheats() async {
    final loaded = await _manager.loadCheats(widget.gameSlug);
    if (!mounted) return;
    setState(() {
      _cheats = List<CheatEntry>.from(loaded);
      _loading = false;
    });
  }

  Future<void> _persistAndApply({bool applyNative = true}) async {
    final reindexed = <CheatEntry>[
      for (var i = 0; i < _cheats.length; i++) _cheats[i].copyWith(index: i),
    ];
    await _manager.saveCheats(widget.gameSlug, reindexed);
    var feedback = 'Lista de cheats salva.';
    if (applyNative && !_isHardcoreLocked) {
      final res = _manager.applyAll(reindexed);
      if (res.hardcoreLocked) {
        _nativeHardcoreLocked = true;
        feedback =
            'Bloqueado pelo modo RetroAchievements Hardcore. Nenhum cheat foi ativado.';
      } else {
        final activeCount = reindexed.where((c) => c.enabled).length;
        feedback = activeCount > 0
            ? '$activeCount cheat(s) ativo(s) aplicado(s).'
            : 'Cheats atualizados (nenhum ativo).';
      }
    }
    if (!mounted) return;
    setState(() {
      _cheats = reindexed;
      _feedback = feedback;
    });
  }

  Future<void> _importCht() async {
    final path = widget.onPickChtFile != null
        ? await widget.onPickChtFile!()
        : await NativeBridge.instance.pickSingleFile(
            title: 'Importar arquivo de cheats (.cht)',
          );
    if (path == null || path.trim().isEmpty || !mounted) return;
    final imported = await _manager.importChtFile(
      widget.gameSlug,
      path,
      merge: true,
    );
    if (!mounted) return;
    final sanitized = _isHardcoreLocked
        ? imported.map((c) => c.copyWith(enabled: false)).toList()
        : imported;
    setState(() {
      _cheats = sanitized;
      _feedback = 'Arquivo .cht importado (${sanitized.length} cheat(s) no total).';
    });
    if (!_isHardcoreLocked) {
      await _persistAndApply();
    } else {
      await _manager.saveCheats(widget.gameSlug, sanitized);
    }
  }

  Future<void> _showCheatEditor({CheatEntry? existing, int? editIndex}) async {
    final descCtrl = TextEditingController(text: existing?.desc ?? '');
    final codeCtrl = TextEditingController(text: existing?.code ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: Radii.mdAll,
          side: const BorderSide(color: AppColors.border),
        ),
        title: Text(
          existing == null ? 'Adicionar Cheat' : 'Editar Cheat',
          style: AppTypography.title,
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: descCtrl,
                decoration: const InputDecoration(
                  labelText: 'Descrição',
                  hintText: 'Ex: Vidas Infinitas',
                ),
              ),
              const SizedBox(height: Spacing.md),
              TextField(
                controller: codeCtrl,
                style: AppTypography.mono.copyWith(color: AppColors.text),
                decoration: const InputDecoration(
                  labelText: 'Código',
                  hintText: 'Ex: 7E0DBE99 ou 82025840 0063',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: AppColors.onAccent,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );

    final desc = descCtrl.text.trim();
    final code = codeCtrl.text.trim();
    descCtrl.dispose();
    codeCtrl.dispose();

    if (saved != true || code.isEmpty || !mounted) return;

    setState(() {
      if (editIndex != null && editIndex >= 0 && editIndex < _cheats.length) {
        _cheats[editIndex] = _cheats[editIndex].copyWith(
          desc: desc.isEmpty ? 'Cheat ${editIndex + 1}' : desc,
          code: code,
        );
      } else {
        _cheats.add(
          CheatEntry(
            index: _cheats.length,
            desc: desc.isEmpty ? 'Cheat ${_cheats.length + 1}' : desc,
            code: code,
            enabled: false,
          ),
        );
      }
    });
    await _persistAndApply(applyNative: !_isHardcoreLocked);
  }

  Future<void> _toggleCheat(int index, bool enabled) async {
    if (_isHardcoreLocked && enabled) return;
    setState(() {
      _cheats[index] = _cheats[index].copyWith(enabled: enabled);
    });
    await _persistAndApply();
  }

  Future<void> _deleteCheat(int index) async {
    setState(() {
      _cheats.removeAt(index);
    });
    await _persistAndApply(applyNative: !_isHardcoreLocked);
  }

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.sizeOf(context).height * 0.85;
    final locked = _isHardcoreLocked;

    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 640, maxHeight: maxH),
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
                        Icons.bolt_rounded,
                        color: AppColors.accent,
                        size: 20,
                      ),
                      const SizedBox(width: Spacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Cheats',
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
                if (locked)
                  Container(
                    key: const ValueKey('cheats-ra-hardcore-banner'),
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(
                      Spacing.lg,
                      Spacing.md,
                      Spacing.lg,
                      0,
                    ),
                    padding: const EdgeInsets.all(Spacing.md),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.14),
                      borderRadius: Radii.smAll,
                      border: Border.all(
                        color: AppColors.danger.withValues(alpha: 0.65),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.gpp_maybe_rounded,
                          color: AppColors.danger,
                          size: 20,
                        ),
                        const SizedBox(width: Spacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'RetroAchievements Hardcore Ativo — Cheats Bloqueados',
                                style: AppTypography.title.copyWith(
                                  fontSize: 13,
                                  color: AppColors.danger,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'A ativação de cheats está desabilitada enquanto o modo Hardcore estiver ligado. Desative o modo Hardcore em Ajustes > Conquistas para usar cheats.',
                                style: AppTypography.caption.copyWith(
                                  color: AppColors.text,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_feedback != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Spacing.lg,
                      Spacing.sm,
                      Spacing.lg,
                      0,
                    ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _feedback!,
                        style: AppTypography.caption.copyWith(
                          color: AppColors.accentBright,
                        ),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Spacing.lg,
                    Spacing.md,
                    Spacing.lg,
                    Spacing.sm,
                  ),
                  child: Wrap(
                    spacing: Spacing.sm,
                    runSpacing: Spacing.sm,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _importCht,
                        icon: const Icon(Icons.file_open_outlined, size: 16),
                        label: const Text('Importar .cht'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () => _showCheatEditor(),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('Adicionar Cheat'),
                      ),
                    ],
                  ),
                ),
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
                      : _cheats.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(Spacing.xl),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.code_off_rounded,
                                    size: 36,
                                    color: AppColors.textMuted,
                                  ),
                                  const SizedBox(height: Spacing.sm),
                                  Text(
                                    'Nenhum cheat cadastrado',
                                    textAlign: TextAlign.center,
                                    style: AppTypography.title.copyWith(
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: Spacing.xs),
                                  Text(
                                    'Importe um arquivo .cht Libretro ou adicione códigos manualmente.',
                                    textAlign: TextAlign.center,
                                    style: AppTypography.caption,
                                  ),
                                ],
                              ),
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              padding: const EdgeInsets.fromLTRB(
                                Spacing.lg,
                                Spacing.xs,
                                Spacing.lg,
                                Spacing.lg,
                              ),
                              itemCount: _cheats.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: Spacing.sm),
                              itemBuilder: (context, idx) {
                                final entry = _cheats[idx];
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: Spacing.md,
                                    vertical: Spacing.sm,
                                  ),
                                  decoration: AppTheme.cardDecoration(
                                    focused: !locked && entry.enabled,
                                    radius: Radii.sm,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              entry.desc,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTypography.title
                                                  .copyWith(fontSize: 13.5),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              entry.code,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTypography.mono
                                                  .copyWith(fontSize: 11.5),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Editar',
                                        onPressed: () => _showCheatEditor(
                                          existing: entry,
                                          editIndex: idx,
                                        ),
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 17,
                                          color: AppColors.textMuted,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Remover',
                                        onPressed: () => _deleteCheat(idx),
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          size: 17,
                                          color: AppColors.danger,
                                        ),
                                      ),
                                      Switch(
                                        value: locked ? false : entry.enabled,
                                        activeThumbColor: AppColors.accent,
                                        onChanged: locked
                                            ? null
                                            : (v) => _toggleCheat(idx, v),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                ),
                const Divider(height: 1, color: AppColors.borderSubtle),
                Padding(
                  padding: const EdgeInsets.all(Spacing.md),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          foregroundColor: AppColors.onAccent,
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Fechar'),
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
}
