import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/screens/chat_room_screen.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/services/chat_socket.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/post_card.dart';

class ProfileScreen extends StatefulWidget {
  final ApiClient api;
  final UserProfile currentUser;
  final ChatSocketService? chatSocket;
  final String? username;
  final VoidCallback? onLogout;
  final void Function(UserProfile updated)? onProfileUpdated;

  const ProfileScreen({
    super.key,
    required this.api,
    required this.currentUser,
    this.chatSocket,
    this.username,
    this.onLogout,
    this.onProfileUpdated,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late Future<(UserProfile, List<PostItem>)> _dataFuture;

  String get _targetUsername => widget.username ?? widget.currentUser.username;
  bool get _isOwnProfile => _targetUsername == widget.currentUser.username;

  @override
  void initState() {
    super.initState();
    _dataFuture = _load();
  }

  Future<(UserProfile, List<PostItem>)> _load() async {
    final user = _isOwnProfile
        ? await widget.api.fetchMe()
        : await widget.api.fetchUserByUsername(_targetUsername);
    final posts = await widget.api.fetchFeed(
      feed: 'friends',
      author: _targetUsername,
    );
    return (user, posts);
  }

  void _reload() {
    setState(() {
      _dataFuture = _load();
    });
  }

  Future<void> _openEditProfile(UserProfile user) async {
    final fullNameCtrl = TextEditingController(text: user.fullName);
    final bioCtrl = TextEditingController(text: user.bio);
    final jobCtrl = TextEditingController(text: user.jobTitle);
    final companyCtrl = TextEditingController(text: user.companyName);
    final siteCtrl = TextEditingController(text: user.siteLocation);
    final certsCtrl = TextEditingController(
      text: user.certifications.join(', '),
    );
    bool saving = false;

    final updated = await showModalBottomSheet<UserProfile>(
      context: context,
      isScrollControlled: true,
      backgroundColor: MineProColors.surfaceDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 16,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Edit Profil Pekerja Tambang',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: fullNameCtrl,
                  decoration: const InputDecoration(labelText: 'Nama Lengkap'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: jobCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Jabatan / Posisi'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: companyCtrl,
                  decoration: const InputDecoration(labelText: 'Perusahaan'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: siteCtrl,
                  decoration: const InputDecoration(labelText: 'Lokasi Site'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: certsCtrl,
                  decoration: const InputDecoration(
                    labelText:
                        'Sertifikasi (pisahkan koma, misal: POP, K3, SIO)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: bioCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Bio Singkat'),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: saving
                      ? null
                      : () async {
                          setSheetState(() => saving = true);
                          try {
                            final certs = certsCtrl.text
                                .split(',')
                                .map((e) => e.trim())
                                .where((e) => e.isNotEmpty)
                                .toList();
                            final res = await widget.api.updateProfile(
                              fullName: fullNameCtrl.text.trim(),
                              bio: bioCtrl.text.trim(),
                              jobTitle: jobCtrl.text.trim(),
                              companyName: companyCtrl.text.trim(),
                              siteLocation: siteCtrl.text.trim(),
                              certifications: certs,
                            );
                            if (ctx.mounted) Navigator.pop(ctx, res);
                          } finally {
                            if (ctx.mounted) setSheetState(() => saving = false);
                          }
                        },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('Simpan Perubahan'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (updated != null) {
      widget.onProfileUpdated?.call(updated);
      _reload();
    }
  }

  Widget _buildFriendshipButton(UserProfile user) {
    if (_isOwnProfile) {
      return OutlinedButton.icon(
        onPressed: () => _openEditProfile(user),
        icon: const Icon(Icons.edit_outlined),
        label: const Text('Edit Profil Tambang'),
      );
    }

    switch (user.friendshipStatus) {
      case 'accepted':
        return Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ChatRoomScreen(
                        api: widget.api,
                        socket: widget.chatSocket,
                        currentUser: widget.currentUser,
                        friend: user,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.chat_rounded, size: 18),
                label: const Text('Kirim Pesan'),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () async {
                await widget.api.removeFriend(user.id);
                _reload();
              },
              child: const Text('Hapus Teman'),
            ),
          ],
        );
      case 'pending_sent':
        return OutlinedButton.icon(
          onPressed: () async {
            await widget.api.removeFriend(user.id);
            _reload();
          },
          icon: const Icon(Icons.hourglass_top_rounded),
          label: const Text('Permintaan Terkirim (Batalkan)'),
        );
      case 'pending_received':
        return Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () async {
                  await widget.api.declineFriendRequest(user.id);
                  _reload();
                },
                child: const Text('Tolak'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: () async {
                  await widget.api.acceptFriendRequest(user.id);
                  _reload();
                },
                child: const Text('Setujui Pertemanan'),
              ),
            ),
          ],
        );
      default:
        return FilledButton.icon(
          onPressed: () async {
            await widget.api.sendFriendRequest(user.id);
            _reload();
          },
          icon: const Icon(Icons.person_add_alt_1_rounded),
          label: const Text('Add Teman'),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isOwnProfile ? 'Profil Saya' : '@$_targetUsername'),
        actions: [
          if (_isOwnProfile && widget.onLogout != null)
            IconButton(
              tooltip: 'Keluar',
              onPressed: widget.onLogout,
              icon: const Icon(Icons.logout_rounded),
            ),
        ],
      ),
      body: FutureBuilder<(UserProfile, List<PostItem>)>(
        future: _dataFuture,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final (user, posts) = snapshot.data!;
          final canSeeFeed =
              _isOwnProfile || user.friendshipStatus == 'accepted';

          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.all(14),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              radius: 32,
                              backgroundColor:
                                  MineProColors.brandGold.withValues(alpha: 0.2),
                              child: Text(
                                user.fullName.isNotEmpty
                                    ? user.fullName[0].toUpperCase()
                                    : 'M',
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.bold,
                                  color: MineProColors.brandGold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          user.fullName,
                                          style: const TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      if (user.isVerified) ...[
                                        const SizedBox(width: 6),
                                        const Icon(
                                          Icons.verified_rounded,
                                          size: 18,
                                          color: MineProColors.brandGold,
                                        ),
                                      ],
                                    ],
                                  ),
                                  Text(
                                    '@${user.username}',
                                    style: const TextStyle(
                                      color: MineProColors.textSecondary,
                                    ),
                                  ),
                                  if (user.jobTitle.isNotEmpty ||
                                      user.companyName.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      [
                                        if (user.jobTitle.isNotEmpty)
                                          user.jobTitle,
                                        if (user.companyName.isNotEmpty)
                                          user.companyName,
                                      ].join(' · '),
                                      style: const TextStyle(
                                        color: MineProColors.brandGold,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (user.siteLocation.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              const Icon(
                                Icons.location_on_outlined,
                                size: 16,
                                color: MineProColors.textSecondary,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                user.siteLocation,
                                style: const TextStyle(
                                  color: MineProColors.textSecondary,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (user.bio.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(user.bio),
                        ],
                        if (user.certifications.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: user.certifications
                                .map(
                                  (cert) => Chip(
                                    label: Text(
                                      cert,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _StatCol(label: 'Postingan', count: user.postsCount),
                            _StatCol(label: 'Teman', count: user.friendsCount),
                          ],
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: _buildFriendshipButton(user),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Postingan (${canSeeFeed ? posts.length : 0})',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 10),
                if (!canSeeFeed)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.lock_outline_rounded,
                            size: 36,
                            color: MineProColors.brandGold,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Tambahkan @${user.username} sebagai teman dan tunggu persetujuannya untuk saling melihat feed.',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: MineProColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (posts.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'Belum ada postingan.',
                        style: TextStyle(color: MineProColors.textSecondary),
                      ),
                    ),
                  )
                else
                  ...posts.map(
                    (post) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: PostCard(
                        post: post,
                        currentUserId: widget.currentUser.id,
                        onTapAuthor: () {},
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
                        onDelete: _isOwnProfile
                            ? () async {
                                await widget.api.deletePost(post.id);
                                _reload();
                              }
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _StatCol extends StatelessWidget {
  final String label;
  final int count;

  const _StatCol({required this.label, required this.count});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          '$count',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: MineProColors.textSecondary,
          ),
        ),
      ],
    );
  }
}
