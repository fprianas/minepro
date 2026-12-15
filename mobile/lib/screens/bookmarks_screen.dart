import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/screens/profile_screen.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/services/chat_socket.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/post_card.dart';
import 'package:minepro_app/widgets/post_composer_sheet.dart';

class BookmarksScreen extends StatefulWidget {
  final ApiClient api;
  final UserProfile currentUser;
  final ChatSocketService? chatSocket;

  const BookmarksScreen({
    super.key,
    required this.api,
    required this.currentUser,
    this.chatSocket,
  });

  @override
  State<BookmarksScreen> createState() => _BookmarksScreenState();
}

class _BookmarksScreenState extends State<BookmarksScreen> {
  late Future<List<PostItem>> _bookmarksFuture;

  @override
  void initState() {
    super.initState();
    _bookmarksFuture = widget.api.fetchBookmarks();
  }

  void _reload() {
    setState(() {
      _bookmarksFuture = widget.api.fetchBookmarks();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Postingan Tersimpan'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<List<PostItem>>(
        future: _bookmarksFuture,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final posts = snapshot.data!;
          if (posts.isEmpty) {
            return const Center(
              child: Text(
                'Belum ada postingan tersimpan.\nTap ikon bookmark pada postingan untuk menyimpannya.',
                textAlign: TextAlign.center,
                style: TextStyle(color: MineProColors.textSecondary),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: posts.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final post = posts[i];
                return PostCard(
                  post: post,
                  currentUserId: widget.currentUser.id,
                  onTapAuthor: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ProfileScreen(
                        api: widget.api,
                        currentUser: widget.currentUser,
                        chatSocket: widget.chatSocket,
                        username: post.author.username,
                      ),
                    ),
                  ),
                  onToggleLike: () async {
                    await widget.api.setLike(post.id, like: !post.isLiked);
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
                  onEdit: () async {
                    final saved = await showPostComposerSheet(
                      context: context,
                      api: widget.api,
                      currentUser: widget.currentUser,
                      initialPost: post,
                    );
                    if (saved) _reload();
                  },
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
    );
  }
}
