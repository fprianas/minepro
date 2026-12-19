import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/screens/all_menus_screen.dart';
import 'package:minepro_app/screens/group_detail_screen.dart';
import 'package:minepro_app/screens/profile_screen.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/services/chat_socket.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/group_sheets.dart';
import 'package:minepro_app/widgets/minepro_intro_card.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';
import 'package:minepro_app/widgets/post_card.dart';
import 'package:minepro_app/widgets/post_composer_sheet.dart';
import 'package:minepro_app/widgets/user_barcode_dialog.dart';

class FeedScreen extends StatefulWidget {
  final ApiClient api;
  final UserProfile currentUser;
  final ChatSocketService? chatSocket;
  final MineProThemeController? themeController;
  final VoidCallback? onOpenExplore;
  final VoidCallback? onOpenChatTab;
  final VoidCallback? onOpenGroupsTab;
  final VoidCallback? onOpenBookmarksTab;
  final VoidCallback? onOpenProfileTab;
  final VoidCallback? onFriendshipsChanged;

  const FeedScreen({
    super.key,
    required this.api,
    required this.currentUser,
    this.chatSocket,
    this.themeController,
    this.onOpenExplore,
    this.onOpenChatTab,
    this.onOpenGroupsTab,
    this.onOpenBookmarksTab,
    this.onOpenProfileTab,
    this.onFriendshipsChanged,
  });

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _CategoryStyle {
  final String key;
  final String label;
  final IconData icon;
  final List<Color> gradient;

  const _CategoryStyle(this.key, this.label, this.icon, this.gradient);
}

class _FeedScreenState extends State<FeedScreen> {
  String _selectedCategory = '';
  bool _showIntro = true;
  bool _loading = true;
  String? _error;
  List<PostItem> _posts = [];
  List<UserProfile> _suggestions = [];
  List<FriendRequestItem> _incomingRequests = [];
  StreamSubscription<Map<String, dynamic>>? _wsSub;

  @override
  void initState() {
    super.initState();
    _initIntroPreference();
    _reload();
    _wsSub = widget.chatSocket?.events.listen(_handleSocketEvent);
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    super.dispose();
  }

  Future<void> _initIntroPreference() async {
    final dismissed = await widget.api.isIntroDismissed();
    if (mounted) {
      setState(() => _showIntro = !dismissed);
    }
  }

  void _handleSocketEvent(Map<String, dynamic> event) {
    if (!mounted) return;
    final type = (event['type'] ?? '').toString();
    switch (type) {
      case 'post_created':
        final raw = event['post'];
        if (raw is! Map<String, dynamic>) return;
        final incoming = PostItem.fromJson(raw);
        if (_selectedCategory.isNotEmpty &&
            incoming.category != _selectedCategory) {
          return;
        }
        if (_posts.any((p) => p.id == incoming.id)) return;
        setState(() {
          _posts = [
            incoming.copyWith(isLiked: false, isBookmarked: false),
            ..._posts,
          ];
        });
      case 'post_updated':
        final raw = event['post'];
        if (raw is! Map<String, dynamic>) return;
        final updated = PostItem.fromJson(raw);
        final idx = _posts.indexWhere((p) => p.id == updated.id);
        if (idx == -1) return;
        setState(() {
          if (_selectedCategory.isNotEmpty &&
              updated.category != _selectedCategory) {
            _posts.removeAt(idx);
          } else {
            final cur = _posts[idx];
            _posts[idx] = cur.copyWith(
              category: updated.category,
              visibility: updated.visibility,
              content: updated.content,
              mediaUrls: updated.mediaUrls,
              locationTag: updated.locationTag,
              updatedAt: updated.updatedAt,
            );
          }
        });
      case 'post_deleted':
        final postId = (event['post_id'] ?? '').toString();
        if (postId.isEmpty) return;
        if (_posts.any((p) => p.id == postId)) {
          setState(() => _posts.removeWhere((p) => p.id == postId));
        }
      case 'post_liked':
        final postId = (event['post_id'] ?? '').toString();
        final actorId = (event['user_id'] ?? '').toString();
        final likesCount = (event['likes_count'] as num?)?.toInt();
        final liked = event['liked'] as bool?;
        final idx = _posts.indexWhere((p) => p.id == postId);
        if (idx == -1 || likesCount == null) return;
        setState(() {
          final cur = _posts[idx];
          _posts[idx] = cur.copyWith(
            likesCount: likesCount,
            isLiked: actorId == widget.currentUser.id && liked != null
                ? liked
                : cur.isLiked,
          );
        });
      case 'comment_created':
        final postId = (event['post_id'] ?? '').toString();
        final commentsCount = (event['comments_count'] as num?)?.toInt();
        final idx = _posts.indexWhere((p) => p.id == postId);
        if (idx == -1 || commentsCount == null) return;
        setState(() {
          _posts[idx] = _posts[idx].copyWith(commentsCount: commentsCount);
        });
      case 'friend_request':
      case 'friend_accepted':
        _reload(silent: true);
    }
  }

  Future<void> _reload({bool silent = false}) async {
    if (!silent && _posts.isEmpty) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final results = await Future.wait([
        widget.api.fetchFeed(feed: 'friends', category: _selectedCategory),
        widget.api.fetchFriendSuggestions(limit: 12),
        widget.api.fetchFriendRequests(),
      ]);
      if (!mounted) return;
      setState(() {
        _posts = results[0] as List<PostItem>;
        _suggestions = results[1] as List<UserProfile>;
        _incomingRequests = (results[2] as FriendRequestsBundle).incoming;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_posts.isEmpty) _error = e.toString();
      });
    }
  }

  Future<void> _openComposer([PostItem? initialPost]) async {
    final saved = await showPostComposerSheet(
      context: context,
      api: widget.api,
      currentUser: widget.currentUser,
      initialPost: initialPost,
    );
    if (saved) {
      _reload();
    }
  }

  void _openUserProfile(String username) {
    Navigator.of(context)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => ProfileScreen(
              api: widget.api,
              currentUser: widget.currentUser,
              chatSocket: widget.chatSocket,
              themeController: widget.themeController,
              username: username,
            ),
          ),
        )
        .then((_) => _reload());
  }

  String _greetingText() {
    final hour = DateTime.now().hour;
    if (hour < 11) return 'Selamat Pagi';
    if (hour < 15) return 'Selamat Siang';
    if (hour < 18) return 'Selamat Sore';
    return 'Selamat Malam';
  }

  Widget _buildHeroAndHubCard(BuildContext context) {
    final p = context.minePro;
    final topPadding = MediaQuery.of(context).padding.top;
    final isDark = widget.themeController?.isDark ?? p.isDark;
    final statusBadgeLabel = widget.currentUser.isVerified ? 'Verified' : 'Basic';
    final siteText = widget.currentUser.siteLocation.isNotEmpty
        ? widget.currentUser.siteLocation
        : (widget.currentUser.jobTitle.isNotEmpty
            ? widget.currentUser.jobTitle
            : 'Komunitas Tambang');

    return Stack(
      children: [
        // Hero gradient header with subtle mining skyline illustration
        Container(
          height: topPadding + 148,
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [p.heroStart, p.heroMid, p.heroEnd],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: CustomPaint(
            painter: _MiningSkylinePainter(isDark: p.isDark),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(top: topPadding + 12),
          child: Column(
            children: [
              // Greeting + circular action pills (Theme Toggle, Requests Bell, Account)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _greetingText(),
                            style: TextStyle(
                              color: p.heroTextMuted,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            widget.currentUser.fullName.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.heroText,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (widget.themeController != null) ...[
                      _HeroGlassIconButton(
                        tooltip:
                            isDark ? 'Ubah ke Mode Terang' : 'Ubah ke Mode Gelap',
                        icon: isDark
                            ? Icons.light_mode_rounded
                            : Icons.dark_mode_rounded,
                        onTap: () => widget.themeController!.toggle(),
                      ),
                      const SizedBox(width: 8),
                    ],
                    _HeroGlassIconButton(
                      tooltip: 'Refresh & Notifikasi Teman',
                      icon: _incomingRequests.isNotEmpty
                          ? Icons.notifications_active_rounded
                          : Icons.notifications_none_rounded,
                      badgeCount: _incomingRequests.length,
                      onTap: () => _reload(silent: true),
                    ),
                    const SizedBox(width: 8),
                    Material(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(24),
                      child: InkWell(
                        onTap: widget.currentUser.userCode.isNotEmpty
                            ? () => showUserBarcodeDialog(
                                  context,
                                  user: widget.currentUser,
                                )
                            : widget.onOpenProfileTab,
                        borderRadius: BorderRadius.circular(24),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(5, 4, 10, 4),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.28),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const MineProLogo(size: 20),
                              const SizedBox(width: 6),
                              Text(
                                widget.currentUser.userCode.isNotEmpty
                                    ? widget.currentUser.userCode
                                    : 'ID',
                                style: TextStyle(
                                  color: p.heroText,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 11.5,
                                  letterSpacing: 0.6,
                                ),
                              ),
                              const SizedBox(width: 3),
                              Icon(
                                widget.currentUser.userCode.isNotEmpty
                                    ? Icons.qr_code_2_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                size: 15,
                                color: p.heroText,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // Floating elevated white/slate summary card overlapping the hero edge
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                decoration: BoxDecoration(
                  color: p.card,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: p.border),
                  boxShadow: [
                    BoxShadow(
                      color: p.cardShadow,
                      blurRadius: 22,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        // Left brand + CTA pill (mirrors KAI's logo + outlined CTA button)
                        Expanded(
                          flex: 4,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const MineProLogo(size: 20),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      'MinePro',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: p.textPrimary,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              SizedBox(
                                height: 29,
                                child: OutlinedButton(
                                  onPressed: () => _openComposer(),
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    side: BorderSide(
                                      color: p.softTileIcon,
                                      width: 1.2,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                  ),
                                  child: Text(
                                    'Buat Post',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: p.softTileIcon,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          height: 46,
                          width: 1,
                          color: p.border,
                          margin: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        // Right 3 mini horizontal actions (mirrors Scan / Top Up / Riwayat)
                        Expanded(
                          flex: 7,
                          child: Row(
                            children: [
                              Expanded(
                                child: _CardMiniAction(
                                  icon: Icons.edit_note_rounded,
                                  label: 'Posting',
                                  onTap: () => _openComposer(),
                                ),
                              ),
                              Expanded(
                                child: _CardMiniAction(
                                  icon: Icons.chat_outlined,
                                  label: 'Chat',
                                  onTap: widget.onOpenChatTab,
                                ),
                              ),
                              Expanded(
                                child: _CardMiniAction(
                                  icon: Icons.group_add_outlined,
                                  label: 'Teman',
                                  onTap: widget.onOpenExplore,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 11),
                    Divider(height: 1, color: p.border),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: MineProColors.brandGold.withValues(
                              alpha: 0.18,
                            ),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.location_on_rounded,
                            size: 14,
                            color: p.accentText,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: '${_posts.length} Feed ',
                                  style: TextStyle(
                                    color: p.accentText,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12.5,
                                  ),
                                ),
                                TextSpan(
                                  text: '· $siteText',
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (widget.currentUser.userCode.isNotEmpty) ...[
                          InkWell(
                            onTap: () => showUserBarcodeDialog(
                              context,
                              user: widget.currentUser,
                            ),
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: p.accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: p.accent.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.qr_code_2_rounded,
                                    size: 13,
                                    color: p.accentText,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    widget.currentUser.userCode,
                                    style: TextStyle(
                                      color: p.accentText,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        InkWell(
                          onTap: widget.onOpenProfileTab,
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(8, 4, 5, 4),
                            decoration: BoxDecoration(
                              color: p.softTileBg,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: p.border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  widget.currentUser.isVerified
                                      ? Icons.verified_rounded
                                      : Icons.shield_outlined,
                                  size: 14,
                                  color: p.softTileIcon,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  statusBadgeLabel,
                                  style: TextStyle(
                                    color: p.softTileIcon,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 15,
                                  color: p.softTileIcon,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static const _primaryCategories = <_CategoryStyle>[
    _CategoryStyle(
      '',
      'Semua',
      Icons.grid_view_rounded,
      [Color(0xFF2563EB), Color(0xFF1E3A8A)],
    ),
    _CategoryStyle(
      'safety_k3',
      'Safety K3',
      Icons.health_and_safety_rounded,
      [Color(0xFFF97316), Color(0xFFDC2626)],
    ),
    _CategoryStyle(
      'heavy_equipment',
      'Alat Berat',
      Icons.precision_manufacturing_rounded,
      [Color(0xFFF59E0B), Color(0xFFD97706)],
    ),
    _CategoryStyle(
      'mining_ops',
      'Mining Ops',
      Icons.terrain_rounded,
      [Color(0xFF14B8A6), Color(0xFF0F766E)],
    ),
  ];

  void _openAllMenus() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AllMenusScreen(
          currentUser: widget.currentUser,
          selectedCategory: _selectedCategory,
          themeController: widget.themeController,
          onSelectCategory: (cat) {
            setState(() => _selectedCategory = cat);
            _reload();
          },
          onOpenComposer: () => _openComposer(),
          onOpenGroupsTab: widget.onOpenGroupsTab,
          onOpenCreateGroup: () async {
            final created =
                await showCreateGroupSheet(context, api: widget.api);
            if (created == null || !mounted) return;
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => GroupDetailScreen(
                  api: widget.api,
                  currentUser: widget.currentUser,
                  groupId: created.id,
                  chatSocket: widget.chatSocket,
                ),
              ),
            );
          },
          onOpenChatTab: widget.onOpenChatTab,
          onOpenExplore: widget.onOpenExplore,
          onOpenBookmarksTab: widget.onOpenBookmarksTab,
          onOpenProfileTab: widget.onOpenProfileTab,
        ),
      ),
    );
  }

  String _categoryDisplayLabel(String cat) {
    switch (cat) {
      case 'safety_k3':
        return 'Safety K3';
      case 'heavy_equipment':
        return 'Alat Berat';
      case 'mining_ops':
        return 'Mining Ops';
      case 'career':
        return 'Karier';
      case 'general':
        return 'Diskusi';
      default:
        return 'Semua';
    }
  }

  Widget _buildCircularCategories(BuildContext context) {
    final p = context.minePro;
    return LayoutBuilder(
      builder: (context, constraints) {
        final slotWidth = ((constraints.maxWidth - 32) / 4).clamp(62.0, 120.0);
        final circleSize = (slotWidth * 0.78).clamp(58.0, 72.0);
        final iconSize = (circleSize * 0.44).clamp(24.0, 32.0);

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: _primaryCategories.map((cat) {
              final isAllMenuButton = cat.key.isEmpty;
              final selected = isAllMenuButton
                  ? _selectedCategory.isEmpty
                  : _selectedCategory == cat.key;
              return Expanded(
                child: GestureDetector(
                  onTap: () {
                    if (isAllMenuButton) {
                      _openAllMenus();
                      return;
                    }
                    final next = (_selectedCategory == cat.key) ? '' : cat.key;
                    setState(() => _selectedCategory = next);
                    _reload();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: circleSize,
                          height: circleSize,
                          padding: selected
                              ? const EdgeInsets.all(2.5)
                              : EdgeInsets.zero,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: selected
                                ? Border.all(color: p.accent, width: 2.5)
                                : null,
                            boxShadow: selected
                                ? [
                                    BoxShadow(
                                      color: cat.gradient.first
                                          .withValues(alpha: 0.35),
                                      blurRadius: 10,
                                      offset: const Offset(0, 4),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: cat.gradient,
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                            ),
                            child: Icon(
                              cat.icon,
                              color: Colors.white,
                              size: iconSize,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          cat.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight:
                                selected ? FontWeight.w800 : FontWeight.w600,
                            color: selected ? p.accentText : p.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }

  Widget _buildQuickShortcutGrid(BuildContext context) {
    final p = context.minePro;
    final isDark = widget.themeController?.isDark ?? p.isDark;

    return LayoutBuilder(
      builder: (context, constraints) {
        final slotWidth = ((constraints.maxWidth - 32) / 4).clamp(62.0, 120.0);
        final circleSize = (slotWidth * 0.78).clamp(58.0, 72.0);

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _SoftShortcutItem(
                  icon: Icons.account_tree_rounded,
                  label: 'Grup\nKerja',
                  circleSize: circleSize,
                  gradient: const [Color(0xFF10B981), Color(0xFF047857)],
                  onTap: widget.onOpenGroupsTab,
                ),
              ),
              Expanded(
                child: _SoftShortcutItem(
                  icon: Icons.add_a_photo_rounded,
                  label: 'Buat\nPost',
                  circleSize: circleSize,
                  gradient: const [Color(0xFFEC4899), Color(0xFFE11D48)],
                  onTap: () => _openComposer(),
                ),
              ),
              Expanded(
                child: _SoftShortcutItem(
                  icon: Icons.bookmark_rounded,
                  label: 'Post\nDisimpan',
                  circleSize: circleSize,
                  gradient: const [Color(0xFF8B5CF6), Color(0xFF4F46E5)],
                  onTap: widget.onOpenBookmarksTab,
                ),
              ),
              Expanded(
                child: _SoftShortcutItem(
                  icon: isDark
                      ? Icons.light_mode_rounded
                      : Icons.dark_mode_rounded,
                  label: isDark ? 'Mode\nTerang' : 'Mode\nGelap',
                  circleSize: circleSize,
                  gradient: isDark
                      ? const [Color(0xFFF59E0B), Color(0xFFEA580C)]
                      : const [Color(0xFF0284C7), Color(0xFF1E40AF)],
                  onTap: () => widget.themeController?.toggle(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openComposer(),
        icon: const Icon(Icons.edit_rounded, size: 20),
        label: const Text(
          'Post',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          // Sticky Hero Header + Floating MinePro Card stays fixed while content scrolls
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _buildHeroAndHubCard(context),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _reload(silent: true),
              child: ListView(
                padding: const EdgeInsets.only(top: 8, bottom: 96),
                children: [
                  _buildCircularCategories(context),
                  const SizedBox(height: 12),
                  _buildQuickShortcutGrid(context),
                  const SizedBox(height: 14),
                  if (_selectedCategory.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: p.accent.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: p.accent.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.filter_alt_outlined,
                              size: 16,
                              color: p.accentText,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Topik aktif: ${_categoryDisplayLabel(_selectedCategory)}',
                                style: TextStyle(
                                  color: p.accentText,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                setState(() => _selectedCategory = '');
                                _reload();
                              },
                              child: const Text('Reset'),
                            ),
                          ],
                        ),
                      ),
                    ),
            if (_showIntro) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: MineProIntroCard(
                  onDismiss: () async {
                    await widget.api.setIntroDismissed(true);
                    if (mounted) {
                      setState(() => _showIntro = false);
                    }
                  },
                  onFindFriends: () => widget.onOpenExplore?.call(),
                ),
              ),
              const SizedBox(height: 16),
            ] else ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () async {
                      await widget.api.setIntroDismissed(false);
                      if (mounted) setState(() => _showIntro = true);
                    },
                    icon: const Icon(Icons.info_outline_rounded, size: 16),
                    label: const Text('Tampilkan Info MinePro'),
                  ),
                ),
              ),
            ],
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Gagal memuat beranda: $_error',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: _reload,
                      child: const Text('Coba Lagi'),
                    ),
                  ],
                ),
              )
            else ...[
              if (_incomingRequests.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _IncomingRequestsSection(
                    requests: _incomingRequests,
                    onTapUser: _openUserProfile,
                    onAccept: (userId) async {
                      await widget.api.acceptFriendRequest(userId);
                      _reload(silent: true);
                      widget.onFriendshipsChanged?.call();
                    },
                    onDecline: (userId) async {
                      await widget.api.declineFriendRequest(userId);
                      _reload(silent: true);
                      widget.onFriendshipsChanged?.call();
                    },
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if (_suggestions.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _SuggestFriendsSection(
                    suggestions: _suggestions,
                    onTapUser: _openUserProfile,
                    onAddFriend: (userId) async {
                      await widget.api.sendFriendRequest(userId);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Permintaan pertemanan terkirim. Setelah disetujui, kalian bisa saling melihat feed.',
                            ),
                          ),
                        );
                      }
                      _reload(silent: true);
                      widget.onFriendshipsChanged?.call();
                    },
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Row(
                  children: [
                    Icon(
                      Icons.dynamic_feed_rounded,
                      size: 18,
                      color: p.accentText,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Feed Teman',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Muat ulang',
                      visualDensity: VisualDensity.compact,
                      onPressed: _reload,
                      icon: Icon(
                        Icons.refresh_rounded,
                        size: 20,
                        color: p.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (_posts.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: p.accent.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.group_add_outlined,
                              size: 36,
                              color: p.accentText,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Feed teman masih kosong',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Tambahkan teman dari "Suggest Friend" di atas. Begitu permintaan disetujui, postingan kalian akan muncul di sini!',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: p.textSecondary,
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                ..._posts.map(
                  (post) => Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: PostCard(
                      post: post,
                      currentUserId: widget.currentUser.id,
                      onTapAuthor: () => _openUserProfile(post.author.username),
                      onToggleLike: () async {
                        final nextLiked = !post.isLiked;
                        final count = await widget.api.setLike(
                          post.id,
                          like: nextLiked,
                        );
                        if (!mounted) return;
                        setState(() {
                          final idx = _posts.indexWhere((x) => x.id == post.id);
                          if (idx != -1) {
                            _posts[idx] = _posts[idx].copyWith(
                              isLiked: nextLiked,
                              likesCount: count,
                            );
                          }
                        });
                      },
                      onToggleBookmark: () async {
                        final nextBookmarked = !post.isBookmarked;
                        final saved = await widget.api.setBookmark(
                          post.id,
                          bookmark: nextBookmarked,
                        );
                        if (!mounted) return;
                        setState(() {
                          final idx = _posts.indexWhere((x) => x.id == post.id);
                          if (idx != -1) {
                            _posts[idx] = _posts[idx].copyWith(
                              isBookmarked: saved,
                            );
                          }
                        });
                      },
                      onOpenComments: () => showCommentsSheet(
                        context: context,
                        api: widget.api,
                        post: post,
                        socket: widget.chatSocket,
                        onCommentAdded: () {
                          if (!mounted) return;
                          setState(() {
                            final idx =
                                _posts.indexWhere((x) => x.id == post.id);
                            if (idx != -1) {
                              _posts[idx] = _posts[idx].copyWith(
                                commentsCount: _posts[idx].commentsCount + 1,
                              );
                            }
                          });
                        },
                      ),
                      onEdit: () => _openComposer(post),
                      onDelete: () async {
                        await widget.api.deletePost(post.id);
                        if (!mounted) return;
                        setState(() {
                          _posts.removeWhere((x) => x.id == post.id);
                        });
                      },
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
          ),
        ],
      ),
    );
  }
}

class _HeroGlassIconButton extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final int badgeCount;
  final VoidCallback onTap;

  const _HeroGlassIconButton({
    required this.tooltip,
    required this.icon,
    this.badgeCount = 0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    return Tooltip(
      message: tooltip,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Material(
            color: Colors.white.withValues(alpha: 0.18),
            shape: const CircleBorder(),
            child: InkWell(
              onTap: onTap,
              customBorder: const CircleBorder(),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.28),
                  ),
                ),
                child: Icon(icon, size: 19, color: p.heroText),
              ),
            ),
          ),
          if (badgeCount > 0)
            Positioned(
              right: -2,
              top: -2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: MineProColors.brandRed,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white, width: 1.2),
                ),
                child: Text(
                  badgeCount > 9 ? '9+' : '$badgeCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CardMiniAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _CardMiniAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: p.softTileIcon),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: p.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SoftShortcutItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final double circleSize;
  final List<Color> gradient;
  final VoidCallback? onTap;

  const _SoftShortcutItem({
    required this.icon,
    required this.label,
    this.circleSize = 62,
    required this.gradient,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    final iconSize = (circleSize * 0.44).clamp(24.0, 30.0);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: circleSize,
              height: circleSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: gradient,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: gradient.first.withValues(alpha: 0.28),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(icon, color: Colors.white, size: iconSize),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: p.textPrimary,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                height: 1.25,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiningSkylinePainter extends CustomPainter {
  final bool isDark;

  const _MiningSkylinePainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final silhouette = Paint()
      ..color = Colors.white.withValues(alpha: isDark ? 0.05 : 0.08);
    final accentLine = Paint()
      ..color = Colors.white.withValues(alpha: isDark ? 0.06 : 0.12)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    // Terraced open-pit mountain & headframe crane silhouettes along header bottom
    final pitPath = Path()
      ..moveTo(0, size.height)
      ..lineTo(0, size.height * 0.62)
      ..lineTo(size.width * 0.16, size.height * 0.56)
      ..lineTo(size.width * 0.24, size.height * 0.72)
      ..lineTo(size.width * 0.44, size.height * 0.64)
      ..lineTo(size.width * 0.58, size.height * 0.48)
      ..lineTo(size.width * 0.72, size.height * 0.68)
      ..lineTo(size.width * 0.88, size.height * 0.54)
      ..lineTo(size.width, size.height * 0.64)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(pitPath, silhouette);

    // Subtle industrial derrick / hoist tower outline on right
    final tx = size.width * 0.74;
    final ty = size.height * 0.34;
    canvas.drawLine(Offset(tx, ty), Offset(tx - 14, size.height * 0.72), accentLine);
    canvas.drawLine(Offset(tx, ty), Offset(tx + 14, size.height * 0.72), accentLine);
    canvas.drawCircle(Offset(tx, ty), 5, accentLine);
  }

  @override
  bool shouldRepaint(covariant _MiningSkylinePainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

class _IncomingRequestsSection extends StatelessWidget {
  final List<FriendRequestItem> requests;
  final void Function(String username) onTapUser;
  final Future<void> Function(String userId) onAccept;
  final Future<void> Function(String userId) onDecline;

  const _IncomingRequestsSection({
    required this.requests,
    required this.onTapUser,
    required this.onAccept,
    required this.onDecline,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.notifications_active_outlined,
                  size: 18,
                  color: p.accentText,
                ),
                const SizedBox(width: 8),
                Text(
                  'Permintaan Pertemanan (${requests.length})',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...requests.map(
              (req) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => onTapUser(req.user.username),
                      child: MineProAvatar(
                        fullName: req.user.fullName,
                        avatarUrl: req.user.avatarUrl,
                        radius: 19,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => onTapUser(req.user.username),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              req.user.fullName,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              [
                                '@${req.user.username}',
                                if (req.user.jobTitle.isNotEmpty)
                                  req.user.jobTitle,
                              ].join(' · '),
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: p.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => onDecline(req.user.id),
                      child: const Text('Tolak'),
                    ),
                    const SizedBox(width: 4),
                    FilledButton(
                      onPressed: () => onAccept(req.user.id),
                      child: const Text('Setujui'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SuggestFriendsSection extends StatelessWidget {
  final List<UserProfile> suggestions;
  final void Function(String username) onTapUser;
  final Future<void> Function(String userId) onAddFriend;

  const _SuggestFriendsSection({
    required this.suggestions,
    required this.onTapUser,
    required this.onAddFriend,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.person_add_outlined,
              size: 18,
              color: p.accentText,
            ),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Suggest Friend · Rekomendasi Teman',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 182,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: suggestions.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final u = suggestions[i];
              return SizedBox(
                width: 168,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        GestureDetector(
                          onTap: () => onTapUser(u.username),
                          child: Column(
                            children: [
                              MineProAvatar(
                                fullName: u.fullName,
                                avatarUrl: u.avatarUrl,
                                radius: 22,
                                showBorder: true,
                              ),
                              const SizedBox(height: 7),
                              Text(
                                u.fullName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                u.jobTitle.isNotEmpty
                                    ? u.jobTitle
                                    : '@${u.username}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 11.5,
                                ),
                              ),
                              if (u.siteLocation.isNotEmpty)
                                Text(
                                  u.siteLocation,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.accentText,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: double.infinity,
                          height: 32,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              padding: EdgeInsets.zero,
                              textStyle: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            onPressed: () => onAddFriend(u.id),
                            child: const Text('+ Add Teman'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
