import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/miner_avatar.dart';

/// Crisp vector recreation of the circular amber-gold Mine Pro "M" ribbon logo
/// (bright red left fold + crisp white right fold).
class MineProLogo extends StatelessWidget {
  final double size;
  final bool showGlow;

  const MineProLogo({
    super.key,
    this.size = 40,
    this.showGlow = false,
  });

  @override
  Widget build(BuildContext context) {
    final logo = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _MineProLogoPainter()),
    );

    if (!showGlow) return logo;

    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: MineProColors.brandGold.withValues(alpha: 0.30),
            blurRadius: size * 0.45,
            spreadRadius: size * 0.04,
          ),
        ],
      ),
      child: logo,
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

    // Circular amber-gold background (#FAB503)
    canvas.drawCircle(center, radius, Paint()..color = MineProColors.brandGold);

    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: center, radius: radius * 0.96)),
    );

    // Subtle drop shadow behind the M ribbon
    final sOff = w * 0.015;
    final shadowPaint = Paint()..color = const Color(0x388C5200);
    for (final poly in [
      [
        Offset(w * 0.17, h * 0.23),
        Offset(w * 0.345, h * 0.15),
        Offset(w * 0.345, h * 0.84),
        Offset(w * 0.17, h * 0.76),
      ],
      [
        Offset(w * 0.345, h * 0.15),
        Offset(w * 0.50, h * 0.30),
        Offset(w * 0.50, h * 0.58),
        Offset(w * 0.345, h * 0.43),
      ],
      [
        Offset(w * 0.50, h * 0.30),
        Offset(w * 0.655, h * 0.15),
        Offset(w * 0.655, h * 0.43),
        Offset(w * 0.50, h * 0.58),
      ],
      [
        Offset(w * 0.655, h * 0.15),
        Offset(w * 0.83, h * 0.23),
        Offset(w * 0.83, h * 0.76),
        Offset(w * 0.655, h * 0.84),
      ],
    ]) {
      final path = Path()
        ..addPolygon(
          poly.map((p) => p.translate(sOff, sOff)).toList(),
          true,
        );
      canvas.drawPath(path, shadowPaint);
    }

    // Left outer pillar (bright crimson red)
    final leftPillar = Path()
      ..moveTo(w * 0.17, h * 0.23)
      ..lineTo(w * 0.345, h * 0.15)
      ..lineTo(w * 0.345, h * 0.84)
      ..lineTo(w * 0.17, h * 0.76)
      ..close();
    canvas.drawPath(leftPillar, Paint()..color = MineProColors.brandRed);

    // Left diagonal ribbon fold (darker crimson)
    final leftFold = Path()
      ..moveTo(w * 0.345, h * 0.15)
      ..lineTo(w * 0.50, h * 0.30)
      ..lineTo(w * 0.50, h * 0.58)
      ..lineTo(w * 0.345, h * 0.43)
      ..close();
    canvas.drawPath(leftFold, Paint()..color = MineProColors.brandRedDark);

    // Right diagonal ribbon fold (soft silver-white)
    final rightFold = Path()
      ..moveTo(w * 0.50, h * 0.30)
      ..lineTo(w * 0.655, h * 0.15)
      ..lineTo(w * 0.655, h * 0.43)
      ..lineTo(w * 0.50, h * 0.58)
      ..close();
    canvas.drawPath(rightFold, Paint()..color = const Color(0xFFE8EAED));

    // Right outer pillar (crisp white)
    final rightPillar = Path()
      ..moveTo(w * 0.655, h * 0.15)
      ..lineTo(w * 0.83, h * 0.23)
      ..lineTo(w * 0.83, h * 0.76)
      ..lineTo(w * 0.655, h * 0.84)
      ..close();
    canvas.drawPath(rightPillar, Paint()..color = Colors.white);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Reusable worker avatar with subtle amber ring and fallback initials.
class MineProAvatar extends StatelessWidget {
  final String fullName;
  final String avatarUrl;
  final double radius;
  final bool showBorder;

  const MineProAvatar({
    super.key,
    required this.fullName,
    this.avatarUrl = '',
    this.radius = 20,
    this.showBorder = false,
  });

  @override
  Widget build(BuildContext context) {
    final initial =
        fullName.trim().isNotEmpty ? fullName.trim()[0].toUpperCase() : 'M';
    final spec = MinerAvatarSpec.tryParse(avatarUrl);

    Widget initialFallback() => CircleAvatar(
          radius: radius,
          backgroundColor: MineProColors.cardElevated,
          child: Text(
            initial,
            style: TextStyle(
              color: MineProColors.brandGold,
              fontWeight: FontWeight.w800,
              fontSize: radius * 0.72,
            ),
          ),
        );

    final Widget avatar;
    if (spec != null) {
      avatar = MinerAvatarGraphic(spec: spec, size: radius * 2);
    } else if (avatarUrl.isNotEmpty) {
      avatar = ClipOval(
        child: SizedBox.square(
          dimension: radius * 2,
          child: Image.network(
            avatarUrl,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => initialFallback(),
          ),
        ),
      );
    } else {
      avatar = initialFallback();
    }

    if (!showBorder) return avatar;

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [MineProColors.brandGold, MineProColors.brandRed],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: CircleAvatar(
        radius: radius,
        backgroundColor: MineProColors.canvasDark,
        child: avatar,
      ),
    );
  }
}
