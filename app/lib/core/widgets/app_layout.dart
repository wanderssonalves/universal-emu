import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'status_badge.dart';

enum AppSection { library, engines, settings }

class AppLayout extends StatelessWidget {
  final AppSection activeSection;
  final ValueChanged<AppSection> onSelectSection;
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onAddGame;
  final VoidCallback? onOpenFilters;
  final bool isGridView;
  final VoidCallback? onToggleViewMode;
  final bool showTopbar;
  final bool showViewToggle;
  final bool controllerConnected;
  final String footerL1R1Label;
  final String? footerYLabel;
  final Widget child;

  const AppLayout({
    super.key,
    required this.activeSection,
    required this.onSelectSection,
    required this.searchController,
    required this.onSearchChanged,
    required this.onAddGame,
    this.onOpenFilters,
    this.isGridView = true,
    this.onToggleViewMode,
    this.showTopbar = true,
    this.showViewToggle = true,
    this.controllerConnected = true,
    this.footerL1R1Label = 'Alternar categoria',
    this.footerYLabel = 'Opções',
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final isCompact = MediaQuery.sizeOf(context).width < 820;

    return Scaffold(
      backgroundColor: AppColors.bgPrimary,
      body: Column(
        children: [
          Expanded(
            child: Row(
              children: [
                if (!isCompact)
                  Sidebar(
                    activeSection: activeSection,
                    onSelectSection: onSelectSection,
                    controllerConnected: controllerConnected,
                  ),
                Expanded(
                  child: Column(
                    children: [
                      if (showTopbar)
                        Topbar(
                          searchController: searchController,
                          onSearchChanged: onSearchChanged,
                          onAddGame: onAddGame,
                          onOpenFilters: onOpenFilters,
                          isGridView: isGridView,
                          onToggleViewMode: onToggleViewMode,
                          showViewToggle: showViewToggle,
                        ),
                      Expanded(child: child),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (controllerConnected)
            ControllerFooter(
              l1R1Label: footerL1R1Label,
              yLabel: footerYLabel,
            ),
        ],
      ),
      bottomNavigationBar: isCompact
          ? NavigationBar(
              backgroundColor: AppColors.sidebarBg,
              selectedIndex: activeSection.index,
              onDestinationSelected: (i) =>
                  onSelectSection(AppSection.values[i]),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.sports_esports_outlined),
                  selectedIcon: Icon(Icons.sports_esports),
                  label: 'Jogos',
                ),
                NavigationDestination(
                  icon: Icon(Icons.layers_outlined),
                  selectedIcon: Icon(Icons.layers),
                  label: 'Motores',
                ),
                NavigationDestination(
                  icon: Icon(Icons.settings_outlined),
                  selectedIcon: Icon(Icons.settings),
                  label: 'Ajustes',
                ),
              ],
            )
          : null,
    );
  }
}

class Sidebar extends StatelessWidget {
  final AppSection activeSection;
  final ValueChanged<AppSection> onSelectSection;
  final bool controllerConnected;

  const Sidebar({
    super.key,
    required this.activeSection,
    required this.onSelectSection,
    required this.controllerConnected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 224,
      decoration: const BoxDecoration(
        color: AppColors.sidebarBg,
        border: Border(
          right: BorderSide(color: AppColors.borderSubtle, width: 1),
        ),
      ),
      child: Column(
        children: [
          // Brand Logo
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 20, 16, 22),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(11),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.bluePrimary.withValues(alpha: 0.45),
                        blurRadius: 14,
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Image.asset(
                    'assets/logo.png',
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 11),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Universal_Emu',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                          letterSpacing: 0.2,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Emule • Organize • Jogue',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Navigation items
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Column(
              children: [
                _SidebarNavItem(
                  icon: Icons.sports_esports_rounded,
                  label: 'Jogos',
                  selected: activeSection == AppSection.library,
                  onTap: () => onSelectSection(AppSection.library),
                ),
                const SizedBox(height: 6),
                _SidebarNavItem(
                  icon: Icons.layers_rounded,
                  label: 'Motores',
                  selected: activeSection == AppSection.engines,
                  onTap: () => onSelectSection(AppSection.engines),
                ),
                const SizedBox(height: 6),
                _SidebarNavItem(
                  icon: Icons.settings_rounded,
                  label: 'Ajustes',
                  selected: activeSection == AppSection.settings,
                  onTap: () => onSelectSection(AppSection.settings),
                ),
              ],
            ),
          ),

          const Spacer(),
          const Divider(height: 1, color: AppColors.borderSubtle),

          // User profile
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                Stack(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: const LinearGradient(
                          colors: [Color(0xFF7C3AED), AppColors.bluePrimary],
                        ),
                        border: Border.all(
                          color: AppColors.blueAccent.withValues(alpha: 0.7),
                          width: 1.5,
                        ),
                      ),
                      child: const Icon(Icons.person, size: 22, color: Colors.white),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: AppColors.greenAction,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.sidebarBg, width: 1.5),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Wandersson',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Nível 12',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: 0.72,
                          minHeight: 3,
                          backgroundColor: Colors.white12,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            AppColors.blueAccent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 1, color: AppColors.borderSubtle),

          // Controller status
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Row(
              children: [
                Icon(
                  Icons.sports_esports,
                  size: 22,
                  color: controllerConnected
                      ? AppColors.greenAction
                      : AppColors.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        controllerConnected
                            ? 'Controle Conectado'
                            : 'Sem Controle',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: controllerConnected
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                        ),
                      ),
                      Text(
                        controllerConnected
                            ? 'Xbox / XInput Pronto'
                            : 'Teclado Ativo',
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: AppColors.textSecondary,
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
    );
  }
}

class _SidebarNavItem extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SidebarNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_SidebarNavItem> createState() => _SidebarNavItemState();
}

class _SidebarNavItemState extends State<_SidebarNavItem> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.selected || _focused;
    return FocusableActionDetector(
      onShowHoverHighlight: (v) => setState(() => _hovered = v),
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap();
            return null;
          },
        ),
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 44,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              gradient: widget.selected
                  ? LinearGradient(
                      colors: [
                        AppColors.bluePrimary.withValues(alpha: 0.34),
                        AppColors.bluePrimary.withValues(alpha: 0.12),
                      ],
                    )
                  : null,
              color: !widget.selected && (_hovered || _focused)
                  ? Colors.white.withValues(alpha: 0.06)
                  : null,
              border: Border.all(
                color: _focused
                    ? AppColors.blueAccent
                    : (widget.selected
                        ? AppColors.blueAccent.withValues(alpha: 0.75)
                        : Colors.transparent),
                width: _focused ? 2 : 1,
              ),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: AppColors.bluePrimary.withValues(alpha: 0.25),
                        blurRadius: 12,
                      ),
                    ]
                  : null,
            ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 3.5,
                height: widget.selected ? 22 : 0,
                decoration: BoxDecoration(
                  color: AppColors.blueAccent,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 12),
              Icon(
                widget.icon,
                size: 20,
                color: widget.selected
                    ? AppColors.blueAccent
                    : AppColors.textSecondary,
              ),
              const SizedBox(width: 12),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight:
                      widget.selected ? FontWeight.w700 : FontWeight.w500,
                  color: widget.selected
                      ? AppColors.textPrimary
                      : AppColors.textSecondary,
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

class Topbar extends StatelessWidget {
  final TextEditingController searchController;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onAddGame;
  final VoidCallback? onOpenFilters;
  final bool isGridView;
  final VoidCallback? onToggleViewMode;
  final bool showViewToggle;

  const Topbar({
    super.key,
    required this.searchController,
    required this.onSearchChanged,
    required this.onAddGame,
    this.onOpenFilters,
    this.isGridView = true,
    this.onToggleViewMode,
    this.showViewToggle = true,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      decoration: const BoxDecoration(
        color: AppColors.bgPrimary,
        border: Border(
          bottom: BorderSide(color: AppColors.borderSubtle, width: 1),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 42,
              decoration: BoxDecoration(
                color: AppColors.bgSecondary,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: TextField(
                controller: searchController,
                onChanged: onSearchChanged,
                style: const TextStyle(fontSize: 13.5),
                decoration: const InputDecoration(
                  hintText: 'Buscar jogos, gêneros ou consoles...',
                  hintStyle: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13.5,
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: AppColors.textSecondary,
                    size: 20,
                  ),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 11),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          FocusableButton(
            onPressed: onAddGame,
            backgroundColor: AppColors.bluePrimary,
            glowColor: AppColors.bluePrimary,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add_rounded, size: 18, color: Colors.white),
                SizedBox(width: 6),
                Text('Adicionar Jogo'),
              ],
            ),
          ),
          if (showViewToggle) ...[
            const SizedBox(width: 8),
            FocusableButton(
              onPressed: onOpenFilters,
              backgroundColor: AppColors.bgSecondary,
              borderColor: AppColors.border,
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.filter_alt_outlined,
                      size: 17, color: AppColors.textSecondary),
                  SizedBox(width: 6),
                  Text('Filtros',
                      style: TextStyle(color: AppColors.textPrimary)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FocusableButton(
              onPressed: onToggleViewMode,
              backgroundColor: AppColors.bgSecondary,
              borderColor: AppColors.border,
              padding: const EdgeInsets.all(10),
              child: Icon(
                isGridView ? Icons.grid_view_rounded : Icons.view_list_rounded,
                size: 18,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class ControllerFooter extends StatelessWidget {
  final String l1R1Label;
  final String? yLabel;

  const ControllerFooter({
    super.key,
    required this.l1R1Label,
    this.yLabel = 'Opções',
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: const BoxDecoration(
        color: Color(0xFF090C12),
        border: Border(
          top: BorderSide(color: AppColors.borderSubtle, width: 1),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _bumperPill('L1'),
            const SizedBox(width: 4),
            _bumperPill('R1'),
            const SizedBox(width: 8),
            Text(l1R1Label,
                style: const TextStyle(
                    fontSize: 11.5, color: AppColors.textSecondary)),
            const SizedBox(width: 24),
            const Icon(Icons.gamepad_outlined,
                size: 16, color: AppColors.textSecondary),
            const SizedBox(width: 6),
            const Text('Navegar',
                style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
            const SizedBox(width: 24),
            _actionDot('A', AppColors.greenAction),
            const SizedBox(width: 6),
            const Text('Selecionar',
                style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
            const SizedBox(width: 24),
            _actionDot('B', AppColors.redDanger),
            const SizedBox(width: 6),
            const Text('Voltar',
                style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
            if (yLabel != null) ...[
              const SizedBox(width: 24),
              _actionDot('Y', AppColors.yellowAlert),
              const SizedBox(width: 6),
              Text(yLabel!,
                  style: const TextStyle(
                      fontSize: 11.5, color: AppColors.textSecondary)),
            ],
            const SizedBox(width: 24),
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.textSecondary),
              ),
              child: const Icon(Icons.menu,
                  size: 12, color: AppColors.textSecondary),
            ),
            const SizedBox(width: 6),
            const Text('Menu',
                style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }

  Widget _bumperPill(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.bgSecondary,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }

  Widget _actionDot(String letter, Color color) {
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.2),
        border: Border.all(color: color, width: 1.4),
      ),
      alignment: Alignment.center,
      child: Text(
        letter,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}
