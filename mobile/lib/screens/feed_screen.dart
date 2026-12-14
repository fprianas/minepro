import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/services/api_client.dart';

class FeedScreen extends StatefulWidget {
  final ApiClient api;
  final UserProfile currentUser;
  final VoidCallback onLogout;

  const FeedScreen({
    super.key,
    required this.api,
    required this.currentUser,
    required this.onLogout,
  });

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  static const _categories = <(String, String)>[
    ('', 'Semua'),
    ('safety_k3', 'Safety / K3'),
    ('heavy_equipment', 'Alat Berat'),
    ('mining_ops', 'Mining Ops'),
    ('career', 'Karier'),
    ('general', 'Diskusi'),
  ];

  String _selectedCategory = '';
  late Future<List<PostItem>> _feedFuture;

  @override
  void initState() {
    super.initState();
    _feedFuture = widget.api.fetchFeed(category: _selectedCategory);
  }

  void _reload() {
    setState(() {
      _feedFuture = widget.api.fetchFeed(category: _selectedCategory);
    });
  }

  Future<void> _openComposer() async {
    final contentController = TextEditingController();
    final locationController = TextEditingController(
      text: widget.currentUser.siteLocation,
    );
    String category = 'safety_k3';

    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Buat Postingan Baru',
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: const InputDecoration(
                  labelText: 'Kategori',
                  border: OutlineInputBorder(),
                ),
                items: _categories
                    .where((c) => c.$1.isNotEmpty)
                    .map((c) => DropdownMenuItem(value: c.$1, child: Text(c.$2)))
                    .toList(),
                onChanged: (val) {
                  if (val != null) {
                    setSheetState(() => category = val);
                  }
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: contentController,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: 'Bagikan info lapangan, safety talk, atau diskusi teknis...',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: locationController,
                decoration: const InputDecoration(
                  labelText: 'Lokasi / Site',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () async {
                  if (contentController.text.trim().isEmpty) return;
                  await widget.api.createPost(
                    category: category,
                    content: contentController.text.trim(),
                    locationTag: locationController.text.trim(),
                  );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                },
                child: const Text('Posting'),
              ),
            ],
          ),
        ),
      ),
    );

    if (created == true) {
      _reload();
    }
  }

  Future<void> _openComments(PostItem post) async {
    final commentController = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          builder: (_, scrollController) => Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 12,
            ),
            child: Column(
              children: [
                Text(
                  'Komentar',
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                const Divider(),
                Expanded(
                  child: FutureBuilder<List<CommentItem>>(
                    future: widget.api.fetchComments(post.id),
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return Center(child: Text('Gagal memuat: ${snapshot.error}'));
                      }
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final items = snapshot.data!;
                      if (items.isEmpty) {
                        return const Center(child: Text('Belum ada komentar.'));
                      }
                      return ListView.separated(
                        controller: scrollController,
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final cm = items[i];
                          return ListTile(
                            title: Text(
                              '${cm.author.fullName} (@${cm.author.username})',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(cm.content),
                          );
                        },
                      );
                    },
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: commentController,
                        decoration: const InputDecoration(
                          hintText: 'Tulis komentar...',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: () async {
                        final text = commentController.text.trim();
                        if (text.isEmpty) return;
                        await widget.api.createComment(post.id, text);
                        commentController.clear();
                        setSheetState(() {});
                        _reload();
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('MinePro'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: 'Keluar',
            onPressed: widget.onLogout,
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openComposer,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Post'),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 52,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              itemCount: _categories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, index) {
                final cat = _categories[index];
                final selected = _selectedCategory == cat.$1;
                return ChoiceChip(
                  label: Text(cat.$2),
                  selected: selected,
                  onSelected: (_) {
                    _selectedCategory = cat.$1;
                    _reload();
                  },
                );
              },
            ),
          ),
          Expanded(
            child: FutureBuilder<List<PostItem>>(
              future: _feedFuture,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Error: ${snapshot.error}'),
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
                final posts = snapshot.data!;
                if (posts.isEmpty) {
                  return const Center(
                    child: Text('Belum ada postingan. Jadilah yang pertama!'),
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 88),
                    itemCount: posts.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, index) {
                      final post = posts[index];
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  CircleAvatar(
                                    child: Text(
                                      post.author.fullName.isNotEmpty
                                          ? post.author.fullName[0].toUpperCase()
                                          : 'M',
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          post.author.fullName,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          [
                                            '@${post.author.username}',
                                            if (post.author.jobTitle.isNotEmpty)
                                              post.author.jobTitle,
                                            if (post.locationTag.isNotEmpty)
                                              post.locationTag,
                                          ].join(' · '),
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Chip(
                                    label: Text(post.category),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(post.content),
                              if (post.mediaUrls.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.network(
                                    post.mediaUrls.first,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => const SizedBox(),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  TextButton.icon(
                                    onPressed: () async {
                                      await widget.api.setLike(
                                        post.id,
                                        like: !post.isLiked,
                                      );
                                      _reload();
                                    },
                                    icon: Icon(
                                      post.isLiked
                                          ? Icons.thumb_up_alt_rounded
                                          : Icons.thumb_up_off_alt_rounded,
                                    ),
                                    label: Text('${post.likesCount}'),
                                  ),
                                  TextButton.icon(
                                    onPressed: () => _openComments(post),
                                    icon: const Icon(Icons.comment_outlined),
                                    label: Text('${post.commentsCount}'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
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
