import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/screens/profile_screen.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/services/chat_socket.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/minepro_intro_card.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';
import 'package:minepro_app/widgets/post_card.dart';

class FeedScreen extends StatefulWidget {
  final ApiClient api;
  final UserProfile currentUser;
  final ChatSocketService? chatSocket;
  final VoidCallback? onOpenExplore;

  const FeedScreen({
    super.key,
    required this.api,
    required this.currentUser,
    this.chatSocket,
    this.onOpenExplore,
  });

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedHomeBundle {
  final List<PostItem> posts;
  final List<UserProfile> suggestions;
  final List<FriendRequestItem> incomingRequests;

  const _FeedHomeBundle({
    required this.posts,
    required this.suggestions,
    required this.incomingRequests,
  });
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
  late Future<_FeedHomeBundle> _homeFuture;

  @override
  void initState() {
    super.initState();
    _initIntroPreference();
    _homeFuture = _loadHome();
  }

  Future<void> _initIntroPreference() async {
    final dismissed = await widget.api.isIntroDismissed();
    if (mounted) {
      setState(() => _showIntro = !dismissed);
    }
  }

  Future<_FeedHomeBundle> _loadHome() async {
    final results = await Future.wait([
      widget.api.fetchFeed(feed: 'friends', category: _selectedCategory),
      widget.api.fetchFriendSuggestions(limit: 12),
      widget.api.fetchFriendRequests(),
    ]);
    return _FeedHomeBundle(
      posts: results[0] as List<PostItem>,
      suggestions: results[1] as List<UserProfile>,
      incomingRequests: (results[2] as FriendRequestsBundle).incoming,
    );
  }

  void _reload() {
    setState(() {
      _homeFuture = _loadHome();
    });
  }

  Future<void> _openComposer() async {
    final contentController = TextEditingController();
    final locationController = TextEditingController(
      text: widget.currentUser.siteLocation,
    );
    final picker = ImagePicker();
    String category = 'safety_k3';
    String visibility = 'friends';
    XFile? selectedImage;
    Uint8List? selectedBytes;
    bool posting = false;
    String? errorMsg;

    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: MineProColors.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 12,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: MineProColors.borderSubtle,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Buat Postingan Lapangan',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Kategori'),
                  items: _categories
                      .where((c) => c.$1.isNotEmpty)
                      .map((c) => DropdownMenuItem(value: c.$1, child: Text(c.$2)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setSheetState(() => category = val);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: contentController,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    hintText:
                        'Bagikan info lapangan, safety talk, alat berat, atau diskusi teknis...',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: locationController,
                  decoration: const InputDecoration(
                    labelText: 'Lokasi / Site',
                    prefixIcon: Icon(Icons.location_on_outlined),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Hanya Teman yang Disetujui',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    visibility == 'friends'
                        ? 'Hanya Anda dan teman yang sudah disetujui yang bisa melihat'
                        : 'Dapat dilihat semua pengguna Mine Pro',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: MineProColors.textSecondary,
                    ),
                  ),
                  value: visibility == 'friends',
                  onChanged: (val) => setSheetState(
                    () => visibility = val ? 'friends' : 'public',
                  ),
                ),
                if (selectedBytes != null) ...[
                  const SizedBox(height: 8),
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(
                          selectedBytes!,
                          height: 140,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                      ),
                      Positioned(
                        top: 6,
                        right: 6,
                        child: IconButton.filled(
                          onPressed: posting
                              ? null
                              : () => setSheetState(() {
                                    selectedImage = null;
                                    selectedBytes = null;
                                  }),
                          icon: const Icon(Icons.close_rounded, size: 18),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: posting
                          ? null
                          : () async {
                              final picked = await picker.pickImage(
                                source: ImageSource.gallery,
                                maxWidth: 1600,
                                imageQuality: 85,
                              );
                              if (picked != null) {
                                final bytes = await picked.readAsBytes();
                                setSheetState(() {
                                  selectedImage = picked;
                                  selectedBytes = bytes;
                                });
                              }
                            },
                      icon: const Icon(Icons.photo_library_outlined),
                      label: Text(
                        selectedImage == null ? 'Lampirkan Foto' : 'Ganti Foto',
                      ),
                    ),
                  ],
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errorMsg!,
                    style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: posting
                      ? null
                      : () async {
                          final text = contentController.text.trim();
                          if (text.isEmpty && selectedImage == null) {
                            setSheetState(
                              () => errorMsg = 'Isi teks atau pilih foto dulu.',
                            );
                            return;
                          }
                          setSheetState(() {
                            posting = true;
                            errorMsg = null;
                          });
                          try {
                            final mediaUrls = <String>[];
                            if (selectedImage != null) {
                              final url =
                                  await widget.api.uploadMedia(selectedImage!);
                              if (url.isNotEmpty) mediaUrls.add(url);
                            }
                            await widget.api.createPost(
                              category: category,
                              visibility: visibility,
                              content: text,
                              mediaUrls: mediaUrls,
                              locationTag: locationController.text.trim(),
                            );
                            if (ctx.mounted) Navigator.pop(ctx, true);
                          } catch (e) {
                            if (ctx.mounted) {
                              setSheetState(() {
                                posting = false;
                                errorMsg = e.toString();
                              });
                            }
                          }
                        },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    child: posting
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: MineProColors.canvasDark,
                            ),
                          )
                        : const Text('Posting Sekarang'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (created == true) {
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
            child: FutureBuilder<_FeedHomeBundle>(
              future: _homeFuture,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Gagal memuat beranda: ${snapshot.error}'),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: _reload,
                            child: const Text('Coba Lagi'),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final bundle = snapshot.data!;

                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 92),
                    children: [
                      if (_showIntro) ...[
                        MineProIntroCard(
                          onDismiss: () async {
                            await widget.api.setIntroDismissed(true);
                            if (mounted) setState(() => _showIntro = false);
                          },
                          onFindFriends: () => widget.onOpenExplore?.call(),
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (bundle.incomingRequests.isNotEmpty) ...[
                        _IncomingRequestsSection(
                          requests: bundle.incomingRequests,
                          onTapUser: _openUserProfile,
                          onAccept: (userId) async {
                            await widget.api.acceptFriendRequest(userId);
                            _reload();
                          },
                          onDecline: (userId) async {
                            await widget.api.declineFriendRequest(userId);
                            _reload();
                          },
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (bundle.suggestions.isNotEmpty) ...[
                        _SuggestFriendsSection(
                          suggestions: bundle.suggestions,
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
                            _reload();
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
                      if (bundle.posts.isEmpty)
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
                        ...bundle.posts.map(
                          (post) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: PostCard(
                              post: post,
                              currentUserId: widget.currentUser.id,
                              onTapAuthor: () =>
                                  _openUserProfile(post.author.username),
                              onToggleLike: () async {
                                await widget.api.setLike(
                                  post.id,
                                  like: !post.isLiked,
                                );
                                _reload();
                              },
                              onToggleBookmark: () async {
                                await widget.api.setBookmark(
                                  post.id,
                                  bookmark: !post.isBookmarked,
                                );
                                _reload();
                              },
                              onOpenComments: () => showCommentsSheet(
                                context: context,
                                api: widget.api,
                                post: post,
                                onCommentAdded: _reload,
                              ),
                              onDelete: () async {
                                await widget.api.deletePost(post.id);
                                _reload();
                              },
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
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
