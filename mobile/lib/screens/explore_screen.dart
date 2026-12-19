import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/screens/chat_room_screen.dart';
import 'package:minepro_app/screens/group_detail_screen.dart';
import 'package:minepro_app/screens/profile_screen.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/services/chat_socket.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/group_sheets.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';

class ExploreScreen extends StatefulWidget {
  final ApiClient api;
  final UserProfile currentUser;
  final ChatSocketService? chatSocket;
  final ValueListenable<int>? refreshSignal;
  final VoidCallback? onFriendshipsChanged;

  const ExploreScreen({
    super.key,
    required this.api,
    required this.currentUser,
    this.chatSocket,
    this.refreshSignal,
    this.onFriendshipsChanged,
  });

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

enum _FriendsTab { suggestAndSearch, requests, myFriends }

class _ExploreScreenState extends State<ExploreScreen> {
  final _searchController = TextEditingController();
  _FriendsTab _activeTab = _FriendsTab.suggestAndSearch;

  late Future<List<UserProfile>> _usersFuture;
  late Future<FriendRequestsBundle> _requestsFuture;
  late Future<List<UserProfile>> _friendsFuture;

  @override
  void initState() {
    super.initState();
    _reloadAll();
    widget.refreshSignal?.addListener(_reloadAll);
  }

  @override
  void dispose() {
    widget.refreshSignal?.removeListener(_reloadAll);
    _searchController.dispose();
    super.dispose();
  }

  void _reloadAll() {
    if (!mounted) return;
    final q = _searchController.text.trim();
    setState(() {
      _usersFuture = q.isEmpty
          ? widget.api.fetchFriendSuggestions(limit: 30)
          : widget.api.searchUsers(query: q);
      _requestsFuture = widget.api.fetchFriendRequests();
      _friendsFuture = widget.api.fetchFriends();
    });
  }

  void _openProfile(String username) {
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
        .then((_) => _reloadAll());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Teman & Komunitas'),
        actions: [
          TextButton.icon(
            onPressed: () async {
              final created = await showCreateGroupSheet(
                context,
                api: widget.api,
              );
              if (created == null || !context.mounted) return;
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => GroupDetailScreen(
                    api: widget.api,
                    currentUser: widget.currentUser,
                    groupId: created.id,
                    chatSocket: widget.chatSocket,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.group_add_outlined, size: 18),
            label: const Text('Buat Grup'),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _reloadAll,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            decoration: BoxDecoration(
              color: context.minePro.surface,
              border: Border(
                bottom: BorderSide(color: context.minePro.border),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
            child: Column(
              children: [
                if (_activeTab == _FriendsTab.suggestAndSearch) ...[
                  TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _reloadAll(),
                    decoration: InputDecoration(
                      hintText:
                          'Cari nama, @username, kode 5 digit, jabatan...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      isDense: true,
                      suffixIcon: IconButton(
                        onPressed: _reloadAll,
                        icon: const Icon(Icons.arrow_forward_rounded),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('Suggest Friend'),
                        selected: _activeTab == _FriendsTab.suggestAndSearch,
                        onSelected: (_) {
                          _activeTab = _FriendsTab.suggestAndSearch;
                          _reloadAll();
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Permintaan'),
                        selected: _activeTab == _FriendsTab.requests,
                        onSelected: (_) {
                          _activeTab = _FriendsTab.requests;
                          _reloadAll();
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Teman Saya'),
                        selected: _activeTab == _FriendsTab.myFriends,
                        onSelected: (_) {
                          _activeTab = _FriendsTab.myFriends;
                          _reloadAll();
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: switch (_activeTab) {
              _FriendsTab.suggestAndSearch => _buildSuggestionsOrSearch(),
              _FriendsTab.requests => _buildRequestsTab(),
              _FriendsTab.myFriends => _buildMyFriendsTab(),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestionsOrSearch() {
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
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Belum ada rekomendasi atau pengguna lain yang cocok.',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.minePro.textSecondary),
              ),
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () async => _reloadAll(),
          child: ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: users.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, i) => _buildUserCard(users[i]),
          ),
        );
      },
    );
  }

  Widget _buildRequestsTab() {
    return FutureBuilder<FriendRequestsBundle>(
      future: _requestsFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final bundle = snapshot.data!;
        if (bundle.incoming.isEmpty && bundle.outgoing.isEmpty) {
          return Center(
            child: Text(
              'Belum ada permintaan pertemanan tertunda.',
              style: TextStyle(color: context.minePro.textSecondary),
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () async => _reloadAll(),
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              if (bundle.incoming.isNotEmpty) ...[
                const Text(
                  'Permintaan Masuk',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 8),
                ...bundle.incoming.map(
                  (r) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _buildUserCard(r.user),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (bundle.outgoing.isNotEmpty) ...[
                const Text(
                  'Menunggu Persetujuan',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 8),
                ...bundle.outgoing.map(
                  (r) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _buildUserCard(r.user),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildMyFriendsTab() {
    return FutureBuilder<List<UserProfile>>(
      future: _friendsFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final friends = snapshot.data!;
        if (friends.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Anda belum memiliki teman.\nTambahkan teman dari tab Suggest Friend!',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.minePro.textSecondary),
              ),
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: () async => _reloadAll(),
          child: ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: friends.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, i) => _buildUserCard(friends[i]),
          ),
        );
      },
    );
  }

  Widget _buildUserCard(UserProfile u) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Row(
          children: [
            GestureDetector(
              onTap: () => _openProfile(u.username),
              child: MineProAvatar(
                fullName: u.fullName,
                avatarUrl: u.avatarUrl,
                radius: 22,
                showBorder: u.isVerified,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: GestureDetector(
                onTap: () => _openProfile(u.username),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: u.fullName,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          if (u.isVerified)
                            WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: Padding(
                                padding: const EdgeInsets.only(left: 4),
                                child: Icon(
                                  Icons.verified_rounded,
                                  size: 15,
                                  color: context.minePro.accent,
                                ),
                              ),
                            ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        '@${u.username}',
                        if (u.userCode.isNotEmpty) 'ID: ${u.userCode}',
                        if (u.jobTitle.isNotEmpty) u.jobTitle,
                        if (u.companyName.isNotEmpty) u.companyName,
                        if (u.siteLocation.isNotEmpty) u.siteLocation,
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.minePro.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            _buildFriendAction(u),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmAndRemoveFriend(UserProfile u) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Pertemanan?'),
        content: Text(
          'Anda dan ${u.fullName} tidak lagi bisa saling chat langsung atau melihat feed khusus teman.',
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
    await widget.api.removeFriend(u.id);
    _reloadAll();
    widget.onFriendshipsChanged?.call();
  }

  Widget _buildFriendAction(UserProfile u) {
    if (u.id == widget.currentUser.id) {
      return const SizedBox.shrink();
    }
    switch (u.friendshipStatus) {
      case 'accepted':
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 8,
                ),
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ChatRoomScreen(
                      api: widget.api,
                      socket: widget.chatSocket,
                      currentUser: widget.currentUser,
                      friend: u,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.chat_rounded, size: 16),
              label: const Text('Chat'),
            ),
            PopupMenuButton<String>(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              icon: const Icon(Icons.more_vert_rounded, size: 20),
              onSelected: (val) {
                if (val == 'profile') _openProfile(u.username);
                if (val == 'remove') _confirmAndRemoveFriend(u);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'profile',
                  child: Text('Lihat Profil'),
                ),
                PopupMenuItem(
                  value: 'remove',
                  child: Text('Hapus Teman'),
                ),
              ],
            ),
          ],
        );
      case 'pending_sent':
        return OutlinedButton(
          onPressed: () async {
            await widget.api.removeFriend(u.id);
            _reloadAll();
            widget.onFriendshipsChanged?.call();
          },
          child: const Text('Menunggu'),
        );
      case 'pending_received':
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Tolak',
              onPressed: () async {
                await widget.api.declineFriendRequest(u.id);
                _reloadAll();
                widget.onFriendshipsChanged?.call();
              },
              icon: Icon(Icons.close_rounded, color: context.minePro.danger),
            ),
            FilledButton(
              onPressed: () async {
                await widget.api.acceptFriendRequest(u.id);
                _reloadAll();
                widget.onFriendshipsChanged?.call();
              },
              child: const Text('Setujui'),
            ),
          ],
        );
      default:
        return FilledButton(
          onPressed: () async {
            await widget.api.sendFriendRequest(u.id);
            _reloadAll();
            widget.onFriendshipsChanged?.call();
          },
          child: const Text('+ Add'),
        );
    }
  }
}
