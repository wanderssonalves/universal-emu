part of 'ryujinx_controller_config.dart';

class _ProControllerPainter extends CustomPainter {
  final String? highlightedButton;
  final int liveMask;

  _ProControllerPainter({this.highlightedButton, this.liveMask = 0});

  bool _pressed(int bit) => (liveMask & (1 << bit)) != 0;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2 + 6;
    final w = size.width * 0.72;
    final h = size.height * 0.78;

    // Shoulders L / R
    final shoulderPaint = Paint()..color = AppColors.surfaceAlt;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx - w * 0.28, cy - h * 0.42),
          width: w * 0.28,
          height: h * 0.14,
        ),
        const Radius.circular(Radii.md),
      ),
      shoulderPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx + w * 0.28, cy - h * 0.42),
          width: w * 0.28,
          height: h * 0.14,
        ),
        const Radius.circular(Radii.md),
      ),
      shoulderPaint,
    );

    // Grips
    final gripPaint = Paint()..color = AppColors.surface;
    final leftGrip = Path()
      ..moveTo(cx - w * 0.44, cy - h * 0.18)
      ..quadraticBezierTo(
        cx - w * 0.54,
        cy + h * 0.28,
        cx - w * 0.44,
        cy + h * 0.46,
      )
      ..quadraticBezierTo(
        cx - w * 0.34,
        cy + h * 0.54,
        cx - w * 0.24,
        cy + h * 0.32,
      )
      ..lineTo(cx - w * 0.18, cy + h * 0.10)
      ..close();
    final rightGrip = Path()
      ..moveTo(cx + w * 0.44, cy - h * 0.18)
      ..quadraticBezierTo(
        cx + w * 0.54,
        cy + h * 0.28,
        cx + w * 0.44,
        cy + h * 0.46,
      )
      ..quadraticBezierTo(
        cx + w * 0.34,
        cy + h * 0.54,
        cx + w * 0.24,
        cy + h * 0.32,
      )
      ..lineTo(cx + w * 0.18, cy + h * 0.10)
      ..close();
    canvas.drawPath(leftGrip, gripPaint);
    canvas.drawPath(rightGrip, gripPaint);

    // Center Pro Controller body
    final body = Path()
      ..moveTo(cx - w * 0.36, cy - h * 0.38)
      ..quadraticBezierTo(cx, cy - h * 0.44, cx + w * 0.36, cy - h * 0.38)
      ..quadraticBezierTo(
        cx + w * 0.48,
        cy - h * 0.26,
        cx + w * 0.42,
        cy + h * 0.14,
      )
      ..quadraticBezierTo(
        cx + w * 0.30,
        cy + h * 0.24,
        cx,
        cy + h * 0.22,
      )
      ..quadraticBezierTo(
        cx - w * 0.30,
        cy + h * 0.24,
        cx - w * 0.42,
        cy + h * 0.14,
      )
      ..quadraticBezierTo(
        cx - w * 0.48,
        cy - h * 0.26,
        cx - w * 0.36,
        cy - h * 0.38,
      )
      ..close();
    canvas.drawPath(body, Paint()..color = AppColors.bg);
    canvas.drawPath(
      body,
      Paint()
        ..color = AppColors.border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // Left stick & Right stick (Pro Controller asymmetric layout)
    final stickFill = Paint()..color = AppColors.surfaceAlt;
    final stickRing = Paint()
      ..color = AppColors.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    final lStick = Offset(cx - w * 0.28, cy - h * 0.14);
    final rStick = Offset(cx + w * 0.12, cy + h * 0.04);
    for (final pt in [lStick, rStick]) {
      canvas.drawCircle(pt, h * 0.105, stickFill);
      canvas.drawCircle(pt, h * 0.105, stickRing);
    }

    // D-Pad
    final dpad = Offset(cx - w * 0.14, cy + h * 0.05);
    final dpadPaint = Paint()..color = AppColors.surfaceAlt;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: dpad, width: h * 0.24, height: h * 0.08),
        const Radius.circular(3),
      ),
      dpadPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: dpad, width: h * 0.08, height: h * 0.24),
        const Radius.circular(3),
      ),
      dpadPaint,
    );

    // Center small buttons (-, +, Capture, Home)
    final smallPaint = Paint()..color = AppColors.border;
    canvas.drawCircle(
      Offset(cx - w * 0.12, cy - h * 0.24),
      h * 0.032,
      smallPaint,
    );
    canvas.drawCircle(
      Offset(cx + w * 0.12, cy - h * 0.24),
      h * 0.032,
      smallPaint,
    );
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(cx - w * 0.06, cy - h * 0.12),
        width: h * 0.06,
        height: h * 0.06,
      ),
      smallPaint,
    );
    canvas.drawCircle(
      Offset(cx + w * 0.08, cy - h * 0.12),
      h * 0.038,
      smallPaint,
    );

    // ABXY buttons (acendem em Ember ao vivo quando pressionados no controle)
    final btnR = h * 0.058;
    final abxy = Offset(cx + w * 0.28, cy - h * 0.14);
    final d = h * 0.11;
    Paint btnPaint(String name, int bit) => Paint()
      ..color = (highlightedButton == name || _pressed(bit))
          ? AppColors.accent
          : AppColors.surfaceAlt;

    canvas.drawCircle(abxy.translate(0, -d), btnR, btnPaint('X', 9));
    canvas.drawCircle(abxy.translate(d, 0), btnR, btnPaint('A', 8));
    canvas.drawCircle(abxy.translate(0, d), btnR, btnPaint('B', 0));
    canvas.drawCircle(abxy.translate(-d, 0), btnR, btnPaint('Y', 1));
  }

  @override
  bool shouldRepaint(covariant _ProControllerPainter oldDelegate) =>
      oldDelegate.highlightedButton != highlightedButton ||
      oldDelegate.liveMask != liveMask;
}
