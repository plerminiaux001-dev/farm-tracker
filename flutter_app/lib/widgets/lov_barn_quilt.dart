import 'package:material_ui/material_ui.dart';

/// Brand colors inspired by the LOV Farms Barn Quilt logo.
class LovColors {
  static const forestGreen = Color(0xFF0D6938);
  static const brightLeaf = Color(0xFF22C55E);
  static const harvestGold = Color(0xFFF5A623);
  static const morningSky = Color(0xFF38BDF8);

  // Dark surfaces (deep pine-charcoal, no M3 olive tint)
  static const darkBg = Color(0xFF0B120E);
  static const darkCard = Color(0xFF131F18);
  static const darkInput = Color(0xFF1A2A21);
  static const darkBorder = Color(0xFF263B2F);

  // Light surfaces (warm barn-cream)
  static const lightBg = Color(0xFFF6F3EB);
  static const lightCard = Color(0xFFFFFFFF);
  static const lightInput = Color(0xFFEDE9DE);
  static const lightBorder = Color(0xFFDAD3C3);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color mutedText(BuildContext context) =>
      isDark(context) ? const Color(0xFF94A3B8) : const Color(0xFF4F6156);

  static Color greenAccent(BuildContext context) =>
      isDark(context) ? brightLeaf : forestGreen;

  static Color skyAccent(BuildContext context) =>
      isDark(context) ? morningSky : const Color(0xFF0369A1);

  static Color goldAccent(BuildContext context) =>
      isDark(context) ? harvestGold : const Color(0xFFB45309);
}

/// Geometric Barn Quilt emblem drawn with CustomPainter, inspired by LOV_Barn_Quilt.ai.
class LovBarnQuiltMark extends StatelessWidget {
  const LovBarnQuiltMark({super.key, this.size = 32});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _BarnQuiltPainter()),
    );
  }
}

class _BarnQuiltPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final cell = s / 3;

    final green = Paint()..color = LovColors.forestGreen;
    final gold = Paint()..color = LovColors.harvestGold;
    final cream = Paint()..color = const Color(0xFFFAF8F2);

    // Clip to rounded square
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(s * 0.16),
    );
    canvas.clipRRect(rrect);
    canvas.drawRect(Offset.zero & size, cream);

    void drawTri(Offset a, Offset b, Offset c, Paint p) {
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(c.dx, c.dy)
        ..close();
      canvas.drawPath(path, p);
    }

    // 4 Corner triangles (Forest Green + Harvest Gold)
    // Top-left
    drawTri(Offset(0, 0), Offset(cell, 0), Offset(0, cell), gold);
    drawTri(Offset(cell, 0), Offset(cell, cell), Offset(0, cell), green);
    // Top-right
    drawTri(Offset(2 * cell, 0), Offset(s, 0), Offset(s, cell), gold);
    drawTri(Offset(2 * cell, 0), Offset(s, cell), Offset(2 * cell, cell), green);
    // Bottom-left
    drawTri(Offset(0, 2 * cell), Offset(cell, 2 * cell), Offset(0, s), green);
    drawTri(Offset(cell, 2 * cell), Offset(cell, s), Offset(0, s), gold);
    // Bottom-right
    drawTri(Offset(2 * cell, 2 * cell), Offset(s, 2 * cell), Offset(s, s), green);
    drawTri(Offset(2 * cell, 2 * cell), Offset(s, s), Offset(2 * cell, s), gold);

    // 4 Edge diamond-star triangles
    // Top center
    drawTri(Offset(cell, 0), Offset(2 * cell, 0), Offset(1.5 * cell, cell), green);
    drawTri(Offset(cell, 0), Offset(1.5 * cell, cell), Offset(cell, cell), gold);
    drawTri(Offset(2 * cell, 0), Offset(2 * cell, cell), Offset(1.5 * cell, cell), gold);
    // Bottom center
    drawTri(Offset(cell, s), Offset(2 * cell, s), Offset(1.5 * cell, 2 * cell), green);
    drawTri(Offset(cell, 2 * cell), Offset(1.5 * cell, 2 * cell), Offset(cell, s), gold);
    drawTri(Offset(2 * cell, 2 * cell), Offset(2 * cell, s), Offset(1.5 * cell, 2 * cell), gold);
    // Left center
    drawTri(Offset(0, cell), Offset(0, 2 * cell), Offset(cell, 1.5 * cell), green);
    drawTri(Offset(0, cell), Offset(cell, cell), Offset(cell, 1.5 * cell), gold);
    drawTri(Offset(0, 2 * cell), Offset(cell, 1.5 * cell), Offset(cell, 2 * cell), gold);
    // Right center
    drawTri(Offset(s, cell), Offset(s, 2 * cell), Offset(2 * cell, 1.5 * cell), green);
    drawTri(Offset(2 * cell, cell), Offset(s, cell), Offset(2 * cell, 1.5 * cell), gold);
    drawTri(Offset(2 * cell, 2 * cell), Offset(2 * cell, 1.5 * cell), Offset(s, 2 * cell), gold);

    // Center sunrise motif
    final center = Offset(s / 2, s * 0.56);
    canvas.drawCircle(center, cell * 0.24, gold);
    canvas.drawRect(
      Rect.fromLTWH(cell * 1.08, s * 0.56, cell * 0.84, cell * 0.26),
      green,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
