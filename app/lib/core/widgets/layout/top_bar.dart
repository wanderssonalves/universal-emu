part of '../app_layout.dart';

class _PlayStoreMobileHeader extends StatefulWidget {
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onAddGame;
  final VoidCallback onOpenProfile;

  const _PlayStoreMobileHeader({
    required this.searchController,
    required this.onSearchChanged,
    required this.onAddGame,
    required this.onOpenProfile,
  });

  @override
  State<_PlayStoreMobileHeader> createState() => _PlayStoreMobileHeaderState();
}

class _PlayStoreMobileHeaderState extends State<_PlayStoreMobileHeader> {
  final FocusNode _searchFocusNode = FocusNode(skipTraversal: true);

  @override
  void dispose() {
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Row(
          children: [
            Expanded(
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: Radii.pillAll,
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    const BrandMark(size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        focusNode: _searchFocusNode,
                        controller: widget.searchController,
                        onChanged: widget.onSearchChanged,
                        onTapOutside: (_) => _searchFocusNode.unfocus(),
                        style: AppTypography.body.copyWith(fontSize: 14),
                        decoration: InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          hintText: 'Buscar jogos ou consoles...',
                          hintStyle: AppTypography.body.copyWith(
                            fontSize: 14,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: AppColors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 6),
            Material(
              color: AppColors.accent,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: widget.onAddGame,
                child: const SizedBox(
                  width: 38,
                  height: 38,
                  child: Icon(
                    Icons.add_rounded,
                    color: AppColors.onAccent,
                    size: 21,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 5),
            const CloudStatusButton(compactMobile: true),
            const SizedBox(width: 5),
            InkWell(
              customBorder: const CircleBorder(),
              onTap: widget.onOpenProfile,
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.border),
                ),
                child: const Icon(
                  Icons.person_rounded,
                  size: 19,
                  color: AppColors.accent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BigPictureHeader extends StatelessWidget {
  final AppSection activeSection;
  final ValueChanged<AppSection> onSelectSection;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onAddGame;
  final bool showSearch;
  final bool showViewToggle;
  final bool isGridView;
  final VoidCallback? onToggleViewMode;
  final bool controllerConnected;
  final String clockText;
  final VoidCallback? onToggleFullscreen;
  final VoidCallback? onToggleQuickMenu;
  final VoidCallback? onOpenRetroAchievements;

  const _BigPictureHeader({
    required this.activeSection,
    required this.onSelectSection,
    required this.searchController,
    required this.onSearchChanged,
    required this.onAddGame,
    required this.showSearch,
    required this.showViewToggle,
    required this.isGridView,
    required this.onToggleViewMode,
    required this.controllerConnected,
    required this.clockText,
    required this.onToggleFullscreen,
    required this.onToggleQuickMenu,
    required this.onOpenRetroAchievements,
  });

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 1360;
    final dense = width < 1240;

    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
      decoration: BoxDecoration(
        color: AppColors.bg.withValues(alpha: 0.78),
        border: const Border(
          bottom: BorderSide(color: AppColors.borderSubtle),
        ),
      ),
      child: Row(
        children: [
          _MenuButton(onTap: onToggleQuickMenu, compact: compact),
          const Spacer(),
          // Busca compacta + Adicionar
          if (showSearch) ...[
            SizedBox(
              width: dense ? 200 : 250,
              child: _SearchField(
                controller: searchController,
                onChanged: onSearchChanged,
              ),
            ),
            const SizedBox(width: Spacing.xs),
            _IconSquareButton(
              tooltip: 'Adicionar jogo',
              icon: Icons.add_rounded,
              onPressed: onAddGame,
            ),
            if (showViewToggle) ...[
              const SizedBox(width: Spacing.xs),
              _IconSquareButton(
                tooltip: isGridView ? 'Lista' : 'Grade',
                icon: isGridView
                    ? Icons.grid_view_rounded
                    : Icons.view_list_rounded,
                onPressed: onToggleViewMode,
              ),
            ],
            const SizedBox(width: Spacing.sm),
          ],
          // Status Icons (Cloud Sync, Controller, Fullscreen, Clock)
          const CloudStatusButton(),
          const SizedBox(width: Spacing.xs),
          _ControllerChip(connected: controllerConnected),
          if (onToggleFullscreen != null) ...[
            const SizedBox(width: Spacing.xs),
            _IconSquareButton(
              tooltip: 'Tela Cheia (F11)',
              icon: Icons.fullscreen_rounded,
              onPressed: onToggleFullscreen,
            ),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.sm),
            child: Text(
              clockText,
              style: AppTypography.mono.copyWith(
                fontSize: 12,
                color: AppColors.textSecondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          // Avatar limpo de Perfil (sem texto longo)
          ListenableBuilder(
            listenable: PlayerProfileStore.instance,
            builder: (context, _) {
              final profile = PlayerProfileStore.instance;
              final lp = profile.levelProgress;
              final initial = profile.displayName.trim().isEmpty
                  ? '?'
                  : profile.displayName.trim()[0].toUpperCase();
              final hasLocalAvatar = !kIsWeb &&
                  profile.avatarPath != null &&
                  File(profile.avatarPath!).existsSync();
              return Tooltip(
                message: '${profile.displayName} • Nível ${lp.level}',
                child: InkWell(
                  borderRadius: Radii.smAll,
                  onTap: () => onSelectSection(AppSection.profile),
                  child: Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.accentSoft,
                      borderRadius: Radii.smAll,
                      border: Border.all(
                        color: activeSection == AppSection.profile
                            ? AppColors.accent
                            : AppColors.border,
                        width: activeSection == AppSection.profile ? 1.8 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: hasLocalAvatar
                        ? Image.file(
                            File(profile.avatarPath!),
                            width: 32,
                            height: 32,
                            fit: BoxFit.cover,
                          )
                        : (profile.raAvatarUrl != null &&
                                profile.raAvatarUrl!.isNotEmpty
                            ? Image.network(
                                profile.raAvatarUrl!,
                                width: 32,
                                height: 32,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Text(
                                  initial,
                                  style: AppTypography.h3.copyWith(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.accent,
                                  ),
                                ),
                              )
                            : Text(
                                initial,
                                style: AppTypography.h3.copyWith(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.accent,
                                ),
                              )),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Campo de busca com anel de foco do acento (sem pílula de vidro).
class _SearchField extends StatefulWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  const _SearchField({required this.controller, required this.onChanged});

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  final FocusNode _focusNode = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (_focused != _focusNode.hasFocus) {
      setState(() => _focused = _focusNode.hasFocus);
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: Motion.medium,
      curve: Motion.standard,
      height: 36,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: Radii.smAll,
        border: Border.all(
          color: _focused ? AppColors.accent : AppColors.border,
        ),
        boxShadow: _focused ? Elevation.focusRing(AppColors.accent) : null,
      ),
      child: TextField(
        controller: widget.controller,
        focusNode: _focusNode,
        onChanged: widget.onChanged,
        style: AppTypography.body.copyWith(fontSize: 13, color: AppColors.text),
        cursorColor: AppColors.accent,
        decoration: InputDecoration(
          hintText: 'Buscar jogos ou consoles...',
          hintStyle: AppTypography.body.copyWith(
            color: AppColors.textDisabled,
            fontSize: 12.5,
          ),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: AppColors.textMuted,
            size: 17,
          ),
          prefixIconConstraints: const BoxConstraints(minWidth: 36),
          border: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 9),
        ),
      ),
    );
  }
}

/// Botão quadrado de ícone (view toggle, fullscreen).
class _IconSquareButton extends StatefulWidget {
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  const _IconSquareButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  @override
  State<_IconSquareButton> createState() => _IconSquareButtonState();
}

class _IconSquareButtonState extends State<_IconSquareButton> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: FocusableActionDetector(
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed?.call();
              return null;
            },
          ),
        },
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: widget.onPressed,
            child: AnimatedContainer(
              duration: Motion.fast,
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: _hovered ? AppColors.surfaceAlt : Colors.transparent,
                borderRadius: Radii.smAll,
                border: Border.all(
                  color: _focused
                      ? AppColors.accent
                      : (_hovered ? AppColors.border : Colors.transparent),
                ),
              ),
              child: Icon(
                widget.icon,
                size: 18,
                color: _hovered || _focused
                    ? AppColors.text
                    : AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Indicador de controle conectado / modo teclado.
class _ControllerChip extends StatelessWidget {
  final bool connected;

  const _ControllerChip({required this.connected});

  @override
  Widget build(BuildContext context) {
    final color = connected ? AppColors.success : AppColors.textMuted;
    return Tooltip(
      message: connected ? 'Controle conectado' : 'Modo teclado / mouse',
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: Radii.smAll,
          border: Border.all(color: color.withValues(alpha: 0.30)),
        ),
        child: Icon(Icons.sports_esports, size: 15, color: color),
      ),
    );
  }
}
