import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/screens/profile_screen.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/services/chat_socket.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/minepro_intro_card.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';
import 'package:minepro_app/widgets/post_card.dart';
import 'package:minepro_app/widgets/post_composer_sheet.dart';

class FeedScreen extends StatefulWidget {
  final ApiClient api;
  final UserProfile currentUser;
  final ChatSocketService? chatSocket;
  final VoidCallback? onOpenExplore;
  final VoidCallback? onFriendshipsChanged;

  const FeedScreen({
    super.key,
    required this.api,
    required this.currentUser,
    this.chatSocket,
    this.onOpenExplore,
    this.onFriendshipsChanged,
  });

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  static const _categories = <(String, String, IconData)>[
    ('', 'Semua', Icons.grid_view_rounded),
    ('safety_k3', 'Safety / K3', Icons.health_and_safety_rounded),
    ('heavy_equipment', 'Alat Berat', Icons.precision_manufacturing_rounded),
    ('mining_ops', 'Mining Ops', Icons.terrain_rounded),
    ('career', 'Karier', Icons.work_outline_rounded),
    ('general', 'Diskusi', Icons.forum_outlined),
  ];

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
              username: username,
            ),
          ),
        )
        .then((_) => _reload());
  }

  @override
  Widget build(BuildContext context) {
    final subtitleParts = [
      if (widget.currentUser.jobTitle.isNotEmpty) widget.currentUser.jobTitle,
      if (widget.currentUser.siteLocation.isNotEmpty)
        widget.currentUser.siteLocation,
    ];
    final headerSubtitle = subtitleParts.isNotEmpty
        ? subtitleParts.join(' · ')
        : 'Komunitas Pekerja Tambang';

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 14,
        title: Row(
          children: [
            const MineProLogo(size: 38),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Mine Pro',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      height: 1.1,
                    ),
                  ),
                  Text(
                    headerSubtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: MineProColors.textSecondary,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (!_showIntro)
            IconButton(
              tooltip: 'Tentang Mine Pro',
              onPressed: () async {
                await widget.api.setIntroDismissed(false);
                if (mounted) setState(() => _showIntro = true);
              },
              icon: const Icon(Icons.info_outline_rounded),
            ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openComposer,
        icon: const Icon(Icons.edit_rounded, size: 20),
        label: const Text(
          'Post',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          Container(
            decoration: const BoxDecoration(
              color: MineProColors.surfaceDark,
              border: Border(
                bottom: BorderSide(color: MineProColors.borderSubtle),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
            child: SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _categories.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, index) {
                  final cat = _categories[index];
                  final selected = _selectedCategory == cat.$1;
                  return FilterChip(
                    avatar: Icon(
                      cat.$3,
                      size: 15,
                      color: selected
                          ? MineProColors.brandGold
                          : MineProColors.textSecondary,
                    ),
                    label: Text(cat.$2),
                    selected: selected,
                    showCheckmark: false,
                    onSelected: (_) {
                      _selectedCategory = cat.$1;
                      _reload();
                    },
                  );
                },
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('Gagal memuat beranda: $_error'),
                              const SizedBox(height: 12),
                              OutlinedButton(
                                onPressed: _reload,
                                child: const Text('Coba Lagi'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: () => _reload(silent: true),
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 92),
                          children: [
                            if (_showIntro) ...[
                              MineProIntroCard(
                                onDismiss: () async {
                                  await widget.api.setIntroDismissed(true);
                                  if (mounted) {
                                    setState(() => _showIntro = false);
                                  }
                                },
                                onFindFriends: () =>
                                    widget.onOpenExplore?.call(),
                              ),
                              const SizedBox(height: 14),
                            ],
                            if (_incomingRequests.isNotEmpty) ...[
                              _IncomingRequestsSection(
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
                              const SizedBox(height: 14),
                            ],
                            if (_suggestions.isNotEmpty) ...[
                              _SuggestFriendsSection(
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
                              const SizedBox(height: 16),
                            ],
                            const Padding(
                              padding: EdgeInsets.only(bottom: 10),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.dynamic_feed_rounded,
                                    size: 18,
                                    color: MineProColors.brandGold,
                                  ),
                                  SizedBox(width: 8),
                                  Text(
                                    'Feed Teman',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_posts.isEmpty)
                              Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(14),
                                        decoration: BoxDecoration(
                                          color: MineProColors.brandGold
                                              .withValues(alpha: 0.14),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.group_add_outlined,
                                          size: 36,
                                          color: MineProColors.brandGold,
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
                                      const Text(
                                        'Tambahkan teman dari "Suggest Friend" di atas. Begitu permintaan disetujui, postingan kalian akan muncul di sini!',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: MineProColors.textSecondary,
                                          fontSize: 13,
                                          height: 1.4,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            else
                              ..._posts.map(
                                (post) => Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: PostCard(
                                    post: post,
                                    currentUserId: widget.currentUser.id,
                                    onTapAuthor: () =>
                                        _openUserProfile(post.author.username),
                                    onToggleLike: () async {
                                      final nextLiked = !post.isLiked;
                                      final count = await widget.api.setLike(
                                        post.id,
                                        like: nextLiked,
                                      );
                                      if (!mounted) return;
                                      setState(() {
                                        final idx = _posts
                                            .indexWhere((p) => p.id == post.id);
                                        if (idx != -1) {
                                          _posts[idx] = _posts[idx].copyWith(
                                            isLiked: nextLiked,
                                            likesCount: count,
                                          );
                                        }
                                      });
                                    },
                                    onToggleBookmark: () async {
                                      final nextBookmarked =
                                          !post.isBookmarked;
                                      final saved = await widget.api.setBookmark(
                                        post.id,
                                        bookmark: nextBookmarked,
                                      );
                                      if (!mounted) return;
                                      setState(() {
                                        final idx = _posts
                                            .indexWhere((p) => p.id == post.id);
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
                                          final idx = _posts.indexWhere(
                                            (p) => p.id == post.id,
                                          );
                                          if (idx != -1) {
                                            _posts[idx] = _posts[idx].copyWith(
                                              commentsCount:
                                                  _posts[idx].commentsCount + 1,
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
                                        _posts.removeWhere(
                                          (p) => p.id == post.id,
                                        );
                                      });
                                    },
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
          ),
        ],
      ),
    );
  }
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.notifications_active_outlined,
                  size: 18,
                  color: MineProColors.brandGold,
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
                              style: const TextStyle(
                                fontSize: 12,
                                color: MineProColors.textSecondary,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(
              Icons.person_add_outlined,
              size: 18,
              color: MineProColors.brandGold,
            ),
            SizedBox(width: 8),
            Text(
              'Suggest Friend · Rekomendasi Teman',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 176,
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
                                style: const TextStyle(
                                  color: MineProColors.textSecondary,
                                  fontSize: 11.5,
                                ),
                              ),
                              if (u.siteLocation.isNotEmpty)
                                Text(
                                  u.siteLocation,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: MineProColors.brandGoldSoft,
                                    fontSize: 11,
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
