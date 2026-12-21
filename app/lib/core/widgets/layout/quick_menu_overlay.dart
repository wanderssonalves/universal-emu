part of '../app_layout.dart';

class _BigPictureQuickMenu extends StatelessWidget {
  final AppSection activeSection;
  final VoidCallback onClose;
  final ValueChanged<AppSection> onSelectSection;
  final VoidCallback onAddGame;
  final VoidCallback onOpenRetroAchievements;
  final VoidCallback onToggleFullscreen;

  const _BigPictureQuickMenu({
    required this.activeSection,
    required this.onClose,
    required this.onSelectSection,
    required this.onAddGame,
    required this.onOpenRetroAchievements,
    required this.onToggleFullscreen,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        GestureDetector(
          onTap: onClose,
          child: Container(color: AppColors.bg.withValues(alpha: 0.72)),
        ),
        TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: -280, end: 0),
          duration: Motion.medium,
          curve: Motion.standard,
          builder: (context, offset, child) => Positioned(
            top: 0,
            bottom: 0,
            left: offset,
            width: 280,
            child: child!,
          ),
          child: FocusScope(
            autofocus: true,
            child: Container(
              padding: const EdgeInsets.fromLTRB(22, 26, 22, 20),
              decoration: const BoxDecoration(
                color: AppColors.sidebar,
                border: Border(
                  right: BorderSide(color: AppColors.border),
                ),
                boxShadow: Elevation.level3,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const BrandLockup(
                    markSize: 32,
                    tagline: 'Console Archive',
                  ),
                  const SizedBox(height: Spacing.xl),
                  _QuickMenuItem(
                    icon: Icons.home_rounded,
                    label: 'Início',
                    selected: activeSection == AppSection.home,
                    autofocus: true,
                    onTap: () => onSelectSection(AppSection.home),
                  ),
                  _QuickMenuItem(
                    icon: Icons.grid_view_rounded,
                    label: 'Biblioteca',
                    selected: activeSection == AppSection.library,
                    onTap: () => onSelectSection(AppSection.library),
                  ),
                  _QuickMenuItem(
                    icon: Icons.layers_rounded,
                    label: 'Motores',
                    selected: activeSection == AppSection.engines,
                    onTap: () => onSelectSection(AppSection.engines),
                  ),
                  _QuickMenuItem(
                    icon: Icons.person_outline_rounded,
                    label: 'Perfil',
                    selected: activeSection == AppSection.profile,
                    onTap: () => onSelectSection(AppSection.profile),
                  ),
                  _QuickMenuItem(
                    icon: Icons.add_circle_outline_rounded,
                    label: 'Adicionar',
                    onTap: onAddGame,
                  ),
                  _QuickMenuItem(
                    icon: Icons.settings_rounded,
                    label: 'Ajustes',
                    selected: activeSection == AppSection.settings,
                    onTap: () => onSelectSection(AppSection.settings),
                  ),
                  const Spacer(),
                  const Divider(color: AppColors.borderSubtle),
                  const SizedBox(height: Spacing.xs),
                  _QuickMenuItem(
                    icon: Icons.fullscreen_rounded,
                    label: 'Tela cheia',
                    hint: 'F11',
                    onTap: onToggleFullscreen,
                  ),
                  _QuickMenuItem(
                    icon: Icons.power_settings_new_rounded,
                    label: 'Sair',
                    danger: true,
                    onTap: () => exit(0),
                  ),
                  const SizedBox(height: Spacing.sm),
                  Row(
                    children: [
                      const _KeyCap('START'),
                      const SizedBox(width: Spacing.xs),
                      const _KeyCap('ESC'),
                      const SizedBox(width: Spacing.sm),
                      Text(
                        'Fechar menu',
                        style: AppTypography.mono.copyWith(
                          fontSize: 10.5,
                          color: AppColors.textDisabled,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _QuickMenuItem extends StatefulWidget {
  final IconData icon;
  final String label;
  final String? hint;
  final bool selected;
  final bool danger;
  final bool autofocus;
  final VoidCallback onTap;

  const _QuickMenuItem({
    required this.icon,
    required this.label,
    this.hint,
    this.selected = false,
    this.danger = false,
    this.autofocus = false,
    required this.onTap,
  });

  @override
  State<_QuickMenuItem> createState() => _QuickMenuItemState();
}

class _QuickMenuItemState extends State<_QuickMenuItem> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final active = _hovered || _focused;
    final color = widget.danger
        ? AppColors.danger
        : (widget.selected || _focused ? AppColors.accent : AppColors.textMuted);
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.xxs),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          autofocus: widget.autofocus,
          borderRadius: Radii.smAll,
          onTap: widget.onTap,
          onHover: (h) => setState(() => _hovered = h),
          onFocusChange: (f) => setState(() => _focused = f),
          child: AnimatedContainer(
            duration: Motion.fast,
            curve: Motion.standard,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: widget.selected
                  ? AppColors.accentSoft
                  : (active ? AppColors.surfaceAlt : Colors.transparent),
              borderRadius: Radii.smAll,
              border: Border.all(
                color: _focused
                    ? AppColors.accent
                    : (widget.selected
                        ? AppColors.accent.withValues(alpha: 0.35)
                        : Colors.transparent),
                width: _focused ? 1.5 : 1.0,
              ),
            ),
            child: Row(
              children: [
                if (widget.selected) ...[
                  Container(
                    width: 2,
                    height: 16,
                    decoration: BoxDecoration(
                      color: AppColors.accent,
                      borderRadius: Radii.xsAll,
                    ),
                  ),
                  const SizedBox(width: Spacing.sm),
                ],
                Icon(widget.icon, size: 18, color: color),
                const SizedBox(width: Spacing.md),
                Expanded(
                  child: Text(
                    widget.label,
                    style: AppTypography.title.copyWith(
                      fontSize: 13,
                      fontWeight: widget.selected || _focused
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: widget.selected || widget.danger || _focused
                          ? color
                          : (active ? AppColors.text : AppColors.textMuted),
                    ),
                  ),
                ),
                if (widget.hint != null) _KeyCap(widget.hint!),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _KeyCap extends StatelessWidget {
  final String text;

  const _KeyCap(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: Radii.xsAll,
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        text,
        style: AppTypography.mono.copyWith(
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
          color: AppColors.textMuted,
        ),
      ),
    );
  }
}
