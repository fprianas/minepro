import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/screens/chat_room_screen.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/services/chat_socket.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';
import 'package:minepro_app/widgets/typing_indicator.dart';

class ChatsScreen extends StatefulWidget {
  final ApiClient api;
  final ChatSocketService socket;
  final UserProfile currentUser;
  final ValueListenable<int>? refreshSignal;
  final VoidCallback? onOpenFriendsTab;
  final void Function(int totalUnread)? onUnreadChanged;

  const ChatsScreen({
    super.key,
    required this.api,
    required this.socket,
    required this.currentUser,
    this.refreshSignal,
    this.onOpenFriendsTab,
    this.onUnreadChanged,
  });

  @override
  State<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends State<ChatsScreen> {
  final _searchController = TextEditingController();
  late Future<List<ChatThreadItem>> _threadsFuture;
  StreamSubscription<Map<String, dynamic>>? _wsSub;
  final Set<String> _typingUserIds = {};
  final Map<String, Timer> _typingTimers = {};
  String _query = '';

  @override
  void initState() {
    super.initState();
    _threadsFuture = _loadThreads();
    widget.refreshSignal?.addListener(_reload);
    widget.socket.onlineUserIds.addListener(_onPresenceChanged);
    _wsSub = widget.socket.events.listen((event) {
      final type = event['type'];
      if (type == 'new_message') {
        final rawMsg = event['message'];
        if (rawMsg is Map<String, dynamic>) {
          _setFriendTyping((rawMsg['sender_id'] ?? '').toString(), false);
        }
        _reload();
      } else if (type == 'messages_read') {
        _reload();
      } else if (type == 'typing') {
        final uid = (event['user_id'] ?? '').toString();
        _setFriendTyping(uid, event['is_typing'] == true);
      } else if (type == 'presence' && event['is_online'] == false) {
        _setFriendTyping((event['user_id'] ?? '').toString(), false);
      }
    });
  }

  void _onPresenceChanged() {
    if (mounted) setState(() {});
  }

  void _setFriendTyping(String userId, bool isTyping) {
    if (userId.isEmpty) return;
    _typingTimers.remove(userId)?.cancel();
    if (isTyping) {
      if (mounted && _typingUserIds.add(userId)) {
        setState(() {});
      }
      _typingTimers[userId] = Timer(const Duration(seconds: 5), () {
        _typingTimers.remove(userId);
        if (mounted && _typingUserIds.remove(userId)) {
          setState(() {});
        }
      });
    } else if (mounted && _typingUserIds.remove(userId)) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    widget.refreshSignal?.removeListener(_reload);
    widget.socket.onlineUserIds.removeListener(_onPresenceChanged);
    for (final t in _typingTimers.values) {
      t.cancel();
    }
    _typingTimers.clear();
    _wsSub?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<List<ChatThreadItem>> _loadThreads() async {
    final (threads, totalUnread) = await widget.api.fetchChatThreads();
    widget.socket.syncOnlineUsers(
      threads.where((t) => t.friend.isOnline).map((t) => t.friend.id),
    );
    widget.onUnreadChanged?.call(totalUnread);
    return threads;
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _threadsFuture = _loadThreads();
    });
  }

  String _formatDateOrTime(DateTime dt) {
    final local = dt.toLocal();
    final now = DateTime.now();
    if (local.year == now.year &&
        local.month == now.month &&
        local.day == now.day) {
      return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    }
    return '${local.day}/${local.month}';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 14,
        title: const Row(
          children: [
            MineProLogo(size: 32),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Mine Pro Chat',
                overflow: TextOverflow.ellipsis,
              ),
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
      body: Column(
        children: [
          Container(
            decoration: BoxDecoration(
              color: p.surface,
              border: Border(
                bottom: BorderSide(color: p.border),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
              decoration: const InputDecoration(
                hintText: 'Cari teman atau site untuk chat...',
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<ChatThreadItem>>(
              future: _threadsFuture,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Gagal memuat chat: ${snapshot.error}'),
                        const SizedBox(height: 10),
                        OutlinedButton(
                          onPressed: _reload,
                          child: const Text('Coba Lagi'),
                        ),
                      ],
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final allThreads = snapshot.data!;
                final filtered = _query.isEmpty
                    ? allThreads
                    : allThreads.where((t) {
                        return t.friend.fullName
                                .toLowerCase()
                                .contains(_query) ||
                            t.friend.username.toLowerCase().contains(_query) ||
                            t.friend.siteLocation
                                .toLowerCase()
                                .contains(_query);
                      }).toList();

                if (allThreads.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(22),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: p.accent.withValues(alpha: 0.14),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 38,
                                  color: p.accentText,
                                ),
                              ),
                              const SizedBox(height: 14),
                              const Text(
                                'Belum ada teman untuk di-chat',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15.5,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Fitur chat khusus untuk teman yang sudah saling menyetujui. Tambahkan teman dulu dari menu Teman.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 13,
                                  height: 1.4,
                                ),
                              ),
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                onPressed: widget.onOpenFriendsTab,
                                icon: const Icon(Icons.person_add_alt_1_rounded),
                                label: const Text('Cari & Tambah Teman'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }

                if (filtered.isEmpty) {
                  return Center(
                    child: Text(
                      'Tidak ada teman yang cocok.',
                      style: TextStyle(color: p.textSecondary),
                    ),
                  );
                }

                return RefreshIndicator(
                  onRefresh: () async => _reload(),
                  child: ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const Divider(
                      height: 1,
                      indent: 76,
                    ),
                    itemBuilder: (_, index) {
                      final thread = filtered[index];
                      final friend = thread.friend;
                      final last = thread.lastMessage;
                      final preview = last == null
                          ? 'Ketuk untuk mulai chat · ${friend.siteLocation.isNotEmpty ? friend.siteLocation : '@${friend.username}'}'
                          : '${last.senderId == widget.currentUser.id ? 'Anda: ' : ''}${last.previewText}';

                      final isFriendOnline =
                          widget.socket.isOnline(friend.id) || friend.isOnline;
                      final isFriendTyping = _typingUserIds.contains(friend.id);

                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        leading: MineProAvatar(
                          fullName: friend.fullName,
                          avatarUrl: friend.avatarUrl,
                          radius: 24,
                          showBorder: thread.unreadCount > 0,
                          isOnline: isFriendOnline,
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                friend.fullName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            if (last != null)
                              Text(
                                _formatDateOrTime(last.createdAt),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: thread.unreadCount > 0
                                      ? p.accentText
                                      : p.textSecondary,
                                  fontWeight: thread.unreadCount > 0
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                ),
                              ),
                          ],
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Row(
                            children: [
                              if (isFriendTyping) ...[
                                const Text(
                                  'Sedang mengetik',
                                  style: TextStyle(
                                    color: MineProAvatar.onlineGreen,
                                    fontWeight: FontWeight.w600,
                                    fontStyle: FontStyle.italic,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Padding(
                                  padding: EdgeInsets.only(top: 2),
                                  child: TypingDots(
                                    color: MineProAvatar.onlineGreen,
                                    dotSize: 4.5,
                                    spacing: 3,
                                  ),
                                ),
                                const Spacer(),
                              ] else ...[
                                if (last != null &&
                                    last.senderId == widget.currentUser.id) ...[
                                  Icon(
                                    Icons.done_all_rounded,
                                    size: 15,
                                    color: last.readAt != null
                                        ? MineProColors.readBlue
                                        : p.textSecondary,
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                Expanded(
                                  child: Text(
                                    preview,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: thread.unreadCount > 0
                                          ? p.textPrimary
                                          : p.textSecondary,
                                      fontWeight: thread.unreadCount > 0
                                          ? FontWeight.w500
                                          : FontWeight.w400,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                              if (thread.unreadCount > 0) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: MineProColors.brandGold,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    '${thread.unreadCount}',
                                    style: TextStyle(
                                      color: p.onAccent,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        onTap: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => ChatRoomScreen(
                                api: widget.api,
                                socket: widget.socket,
                                currentUser: widget.currentUser,
                                friend: friend,
                              ),
                            ),
                          );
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
