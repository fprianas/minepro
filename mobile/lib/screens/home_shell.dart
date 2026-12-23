import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/screens/bookmarks_screen.dart';
import 'package:minepro_app/screens/chat_room_screen.dart';
import 'package:minepro_app/screens/chats_screen.dart';
import 'package:minepro_app/screens/explore_screen.dart';
import 'package:minepro_app/screens/feed_screen.dart';
import 'package:minepro_app/screens/group_detail_screen.dart';
import 'package:minepro_app/screens/groups_screen.dart';
import 'package:minepro_app/screens/profile_screen.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/services/chat_socket.dart';
import 'package:minepro_app/services/push_service.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/minepro_message_toast.dart';

class HomeShell extends StatefulWidget {
  final ApiClient api;
  final UserProfile currentUser;
  final MineProThemeController? themeController;
  final Future<void> Function() onLogout;
  final void Function(UserProfile updated) onProfileUpdated;

  const HomeShell({
    super.key,
    required this.api,
    required this.currentUser,
    this.themeController,
    required this.onLogout,
    required this.onProfileUpdated,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _tabIndex = 0;
  int _unreadChatCount = 0;
  int _unreadGroupAlerts = 0;
  final ValueNotifier<int> _refreshSignal = ValueNotifier<int>(0);
  final _toastController = MineProMessageToastController();
  final Set<String> _notifiedMessageIds = {};
  late final ChatSocketService _chatSocket;
  late final PushService _pushService;
  StreamSubscription<Map<String, dynamic>>? _wsSub;

  void _bumpRefresh() {
    _refreshSignal.value++;
    _refreshUnreadCount();
  }

  void _showIncomingMessageToast({
    required String messageId,
    required UserProfile sender,
    required String previewText,
  }) {
    if (!mounted) return;
    if (sender.id == widget.currentUser.id) return;
    if (ChatRoomScreen.activeFriendId == sender.id) return;
    if (messageId.isNotEmpty && !_notifiedMessageIds.add(messageId)) return;
    if (_notifiedMessageIds.length > 80) {
      _notifiedMessageIds.clear();
    }

    final tag = sender.siteLocation.isNotEmpty
        ? sender.siteLocation
        : sender.jobTitle;

    _toastController.show(
      context: context,
      senderName: sender.fullName,
      senderAvatarUrl: sender.avatarUrl,
      previewText: previewText.isNotEmpty ? previewText : '📷 Mengirim foto',
      subtitleTag: tag,
      duration: const Duration(seconds: 5),
      onTap: () => _openChatWithFriend(sender),
    );
  }

  void _openChatWithFriend(UserProfile friend) {
    if (!mounted) return;
    setState(() => _tabIndex = 1);
    if (ChatRoomScreen.activeFriendId == friend.id) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatRoomScreen(
          api: widget.api,
          socket: _chatSocket,
          currentUser: widget.currentUser,
          friend: friend,
        ),
      ),
    );
  }

  Future<void> _handleNotificationTap(
    String title,
    String body,
    Map<String, dynamic> data,
  ) async {
    if (!mounted) return;
    final type = (data['type'] ?? '').toString();
    if (type == 'new_message') {
      final friendId = (data['friend_id'] ?? '').toString();
      final username = (data['sender_username'] ?? '').toString();
      if (friendId.isEmpty) {
        setState(() => _tabIndex = 1);
        _bumpRefresh();
        return;
      }
      UserProfile friend = UserProfile(
        id: friendId,
        username: username,
        fullName: title.isNotEmpty ? title : 'Chat',
      );
      if (username.isNotEmpty) {
        try {
          friend = await widget.api.fetchUserByUsername(username);
        } catch (_) {}
      }
      _openChatWithFriend(friend);
      return;
    }
    if (type == 'friend_request' || type == 'friend_accepted') {
      setState(() => _tabIndex = 3);
      _bumpRefresh();
      return;
    }
    if (type == 'post_comment') {
      setState(() => _tabIndex = 0);
      _bumpRefresh();
      return;
    }
    const groupTypes = {
      'member_added',
      'task_assigned',
      'task_completed',
      'task_not_completed',
      'task_overdue',
      'task_comment',
      'group_notification',
    };
    if (groupTypes.contains(type)) {
      final groupId = (data['group_id'] ?? '').toString();
      setState(() => _tabIndex = 2);
      _bumpRefresh();
      if (groupId.isNotEmpty) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => GroupDetailScreen(
              api: widget.api,
              currentUser: widget.currentUser,
              groupId: groupId,
              chatSocket: _chatSocket,
            ),
          ),
        );
      }
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _chatSocket = ChatSocketService(widget.api)..connect();
    _pushService = PushService(widget.api)
      ..init(
        onForegroundMessage: (title, body, data) async {
          if (!mounted) return;
          final type = (data['type'] ?? '').toString();
          if (type == 'friend_accepted' || type == 'friend_request') {
            _bumpRefresh();
          }
          if (type == 'new_message') {
            final friendId = (data['friend_id'] ?? '').toString();
            final messageId = (data['message_id'] ?? '').toString();
            final username = (data['sender_username'] ?? '').toString();
            if (friendId.isEmpty ||
                ChatRoomScreen.activeFriendId == friendId) {
              return;
            }
            if (messageId.isNotEmpty &&
                _notifiedMessageIds.contains(messageId)) {
              return;
            }
            UserProfile sender = UserProfile(
              id: friendId,
              username: username,
              fullName: title,
            );
            if (username.isNotEmpty) {
              try {
                sender = await widget.api.fetchUserByUsername(username);
              } catch (_) {}
            }
            _showIncomingMessageToast(
              messageId: messageId,
              sender: sender,
              previewText: body,
            );
            return;
          }
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(body.isEmpty ? title : '$title: $body'),
              duration: const Duration(seconds: 4),
            ),
          );
        },
        onNotificationTap: _handleNotificationTap,
      );
    _refreshUnreadCount();
    _wsSub = _chatSocket.events.listen((event) {
      final type = event['type'];
      if (type == 'new_message') {
        _refreshUnreadCount();
        final rawMsg = event['message'];
        if (rawMsg is Map<String, dynamic>) {
          final msg = ChatMessageItem.fromJson(rawMsg);
          final rawSender = event['sender'];
          final sender = rawSender is Map<String, dynamic>
              ? UserProfile.fromJson(rawSender)
              : UserProfile(
                  id: msg.senderId,
                  username: '',
                  fullName: 'Pesan Baru',
                );
          _showIncomingMessageToast(
            messageId: msg.id,
            sender: sender,
            previewText: msg.previewText,
          );
        }
      } else if (type == 'messages_read') {
        _refreshUnreadCount();
      } else if (type == 'friend_accepted' || type == 'friend_request') {
        _bumpRefresh();
      } else if (type == 'group_notification') {
        _bumpRefresh();
        final groupId = (event['group_id'] ?? '').toString();
        final title = (event['title'] ?? 'Update Grup').toString();
        final body = (event['body'] ?? '').toString();
        if (mounted && title.isNotEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(body.isEmpty ? title : '$title: $body'),
              action: groupId.isNotEmpty
                  ? SnackBarAction(
                      label: 'Buka',
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => GroupDetailScreen(
                              api: widget.api,
                              currentUser: widget.currentUser,
                              groupId: groupId,
                              chatSocket: _chatSocket,
                            ),
                          ),
                        );
                      },
                    )
                  : null,
            ),
          );
        }
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _chatSocket.connect();
      _refreshUnreadCount();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _chatSocket.disconnect();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _wsSub?.cancel();
    _toastController.dispose();
    _refreshSignal.dispose();
    _chatSocket.dispose();
    _pushService.dispose();
    super.dispose();
  }

  Future<void> _refreshUnreadCount() async {
    try {
      final (threads, totalUnread) = await widget.api.fetchChatThreads();
      _chatSocket.syncOnlineUsers(
        threads.where((t) => t.friend.isOnline).map((t) => t.friend.id),
      );
      if (mounted) {
        setState(() => _unreadChatCount = totalUnread);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    final pages = [
      FeedScreen(
        api: widget.api,
        currentUser: widget.currentUser,
        chatSocket: _chatSocket,
        themeController: widget.themeController,
        onOpenExplore: () => setState(() => _tabIndex = 3),
        onOpenChatTab: () {
          setState(() => _tabIndex = 1);
          _refreshUnreadCount();
        },
        onOpenGroupsTab: () {
          setState(() => _tabIndex = 2);
          _refreshSignal.value++;
        },
        onOpenBookmarksTab: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => BookmarksScreen(
                api: widget.api,
                currentUser: widget.currentUser,
                chatSocket: _chatSocket,
              ),
            ),
          );
        },
        onOpenProfileTab: () => setState(() => _tabIndex = 4),
        onFriendshipsChanged: _bumpRefresh,
      ),
      ChatsScreen(
        api: widget.api,
        socket: _chatSocket,
        currentUser: widget.currentUser,
        refreshSignal: _refreshSignal,
        onOpenFriendsTab: () {
          setState(() => _tabIndex = 3);
          _bumpRefresh();
        },
        onUnreadChanged: (count) {
          if (mounted && count != _unreadChatCount) {
            setState(() => _unreadChatCount = count);
          }
        },
      ),
      GroupsScreen(
        api: widget.api,
        socket: _chatSocket,
        currentUser: widget.currentUser,
        refreshSignal: _refreshSignal,
        onUnreadAlertsChanged: (count) {
          if (mounted && count != _unreadGroupAlerts) {
            setState(() => _unreadGroupAlerts = count);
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
      ProfileScreen(
        api: widget.api,
        currentUser: widget.currentUser,
        chatSocket: _chatSocket,
        themeController: widget.themeController,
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
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: p.border),
          ),
          boxShadow: [
            BoxShadow(
              color: p.cardShadow,
              blurRadius: 12,
              offset: const Offset(0, -3),
            ),
          ],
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
            NavigationDestination(
              icon: Badge.count(
                count: _unreadGroupAlerts,
                isLabelVisible: _unreadGroupAlerts > 0,
                child: const Icon(Icons.account_tree_outlined),
              ),
              selectedIcon: Badge.count(
                count: _unreadGroupAlerts,
                isLabelVisible: _unreadGroupAlerts > 0,
                child: const Icon(Icons.account_tree_rounded),
              ),
              label: 'Grup',
            ),
            const NavigationDestination(
              icon: Icon(Icons.group_outlined),
              selectedIcon: Icon(Icons.group_rounded),
              label: 'Teman',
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
