part of '../app_layout.dart';

class _MobileBottomNav extends StatelessWidget {
  final AppSection activeSection;
  final ValueChanged<AppSection> onSelectSection;

  const _MobileBottomNav({
    required this.activeSection,
    required this.onSelectSection,
  });

  @override
  Widget build(BuildContext context) {
    return NavigationBar(
      height: 62,
      backgroundColor: AppColors.sidebar,
      indicatorColor: AppColors.accentSoft,
      selectedIndex: switch (activeSection) {
        AppSection.home => 0,
        AppSection.library => 1,
        AppSection.engines => 2,
        _ => 3,
      },
      onDestinationSelected: (idx) {
        final target = switch (idx) {
          0 => AppSection.home,
          1 => AppSection.library,
          2 => AppSection.engines,
          _ => AppSection.settings,
        };
        onSelectSection(target);
      },
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home_rounded, color: AppColors.accent),
          label: 'Início',
        ),
        NavigationDestination(
          icon: Icon(Icons.grid_view_outlined),
          selectedIcon: Icon(Icons.grid_view_rounded, color: AppColors.accent),
          label: 'Biblioteca',
        ),
        NavigationDestination(
          icon: Icon(Icons.layers_outlined),
          selectedIcon: Icon(Icons.layers_rounded, color: AppColors.accent),
          label: 'Motores',
        ),
        NavigationDestination(
          icon: Icon(Icons.settings_outlined),
          selectedIcon: Icon(Icons.settings_rounded, color: AppColors.accent),
          label: 'Ajustes',
        ),
      ],
    );
  }
}
