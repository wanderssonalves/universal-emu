import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

enum BadgeVariant { success, warning, danger, info, neutral }

class StatusBadge extends StatelessWidget {
  final String label;
  final BadgeVariant variant;
  final IconData? icon;

  const StatusBadge({
    super.key,
    required this.label,
    this.variant = BadgeVariant.neutral,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final (Color color, Color bg) = switch (variant) {
      BadgeVariant.success => (
          AppColors.greenAction,
          AppColors.greenAction.withValues(alpha: 0.14),
        ),
      BadgeVariant.warning => (
          AppColors.yellowAlert,
          AppColors.yellowAlert.withValues(alpha: 0.14),
        ),
      BadgeVariant.danger => (
          AppColors.redDanger,
          AppColors.redDanger.withValues(alpha: 0.14),
        ),
      BadgeVariant.info => (
          AppColors.blueAccent,
          AppColors.bluePrimary.withValues(alpha: 0.18),
        ),
      BadgeVariant.neutral => (
          AppColors.textSecondary,
          Colors.white.withValues(alpha: 0.06),
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class FocusableButton extends StatefulWidget {
  final VoidCallback? onPressed;
  final Widget child;
  final Color backgroundColor;
  final Color? borderColor;
  final Color? glowColor;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  const FocusableButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.backgroundColor = AppColors.bluePrimary,
    this.borderColor,
    this.glowColor,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    this.borderRadius = 10,
  });

  @override
  State<FocusableButton> createState() => _FocusableButtonState();
}

class _FocusableButtonState extends State<FocusableButton> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final active = _hovered || _focused;
    final glow = widget.glowColor ?? widget.backgroundColor;

    return FocusableActionDetector(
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
        cursor: widget.onPressed != null
            ? SystemMouseCursors.click
            : SystemMouseCursors.basic,
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: widget.padding,
            decoration: BoxDecoration(
              color: active
                  ? Color.lerp(widget.backgroundColor, Colors.white, 0.08)
                  : widget.backgroundColor,
              borderRadius: BorderRadius.circular(widget.borderRadius),
              border: Border.all(
                color: _focused
                    ? AppColors.blueAccent
                    : (widget.borderColor ?? Colors.white.withValues(alpha: 0.14)),
                width: _focused ? 2 : 1,
              ),
              boxShadow: active || widget.glowColor != null
                  ? [
                      BoxShadow(
                        color: glow.withValues(alpha: active ? 0.48 : 0.28),
                        blurRadius: active ? 16 : 10,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: DefaultTextStyle(
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
