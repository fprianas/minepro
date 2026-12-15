import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/theme/minepro_theme.dart';

/// Vector recreation of the circular amber-gold Mine Pro "M" ribbon logo
/// (red left fold + white right fold).
class MineProLogo extends StatelessWidget {
  final double size;

  const MineProLogo({super.key, this.size = 40});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _MineProLogoPainter()),
    );
  }
}

class _MineProLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w / 2, h / 2);
    final radius = w / 2;

    // Circular amber-gold background
    final bgPaint = Paint()..color = MineProColors.brandGold;
    canvas.drawCircle(center, radius, bgPaint);

    // Clip M ribbon cleanly inside circle with slight padding
    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: center, radius: radius * 0.96)),
    );

    // Left outer pillar (bright red)
    final leftPillar = Path()
      ..moveTo(w * 0.17, h * 0.24)
      ..lineTo(w * 0.34, h * 0.17)
      ..lineTo(w * 0.34, h * 0.80)
      ..lineTo(w * 0.17, h * 0.72)
      ..close();
    canvas.drawPath(leftPillar, Paint()..color = MineProColors.brandRed);

    // Left diagonal ribbon fold (darker crimson)
    final leftFold = Path()
      ..moveTo(w * 0.34, h * 0.17)
      ..lineTo(w * 0.50, h * 0.32)
      ..lineTo(w * 0.50, h * 0.62)
      ..lineTo(w * 0.34, h * 0.48)
      ..close();
    canvas.drawPath(leftFold, Paint()..color = MineProColors.brandRedDark);

    // Right diagonal ribbon fold (soft silver-white)
    final rightFold = Path()
      ..moveTo(w * 0.50, h * 0.32)
      ..lineTo(w * 0.66, h * 0.17)
      ..lineTo(w * 0.66, h * 0.48)
      ..lineTo(w * 0.50, h * 0.62)
      ..close();
    canvas.drawPath(rightFold, Paint()..color = const Color(0xFFE2E8F0));

    // Right outer pillar (crisp white)
    final rightPillar = Path()
      ..moveTo(w * 0.66, h * 0.17)
      ..lineTo(w * 0.83, h * 0.24)
      ..lineTo(w * 0.83, h * 0.72)
      ..lineTo(w * 0.66, h * 0.80)
      ..close();
    canvas.drawPath(rightPillar, Paint()..color = Colors.white);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
