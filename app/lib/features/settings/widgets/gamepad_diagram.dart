import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Ilustração vetorial de alta qualidade de um gamepad com linhas de chamada
/// conectando cada botão à sua função atual.
class GamepadDiagram extends StatelessWidget {
  final Map<String, String> bindings;

  const GamepadDiagram({super.key, required this.bindings});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.neonCardDecoration(radius: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.sports_esports_rounded,
                  size: 18, color: AppColors.blueAccent),
              SizedBox(width: 8),
              Text(
                'Controles & Gamepad',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          const Text(
            'Mapeamento padrão (pode ser editado na aba "Controles").',
            style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 12),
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
                          badgeColor: AppColors.yellowAlert),
                      _calloutLabel('B', bindings['B'] ?? 'Voltar / Cancelar',
                          badgeColor: AppColors.redDanger),
                      _calloutLabel('A', bindings['A'] ?? 'Confirmar / Jogar',
                          badgeColor: AppColors.greenAction),
                      _calloutLabel('X', bindings['X'] ?? 'Abrir Menu',
                          badgeColor: AppColors.bluePrimary),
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
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: (badgeColor ?? AppColors.bluePrimary).withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: (badgeColor ?? AppColors.border).withValues(alpha: 0.8),
        ),
      ),
      child: Text(
        key,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          color: badgeColor ?? AppColors.textPrimary,
        ),
      ),
    );

    final label = Flexible(
      child: Text(
        desc,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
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
      ..color = AppColors.blueAccent.withValues(alpha: 0.35)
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
      ..color = const Color(0xFF1F2A3E)
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx - w * 0.28, cy - h * 0.36), width: w * 0.26, height: h * 0.12),
        const Radius.circular(8),
      ),
      bumperPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx + w * 0.28, cy - h * 0.36), width: w * 0.26, height: h * 0.12),
        const Radius.circular(8),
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
        colors: [Color(0xFF263248), Color(0xFF131926)],
      ).createShader(Rect.fromCenter(center: Offset(cx, cy), width: w, height: h));

    final bodyStroke = Paint()
      ..color = AppColors.blueAccent.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;

    canvas.drawPath(body, bodyFill);
    canvas.drawPath(body, bodyStroke);

    // Guide glow button
    canvas.drawCircle(
      Offset(cx, cy - h * 0.16),
      h * 0.08,
      Paint()..color = AppColors.blueAccent.withValues(alpha: 0.25),
    );
    canvas.drawCircle(
      Offset(cx, cy - h * 0.16),
      h * 0.055,
      Paint()..color = AppColors.blueAccent,
    );

    // Left stick & Right stick
    final stickOuter = Paint()..color = const Color(0xFF0B0E14);
    final stickInner = Paint()
      ..color = const Color(0xFF2D3B55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    for (final pt in [Offset(cx - w * 0.26, cy - h * 0.04), Offset(cx + w * 0.14, cy + h * 0.12)]) {
      canvas.drawCircle(pt, h * 0.11, stickOuter);
      canvas.drawCircle(pt, h * 0.09, stickInner);
    }

    // D-Pad
    final dpadCenter = Offset(cx - w * 0.15, cy + h * 0.13);
    final dpadPaint = Paint()..color = const Color(0xFF0E131D);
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
    canvas.drawCircle(abxyCenter.translate(0, -offset), btnR, Paint()..color = AppColors.yellowAlert); // Y
    canvas.drawCircle(abxyCenter.translate(offset, 0), btnR, Paint()..color = AppColors.redDanger); // B
    canvas.drawCircle(abxyCenter.translate(0, offset), btnR, Paint()..color = AppColors.greenAction); // A
    canvas.drawCircle(abxyCenter.translate(-offset, 0), btnR, Paint()..color = AppColors.bluePrimary); // X
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
