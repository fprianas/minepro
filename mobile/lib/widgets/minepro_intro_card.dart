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
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            MineProColors.cardDark,
            MineProColors.surfaceDark,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: MineProColors.brandGold.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const MineProLogo(size: 42),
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
                    Text(
                      'Sosial Media & Jejaring Pekerja Tambang',
                      style: TextStyle(
                        color: MineProColors.brandGold,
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
            'Mine Pro menghubungkan sesama pekerja tambang lintas site untuk berbagi info keselamatan K3, pengalaman alat berat, operasional pit, dan peluang karier.',
            style: TextStyle(
              color: MineProColors.textPrimary,
              fontSize: 13.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          const _BulletPoint(
            icon: Icons.people_outline_rounded,
            text:
                'Tambahkan teman dari Rekomendasi Teman — setelah saling menyetujui, kalian dapat saling melihat feed & berdiskusi.',
          ),
          const SizedBox(height: 6),
          const _BulletPoint(
            icon: Icons.verified_user_outlined,
            text:
                'Siap berkembang ke Mine Pro Enterprise untuk manajemen masalah & problem solving di server perusahaan.',
          ),
          const SizedBox(height: 12),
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
    );
  }
}

class _BulletPoint extends StatelessWidget {
  final IconData icon;
  final String text;

  const _BulletPoint({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: MineProColors.brandGold),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: MineProColors.textSecondary,
              fontSize: 12.5,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}
