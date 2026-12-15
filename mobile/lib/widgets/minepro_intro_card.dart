import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';

/// Welcome / About card shown on Beranda so new and returning workers understand Mine Pro.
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
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1A2832), MineProColors.surfaceDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: MineProColors.brandGold.withValues(alpha: 0.42),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 4,
            decoration: const BoxDecoration(
              borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
              gradient: LinearGradient(
                colors: [MineProColors.brandRed, MineProColors.brandGold],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 14, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const MineProLogo(size: 44),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Selamat Datang di Mine Pro',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Sosial Media & Jejaring Pekerja Tambang',
                            style: TextStyle(
                              color: MineProColors.brandGoldSoft,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tutup info',
                      onPressed: onDismiss,
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: MineProColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Ruang kolaborasi lintas site untuk berbagi update keselamatan K3, pengalaman alat berat, operasional pit, dan komunikasi tim.',
                  style: TextStyle(
                    color: MineProColors.textPrimary,
                    fontSize: 13.5,
                    height: 1.42,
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
                  child: FilledButton.icon(
                    onPressed: onFindFriends,
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                    label: const Text('Cari & Tambah Teman Tambang'),
                  ),
                ),
              ],
            ),
          ),
        ],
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
        color: MineProColors.cardDark,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: MineProColors.borderSubtle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: MineProColors.brandGold),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: MineProColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
