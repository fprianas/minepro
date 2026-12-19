import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/screens/chat_room_screen.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/services/chat_socket.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/avatar_picker_sheet.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';
import 'package:minepro_app/widgets/post_card.dart';
import 'package:minepro_app/widgets/post_composer_sheet.dart';

class ProfileScreen extends StatefulWidget {
  final ApiClient api;
  final UserProfile currentUser;
  final ChatSocketService? chatSocket;
  final MineProThemeController? themeController;
  final String? username;
  final VoidCallback? onLogout;
  final void Function(UserProfile updated)? onProfileUpdated;

  const ProfileScreen({
    super.key,
    required this.api,
    required this.currentUser,
    this.chatSocket,
    this.themeController,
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

  Future<void> _openAvatarEditor(UserProfile user) async {
    final chosen = await showAvatarPickerSheet(
      context,
      api: widget.api,
      user: user,
    );
    if (chosen == null || !mounted) return;
    try {
      final updated = await widget.api.updateProfile(
        fullName: user.fullName,
        bio: user.bio,
        jobTitle: user.jobTitle,
        companyName: user.companyName,
        siteLocation: user.siteLocation,
        certifications: user.certifications,
        avatarUrl: chosen,
      );
      if (!mounted) return;
      widget.onProfileUpdated?.call(updated);
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Foto / avatar profil diperbarui')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memperbarui avatar: $e')),
      );
    }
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
    String? pendingAvatarUrl;
    bool saving = false;

    final updated = await showModalBottomSheet<UserProfile>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.minePro.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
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
                      color: ctx.minePro.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Edit Profil Pekerja Tambang',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    MineProAvatar(
                      fullName: fullNameCtrl.text.trim().isNotEmpty
                          ? fullNameCtrl.text.trim()
                          : user.fullName,
                      avatarUrl: pendingAvatarUrl ?? user.avatarUrl,
                      radius: 28,
                      showBorder: true,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: saving
                            ? null
                            : () async {
                                final chosen = await showAvatarPickerSheet(
                                  ctx,
                                  api: widget.api,
                                  user: user.copyWith(
                                    avatarUrl:
                                        pendingAvatarUrl ?? user.avatarUrl,
                                  ),
                                );
                                if (chosen != null && ctx.mounted) {
                                  setSheetState(
                                    () => pendingAvatarUrl = chosen,
                                  );
                                }
                              },
                        icon: const Icon(Icons.face_retouching_natural_rounded,
                            size: 18),
                        label: const Text('Ubah Foto / Avatar'),
                      ),
                    ),
                  ],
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
                              avatarUrl: pendingAvatarUrl,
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
        icon: const Icon(Icons.edit_outlined, size: 18),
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
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Hapus Pertemanan?'),
                    content: Text(
                      'Anda dan ${user.fullName} tidak lagi bisa saling chat langsung atau melihat feed teman.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Batal'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Hapus Teman'),
                      ),
                    ],
                  ),
                );
                if (confirmed != true) return;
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
          icon: const Icon(Icons.hourglass_top_rounded, size: 18),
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
          icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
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
          final p = context.minePro;
          final canSeeFeed =
              _isOwnProfile || user.friendshipStatus == 'accepted';

          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Industrial hero cover banner
                      Container(
                        height: 88,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              p.heroStart,
                              p.heroMid,
                              p.heroEnd,
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                        alignment: Alignment.topRight,
                        padding: const EdgeInsets.all(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            user.accountTier.toUpperCase() == 'PRO'
                                ? 'MINE PRO ENTERPRISE'
                                : 'MINE PRO MEMBER',
                            style: TextStyle(
                              color: p.heroText,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Transform.translate(
                              offset: const Offset(0, -32),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  GestureDetector(
                                    onTap: _isOwnProfile
                                        ? () => _openAvatarEditor(user)
                                        : null,
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        MineProAvatar(
                                          fullName: user.fullName,
                                          avatarUrl: user.avatarUrl,
                                          radius: 36,
                                          showBorder: true,
                                        ),
                                        if (_isOwnProfile)
                                          Positioned(
                                            right: -2,
                                            bottom: -2,
                                            child: Container(
                                              padding: const EdgeInsets.all(5),
                                              decoration: BoxDecoration(
                                                color: p.accent,
                                                shape: BoxShape.circle,
                                                border: Border.all(
                                                  color: p.card,
                                                  width: 2,
                                                ),
                                              ),
                                              child: Icon(
                                                Icons.camera_alt_rounded,
                                                size: 13,
                                                color: p.onAccent,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.only(bottom: 2),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  user.fullName,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 19,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                              if (user.isVerified) ...[
                                                const SizedBox(width: 6),
                                                Icon(
                                                  Icons.verified_rounded,
                                                  size: 18,
                                                  color: p.accent,
                                                ),
                                              ],
                                            ],
                                          ),
                                          Text(
                                            '@${user.username}',
                                            style: TextStyle(
                                              color: p.textSecondary,
                                              fontSize: 13,
                                            ),
                                          ),
                                          if (user.userCode.isNotEmpty) ...[
                                            const SizedBox(height: 5),
                                            InkWell(
                                              onTap: () {
                                                Clipboard.setData(
                                                  ClipboardData(
                                                    text: user.userCode,
                                                  ),
                                                );
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      'Kode MinePro ${user.userCode} disalin',
                                                    ),
                                                  ),
                                                );
                                              },
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 9,
                                                  vertical: 3,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: p.accent.withValues(
                                                    alpha: 0.14,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(20),
                                                  border: Border.all(
                                                    color: p.accent.withValues(
                                                      alpha: 0.42,
                                                    ),
                                                  ),
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      Icons.qr_code_2_rounded,
                                                      size: 13,
                                                      color: p.accentText,
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Text(
                                                      'ID: ${user.userCode}',
                                                      style: TextStyle(
                                                        color: p.accentText,
                                                        fontSize: 11.5,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        letterSpacing: 0.8,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Icon(
                                                      Icons.copy_rounded,
                                                      size: 12,
                                                      color: p.accentText,
                                                    ),
                                                  ],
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
                            ),
                            if (user.jobTitle.isNotEmpty ||
                                user.companyName.isNotEmpty ||
                                user.siteLocation.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: p.cardElevated,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: p.border),
                                ),
                                child: Column(
                                  children: [
                                    if (user.jobTitle.isNotEmpty)
                                      _InfoRow(
                                        icon: Icons.engineering_outlined,
                                        text: user.jobTitle,
                                        highlight: true,
                                      ),
                                    if (user.companyName.isNotEmpty) ...[
                                      if (user.jobTitle.isNotEmpty)
                                        const SizedBox(height: 6),
                                      _InfoRow(
                                        icon: Icons.business_outlined,
                                        text: user.companyName,
                                      ),
                                    ],
                                    if (user.siteLocation.isNotEmpty) ...[
                                      if (user.jobTitle.isNotEmpty ||
                                          user.companyName.isNotEmpty)
                                        const SizedBox(height: 6),
                                      _InfoRow(
                                        icon: Icons.location_on_outlined,
                                        text: user.siteLocation,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            if (user.bio.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Text(
                                user.bio,
                                style: const TextStyle(height: 1.42),
                              ),
                            ],
                            if (user.certifications.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: user.certifications
                                    .map(
                                      (cert) => Chip(
                                        avatar: Icon(
                                          Icons.workspace_premium_outlined,
                                          size: 14,
                                          color: p.accentText,
                                        ),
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
                              children: [
                                Expanded(
                                  child: _StatTile(
                                    label: 'Postingan',
                                    count: user.postsCount,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _StatTile(
                                    label: 'Teman',
                                    count: user.friendsCount,
                                  ),
                                ),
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
                    ],
                  ),
                ),
                if (_isOwnProfile && widget.themeController != null) ...[
                  const SizedBox(height: 12),
                  Card(
                    child: SwitchListTile(
                      secondary: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: p.softTileBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          widget.themeController!.isDark
                              ? Icons.dark_mode_rounded
                              : Icons.light_mode_rounded,
                          color: p.softTileIcon,
                        ),
                      ),
                      title: const Text(
                        'Mode Gelap (Dark Mode)',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Text(
                        widget.themeController!.isDark
                            ? 'Nyaman untuk shift malam & ruangan minim cahaya'
                            : 'Mode terang modern dengan kontras optimal di lapangan',
                        style: TextStyle(
                          fontSize: 12,
                          color: p.textSecondary,
                        ),
                      ),
                      value: widget.themeController!.isDark,
                      onChanged: (val) => widget.themeController!.setDark(val),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  'Postingan (${canSeeFeed ? posts.length : 0})',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15.5,
                  ),
                ),
                const SizedBox(height: 10),
                if (!canSeeFeed)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Icon(
                            Icons.lock_outline_rounded,
                            size: 36,
                            color: p.accentText,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Tambahkan @${user.username} sebagai teman dan tunggu persetujuannya untuk saling melihat feed.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: p.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (posts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'Belum ada postingan.',
                        style: TextStyle(color: p.textSecondary),
                      ),
                    ),
                  )
                else
                  ...posts.map(
                    (post) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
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
                          socket: widget.chatSocket,
                          onCommentAdded: _reload,
                        ),
                        onEdit: _isOwnProfile
                            ? () async {
                                final saved = await showPostComposerSheet(
                                  context: context,
                                  api: widget.api,
                                  currentUser: widget.currentUser,
                                  initialPost: post,
                                );
                                if (saved) _reload();
                              }
                            : null,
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

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String text;
  final bool highlight;

  const _InfoRow({
    required this.icon,
    required this.text,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    return Row(
      children: [
        Icon(
          icon,
          size: 16,
          color: highlight ? p.accentText : p.textSecondary,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              color: highlight ? p.accentText : p.textPrimary,
              fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final int count;

  const _StatTile({required this.label, required this.count});

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: p.cardElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      child: Column(
        children: [
          Text(
            '$count',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: p.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
