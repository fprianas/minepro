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
import 'package:minepro_app/services/push_service.dart';

class HomeShell extends StatefulWidget {
  final ApiClient api;
  final UserProfile currentUser;
  final Future<void> Function() onLogout;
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
  final ValueNotifier<int> _refreshSignal = ValueNotifier<int>(0);
  late final ChatSocketService _chatSocket;
  late final PushService _pushService;
  StreamSubscription<Map<String, dynamic>>? _wsSub;

  void _bumpRefresh() {
    _refreshSignal.value++;
    _refreshUnreadCount();
  }

  @override
  void initState() {
    super.initState();
    _chatSocket = ChatSocketService(widget.api)..connect();
    _pushService = PushService(widget.api)
      ..init(
        onForegroundMessage: (title, body, data) {
          if (!mounted) return;
          if (data['type'] == 'friend_accepted' ||
              data['type'] == 'friend_request') {
            _bumpRefresh();
          }
          if (data['type'] == 'new_message' && _tabIndex == 1) {
            // Already viewing Chat tab; badge/list updates live via WebSocket.
            return;
          }
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(body.isEmpty ? title : '$title: $body'),
              duration: const Duration(seconds: 3),
            ),
          );
        },
      );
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
    _refreshSignal.dispose();
    _chatSocket.dispose();
    _pushService.dispose();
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
        onFriendshipsChanged: _bumpRefresh,
      ),
      ChatsScreen(
        api: widget.api,
        socket: _chatSocket,
        currentUser: widget.currentUser,
        refreshSignal: _refreshSignal,
        onOpenFriendsTab: () {
          setState(() => _tabIndex = 2);
          _bumpRefresh();
        },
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
        refreshSignal: _refreshSignal,
        onFriendshipsChanged: _bumpRefresh,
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
        onLogout: () async {
          await _pushService.unregister();
          await widget.onLogout();
        },
        onProfileUpdated: widget.onProfileUpdated,
      ),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _tabIndex,
        children: pages,
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: Color(0xFF263845)),
          ),
        ),
        child: NavigationBar(
          selectedIndex: _tabIndex,
          onDestinationSelected: (idx) {
            setState(() => _tabIndex = idx);
            _refreshSignal.value++;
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
      ),
    );
  }
}
