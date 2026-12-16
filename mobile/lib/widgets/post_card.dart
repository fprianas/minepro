import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/services/chat_socket.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';

String formatRelativeTime(DateTime dt) {
  final diff = DateTime.now().difference(dt);
  if (diff.inSeconds < 60) return 'Baru saja';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}j';
  if (diff.inDays < 7) return '${diff.inDays}h';
  return '${dt.day}/${dt.month}/${dt.year}';
}

(String, Color, IconData) categoryMeta(String category, [MineProPalette? p]) {
  final isDark = p?.isDark ?? true;
  switch (category) {
    case 'safety_k3':
      return (
        'Safety / K3',
        isDark ? MineProColors.brandRed : const Color(0xFFDC2626),
        Icons.health_and_safety_rounded,
      );
    case 'heavy_equipment':
      return (
        'Alat Berat',
        p?.accentText ?? MineProColors.brandGold,
        Icons.precision_manufacturing_rounded,
      );
    case 'mining_ops':
      return (
        'Mining Ops',
        isDark ? const Color(0xFF14B8A6) : const Color(0xFF0F766E),
        Icons.terrain_rounded,
      );
    case 'career':
      return (
        'Karier',
        isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7),
        Icons.work_outline_rounded,
      );
    default:
      return (
        'Diskusi',
        p?.textSecondary ?? const Color(0xFF64748B),
        Icons.forum_outlined,
      );
  }
}

class PostCard extends StatelessWidget {
  final PostItem post;
  final String currentUserId;
  final VoidCallback onTapAuthor;
  final VoidCallback onToggleLike;
  final VoidCallback onToggleBookmark;
  final VoidCallback onOpenComments;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const PostCard({
    super.key,
    required this.post,
    required this.currentUserId,
    required this.onTapAuthor,
    required this.onToggleLike,
    required this.onToggleBookmark,
    required this.onOpenComments,
    this.onEdit,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    final (catLabel, catColor, catIcon) = categoryMeta(post.category, p);
    final isMine = post.author.id == currentUserId;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: onTapAuthor,
                  child: MineProAvatar(
                    fullName: post.author.fullName,
                    avatarUrl: post.author.avatarUrl,
                    radius: 21,
                    showBorder: post.author.isVerified,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: GestureDetector(
                    onTap: onTapAuthor,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: post.author.fullName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                              if (post.author.isVerified)
                                WidgetSpan(
                                  alignment: PlaceholderAlignment.middle,
                                  child: Padding(
                                    padding: const EdgeInsets.only(left: 4),
                                    child: Icon(
                                      Icons.verified_rounded,
                                      size: 16,
                                      color: p.accent,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: [
                                  '@${post.author.username}',
                                  if (post.author.jobTitle.isNotEmpty)
                                    post.author.jobTitle,
                                  '${formatRelativeTime(post.createdAt)}${post.isEdited ? ' (diedit)' : ''}',
                                ].join(' · '),
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                              WidgetSpan(
                                alignment: PlaceholderAlignment.middle,
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 5),
                                  child: Icon(
                                    post.visibility == 'public'
                                        ? Icons.public_rounded
                                        : Icons.group_rounded,
                                    size: 13,
                                    color: p.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 112),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: catColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: catColor.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(catIcon, size: 13, color: catColor),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            catLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: catColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (isMine && (onEdit != null || onDelete != null))
                  SizedBox(
                    width: 32,
                    height: 32,
                    child: PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      icon: Icon(
                        Icons.more_vert_rounded,
                        size: 18,
                        color: p.textSecondary,
                      ),
                      onSelected: (val) {
                        if (val == 'edit') onEdit?.call();
                        if (val == 'delete') onDelete?.call();
                      },
                      itemBuilder: (_) => [
                        if (onEdit != null)
                          const PopupMenuItem(
                            value: 'edit',
                            child: Row(
                              children: [
                                Icon(Icons.edit_outlined, size: 18),
                                SizedBox(width: 8),
                                Text('Edit postingan'),
                              ],
                            ),
                          ),
                        if (onDelete != null)
                          PopupMenuItem(
                            value: 'delete',
                            child: Row(
                              children: [
                                Icon(Icons.delete_outline_rounded,
                                    size: 18, color: p.danger),
                                const SizedBox(width: 8),
                                const Text('Hapus postingan'),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
            if (post.locationTag.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.location_on_outlined,
                    size: 14,
                    color: p.accentText,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      post.locationTag,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.accentText,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (post.content.isNotEmpty) ...[
              const SizedBox(height: 11),
              Text(
                post.content,
                style: TextStyle(
                  fontSize: 14.5,
                  height: 1.48,
                  color: p.textPrimary,
                ),
              ),
            ],
            if (post.mediaUrls.isNotEmpty) ...[
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () => _showImagePreview(context, post.mediaUrls.first),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.border),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: AspectRatio(
                      aspectRatio: 16 / 10,
                      child: Image.network(
                        post.mediaUrls.first,
                        fit: BoxFit.cover,
                        loadingBuilder: (context, child, progress) {
                          if (progress == null) return child;
                          return Container(
                            color: p.cardElevated,
                            child: const Center(
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          );
                        },
                        errorBuilder: (_, _, _) => Container(
                          color: p.cardElevated,
                          alignment: Alignment.center,
                          child: Text(
                            'Gagal memuat gambar',
                            style: TextStyle(color: p.textSecondary),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            const Divider(height: 12),
            Row(
              children: [
                _ActionChip(
                  icon: post.isLiked
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  label: '${post.likesCount}',
                  color: post.isLiked
                      ? MineProColors.brandRed
                      : p.textSecondary,
                  activeBg: post.isLiked
                      ? MineProColors.brandRed.withValues(alpha: 0.12)
                      : null,
                  onTap: onToggleLike,
                ),
                const SizedBox(width: 10),
                _ActionChip(
                  icon: Icons.chat_bubble_outline_rounded,
                  label: '${post.commentsCount}',
                  color: p.textSecondary,
                  onTap: onOpenComments,
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Simpan',
                  visualDensity: VisualDensity.compact,
                  onPressed: onToggleBookmark,
                  icon: Icon(
                    post.isBookmarked
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    color: post.isBookmarked
                        ? p.accentText
                        : p.textSecondary,
                    size: 21,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showImagePreview(BuildContext context, String url) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(
              child: Image.network(url, fit: BoxFit.contain),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton.filled(
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final Color? activeBg;
  final VoidCallback onTap;

  const _ActionChip({
    required this.icon,
    required this.label,
    required this.color,
    this.activeBg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: activeBg ?? p.cardElevated,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            Icon(icon, size: 17, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Reusable bottom sheet for viewing and adding comments on a post with live updates.
Future<void> showCommentsSheet({
  required BuildContext context,
  required ApiClient api,
  required PostItem post,
  required VoidCallback onCommentAdded,
  ChatSocketService? socket,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.minePro.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => _CommentsSheet(
      api: api,
      post: post,
      socket: socket,
      onCommentAdded: onCommentAdded,
    ),
  );
}

class _CommentsSheet extends StatefulWidget {
  final ApiClient api;
  final PostItem post;
  final ChatSocketService? socket;
  final VoidCallback onCommentAdded;

  const _CommentsSheet({
    required this.api,
    required this.post,
    this.socket,
    required this.onCommentAdded,
  });

  @override
  State<_CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<_CommentsSheet> {
  final _commentController = TextEditingController();
  final List<CommentItem> _comments = [];
  StreamSubscription<Map<String, dynamic>>? _wsSub;
  bool _loading = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadComments();
    _wsSub = widget.socket?.events.listen((event) {
      if (event['type'] != 'comment_created') return;
      if ((event['post_id'] ?? '').toString() != widget.post.id) return;
      final raw = event['comment'];
      if (raw is! Map<String, dynamic>) return;
      final incoming = CommentItem.fromJson(raw);
      if (!mounted) return;
      if (_comments.any((c) => c.id == incoming.id)) return;
      setState(() => _comments.add(incoming));
    });
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _loadComments() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.api.fetchComments(widget.post.id);
      if (!mounted) return;
      setState(() {
        _comments
          ..clear()
          ..addAll(list);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _submitComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty) return;
    setState(() => _submitting = true);
    try {
      final created = await widget.api.createComment(widget.post.id, text);
      if (!mounted) return;
      _commentController.clear();
      if (!_comments.any((c) => c.id == created.id)) {
        setState(() => _comments.add(created));
      }
      widget.onCommentAdded();
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      builder: (_, scrollController) => Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 12,
          bottom: MediaQuery.of(context).viewInsets.bottom + 14,
        ),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: context.minePro.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Komentar (${_comments.length})',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            const Divider(height: 1),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(child: Text('Gagal memuat: $_error'))
                      : _comments.isEmpty
                          ? Center(
                              child: Text(
                                'Belum ada komentar. Mulai diskusi teknis!',
                                style: TextStyle(
                                  color: context.minePro.textSecondary,
                                ),
                              ),
                            )
                          : ListView.separated(
                              controller: scrollController,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              itemCount: _comments.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (_, i) {
                                final cm = _comments[i];
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: MineProAvatar(
                                    fullName: cm.author.fullName,
                                    avatarUrl: cm.author.avatarUrl,
                                    radius: 18,
                                  ),
                                  title: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${cm.author.fullName} (@${cm.author.username})',
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        formatRelativeTime(cm.createdAt),
                                        style: TextStyle(
                                          color: context.minePro.textSecondary,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(cm.content),
                                  ),
                                );
                              },
                            ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _commentController,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) {
                      if (!_submitting) _submitComment();
                    },
                    decoration: const InputDecoration(
                      hintText: 'Tulis komentar...',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: MineProColors.brandGold,
                    foregroundColor: context.minePro.onAccent,
                  ),
                  onPressed: _submitting ? null : _submitComment,
                  icon: const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
