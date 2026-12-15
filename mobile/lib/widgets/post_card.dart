import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/theme/minepro_theme.dart';

String formatRelativeTime(DateTime dt) {
  final diff = DateTime.now().difference(dt);
  if (diff.inSeconds < 60) return 'Baru saja';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}j';
  if (diff.inDays < 7) return '${diff.inDays}h';
  return '${dt.day}/${dt.month}/${dt.year}';
}

(String, Color) categoryMeta(String category) {
  switch (category) {
    case 'safety_k3':
      return ('Safety / K3', MineProColors.brandRed);
    case 'heavy_equipment':
      return ('Alat Berat', MineProColors.brandGold);
    case 'mining_ops':
      return ('Mining Ops', const Color(0xFF14B8A6));
    case 'career':
      return ('Karier', const Color(0xFF38BDF8));
    default:
      return ('Diskusi', MineProColors.textSecondary);
  }
}

class PostCard extends StatelessWidget {
  final PostItem post;
  final String currentUserId;
  final VoidCallback onTapAuthor;
  final VoidCallback onToggleLike;
  final VoidCallback onToggleBookmark;
  final VoidCallback onOpenComments;
  final VoidCallback? onDelete;

  const PostCard({
    super.key,
    required this.post,
    required this.currentUserId,
    required this.onTapAuthor,
    required this.onToggleLike,
    required this.onToggleBookmark,
    required this.onOpenComments,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final (catLabel, catColor) = categoryMeta(post.category);
    final isMine = post.author.id == currentUserId;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onTap: onTapAuthor,
                  child: CircleAvatar(
                    radius: 20,
                    backgroundColor: MineProColors.brandGold.withValues(alpha: 0.2),
                    backgroundImage: post.author.avatarUrl.isNotEmpty
                        ? NetworkImage(post.author.avatarUrl)
                        : null,
                    child: post.author.avatarUrl.isEmpty
                        ? Text(
                            post.author.fullName.isNotEmpty
                                ? post.author.fullName[0].toUpperCase()
                                : 'M',
                            style: const TextStyle(
                              color: MineProColors.brandGold,
                              fontWeight: FontWeight.bold,
                            ),
                          )
                        : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GestureDetector(
                    onTap: onTapAuthor,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                post.author.fullName,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            if (post.author.isVerified) ...[
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.verified_rounded,
                                size: 16,
                                color: MineProColors.brandGold,
                              ),
                            ],
                            const SizedBox(width: 6),
                            Text(
                              '· ${formatRelativeTime(post.createdAt)}',
                              style: const TextStyle(
                                color: MineProColors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            '@${post.author.username}',
                            if (post.author.jobTitle.isNotEmpty)
                              post.author.jobTitle,
                            if (post.locationTag.isNotEmpty)
                              post.locationTag
                            else if (post.author.siteLocation.isNotEmpty)
                              post.author.siteLocation,
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: MineProColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: catColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: catColor.withValues(alpha: 0.45)),
                  ),
                  child: Text(
                    catLabel,
                    style: TextStyle(
                      color: catColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (isMine && onDelete != null)
                  PopupMenuButton<String>(
                    icon: const Icon(
                      Icons.more_vert_rounded,
                      size: 18,
                      color: MineProColors.textSecondary,
                    ),
                    onSelected: (val) {
                      if (val == 'delete') onDelete?.call();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'delete',
                        child: Text('Hapus postingan'),
                      ),
                    ],
                  ),
              ],
            ),
            if (post.content.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                post.content,
                style: const TextStyle(fontSize: 14.5, height: 1.42),
              ),
            ],
            if (post.mediaUrls.isNotEmpty) ...[
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () => _showImagePreview(context, post.mediaUrls.first),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: AspectRatio(
                    aspectRatio: 16 / 10,
                    child: Image.network(
                      post.mediaUrls.first,
                      fit: BoxFit.cover,
                      loadingBuilder: (context, child, progress) {
                        if (progress == null) return child;
                        return Container(
                          color: MineProColors.cardDark,
                          child: const Center(
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        );
                      },
                      errorBuilder: (_, _, _) => Container(
                        color: MineProColors.cardDark,
                        alignment: Alignment.center,
                        child: const Text(
                          'Gagal memuat gambar',
                          style: TextStyle(color: MineProColors.textSecondary),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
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
                      : MineProColors.textSecondary,
                  onTap: onToggleLike,
                ),
                const SizedBox(width: 16),
                _ActionChip(
                  icon: Icons.chat_bubble_outline_rounded,
                  label: '${post.commentsCount}',
                  color: MineProColors.textSecondary,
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
                        ? MineProColors.brandGold
                        : MineProColors.textSecondary,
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
  final VoidCallback onTap;

  const _ActionChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            Icon(icon, size: 19, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Reusable bottom sheet for viewing and adding comments on a post.
Future<void> showCommentsSheet({
  required BuildContext context,
  required ApiClient api,
  required PostItem post,
  required VoidCallback onCommentAdded,
}) async {
  final commentController = TextEditingController();
  bool submitting = false;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: MineProColors.surfaceDark,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (_, scrollController) => Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 12,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 14,
          ),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: MineProColors.borderSubtle,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Komentar',
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              const Divider(height: 1),
              Expanded(
                child: FutureBuilder<List<CommentItem>>(
                  future: api.fetchComments(post.id),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Center(
                        child: Text('Gagal memuat: ${snapshot.error}'),
                      );
                    }
                    if (!snapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final items = snapshot.data!;
                    if (items.isEmpty) {
                      return const Center(
                        child: Text(
                          'Belum ada komentar. Mulai diskusi teknis!',
                          style: TextStyle(color: MineProColors.textSecondary),
                        ),
                      );
                    }
                    return ListView.separated(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final cm = items[i];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor:
                                MineProColors.brandGold.withValues(alpha: 0.2),
                            child: Text(
                              cm.author.fullName.isNotEmpty
                                  ? cm.author.fullName[0].toUpperCase()
                                  : 'M',
                              style: const TextStyle(
                                color: MineProColors.brandGold,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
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
                                style: const TextStyle(
                                  color: MineProColors.textSecondary,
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
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: commentController,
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
                      foregroundColor: MineProColors.canvasDark,
                    ),
                    onPressed: submitting
                        ? null
                        : () async {
                            final text = commentController.text.trim();
                            if (text.isEmpty) return;
                            setSheetState(() => submitting = true);
                            try {
                              await api.createComment(post.id, text);
                              commentController.clear();
                              onCommentAdded();
                            } finally {
                              if (ctx.mounted) {
                                setSheetState(() => submitting = false);
                              }
                            }
                          },
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
