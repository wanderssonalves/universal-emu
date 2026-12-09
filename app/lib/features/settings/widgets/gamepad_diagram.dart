import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/tokens.dart';

/// Ilustração vetorial de alta qualidade de um gamepad com linhas de chamada
/// conectando cada botão à sua função atual.
class GamepadDiagram extends StatelessWidget {
  final Map<String, String> bindings;

  const GamepadDiagram({super.key, required this.bindings});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Spacing.lg),
      decoration: AppTheme.cardDecoration(radius: Radii.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.sports_esports_rounded,
                  size: 18, color: AppColors.accent),
              SizedBox(width: Spacing.sm),
              Text(
                'Controles & Gamepad',
                style: AppTypography.title,
              ),
            ],
          ),
          const SizedBox(height: Spacing.xxs),
          Text(
            'Mapeamento padrão (pode ser editado na aba "Controles").',
            style: AppTypography.caption.copyWith(color: AppColors.textMuted),
          ),
          const SizedBox(height: Spacing.md),
          SizedBox(
            height: 186,
            width: double.infinity,
            child: Row(
              children: [
                // Left labels
                Expanded(
                  flex: 3,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _calloutLabel('LT', bindings['LT'] ?? 'Ação Secundária',
                          alignRight: true),
                      _calloutLabel('LB', bindings['LB'] ?? 'Trocar Categoria',
                          alignRight: true),
                      _calloutLabel('L', bindings['L'] ?? 'Movimento',
                          alignRight: true),
                      _calloutLabel('D-Pad', bindings['D-Pad'] ?? 'Navegar',
                          alignRight: true),
                    ],
                  ),
                ),
                // Center gamepad canvas
                Expanded(
                  flex: 5,
                  child: CustomPaint(
                    painter: _GamepadPainter(),
                    child: const SizedBox.expand(),
                  ),
                ),
                // Right labels
                Expanded(
                  flex: 3,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _calloutLabel('RT', bindings['RT'] ?? 'Ação Principal'),
                      _calloutLabel('RB', bindings['RB'] ?? 'Menu Rápido'),
                      _calloutLabel('Y', bindings['Y'] ?? 'Opções / Extra',
                          badgeColor: AppColors.warning),
                      _calloutLabel('B', bindings['B'] ?? 'Voltar / Cancelar',
                          badgeColor: AppColors.danger),
                      _calloutLabel('A', bindings['A'] ?? 'Confirmar / Jogar',
                          badgeColor: AppColors.success),
                      _calloutLabel('X', bindings['X'] ?? 'Abrir Menu',
                          badgeColor: AppColors.accent),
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

  Widget _calloutLabel(
    String key,
    String desc, {
    bool alignRight = false,
    Color? badgeColor,
  }) {
    final color = badgeColor ?? AppColors.accent;
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: Spacing.xxs),
      decoration: BoxDecoration(
        color: badgeColor != null
            ? color.withValues(alpha: 0.16)
            : AppColors.accentSoft,
        borderRadius: Radii.xsAll,
        border: Border.all(
          color: color.withValues(alpha: 0.65),
        ),
      ),
      child: Text(
        key,
        style: AppTypography.label.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: badgeColor ?? AppColors.text,
        ),
      ),
    );

    final label = Flexible(
      child: Text(
        desc,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.caption.copyWith(color: AppColors.textMuted),
      ),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: alignRight
          ? [label, const SizedBox(width: 6), badge]
          : [badge, const SizedBox(width: 6), label],
    );
  }
}

class _GamepadPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2 + 4;
    final w = size.width * 0.78;
    final h = size.height * 0.72;

    // Callout connector lines
    final linePaint = Paint()
      ..color = AppColors.border
      ..strokeWidth = 1.1;

    canvas.drawLine(Offset(6, cy - h * 0.38), Offset(cx - w * 0.30, cy - h * 0.38), linePaint);
    canvas.drawLine(Offset(6, cy - h * 0.16), Offset(cx - w * 0.34, cy - h * 0.26), linePaint);
    canvas.drawLine(Offset(6, cy + h * 0.08), Offset(cx - w * 0.28, cy - h * 0.02), linePaint);
    canvas.drawLine(Offset(6, cy + h * 0.32), Offset(cx - w * 0.16, cy + h * 0.16), linePaint);

    canvas.drawLine(Offset(size.width - 6, cy - h * 0.42), Offset(cx + w * 0.30, cy - h * 0.38), linePaint);
    canvas.drawLine(Offset(size.width - 6, cy - h * 0.24), Offset(cx + w * 0.34, cy - h * 0.26), linePaint);
    canvas.drawLine(Offset(size.width - 6, cy - h * 0.06), Offset(cx + w * 0.28, cy - h * 0.08), linePaint);
    canvas.drawLine(Offset(size.width - 6, cy + h * 0.10), Offset(cx + w * 0.34, cy + h * 0.00), linePaint);
    canvas.drawLine(Offset(size.width - 6, cy + h * 0.26), Offset(cx + w * 0.28, cy + h * 0.08), linePaint);
    canvas.drawLine(Offset(size.width - 6, cy + h * 0.42), Offset(cx + w * 0.22, cy + h * 0.00), linePaint);

    // Bumpers
    final bumperPaint = Paint()
      ..color = AppColors.surfaceAlt
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx - w * 0.28, cy - h * 0.36), width: w * 0.26, height: h * 0.12),
        const Radius.circular(Radii.sm),
      ),
      bumperPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx + w * 0.28, cy - h * 0.36), width: w * 0.26, height: h * 0.12),
        const Radius.circular(Radii.sm),
      ),
      bumperPaint,
    );

    // Controller body silhouette
    final body = Path()
      ..moveTo(cx - w * 0.34, cy - h * 0.32)
      ..quadraticBezierTo(cx, cy - h * 0.40, cx + w * 0.34, cy - h * 0.32)
      ..quadraticBezierTo(cx + w * 0.50, cy - h * 0.20, cx + w * 0.48, cy + h * 0.26)
      ..quadraticBezierTo(cx + w * 0.44, cy + h * 0.52, cx + w * 0.28, cy + h * 0.42)
      ..quadraticBezierTo(cx + w * 0.18, cy + h * 0.22, cx, cy + h * 0.22)
      ..quadraticBezierTo(cx - w * 0.18, cy + h * 0.22, cx - w * 0.28, cy + h * 0.42)
      ..quadraticBezierTo(cx - w * 0.44, cy + h * 0.52, cx - w * 0.48, cy + h * 0.26)
      ..quadraticBezierTo(cx - w * 0.50, cy - h * 0.20, cx - w * 0.34, cy - h * 0.32)
      ..close();

    final bodyFill = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [AppColors.surfaceAlt, AppColors.bg],
      ).createShader(Rect.fromCenter(center: Offset(cx, cy), width: w, height: h));

    final bodyStroke = Paint()
      ..color = AppColors.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;

    canvas.drawPath(body, bodyFill);
    canvas.drawPath(body, bodyStroke);

    // Guide center button
    canvas.drawCircle(
      Offset(cx, cy - h * 0.16),
      h * 0.08,
      Paint()..color = AppColors.accentSoft,
    );
    canvas.drawCircle(
      Offset(cx, cy - h * 0.16),
      h * 0.055,
      Paint()..color = AppColors.accent,
    );

    // Left stick & Right stick
    final stickOuter = Paint()..color = AppColors.bg;
    final stickInner = Paint()
      ..color = AppColors.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    for (final pt in [Offset(cx - w * 0.26, cy - h * 0.04), Offset(cx + w * 0.14, cy + h * 0.12)]) {
      canvas.drawCircle(pt, h * 0.11, stickOuter);
      canvas.drawCircle(pt, h * 0.09, stickInner);
    }

    // D-Pad
    final dpadCenter = Offset(cx - w * 0.15, cy + h * 0.13);
    final dpadPaint = Paint()..color = AppColors.bg;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: dpadCenter, width: h * 0.22, height: h * 0.075),
        const Radius.circular(3),
      ),
      dpadPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: dpadCenter, width: h * 0.075, height: h * 0.22),
        const Radius.circular(3),
      ),
      dpadPaint,
    );

    // ABXY colored buttons
    final btnR = h * 0.052;
    final abxyCenter = Offset(cx + w * 0.28, cy - h * 0.02);
    final offset = h * 0.095;
    canvas.drawCircle(abxyCenter.translate(0, -offset), btnR, Paint()..color = AppColors.warning); // Y
    canvas.drawCircle(abxyCenter.translate(offset, 0), btnR, Paint()..color = AppColors.danger); // B
    canvas.drawCircle(abxyCenter.translate(0, offset), btnR, Paint()..color = AppColors.success); // A
    canvas.drawCircle(abxyCenter.translate(-offset, 0), btnR, Paint()..color = AppColors.accent); // X
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
