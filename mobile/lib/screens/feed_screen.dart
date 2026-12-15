import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/screens/profile_screen.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';
import 'package:minepro_app/widgets/post_card.dart';

class FeedScreen extends StatefulWidget {
  final ApiClient api;
  final UserProfile currentUser;

  const FeedScreen({
    super.key,
    required this.api,
    required this.currentUser,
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

  String _feedMode = 'all';
  String _selectedCategory = '';
  late Future<List<PostItem>> _feedFuture;

  @override
  void initState() {
    super.initState();
    _feedFuture = _loadPosts();
  }

  Future<List<PostItem>> _loadPosts() {
    return widget.api.fetchFeed(
      feed: _feedMode,
      category: _selectedCategory,
    );
  }

  void _reload() {
    setState(() {
      _feedFuture = _loadPosts();
    });
  }

  Future<void> _openComposer() async {
    final contentController = TextEditingController();
    final locationController = TextEditingController(
      text: widget.currentUser.siteLocation,
    );
    final picker = ImagePicker();
    String category = 'safety_k3';
    XFile? selectedImage;
    bool posting = false;
    String? errorMsg;

    final created = await showModalBottomSheet<bool>(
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
                  'Buat Postingan Lapangan',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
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
                const SizedBox(height: 12),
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
                                setSheetState(() => selectedImage = picked);
                              }
                            },
                      icon: const Icon(Icons.photo_library_outlined),
                      label: Text(
                        selectedImage == null ? 'Pilih Foto' : 'Ganti Foto',
                      ),
                    ),
                    if (selectedImage != null) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          selectedImage!.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: MineProColors.brandGold,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: posting
                            ? null
                            : () => setSheetState(() => selectedImage = null),
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                    ],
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
                    padding: const EdgeInsets.symmetric(vertical: 12),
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

  void _openAuthorProfile(String username) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProfileScreen(
          api: widget.api,
          currentUser: widget.currentUser,
          username: username,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 14,
        title: const Row(
          children: [
            MineProLogo(size: 38),
            SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Mine Pro',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                    height: 1.1,
                  ),
                ),
                Text(
                  'Komunitas Pekerja Tambang',
                  style: TextStyle(
                    fontSize: 12,
                    color: MineProColors.textSecondary,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openComposer,
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Post',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          Container(
            color: MineProColors.cardDark,
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Column(
              children: [
                Row(
                  children: [
                    ChoiceChip(
                      label: const Text('Semua Feed'),
                      selected: _feedMode == 'all',
                      onSelected: (_) {
                        _feedMode = 'all';
                        _reload();
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Mengikuti'),
                      selected: _feedMode == 'following',
                      onSelected: (_) {
                        _feedMode = 'following';
                        _reload();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _categories.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (_, index) {
                      final cat = _categories[index];
                      final selected = _selectedCategory == cat.$1;
                      return FilterChip(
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
              ],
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
                          Text('Gagal memuat feed: ${snapshot.error}'),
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
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _feedMode == 'following'
                            ? 'Belum ada postingan dari pekerja yang Anda ikuti.'
                            : 'Belum ada postingan. Tap tombol + Post untuk mulai!',
                        textAlign: TextAlign.center,
                        style:
                            const TextStyle(color: MineProColors.textSecondary),
                      ),
                    ),
                  );
                }
                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 92),
                    itemCount: posts.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, index) {
                      final post = posts[index];
                      return PostCard(
                        post: post,
                        currentUserId: widget.currentUser.id,
                        onTapAuthor: () =>
                            _openAuthorProfile(post.author.username),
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
