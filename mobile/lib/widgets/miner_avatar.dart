import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/theme/minepro_theme.dart';

enum MinerGender { male, female }

class AvatarColorOption {
  final String label;
  final Color color;

  const AvatarColorOption(this.label, this.color);
}

/// Encodes and parses customizable miner avatar selections stored in `avatar_url`.
/// Format: `minepro-avatar:<male|female>:<HELMET_HEX>:<VEST_HEX>`
class MinerAvatarSpec {
  static const String prefix = 'minepro-avatar:';
  static final RegExp _hex6 = RegExp(r'^[0-9A-Fa-f]{6}$');

  static const List<AvatarColorOption> helmetColors = [
    AvatarColorOption('Kuning Safety', Color(0xFFFAB503)),
    AvatarColorOption('Putih Engineer', Color(0xFFF1F5F9)),
    AvatarColorOption('Merah HSE', Color(0xFFE53935)),
    AvatarColorOption('Biru Operator', Color(0xFF1E88E5)),
    AvatarColorOption('Oranye Visitor', Color(0xFFFB8C00)),
    AvatarColorOption('Hijau Env', Color(0xFF22C55E)),
    AvatarColorOption('Abu Taktis', Color(0xFF475569)),
    AvatarColorOption('Pink', Color(0xFFEC407A)),
  ];

  static const List<AvatarColorOption> vestColors = [
    AvatarColorOption('Oranye High-Vis', Color(0xFFFF6D00)),
    AvatarColorOption('Hijau Stabilo', Color(0xFF84CC16)),
    AvatarColorOption('Kuning Terang', Color(0xFFFACC15)),
    AvatarColorOption('Biru Safety', Color(0xFF0EA5E9)),
    AvatarColorOption('Merah Emergency', Color(0xFFEF4444)),
    AvatarColorOption('Hijau Tambang', Color(0xFF16A34A)),
    AvatarColorOption('Hitam Taktis', Color(0xFF1E293B)),
    AvatarColorOption('Ungu', Color(0xFF9333EA)),
  ];

  final MinerGender gender;
  final Color helmetColor;
  final Color vestColor;

  const MinerAvatarSpec({
    this.gender = MinerGender.male,
    this.helmetColor = const Color(0xFFFAB503),
    this.vestColor = const Color(0xFFFF6D00),
  });

  MinerAvatarSpec copyWith({
    MinerGender? gender,
    Color? helmetColor,
    Color? vestColor,
  }) {
    return MinerAvatarSpec(
      gender: gender ?? this.gender,
      helmetColor: helmetColor ?? this.helmetColor,
      vestColor: vestColor ?? this.vestColor,
    );
  }

  String encode() {
    return '$prefix${gender.name}:${colorToHex(helmetColor)}:${colorToHex(vestColor)}';
  }

  static String colorToHex(Color c) {
    final rgb = c.toARGB32() & 0x00FFFFFF;
    return rgb.toRadixString(16).padLeft(6, '0').toUpperCase();
  }

  static MinerAvatarSpec? tryParse(String raw) {
    if (!raw.startsWith(prefix)) return null;
    final parts = raw.substring(prefix.length).split(':');
    if (parts.length != 3) return null;

    final gender = switch (parts[0]) {
      'male' => MinerGender.male,
      'female' => MinerGender.female,
      _ => null,
    };
    if (gender == null) return null;
    if (!_hex6.hasMatch(parts[1]) || !_hex6.hasMatch(parts[2])) return null;

    final helmet = Color(int.parse('FF${parts[1]}', radix: 16));
    final vest = Color(int.parse('FF${parts[2]}', radix: 16));
    return MinerAvatarSpec(
      gender: gender,
      helmetColor: helmet,
      vestColor: vest,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MinerAvatarSpec &&
        other.gender == gender &&
        other.helmetColor.toARGB32() == helmetColor.toARGB32() &&
        other.vestColor.toARGB32() == vestColor.toARGB32();
  }

  @override
  int get hashCode =>
      Object.hash(gender, helmetColor.toARGB32(), vestColor.toARGB32());
}

/// Vector-drawn mining worker avatar with customizable gender, helmet, and safety vest colors.
class MinerAvatarGraphic extends StatelessWidget {
  final MinerAvatarSpec spec;
  final double size;

  const MinerAvatarGraphic({
    super.key,
    required this.spec,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _MinerAvatarPainter(spec),
        ),
      ),
    );
  }
}

class _MinerAvatarPainter extends CustomPainter {
  final MinerAvatarSpec spec;

  _MinerAvatarPainter(this.spec);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final cx = s * 0.5;
    final isFemale = spec.gender == MinerGender.female;

    // 1. Industrial steel radial background
    final bgPaint = Paint()
      ..shader = const RadialGradient(
        center: Alignment(0, -0.15),
        radius: 0.9,
        colors: [Color(0xFF283C4A), Color(0xFF131E26), MineProColors.canvasDark],
      ).createShader(Rect.fromLTWH(0, 0, s, s));
    canvas.drawRect(Rect.fromLTWH(0, 0, s, s), bgPaint);

    // Subtle safety ring pattern in background
    canvas.drawCircle(
      Offset(cx, s * 0.48),
      s * 0.42,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.04)
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.015,
    );

    final hairDark = isFemale ? const Color(0xFF2A1D19) : const Color(0xFF1F242B);
    final hairHighlight =
        isFemale ? const Color(0xFF422E27) : const Color(0xFF333B46);

    // 2. Female back hair layer (flows behind face and shoulders)
    if (isFemale) {
      final backHair = Path()
        ..moveTo(cx - s * 0.19, s * 0.36)
        ..quadraticBezierTo(cx - s * 0.25, s * 0.56, cx - s * 0.24, s * 0.78)
        ..quadraticBezierTo(cx - s * 0.16, s * 0.84, cx - s * 0.10, s * 0.77)
        ..lineTo(cx + s * 0.10, s * 0.77)
        ..quadraticBezierTo(cx + s * 0.16, s * 0.84, cx + s * 0.24, s * 0.78)
        ..quadraticBezierTo(cx + s * 0.25, s * 0.56, cx + s * 0.19, s * 0.36)
        ..close();
      canvas.drawPath(backHair, Paint()..color = hairDark);
    }

    // 3. Shirt / shoulders base
    final shoulderLeft = isFemale ? s * 0.17 : s * 0.12;
    final shoulderRight = isFemale ? s * 0.83 : s * 0.88;
    final shirtPath = Path()
      ..moveTo(s * 0.06, s * 1.04)
      ..lineTo(shoulderLeft, s * 0.79)
      ..quadraticBezierTo(cx - s * 0.14, s * 0.71, cx - s * 0.08, s * 0.70)
      ..lineTo(cx + s * 0.08, s * 0.70)
      ..quadraticBezierTo(cx + s * 0.14, s * 0.71, shoulderRight, s * 0.79)
      ..lineTo(s * 0.94, s * 1.04)
      ..close();
    canvas.drawPath(shirtPath, Paint()..color = const Color(0xFF1B2731));

    // 4. Neck
    final skinBase = isFemale ? const Color(0xFFEDC2A5) : const Color(0xFFE5B699);
    final skinShadow = isFemale ? const Color(0xFFD6A080) : const Color(0xFFCC9574);
    final neckWidth = isFemale ? s * 0.12 : s * 0.145;
    final neckRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx, s * 0.68),
        width: neckWidth,
        height: s * 0.15,
      ),
      Radius.circular(s * 0.05),
    );
    canvas.drawRRect(neckRect, Paint()..color = skinBase);
    // Chin shadow on neck
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, s * 0.64),
        width: neckWidth * 0.95,
        height: s * 0.06,
      ),
      Paint()..color = skinShadow,
    );

    // 5. High-Visibility Safety Vest (rompi)
    final vestShade = Color.lerp(spec.vestColor, Colors.black, 0.22)!;
    final vestHighlight = Color.lerp(spec.vestColor, Colors.white, 0.14)!;

    // Left vest panel
    final leftVest = Path()
      ..moveTo(s * 0.14, s * 1.04)
      ..lineTo(shoulderLeft + s * 0.04, s * 0.76)
      ..quadraticBezierTo(cx - s * 0.13, s * 0.70, cx - s * 0.08, s * 0.70)
      ..lineTo(cx - s * 0.01, s * 0.87)
      ..lineTo(cx - s * 0.01, s * 1.04)
      ..close();
    // Right vest panel
    final rightVest = Path()
      ..moveTo(s * 0.86, s * 1.04)
      ..lineTo(shoulderRight - s * 0.04, s * 0.76)
      ..quadraticBezierTo(cx + s * 0.13, s * 0.70, cx + s * 0.08, s * 0.70)
      ..lineTo(cx + s * 0.01, s * 0.87)
      ..lineTo(cx + s * 0.01, s * 1.04)
      ..close();

    final vestPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [vestHighlight, spec.vestColor, vestShade],
      ).createShader(Rect.fromLTWH(0, s * 0.70, s, s * 0.34));
    canvas.drawPath(leftVest, vestPaint);
    canvas.drawPath(rightVest, vestPaint);

    // Center zipper line
    canvas.drawLine(
      Offset(cx, s * 0.86),
      Offset(cx, s * 1.04),
      Paint()
        ..color = const Color(0xFF0F171E)
        ..strokeWidth = math.max(1.2, s * 0.016),
    );

    // Reflective silver high-vis strips on vest
    final stripPaint = Paint()..color = const Color(0xFFEAF2F8);
    final stripEdge = Paint()
      ..color = Colors.black.withValues(alpha: 0.18)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.6, s * 0.008);

    // Vertical shoulder strips
    for (final xOffset in [-s * 0.145, s * 0.095]) {
      final vStrip = Rect.fromLTWH(cx + xOffset, s * 0.715, s * 0.05, s * 0.21);
      canvas.drawRect(vStrip, stripPaint);
      canvas.drawRect(vStrip, stripEdge);
    }
    // Horizontal lower chest reflective strip (left & right)
    final hLeft = Rect.fromLTWH(s * 0.16, s * 0.90, cx - s * 0.185, s * 0.048);
    final hRight = Rect.fromLTWH(cx + s * 0.025, s * 0.90, cx - s * 0.185, s * 0.048);
    canvas.drawRect(hLeft, stripPaint);
    canvas.drawRect(hLeft, stripEdge);
    canvas.drawRect(hRight, stripPaint);
    canvas.drawRect(hRight, stripEdge);

    // 6. Ears
    final earRadius = s * 0.036;
    final earOffset = isFemale ? s * 0.158 : s * 0.166;
    canvas.drawCircle(Offset(cx - earOffset, s * 0.495), earRadius, Paint()..color = skinShadow);
    canvas.drawCircle(Offset(cx + earOffset, s * 0.495), earRadius, Paint()..color = skinShadow);

    // 7. Face shape
    final faceWidth = isFemale ? s * 0.31 : s * 0.33;
    final faceHeight = isFemale ? s * 0.34 : s * 0.35;
    final faceRect = Rect.fromCenter(
      center: Offset(cx, s * 0.475),
      width: faceWidth,
      height: faceHeight,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        faceRect,
        Radius.circular(isFemale ? s * 0.15 : s * 0.135),
      ),
      Paint()..color = skinBase,
    );

    // 8. Front hair bangs / side temples peeking under hard hat
    if (isFemale) {
      final bangsLeft = Path()
        ..moveTo(cx - s * 0.17, s * 0.38)
        ..quadraticBezierTo(cx - s * 0.11, s * 0.45, cx - s * 0.01, s * 0.39)
        ..lineTo(cx, s * 0.35)
        ..lineTo(cx - s * 0.17, s * 0.35)
        ..close();
      final bangsRight = Path()
        ..moveTo(cx + s * 0.17, s * 0.38)
        ..quadraticBezierTo(cx + s * 0.11, s * 0.45, cx + s * 0.01, s * 0.39)
        ..lineTo(cx, s * 0.35)
        ..lineTo(cx + s * 0.17, s * 0.35)
        ..close();
      canvas.drawPath(bangsLeft, Paint()..color = hairDark);
      canvas.drawPath(bangsRight, Paint()..color = hairDark);
      // Soft side strands framing cheeks
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(cx - s * 0.18, s * 0.39, s * 0.036, s * 0.17),
          Radius.circular(s * 0.02),
        ),
        Paint()..color = hairHighlight,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(cx + s * 0.144, s * 0.39, s * 0.036, s * 0.17),
          Radius.circular(s * 0.02),
        ),
        Paint()..color = hairHighlight,
      );
    } else {
      // Male short sideburns & temple trim
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(cx - s * 0.168, s * 0.39, s * 0.03, s * 0.095),
          Radius.circular(s * 0.015),
        ),
        Paint()..color = hairDark,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(cx + s * 0.138, s * 0.39, s * 0.03, s * 0.095),
          Radius.circular(s * 0.015),
        ),
        Paint()..color = hairDark,
      );
    }

    // 9. Facial features (brows, eyes, nose shadow, smile)
    final eyeY = s * 0.485;
    final eyeSpan = s * 0.068;
    final eyeR = s * 0.02;

    // Eyebrows
    final browPaint = Paint()
      ..color = hairDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.2, s * 0.018)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(cx - eyeSpan - s * 0.025, s * 0.445),
      Offset(cx - eyeSpan + s * 0.025, s * 0.44),
      browPaint,
    );
    canvas.drawLine(
      Offset(cx + eyeSpan - s * 0.025, s * 0.44),
      Offset(cx + eyeSpan + s * 0.025, s * 0.445),
      browPaint,
    );

    // Eyes + catchlights
    final eyePaint = Paint()..color = const Color(0xFF151C22);
    canvas.drawCircle(Offset(cx - eyeSpan, eyeY), eyeR, eyePaint);
    canvas.drawCircle(Offset(cx + eyeSpan, eyeY), eyeR, eyePaint);
    final shinePaint = Paint()..color = Colors.white;
    canvas.drawCircle(Offset(cx - eyeSpan - eyeR * 0.3, eyeY - eyeR * 0.3), eyeR * 0.34, shinePaint);
    canvas.drawCircle(Offset(cx + eyeSpan - eyeR * 0.3, eyeY - eyeR * 0.3), eyeR * 0.34, shinePaint);

    // Subtle eyelash wing for female
    if (isFemale) {
      final lashPaint = Paint()
        ..color = const Color(0xFF151C22)
        ..strokeWidth = math.max(1.0, s * 0.012)
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(cx - eyeSpan - eyeR, eyeY - eyeR * 0.3),
        Offset(cx - eyeSpan - eyeR * 1.5, eyeY - eyeR * 0.85),
        lashPaint,
      );
      canvas.drawLine(
        Offset(cx + eyeSpan + eyeR, eyeY - eyeR * 0.3),
        Offset(cx + eyeSpan + eyeR * 1.5, eyeY - eyeR * 0.85),
        lashPaint,
      );
      // Soft cheek blush
      final blushPaint = Paint()..color = const Color(0xFFE57373).withValues(alpha: 0.22);
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx - s * 0.095, s * 0.535), width: s * 0.055, height: s * 0.03),
        blushPaint,
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx + s * 0.095, s * 0.535), width: s * 0.055, height: s * 0.03),
        blushPaint,
      );
    }

    // Subtle nose
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx, s * 0.525), width: s * 0.04, height: s * 0.025),
      0.2,
      math.pi - 0.4,
      false,
      Paint()
        ..color = skinShadow
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, s * 0.013)
        ..strokeCap = StrokeCap.round,
    );

    // Friendly smile
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx, s * 0.562), width: s * 0.09, height: s * 0.046),
      0.15,
      math.pi - 0.3,
      false,
      Paint()
        ..color = isFemale ? const Color(0xFFC05A5A) : const Color(0xFF9C5E49)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.3, s * 0.018)
        ..strokeCap = StrokeCap.round,
    );

    // 10. Safety Helmet (helm proyek)
    final helmetLight = Color.lerp(spec.helmetColor, Colors.white, 0.28)!;
    final helmetDark = Color.lerp(spec.helmetColor, Colors.black, 0.24)!;

    // Brim shadow on forehead
    canvas.drawArc(
      Rect.fromCenter(center: Offset(cx, s * 0.39), width: s * 0.34, height: s * 0.06),
      0,
      math.pi,
      false,
      Paint()..color = Colors.black.withValues(alpha: 0.22),
    );

    // Helmet dome
    final domePath = Path()
      ..moveTo(cx - s * 0.195, s * 0.375)
      ..cubicTo(
        cx - s * 0.205,
        s * 0.20,
        cx - s * 0.11,
        s * 0.145,
        cx,
        s * 0.145,
      )
      ..cubicTo(
        cx + s * 0.11,
        s * 0.145,
        cx + s * 0.205,
        s * 0.20,
        cx + s * 0.195,
        s * 0.375,
      )
      ..close();
    final domePaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [helmetLight, spec.helmetColor, helmetDark],
      ).createShader(Rect.fromLTWH(cx - s * 0.20, s * 0.14, s * 0.40, s * 0.25));
    canvas.drawPath(domePath, domePaint);

    // Top structural crown ridge on safety helmet
    final ridgePath = Path()
      ..moveTo(cx - s * 0.04, s * 0.145)
      ..quadraticBezierTo(cx, s * 0.125, cx + s * 0.04, s * 0.145)
      ..lineTo(cx + s * 0.048, s * 0.285)
      ..lineTo(cx - s * 0.048, s * 0.285)
      ..close();
    canvas.drawPath(ridgePath, Paint()..color = helmetLight);
    canvas.drawPath(
      ridgePath,
      Paint()
        ..color = helmetDark.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, s * 0.01),
    );

    // Curved front visor / brim
    final brimPath = Path()
      ..moveTo(cx - s * 0.225, s * 0.378)
      ..quadraticBezierTo(cx, s * 0.338, cx + s * 0.225, s * 0.378)
      ..quadraticBezierTo(cx, s * 0.415, cx - s * 0.225, s * 0.378)
      ..close();
    canvas.drawPath(brimPath, Paint()..color = helmetDark);
    canvas.drawPath(
      brimPath,
      Paint()
        ..color = helmetLight.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, s * 0.01),
    );

    // Front miner headlamp on helmet
    final lampHousing = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx, s * 0.305),
        width: s * 0.105,
        height: s * 0.068,
      ),
      Radius.circular(s * 0.018),
    );
    canvas.drawRRect(lampHousing, Paint()..color = const Color(0xFF1E293B));
    canvas.drawRRect(
      lampHousing,
      Paint()
        ..color = const Color(0xFF94A3B8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, s * 0.012),
    );
    canvas.drawCircle(
      Offset(cx, s * 0.305),
      s * 0.021,
      Paint()..color = const Color(0xFFFEF08A),
    );
  }

  @override
  bool shouldRepaint(covariant _MinerAvatarPainter oldDelegate) {
    return oldDelegate.spec != spec;
  }
}
