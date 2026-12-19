import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/user_barcode_dialog.dart';

class _MenuTileSpec {
  final String label;
  final IconData icon;
  final List<Color> gradient;
  final bool selected;
  final VoidCallback onTap;

  const _MenuTileSpec({
    required this.label,
    required this.icon,
    required this.gradient,
    this.selected = false,
    required this.onTap,
  });
}

/// Full menu directory opened when tapping "Semua", strictly capped at 4 icons per row.
class AllMenusScreen extends StatelessWidget {
  final UserProfile currentUser;
  final String selectedCategory;
  final MineProThemeController? themeController;
  final ValueChanged<String> onSelectCategory;
  final VoidCallback onOpenComposer;
  final VoidCallback? onOpenGroupsTab;
  final VoidCallback? onOpenCreateGroup;
  final VoidCallback? onOpenChatTab;
  final VoidCallback? onOpenExplore;
  final VoidCallback? onOpenBookmarksTab;
  final VoidCallback? onOpenProfileTab;

  const AllMenusScreen({
    super.key,
    required this.currentUser,
    required this.selectedCategory,
    this.themeController,
    required this.onSelectCategory,
    required this.onOpenComposer,
    this.onOpenGroupsTab,
    this.onOpenCreateGroup,
    this.onOpenChatTab,
    this.onOpenExplore,
    this.onOpenBookmarksTab,
    this.onOpenProfileTab,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    final isDark = themeController?.isDark ?? p.isDark;

    final feedCategories = <_MenuTileSpec>[
      _MenuTileSpec(
        label: 'Semua\nFeed',
        icon: Icons.dynamic_feed_rounded,
        gradient: const [Color(0xFF2563EB), Color(0xFF1E3A8A)],
        selected: selectedCategory == '',
        onTap: () {
          onSelectCategory('');
          Navigator.pop(context);
        },
      ),
      _MenuTileSpec(
        label: 'Safety\nK3',
        icon: Icons.health_and_safety_rounded,
        gradient: const [Color(0xFFF97316), Color(0xFFDC2626)],
        selected: selectedCategory == 'safety_k3',
        onTap: () {
          onSelectCategory('safety_k3');
          Navigator.pop(context);
        },
      ),
      _MenuTileSpec(
        label: 'Alat\nBerat',
        icon: Icons.precision_manufacturing_rounded,
        gradient: const [Color(0xFFF59E0B), Color(0xFFD97706)],
        selected: selectedCategory == 'heavy_equipment',
        onTap: () {
          onSelectCategory('heavy_equipment');
          Navigator.pop(context);
        },
      ),
      _MenuTileSpec(
        label: 'Mining\nOps',
        icon: Icons.terrain_rounded,
        gradient: const [Color(0xFF14B8A6), Color(0xFF0F766E)],
        selected: selectedCategory == 'mining_ops',
        onTap: () {
          onSelectCategory('mining_ops');
          Navigator.pop(context);
        },
      ),
      _MenuTileSpec(
        label: 'Karier',
        icon: Icons.work_outline_rounded,
        gradient: const [Color(0xFF0EA5E9), Color(0xFF4F46E5)],
        selected: selectedCategory == 'career',
        onTap: () {
          onSelectCategory('career');
          Navigator.pop(context);
        },
      ),
      _MenuTileSpec(
        label: 'Diskusi',
        icon: Icons.forum_outlined,
        gradient: const [Color(0xFF9333EA), Color(0xFFDB2777)],
        selected: selectedCategory == 'general',
        onTap: () {
          onSelectCategory('general');
          Navigator.pop(context);
        },
      ),
    ];

    final services = <_MenuTileSpec>[
      _MenuTileSpec(
        label: 'Grup\nKerja',
        icon: Icons.account_tree_rounded,
        gradient: const [Color(0xFF10B981), Color(0xFF047857)],
        onTap: () {
          Navigator.pop(context);
          onOpenGroupsTab?.call();
        },
      ),
      _MenuTileSpec(
        label: 'Buat\nGrup',
        icon: Icons.group_add_rounded,
        gradient: const [Color(0xFF06B6D4), Color(0xFF0369A1)],
        onTap: () {
          Navigator.pop(context);
          onOpenCreateGroup?.call();
        },
      ),
      _MenuTileSpec(
        label: 'Buat\nPost',
        icon: Icons.add_a_photo_rounded,
        gradient: const [Color(0xFFEC4899), Color(0xFFE11D48)],
        onTap: () {
          Navigator.pop(context);
          onOpenComposer();
        },
      ),
      _MenuTileSpec(
        label: 'Chat\nTeman',
        icon: Icons.chat_rounded,
        gradient: const [Color(0xFF3B82F6), Color(0xFF1D4ED8)],
        onTap: () {
          Navigator.pop(context);
          onOpenChatTab?.call();
        },
      ),
      _MenuTileSpec(
        label: 'Cari\nTeman',
        icon: Icons.person_search_rounded,
        gradient: const [Color(0xFFF97316), Color(0xFFB45309)],
        onTap: () {
          Navigator.pop(context);
          onOpenExplore?.call();
        },
      ),
      _MenuTileSpec(
        label: 'Post\nDisimpan',
        icon: Icons.bookmark_rounded,
        gradient: const [Color(0xFF8B5CF6), Color(0xFF4F46E5)],
        onTap: () {
          Navigator.pop(context);
          onOpenBookmarksTab?.call();
        },
      ),
      _MenuTileSpec(
        label: 'Barcode\nID',
        icon: Icons.qr_code_2_rounded,
        gradient: const [Color(0xFF0F766E), Color(0xFF115E59)],
        onTap: () => showUserBarcodeDialog(context, user: currentUser),
      ),
      _MenuTileSpec(
        label: isDark ? 'Mode\nTerang' : 'Mode\nGelap',
        icon: isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
        gradient: isDark
            ? const [Color(0xFFF59E0B), Color(0xFFEA580C)]
            : const [Color(0xFF334155), Color(0xFF0F172A)],
        onTap: () => themeController?.toggle(),
      ),
      _MenuTileSpec(
        label: 'Profil\nSaya',
        icon: Icons.person_rounded,
        gradient: const [Color(0xFF6366F1), Color(0xFF4338CA)],
        onTap: () {
          Navigator.pop(context);
          onOpenProfileTab?.call();
        },
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Semua Menu MinePro'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          _buildFourColSection(
            context,
            title: 'Layanan & Fitur Tambang',
            items: services,
          ),
          const SizedBox(height: 18),
          _buildFourColSection(
            context,
            title: 'Kategori Topik Feed',
            items: feedCategories,
          ),
        ],
      ),
    );
  }

  Widget _buildFourColSection(
    BuildContext context, {
    required String title,
    required List<_MenuTileSpec> items,
  }) {
    final p = context.minePro;
    final rows = <List<_MenuTileSpec>>[];
    for (int i = 0; i < items.length; i += 4) {
      rows.add(items.sublist(i, (i + 4 > items.length) ? items.length : i + 4));
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final slotWidth = (constraints.maxWidth / 4).clamp(62.0, 120.0);
                final circleSize = (slotWidth * 0.78).clamp(56.0, 70.0);
                final iconSize = (circleSize * 0.45).clamp(24.0, 31.0);

                return Column(
                  children: [
                    for (int r = 0; r < rows.length; r++) ...[
                      if (r > 0) const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (int c = 0; c < 4; c++)
                            Expanded(
                              child: c < rows[r].length
                                  ? InkWell(
                                      borderRadius: BorderRadius.circular(14),
                                      onTap: rows[r][c].onTap,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 2,
                                          vertical: 4,
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              width: circleSize,
                                              height: circleSize,
                                              padding: rows[r][c].selected
                                                  ? const EdgeInsets.all(2.5)
                                                  : EdgeInsets.zero,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                border: rows[r][c].selected
                                                    ? Border.all(
                                                        color: p.accent,
                                                        width: 2.5,
                                                      )
                                                    : null,
                                              ),
                                              child: Container(
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  gradient: LinearGradient(
                                                    colors:
                                                        rows[r][c].gradient,
                                                    begin: Alignment.topLeft,
                                                    end: Alignment.bottomRight,
                                                  ),
                                                ),
                                                child: Icon(
                                                  rows[r][c].icon,
                                                  color: Colors.white,
                                                  size: iconSize,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              rows[r][c].label,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                height: 1.2,
                                                fontWeight: rows[r][c].selected
                                                    ? FontWeight.w800
                                                    : FontWeight.w600,
                                                color: rows[r][c].selected
                                                    ? p.accentText
                                                    : p.textPrimary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                        ],
                      ),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
