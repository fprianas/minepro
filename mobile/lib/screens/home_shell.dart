import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/screens/bookmarks_screen.dart';
import 'package:minepro_app/screens/chats_screen.dart';
import 'package:minepro_app/screens/explore_screen.dart';
import 'package:minepro_app/screens/feed_screen.dart';
import 'package:minepro_app/screens/profile_screen.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/services/chat_socket.dart';

class HomeShell extends StatefulWidget {
  final ApiClient api;
  final UserProfile currentUser;
  final VoidCallback onLogout;
  final void Function(UserProfile updated) onProfileUpdated;

  const HomeShell({
    super.key,
    required this.api,
    required this.currentUser,
    required this.onLogout,
    required this.onProfileUpdated,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tabIndex = 0;
  int _unreadChatCount = 0;
  late final ChatSocketService _chatSocket;
  StreamSubscription<Map<String, dynamic>>? _wsSub;

  @override
  void initState() {
    super.initState();
    _chatSocket = ChatSocketService(widget.api)..connect();
    _refreshUnreadCount();
    _wsSub = _chatSocket.events.listen((event) {
      final type = event['type'];
      if (type == 'new_message' || type == 'messages_read') {
        _refreshUnreadCount();
      }
    });
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _chatSocket.dispose();
    super.dispose();
  }

  Future<void> _refreshUnreadCount() async {
    try {
      final (_, totalUnread) = await widget.api.fetchChatThreads();
      if (mounted) {
        setState(() => _unreadChatCount = totalUnread);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      FeedScreen(
        api: widget.api,
        currentUser: widget.currentUser,
        chatSocket: _chatSocket,
        onOpenExplore: () => setState(() => _tabIndex = 2),
      ),
      ChatsScreen(
        api: widget.api,
        socket: _chatSocket,
        currentUser: widget.currentUser,
        onOpenFriendsTab: () => setState(() => _tabIndex = 2),
        onUnreadChanged: (count) {
          if (mounted && count != _unreadChatCount) {
            setState(() => _unreadChatCount = count);
          }
        },
      ),
      ExploreScreen(
        api: widget.api,
        currentUser: widget.currentUser,
        chatSocket: _chatSocket,
      ),
      BookmarksScreen(
        api: widget.api,
        currentUser: widget.currentUser,
        chatSocket: _chatSocket,
      ),
      ProfileScreen(
        api: widget.api,
        currentUser: widget.currentUser,
        chatSocket: _chatSocket,
        onLogout: widget.onLogout,
        onProfileUpdated: widget.onProfileUpdated,
      ),
    ];

    return Scaffold(
      body: pages[_tabIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) {
          setState(() => _tabIndex = idx);
          if (idx == 1) _refreshUnreadCount();
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Badge.count(
              count: _unreadChatCount,
              isLabelVisible: _unreadChatCount > 0,
              child: const Icon(Icons.chat_bubble_outline_rounded),
            ),
            selectedIcon: Badge.count(
              count: _unreadChatCount,
              isLabelVisible: _unreadChatCount > 0,
              child: const Icon(Icons.chat_bubble_rounded),
            ),
            label: 'Chat',
          ),
          const NavigationDestination(
            icon: Icon(Icons.group_outlined),
            selectedIcon: Icon(Icons.group_rounded),
            label: 'Teman',
          ),
          const NavigationDestination(
            icon: Icon(Icons.bookmark_border_rounded),
            selectedIcon: Icon(Icons.bookmark_rounded),
            label: 'Tersimpan',
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}
