import 'dart:math' as math;
import 'package:flutter/material.dart';

enum ConsoleGlyph {
  nesCart,
  snesButtons,
  gameBoy,
  gbaWide,
  virtualBoy,
  n64Trident,
  dualScreen,
  cubeDisc,
  segaWave,
  saturnRing,
  dreamSwirl,
  psSymbols,
  pspWide,
  atariStick,
  huCard,
  arcadeCab,
  switchSplit,
}

class ConsoleBrand {
  final String coreId;
  final String deviceCode;
  final String deviceName;
  final Color primary;
  final Color secondary;
  final ConsoleGlyph glyph;

  const ConsoleBrand({
    required this.coreId,
    required this.deviceCode,
    required this.deviceName,
    required this.primary,
    required this.secondary,
    required this.glyph,
  });
}

class ConsoleBranding {
  static const Map<String, ConsoleBrand> _brands = {
    'fceumm': ConsoleBrand(
      coreId: 'fceumm',
      deviceCode: 'UE-8',
      deviceName: 'NES 8-Bit',
      primary: Color(0xFFE53935),
      secondary: Color(0xFFB71C1C),
      glyph: ConsoleGlyph.nesCart,
    ),
    'snes9x': ConsoleBrand(
      coreId: 'snes9x',
      deviceCode: 'UE-16',
      deviceName: 'Super Nintendo',
      primary: Color(0xFF7C4DFF),
      secondary: Color(0xFF536DFE),
      glyph: ConsoleGlyph.snesButtons,
    ),
    'gambatte': ConsoleBrand(
      coreId: 'gambatte',
      deviceCode: 'UE-GBC',
      deviceName: 'Game Boy / Color',
      primary: Color(0xFF9CCC65),
      secondary: Color(0xFF558B2F),
      glyph: ConsoleGlyph.gameBoy,
    ),
    'mgba': ConsoleBrand(
      coreId: 'mgba',
      deviceCode: 'UE-GBA',
      deviceName: 'Game Boy Advance',
      primary: Color(0xFF5C6BC0),
      secondary: Color(0xFF3949AB),
      glyph: ConsoleGlyph.gbaWide,
    ),
    'mednafen_vb': ConsoleBrand(
      coreId: 'mednafen_vb',
      deviceCode: 'UE-VB',
      deviceName: 'Virtual Boy',
      primary: Color(0xFFFF1744),
      secondary: Color(0xFF880E4F),
      glyph: ConsoleGlyph.virtualBoy,
    ),
    'mupen64plus_next': ConsoleBrand(
      coreId: 'mupen64plus_next',
      deviceCode: 'UE-64',
      deviceName: 'Nintendo 64',
      primary: Color(0xFF26A69A),
      secondary: Color(0xFFFFB300),
      glyph: ConsoleGlyph.n64Trident,
    ),
    'melonds': ConsoleBrand(
      coreId: 'melonds',
      deviceCode: 'UE-NDS',
      deviceName: 'Nintendo DS',
      primary: Color(0xFF78909C),
      secondary: Color(0xFF455A64),
      glyph: ConsoleGlyph.dualScreen,
    ),
    'citra': ConsoleBrand(
      coreId: 'citra',
      deviceCode: 'UE-3DS',
      deviceName: 'Nintendo 3DS',
      primary: Color(0xFFEF5350),
      secondary: Color(0xFF26C6DA),
      glyph: ConsoleGlyph.dualScreen,
    ),
    'dolphin': ConsoleBrand(
      coreId: 'dolphin',
      deviceCode: 'UE-GCW',
      deviceName: 'GameCube / Wii',
      primary: Color(0xFF6A5ACD),
      secondary: Color(0xFF38BDF8),
      glyph: ConsoleGlyph.cubeDisc,
    ),
    'genesis_plus_gx': ConsoleBrand(
      coreId: 'genesis_plus_gx',
      deviceCode: 'UE-MD',
      deviceName: 'Mega Drive / Master',
      primary: Color(0xFF2563EB),
      secondary: Color(0xFF1E3A8A),
      glyph: ConsoleGlyph.segaWave,
    ),
    'picodrive': ConsoleBrand(
      coreId: 'picodrive',
      deviceCode: 'UE-32X',
      deviceName: 'Sega 32X',
      primary: Color(0xFFF59E0B),
      secondary: Color(0xFF2563EB),
      glyph: ConsoleGlyph.segaWave,
    ),
    'mednafen_saturn': ConsoleBrand(
      coreId: 'mednafen_saturn',
      deviceCode: 'UE-SAT',
      deviceName: 'Sega Saturn',
      primary: Color(0xFF0EA5E9),
      secondary: Color(0xFF6366F1),
      glyph: ConsoleGlyph.saturnRing,
    ),
    'flycast': ConsoleBrand(
      coreId: 'flycast',
      deviceCode: 'UE-DC',
      deviceName: 'Sega Dreamcast',
      primary: Color(0xFFFF6D00),
      secondary: Color(0xFFFF9100),
      glyph: ConsoleGlyph.dreamSwirl,
    ),
    'pcsx_rearmed': ConsoleBrand(
      coreId: 'pcsx_rearmed',
      deviceCode: 'UE-PS1',
      deviceName: 'PlayStation 1',
      primary: Color(0xFF14B8A6),
      secondary: Color(0xFF3B82F6),
      glyph: ConsoleGlyph.psSymbols,
    ),
    'swanstation': ConsoleBrand(
      coreId: 'swanstation',
      deviceCode: 'UE-PS1',
      deviceName: 'PlayStation 1',
      primary: Color(0xFF14B8A6),
      secondary: Color(0xFF3B82F6),
      glyph: ConsoleGlyph.psSymbols,
    ),
    'pcsx2': ConsoleBrand(
      coreId: 'pcsx2',
      deviceCode: 'UE-PS2',
      deviceName: 'PlayStation 2',
      primary: Color(0xFF2563EB),
      secondary: Color(0xFF06B6D4),
      glyph: ConsoleGlyph.psSymbols,
    ),
    'ppsspp': ConsoleBrand(
      coreId: 'ppsspp',
      deviceCode: 'UE-PSP',
      deviceName: 'PlayStation Portable',
      primary: Color(0xFF38BDF8),
      secondary: Color(0xFF1D4ED8),
      glyph: ConsoleGlyph.pspWide,
    ),
    'stella': ConsoleBrand(
      coreId: 'stella',
      deviceCode: 'UE-2600',
      deviceName: 'Atari 2600',
      primary: Color(0xFFD97706),
      secondary: Color(0xFF92400E),
      glyph: ConsoleGlyph.atariStick,
    ),
    'prosystem': ConsoleBrand(
      coreId: 'prosystem',
      deviceCode: 'UE-7800',
      deviceName: 'Atari 7800',
      primary: Color(0xFFEA580C),
      secondary: Color(0xFF7C2D12),
      glyph: ConsoleGlyph.atariStick,
    ),
    'handy': ConsoleBrand(
      coreId: 'handy',
      deviceCode: 'UE-LYNX',
      deviceName: 'Atari Lynx',
      primary: Color(0xFFF97316),
      secondary: Color(0xFF475569),
      glyph: ConsoleGlyph.gbaWide,
    ),
    'mednafen_pce_fast': ConsoleBrand(
      coreId: 'mednafen_pce_fast',
      deviceCode: 'UE-PCE',
      deviceName: 'PC Engine / TG-16',
      primary: Color(0xFFFB7185),
      secondary: Color(0xFFE11D48),
      glyph: ConsoleGlyph.huCard,
    ),
    'mednafen_ngp': ConsoleBrand(
      coreId: 'mednafen_ngp',
      deviceCode: 'UE-NGP',
      deviceName: 'Neo Geo Pocket',
      primary: Color(0xFFEAB308),
      secondary: Color(0xFF2563EB),
      glyph: ConsoleGlyph.gbaWide,
    ),
    'mednafen_wswan': ConsoleBrand(
      coreId: 'mednafen_wswan',
      deviceCode: 'UE-WS',
      deviceName: 'WonderSwan',
      primary: Color(0xFF22D3EE),
      secondary: Color(0xFF0284C7),
      glyph: ConsoleGlyph.gameBoy,
    ),
    'fbneo': ConsoleBrand(
      coreId: 'fbneo',
      deviceCode: 'UE-ARC',
      deviceName: 'Arcade / Neo Geo',
      primary: Color(0xFFF43F5E),
      secondary: Color(0xFFF59E0B),
      glyph: ConsoleGlyph.arcadeCab,
    ),
    'ue_ps3': ConsoleBrand(
      coreId: 'ue_ps3',
      deviceCode: 'UE-PS3',
      deviceName: 'PlayStation 3',
      primary: Color(0xFF6366F1),
      secondary: Color(0xFF1E1B4B),
      glyph: ConsoleGlyph.psSymbols,
    ),
    'ue_vita': ConsoleBrand(
      coreId: 'ue_vita',
      deviceCode: 'UE-VITA',
      deviceName: 'PlayStation Vita',
      primary: Color(0xFF06B6D4),
      secondary: Color(0xFF1D4ED8),
      glyph: ConsoleGlyph.pspWide,
    ),
    'ue_wiiu': ConsoleBrand(
      coreId: 'ue_wiiu',
      deviceCode: 'UE-WIIU',
      deviceName: 'Nintendo Wii U',
      primary: Color(0xFF00ACC1),
      secondary: Color(0xFF0277BD),
      glyph: ConsoleGlyph.pspWide,
    ),
    'ue_switch': ConsoleBrand(
      coreId: 'ue_switch',
      deviceCode: 'UE-NSW',
      deviceName: 'Nintendo Switch',
      primary: Color(0xFFE11D48),
      secondary: Color(0xFF0EA5E9),
      glyph: ConsoleGlyph.switchSplit,
    ),
    'ryujinx': ConsoleBrand(
      coreId: 'ryujinx',
      deviceCode: 'UE-NSW',
      deviceName: 'Nintendo Switch',
      primary: Color(0xFFE11D48),
      secondary: Color(0xFF0EA5E9),
      glyph: ConsoleGlyph.switchSplit,
    ),
  };

  static ConsoleBrand of(String coreId) {
    return _brands[coreId] ??
        ConsoleBrand(
          coreId: coreId,
          deviceCode: 'UE-EMU',
          deviceName: coreId.toUpperCase(),
          primary: const Color(0xFF3B82F6),
          secondary: const Color(0xFF1E40AF),
          glyph: ConsoleGlyph.arcadeCab,
        );
  }
}

/// Logo vetorial exclusiva para cada console, seguindo um único padrão visual.
class ConsoleLogo extends StatelessWidget {
  final ConsoleBrand brand;
  final double size;
  final bool showCode;

  const ConsoleLogo({
    super.key,
    required this.brand,
    this.size = 48,
    this.showCode = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(size * 0.24),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [brand.primary, brand.secondary],
            ),
            boxShadow: [
              BoxShadow(
                color: brand.primary.withValues(alpha: 0.35),
                blurRadius: size * 0.28,
                offset: const Offset(0, 4),
              ),
            ],
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.22),
              width: 1.2,
            ),
          ),
          child: CustomPaint(
            painter: _ConsoleGlyphPainter(brand.glyph),
          ),
        ),
        if (showCode) ...[
          const SizedBox(height: 6),
          Text(
            brand.deviceCode,
            style: TextStyle(
              fontSize: math.max(10, size * 0.2),
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
              color: Colors.white.withValues(alpha: 0.9),
            ),
          ),
        ],
      ],
    );
  }
}

class _ConsoleGlyphPainter extends CustomPainter {
  final ConsoleGlyph glyph;

  _ConsoleGlyphPainter(this.glyph);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.065
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    switch (glyph) {
      case ConsoleGlyph.nesCart:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.22, h * 0.18, w * 0.56, h * 0.64),
            Radius.circular(w * 0.08),
          ),
          stroke,
        );
        canvas.drawLine(Offset(w * 0.34, h * 0.22), Offset(w * 0.34, h * 0.56), stroke);
        canvas.drawRect(Rect.fromLTWH(w * 0.45, h * 0.32, w * 0.22, h * 0.28), fill);
      case ConsoleGlyph.snesButtons:
        final r = w * 0.095;
        canvas.drawCircle(Offset(w * 0.50, h * 0.30), r, fill);
        canvas.drawCircle(Offset(w * 0.50, h * 0.70), r, fill);
        canvas.drawCircle(Offset(w * 0.30, h * 0.50), r, fill);
        canvas.drawCircle(Offset(w * 0.70, h * 0.50), r, fill);
      case ConsoleGlyph.gameBoy:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.26, h * 0.16, w * 0.48, h * 0.68),
            Radius.circular(w * 0.1),
          ),
          stroke,
        );
        canvas.drawRect(Rect.fromLTWH(w * 0.34, h * 0.26, w * 0.32, h * 0.24), fill);
        canvas.drawCircle(Offset(w * 0.60, h * 0.66), w * 0.055, fill);
      case ConsoleGlyph.gbaWide:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.14, h * 0.28, w * 0.72, h * 0.44),
            Radius.circular(w * 0.16),
          ),
          stroke,
        );
        canvas.drawRect(Rect.fromLTWH(w * 0.34, h * 0.37, w * 0.32, h * 0.26), fill);
      case ConsoleGlyph.virtualBoy:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.18, h * 0.26, w * 0.64, h * 0.34),
            Radius.circular(w * 0.08),
          ),
          stroke,
        );
        canvas.drawLine(Offset(w * 0.38, h * 0.62), Offset(w * 0.30, h * 0.80), stroke);
        canvas.drawLine(Offset(w * 0.62, h * 0.62), Offset(w * 0.70, h * 0.80), stroke);
      case ConsoleGlyph.n64Trident:
        final p = Path()
          ..moveTo(w * 0.22, h * 0.74)
          ..lineTo(w * 0.22, h * 0.28)
          ..lineTo(w * 0.50, h * 0.58)
          ..lineTo(w * 0.78, h * 0.28)
          ..lineTo(w * 0.78, h * 0.74);
        canvas.drawPath(p, stroke);
      case ConsoleGlyph.dualScreen:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.24, h * 0.18, w * 0.52, h * 0.28),
            Radius.circular(w * 0.06),
          ),
          stroke,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.24, h * 0.54, w * 0.52, h * 0.28),
            Radius.circular(w * 0.06),
          ),
          stroke,
        );
      case ConsoleGlyph.cubeDisc:
        final hex = Path()
          ..moveTo(w * 0.50, h * 0.18)
          ..lineTo(w * 0.78, h * 0.34)
          ..lineTo(w * 0.78, h * 0.66)
          ..lineTo(w * 0.50, h * 0.82)
          ..lineTo(w * 0.22, h * 0.66)
          ..lineTo(w * 0.22, h * 0.34)
          ..close();
        canvas.drawPath(hex, stroke);
        canvas.drawCircle(Offset(w * 0.50, h * 0.50), w * 0.10, fill);
      case ConsoleGlyph.segaWave:
        final wave = Path()
          ..moveTo(w * 0.72, h * 0.28)
          ..quadraticBezierTo(w * 0.28, h * 0.22, w * 0.30, h * 0.44)
          ..quadraticBezierTo(w * 0.72, h * 0.54, w * 0.70, h * 0.72)
          ..quadraticBezierTo(w * 0.30, h * 0.78, w * 0.26, h * 0.70);
        canvas.drawPath(wave, stroke);
      case ConsoleGlyph.saturnRing:
        canvas.drawCircle(Offset(w * 0.50, h * 0.50), w * 0.20, stroke);
        canvas.save();
        canvas.translate(w * 0.50, h * 0.50);
        canvas.rotate(-0.4);
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: w * 0.74, height: h * 0.22),
          stroke,
        );
        canvas.restore();
      case ConsoleGlyph.dreamSwirl:
        final arc = Path();
        for (double a = 0; a < 4.2 * math.pi; a += 0.15) {
          final r = w * 0.024 * a;
          final x = w * 0.50 + r * math.cos(a);
          final y = h * 0.50 + r * math.sin(a);
          if (a == 0) {
            arc.moveTo(x, y);
          } else {
            arc.lineTo(x, y);
          }
        }
        canvas.drawPath(arc, stroke);
      case ConsoleGlyph.psSymbols:
        // Triângulo, círculo, cruz e quadrado estilizados
        final tri = Path()
          ..moveTo(w * 0.50, h * 0.20)
          ..lineTo(w * 0.60, h * 0.36)
          ..lineTo(w * 0.40, h * 0.36)
          ..close();
        canvas.drawPath(tri, stroke);
        canvas.drawCircle(Offset(w * 0.70, h * 0.54), w * 0.09, stroke);
        canvas.drawRect(Rect.fromLTWH(w * 0.22, h * 0.46, w * 0.16, h * 0.16), stroke);
        canvas.drawLine(Offset(w * 0.43, h * 0.66), Offset(w * 0.57, h * 0.80), stroke);
        canvas.drawLine(Offset(w * 0.57, h * 0.66), Offset(w * 0.43, h * 0.80), stroke);
      case ConsoleGlyph.pspWide:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.12, h * 0.30, w * 0.76, h * 0.40),
            Radius.circular(w * 0.18),
          ),
          stroke,
        );
        canvas.drawRect(Rect.fromLTWH(w * 0.28, h * 0.39, w * 0.44, h * 0.22), fill);
      case ConsoleGlyph.atariStick:
        canvas.drawLine(Offset(w * 0.50, h * 0.24), Offset(w * 0.50, h * 0.64), stroke);
        canvas.drawCircle(Offset(w * 0.50, h * 0.24), w * 0.09, fill);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.22, h * 0.64, w * 0.56, h * 0.16),
            Radius.circular(w * 0.06),
          ),
          stroke,
        );
      case ConsoleGlyph.huCard:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.24, h * 0.20, w * 0.52, h * 0.60),
            Radius.circular(w * 0.07),
          ),
          stroke,
        );
        canvas.drawLine(Offset(w * 0.34, h * 0.68), Offset(w * 0.66, h * 0.68), stroke);
        canvas.drawLine(Offset(w * 0.34, h * 0.56), Offset(w * 0.66, h * 0.56), stroke);
      case ConsoleGlyph.arcadeCab:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.24, h * 0.18, w * 0.52, h * 0.64),
            Radius.circular(w * 0.08),
          ),
          stroke,
        );
        canvas.drawRect(Rect.fromLTWH(w * 0.33, h * 0.28, w * 0.34, h * 0.24), fill);
        canvas.drawCircle(Offset(w * 0.42, h * 0.66), w * 0.055, fill);
        canvas.drawCircle(Offset(w * 0.58, h * 0.66), w * 0.055, fill);
      case ConsoleGlyph.switchSplit:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.20, h * 0.20, w * 0.24, h * 0.60),
            Radius.circular(w * 0.10),
          ),
          stroke,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.56, h * 0.20, w * 0.24, h * 0.60),
            Radius.circular(w * 0.10),
          ),
          stroke,
        );
        canvas.drawCircle(Offset(w * 0.32, h * 0.38), w * 0.05, fill);
        canvas.drawCircle(Offset(w * 0.68, h * 0.60), w * 0.05, fill);
    }
  }

  @override
  bool shouldRepaint(covariant _ConsoleGlyphPainter oldDelegate) =>
      oldDelegate.glyph != glyph;
}
