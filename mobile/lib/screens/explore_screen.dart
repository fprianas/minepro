import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/screens/profile_screen.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/post_card.dart';

class ExploreScreen extends StatefulWidget {
  final ApiClient api;
  final UserProfile currentUser;

  const ExploreScreen({
    super.key,
    required this.api,
    required this.currentUser,
  });

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  final _searchController = TextEditingController();
  bool _searchPeople = true;
  late Future<List<UserProfile>> _usersFuture;
  late Future<List<PostItem>> _postsFuture;

  @override
  void initState() {
    super.initState();
    _usersFuture = widget.api.searchUsers();
    _postsFuture = widget.api.fetchFeed();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _runSearch() {
    final q = _searchController.text.trim();
    setState(() {
      if (_searchPeople) {
        _usersFuture = widget.api.searchUsers(query: q);
      } else {
        _postsFuture = widget.api.fetchFeed(query: q);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Jelajah & Cari')),
      body: Column(
        children: [
          Container(
            color: MineProColors.cardDark,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _runSearch(),
                  decoration: InputDecoration(
                    hintText: _searchPeople
                        ? 'Cari nama, jabatan, perusahaan, atau site...'
                        : 'Cari postingan, topik K3, alat berat...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: IconButton(
                      onPressed: _runSearch,
                      icon: const Icon(Icons.arrow_forward_rounded),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    ChoiceChip(
                      label: const Text('Pekerja Tambang'),
                      selected: _searchPeople,
                      onSelected: (_) {
                        _searchPeople = true;
                        _runSearch();
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Postingan'),
                      selected: !_searchPeople,
                      onSelected: (_) {
                        _searchPeople = false;
                        _runSearch();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _searchPeople ? _buildUsersList() : _buildPostsList(),
          ),
        ],
      ),
    );
  }

  Widget _buildUsersList() {
    return FutureBuilder<List<UserProfile>>(
      future: _usersFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final users = snapshot.data!;
        if (users.isEmpty) {
          return const Center(
            child: Text(
              'Tidak ada pekerja yang cocok.',
              style: TextStyle(color: MineProColors.textSecondary),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: users.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (_, i) {
            final u = users[i];
            final isMe = u.id == widget.currentUser.id;
            return Card(
              child: ListTile(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ProfileScreen(
                      api: widget.api,
                      currentUser: widget.currentUser,
                      username: u.username,
                    ),
                  ),
                ),
                leading: CircleAvatar(
                  backgroundColor:
                      MineProColors.brandGold.withValues(alpha: 0.2),
                  child: Text(
                    u.fullName.isNotEmpty ? u.fullName[0].toUpperCase() : 'M',
                    style: const TextStyle(
                      color: MineProColors.brandGold,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                title: Text(
                  u.fullName,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  [
                    '@${u.username}',
                    if (u.jobTitle.isNotEmpty) u.jobTitle,
                    if (u.companyName.isNotEmpty) u.companyName,
                    if (u.siteLocation.isNotEmpty) u.siteLocation,
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: isMe
                    ? null
                    : OutlinedButton(
                        onPressed: () async {
                          await widget.api.setFollow(
                            u.id,
                            follow: !u.isFollowing,
                          );
                          _runSearch();
                        },
                        child: Text(u.isFollowing ? 'Mengikuti' : 'Ikuti'),
                      ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildPostsList() {
    return FutureBuilder<List<PostItem>>(
      future: _postsFuture,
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
              'Tidak ada postingan yang cocok.',
              style: TextStyle(color: MineProColors.textSecondary),
            ),
          );
        }
        return ListView.separated(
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
                    username: post.author.username,
                  ),
                ),
              ),
              onToggleLike: () async {
                await widget.api.setLike(post.id, like: !post.isLiked);
                _runSearch();
              },
              onToggleBookmark: () async {
                await widget.api.setBookmark(
                  post.id,
                  bookmark: !post.isBookmarked,
                );
                _runSearch();
              },
              onOpenComments: () => showCommentsSheet(
                context: context,
                api: widget.api,
                post: post,
                onCommentAdded: _runSearch,
              ),
            );
          },
        );
      },
    );
  }
}
