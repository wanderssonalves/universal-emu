import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/bridge/native_bridge.dart';
import '../../core/profile/player_profile.dart';
import '../../core/settings/per_game_settings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/console_branding.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/status_badge.dart';
import '../player/cheats_manager.dart';
import '../player/widgets/per_game_settings_sheet.dart';
import 'library_screen.dart';

class GameDetailScreen extends StatefulWidget {
  static void Function(int delta)? activeCycleTab;
  static VoidCallback? activeStartPlay;

  final GameItem game;
  final bool coreReady;
  final void Function(int selectedDiscIndex, int? selectedSaveSlot) onPlay;
  final VoidCallback? onToggleFavorite;
  final VoidCallback? onPickCustomCover;
  final VoidCallback? onRemoveGame;

  const GameDetailScreen({
    super.key,
    required this.game,
    required this.coreReady,
    required this.onPlay,
    this.onToggleFavorite,
    this.onPickCustomCover,
    this.onRemoveGame,
  });

  @override
  State<GameDetailScreen> createState() => _GameDetailScreenState();
}

class _GameDetailScreenState extends State<GameDetailScreen> {
  int _tab = 0; // 0 = Visão geral, 1 = Saves, 2 = Conquistas, 3 = Informações
  int _selectedDiscIndex = 0;
  late bool _favorite;
  bool _loadingRa = false;
  Map<String, dynamic>? _raSummary;
  String? _raError;

  final FocusNode _playFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _favorite = widget.game.favorite;
    GameDetailScreen.activeCycleTab = (delta) {
      if (!mounted) return;
      setState(() => _tab = (_tab + delta + 4) % 4);
    };
    GameDetailScreen.activeStartPlay = () {
      if (!mounted || !widget.coreReady) return;
      widget.onPlay(_selectedDiscIndex, null);
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _playFocusNode.requestFocus();
    });
    if (PlayerProfileStore.instance.raConnected &&
        widget.game.romPath != null &&
        widget.game.system.isNotEmpty) {
      _loadAchievements();
    }
  }

  @override
  void dispose() {
    GameDetailScreen.activeCycleTab = null;
    GameDetailScreen.activeStartPlay = null;
    _playFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadAchievements() async {
    if (widget.game.romPath == null) return;
    setState(() {
      _loadingRa = true;
      _raError = null;
    });
    final res = await NativeBridge.instance.raPreviewGame(
      widget.game.system,
      widget.game.romPath!,
    );
    if (!mounted) return;
    setState(() {
      _loadingRa = false;
      _raSummary = res.summary;
      _raError = res.error;
    });
  }

  String get _gameId =>
      CheatsManager.safeGameSlug(widget.game.romPath ?? widget.game.title);

  Future<void> _openPerGameSettings() async {
    await PerGameSettingsSheet.show(
      context,
      gameId: _gameId,
      gameTitle: widget.game.title,
    );
    if (mounted) setState(() {});
  }

  String _formatRomSize() {
    final path = widget.game.romPath;
    if (kIsWeb || path == null || path.isEmpty) return '—';
    try {
      final f = File(path);
      if (!f.existsSync()) return '—';
      final bytes = f.lengthSync();
      if (bytes >= 1024 * 1024 * 1024) {
        return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
      }
      if (bytes >= 1024 * 1024) {
        return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
      }
      return '${(bytes / 1024).round()} KB';
    } catch (_) {
      return '—';
    }
  }

  String _statePath(int slot) {
    final safeName = widget.game.title.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return '${NativeBridge.instance.savesDir}\\${safeName}_slot$slot.state';
  }

  String _thumbPath(int slot) {
    final safeName = widget.game.title.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return '${NativeBridge.instance.savesDir}\\${safeName}_slot$slot.png';
  }

  @override
  Widget build(BuildContext context) {
    final brand = ConsoleBranding.of(widget.game.coreId);
    final hasCover = !kIsWeb &&
        widget.game.coverPath != null &&
        File(widget.game.coverPath!).existsSync();

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: ListView(
          padding: EdgeInsets.zero,
          children: [
            // Hero Banner amplo estilo Big Picture
            SizedBox(
              height: 300,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (hasCover)
                    Image.file(
                      File(widget.game.coverPath!),
                      fit: BoxFit.cover,
                      alignment: const Alignment(0, -0.25),
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            brand.primary.withValues(alpha: 0.25),
                            AppColors.surfaceAlt,
                            AppColors.bg,
                          ],
                        ),
                      ),
                      alignment: Alignment.center,
                      child: ConsoleLogo(brand: brand, size: 92, showCode: true),
                    ),
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.0, 0.52, 1.0],
                        colors: [
                          AppColors.bg.withValues(alpha: 0.32),
                          AppColors.bg.withValues(alpha: 0.55),
                          AppColors.bg,
                        ],
                      ),
                    ),
                  ),
                  // Botão Voltar no topo esquerdo
                  Positioned(
                    top: Spacing.lg,
                    left: Spacing.xl,
                    child: Material(
                      color: AppColors.surface.withValues(alpha: 0.85),
                      borderRadius: Radii.pillAll,
                      child: InkWell(
                        borderRadius: Radii.pillAll,
                        onTap: () => Navigator.of(context).pop(),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Spacing.md,
                            vertical: Spacing.sm,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: Radii.pillAll,
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.arrow_back_rounded,
                                size: 17,
                                color: AppColors.text,
                              ),
                              const SizedBox(width: Spacing.xs),
                              Text(
                                'Voltar',
                                style: AppTypography.caption.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.text,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Cartaz completo + Título + Sistema no rodapé do Hero
                  Positioned(
                    left: Spacing.xxl,
                    right: Spacing.xxl,
                    bottom: Spacing.lg,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (hasCover) ...[
                          Container(
                            width: 140,
                            height: 188,
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: Radii.mdAll,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.16),
                              ),
                              boxShadow: Elevation.level3,
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Image.file(
                              File(widget.game.coverPath!),
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(width: Spacing.xl),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: Spacing.sm,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.surface.withValues(alpha: 0.85),
                                  borderRadius: Radii.xsAll,
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Text(
                                  '${brand.deviceCode} • ${brand.deviceName}',
                                  style: AppTypography.mono.copyWith(
                                    fontSize: 10.5,
                                    color: AppColors.accent,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(height: Spacing.sm),
                              Text(
                                widget.game.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.h1.copyWith(
                                  fontSize: 32,
                                  height: 1.1,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Barra de Ações + Metadados
            LayoutBuilder(
              builder: (context, constraints) {
                final isCompact = constraints.maxWidth < 760;
                final hPad = isCompact ? Spacing.lg : Spacing.xxl;
                final playButton = SizedBox(
                  height: 46,
                  child: FilledButton.icon(
                    focusNode: _playFocusNode,
                    autofocus: true,
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onPlay(_selectedDiscIndex, null);
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: AppColors.bg,
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      shape: RoundedRectangleBorder(
                        borderRadius: Radii.smAll,
                      ),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded, size: 22),
                    label: Text(
                      'Jogar',
                      style: AppTypography.title.copyWith(
                        color: AppColors.bg,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                );
                final controllerStat = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CONTROLE',
                      style: AppTypography.mono.copyWith(
                        fontSize: 10,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 3),
                    const Icon(
                      Icons.sports_esports_rounded,
                      size: 18,
                      color: AppColors.text,
                    ),
                  ],
                );
                final metaWidgets = <Widget>[
                  _MetaStat(label: 'TAMANHO', value: _formatRomSize()),
                  _MetaStat(
                    label: 'MOTOR',
                    value: widget.coreReady
                        ? widget.game.coreName
                        : '${widget.game.coreName} (auto)',
                  ),
                  _MetaStat(
                    label: 'TEMPO DE JOGO',
                    value: widget.game.playTime,
                  ),
                  controllerStat,
                ];
                final actionButtons = <Widget>[
                  _SquareAction(
                    tooltip:
                        _favorite ? 'Remover dos favoritos' : 'Favoritar',
                    icon: _favorite
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    iconColor: _favorite ? AppColors.accent : AppColors.text,
                    onPressed: () {
                      setState(() => _favorite = !_favorite);
                      widget.onToggleFavorite?.call();
                    },
                  ),
                  _SquareAction(
                    tooltip: 'Configurações deste Jogo',
                    icon: Icons.tune_rounded,
                    iconColor:
                        PerGameSettingsStore.instance.hasOverride(_gameId)
                            ? AppColors.accent
                            : AppColors.text,
                    onPressed: _openPerGameSettings,
                  ),
                  if (widget.onPickCustomCover != null)
                    _SquareAction(
                      tooltip: 'Alterar capa',
                      icon: Icons.image_outlined,
                      onPressed: widget.onPickCustomCover!,
                    ),
                  if (widget.onRemoveGame != null)
                    _SquareAction(
                      tooltip: 'Remover da biblioteca',
                      icon: Icons.delete_outline_rounded,
                      iconColor: AppColors.danger,
                      onPressed: () {
                        Navigator.of(context).pop();
                        widget.onRemoveGame!();
                      },
                    ),
                ];

                if (isCompact) {
                  return Padding(
                    padding: EdgeInsets.fromLTRB(
                      hPad,
                      Spacing.md,
                      hPad,
                      Spacing.lg,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: Spacing.sm,
                          runSpacing: Spacing.sm,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [playButton, ...actionButtons],
                        ),
                        const SizedBox(height: Spacing.md),
                        Wrap(
                          spacing: Spacing.lg,
                          runSpacing: Spacing.sm,
                          children: metaWidgets,
                        ),
                      ],
                    ),
                  );
                }

                return Padding(
                  padding: EdgeInsets.fromLTRB(
                    hPad,
                    Spacing.md,
                    hPad,
                    Spacing.lg,
                  ),
                  child: Row(
                    children: [
                      playButton,
                      const SizedBox(width: Spacing.xxl),
                      metaWidgets[0],
                      const SizedBox(width: Spacing.xl),
                      metaWidgets[1],
                      const SizedBox(width: Spacing.xl),
                      metaWidgets[2],
                      const SizedBox(width: Spacing.xl),
                      metaWidgets[3],
                      const Spacer(),
                      for (var i = 0; i < actionButtons.length; i++) ...[
                        if (i > 0) const SizedBox(width: Spacing.sm),
                        actionButtons[i],
                      ],
                    ],
                  ),
                );
              },
            ),

            // Sub-abas em cápsula centralizada
            Center(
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
                        selected: _tab == 0,
                        onTap: () => setState(() => _tab = 0),
                      ),
                      _DetailTabPill(
                        label: 'SAVES',
                        selected: _tab == 1,
                        onTap: () => setState(() => _tab = 1),
                      ),
                      _DetailTabPill(
                        label: 'CONQUISTAS',
                        selected: _tab == 2,
                        onTap: () => setState(() => _tab = 2),
                      ),
                      _DetailTabPill(
                        label: 'INFORMAÇÕES',
                        selected: _tab == 3,
                        onTap: () => setState(() => _tab = 3),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: Spacing.xl),

            // Conteúdo da aba ativa
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Spacing.xxl,
                0,
                Spacing.xxl,
                Spacing.xxl,
              ),
              child: AnimatedSwitcher(
                duration: Motion.medium,
                switchInCurve: Motion.standard,
                child: KeyedSubtree(
                  key: ValueKey<int>(_tab),
                  child: switch (_tab) {
                    0 => _buildOverviewTab(brand),
                    1 => _buildSavesTab(),
                    2 => _buildAchievementsTab(),
                    _ => _buildInfoTab(),
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverviewTab(ConsoleBrand brand) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.game.discs.length > 1) ...[
          Text(
            'Discos disponíveis',
            style: AppTypography.title.copyWith(fontSize: 15),
          ),
          const SizedBox(height: Spacing.sm),
          Wrap(
            spacing: Spacing.sm,
            runSpacing: Spacing.sm,
            children: [
              for (int i = 0; i < widget.game.discs.length; i++)
                ChoiceChip(
                  label: Text(widget.game.discs[i]),
                  selected: _selectedDiscIndex == i,
                  onSelected: (_) => setState(() => _selectedDiscIndex = i),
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
                      widget.coreReady
                          ? 'Motor ${widget.game.coreName} pronto para executar'
                          : 'Motor ${widget.game.coreName} será baixado ao iniciar',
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
                    label: PerGameSettingsStore.instance.hasOverride(_gameId)
                        ? 'Personalizado'
                        : 'Usando Global',
                    variant: PerGameSettingsStore.instance.hasOverride(_gameId)
                        ? BadgeVariant.info
                        : BadgeVariant.neutral,
                  ),
                ],
              ),
              OutlinedButton.icon(
                onPressed: _openPerGameSettings,
                icon: const Icon(Icons.tune_rounded, size: 16),
                label: const Text('Configurar'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSavesTab() {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        crossAxisSpacing: Spacing.md,
        mainAxisSpacing: Spacing.md,
        childAspectRatio: 1.45,
      ),
      itemCount: 4,
      itemBuilder: (context, i) {
        final slot = i + 1;
        final stateExists = !kIsWeb && File(_statePath(slot)).existsSync();
        final thumbFile = File(_thumbPath(slot));
        final thumbExists = !kIsWeb && thumbFile.existsSync();

        return InkWell(
          borderRadius: Radii.mdAll,
          onTap: () {
            Navigator.of(context).pop();
            widget.onPlay(_selectedDiscIndex, slot);
          },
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
                      color: stateExists ? AppColors.accent : AppColors.textMuted,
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
    );
  }

  Widget _buildAchievementsTab() {
    if (!PlayerProfileStore.instance.raConnected) {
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
    if (_loadingRa) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(Spacing.xl),
          child: CircularProgressIndicator(color: AppColors.accent),
        ),
      );
    }
    if (_raError != null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(Spacing.lg),
        decoration: AppTheme.cardDecoration(radius: Radii.md),
        child: Text(
          _raError!,
          style: AppTypography.body.copyWith(color: AppColors.textMuted),
        ),
      );
    }
    final list = (_raSummary?['achievements'] as List<dynamic>?) ?? const [];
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

  Widget _buildInfoTab() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Spacing.lg),
      decoration: AppTheme.cardDecoration(radius: Radii.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _InfoLine(label: 'Sistema', value: widget.game.system),
          const SizedBox(height: Spacing.sm),
          _InfoLine(label: 'Motor', value: '${widget.game.coreName} (${widget.game.coreId})'),
          const SizedBox(height: Spacing.sm),
          _InfoLine(label: 'Gênero', value: widget.game.genre),
          const SizedBox(height: Spacing.sm),
          _InfoLine(label: 'Arquivo', value: widget.game.romPath ?? '—'),
        ],
      ),
    );
  }
}

class _MetaStat extends StatelessWidget {
  final String label;
  final String value;

  const _MetaStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.mono.copyWith(
            fontSize: 10,
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: AppTypography.title.copyWith(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _SquareAction extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final Color? iconColor;
  final VoidCallback onPressed;

  const _SquareAction({
    required this.tooltip,
    required this.icon,
    this.iconColor,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: Radii.smAll,
        onTap: onPressed,
        child: Container(
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: Radii.smAll,
            border: Border.all(color: AppColors.border),
          ),
          child: Icon(icon, size: 19, color: iconColor ?? AppColors.text),
        ),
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
