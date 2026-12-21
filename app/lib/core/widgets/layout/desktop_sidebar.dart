part of '../app_layout.dart';

/// Botão da marca que abre o menu lateral (equivalente ao botão Guide).
class _MenuButton extends StatefulWidget {
  final VoidCallback? onTap;
  final bool compact;

  const _MenuButton({required this.onTap, required this.compact});

  @override
  State<_MenuButton> createState() => _MenuButtonState();
}

class _MenuButtonState extends State<_MenuButton> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      onShowHoverHighlight: (v) => setState(() => _hovered = v),
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onTap?.call();
            return null;
          },
        ),
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: Motion.medium,
            curve: Motion.standard,
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(
              color: _hovered ? AppColors.surfaceAlt : AppColors.surface,
              borderRadius: Radii.smAll,
              border: Border.all(
                color: _focused
                    ? AppColors.accent
                    : (_hovered ? AppColors.border : AppColors.borderSubtle),
                width: _focused ? 2 : 1,
              ),
              boxShadow: _focused ? Elevation.focusRing(AppColors.accent) : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const BrandMark(size: 24, mono: true),
                if (!widget.compact) ...[
                  const SizedBox(width: 8),
                  Text(
                    'MENU',
                    style: AppTypography.label.copyWith(
                      fontSize: 10,
                      letterSpacing: 1.6,
                      color: _hovered ? AppColors.text : AppColors.textMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
