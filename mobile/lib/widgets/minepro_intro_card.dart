import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';

/// Featured promotional/welcome banner card styled like modern super-app
/// highlight cards with sculpted pit-hill background and bright CTA pill.
class MineProIntroCard extends StatelessWidget {
  final VoidCallback onDismiss;
  final VoidCallback onFindFriends;

  const MineProIntroCard({
    super.key,
    required this.onDismiss,
    required this.onFindFriends,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    final gradientColors = p.isDark
        ? const [Color(0xFF1D3140), Color(0xFF282032), Color(0xFF1A2530)]
        : const [Color(0xFF1C3D6E), Color(0xFF3E3480), Color(0xFF7B2B72)];

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: p.isDark
            ? Border.all(color: MineProColors.brandGold.withValues(alpha: 0.35))
            : null,
        boxShadow: [
          BoxShadow(
            color: p.cardShadow,
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _MiningBackdropPainter(isDark: p.isDark),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 14, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const MineProLogo(size: 38),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: 'MinePro Hub  ',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16.5,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Baru',
                              style: TextStyle(
                                color: Color(0xFF7B2B72),
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                              ),
                            ),
                            SizedBox(width: 3),
                            Icon(
                              Icons.auto_awesome_rounded,
                              size: 12,
                              color: MineProColors.brandGoldDeep,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: onDismiss,
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Ruang kolaborasi pekerja tambang: berbagi update K3, perawatan alat berat, operasional pit, dan chat tim.',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.92),
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _FeatureBadge(
                        icon: Icons.health_and_safety_outlined,
                        label: 'Info K3 & Alat Berat',
                      ),
                      _FeatureBadge(
                        icon: Icons.verified_user_outlined,
                        label: 'Feed Khusus Teman',
                      ),
                      _FeatureBadge(
                        icon: Icons.chat_outlined,
                        label: 'Chat Real-Time',
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: Material(
                      color: p.isDark ? MineProColors.brandGold : Colors.white,
                      borderRadius: BorderRadius.circular(30),
                      child: InkWell(
                        onTap: onFindFriends,
                        borderRadius: BorderRadius.circular(30),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 11,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.person_add_alt_1_rounded,
                                size: 18,
                                color: p.isDark
                                    ? const Color(0xFF091116)
                                    : const Color(0xFF1C3D6E),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Cari & Tambah Teman Tambang',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.isDark
                                        ? const Color(0xFF091116)
                                        : const Color(0xFF1C3D6E),
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeatureBadge extends StatelessWidget {
  final IconData icon;
  final String label;

  const _FeatureBadge({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.24)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: MineProColors.brandGoldSoft),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiningBackdropPainter extends CustomPainter {
  final bool isDark;

  const _MiningBackdropPainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final hillPaint = Paint()
      ..color = (isDark ? MineProColors.brandGold : Colors.white)
          .withValues(alpha: isDark ? 0.06 : 0.08);
    final hill2Paint = Paint()
      ..color = Colors.white.withValues(alpha: isDark ? 0.04 : 0.06);

    final path1 = Path()
      ..moveTo(0, size.height * 0.72)
      ..quadraticBezierTo(
        size.width * 0.28,
        size.height * 0.52,
        size.width * 0.62,
        size.height * 0.68,
      )
      ..quadraticBezierTo(
        size.width * 0.85,
        size.height * 0.80,
        size.width,
        size.height * 0.56,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path1, hillPaint);

    final path2 = Path()
      ..moveTo(size.width * 0.35, size.height)
      ..quadraticBezierTo(
        size.width * 0.65,
        size.height * 0.60,
        size.width,
        size.height * 0.76,
      )
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(path2, hill2Paint);
  }

  @override
  bool shouldRepaint(covariant _MiningBackdropPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
