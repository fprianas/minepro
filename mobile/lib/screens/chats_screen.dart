import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/screens/chat_room_screen.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/services/chat_socket.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';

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
  String _query = '';

  @override
  void initState() {
    super.initState();
    _threadsFuture = _loadThreads();
    widget.refreshSignal?.addListener(_reload);
    _wsSub = widget.socket.events.listen((event) {
      final type = event['type'];
      if (type == 'new_message' || type == 'messages_read') {
        _reload();
      }
    });
  }

  @override
  void dispose() {
    widget.refreshSignal?.removeListener(_reload);
    _wsSub?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<List<ChatThreadItem>> _loadThreads() async {
    final (threads, totalUnread) = await widget.api.fetchChatThreads();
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
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 14,
        title: const Row(
          children: [
            MineProLogo(size: 34),
            SizedBox(width: 10),
            Text('Mine Pro Chat'),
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
            decoration: const BoxDecoration(
              color: MineProColors.surfaceDark,
              border: Border(
                bottom: BorderSide(color: MineProColors.borderSubtle),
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
                                  color: MineProColors.brandGold
                                      .withValues(alpha: 0.14),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 38,
                                  color: MineProColors.brandGold,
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
                              const Text(
                                'Fitur chat khusus untuk teman yang sudah saling menyetujui. Tambahkan teman dulu dari menu Teman.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: MineProColors.textSecondary,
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
                  return const Center(
                    child: Text(
                      'Tidak ada teman yang cocok.',
                      style: TextStyle(color: MineProColors.textSecondary),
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
                          : '${last.senderId == widget.currentUser.id ? 'Anda: ' : ''}${last.body.isNotEmpty ? last.body : '📷 Foto'}';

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
                                      ? MineProColors.brandGold
                                      : MineProColors.textSecondary,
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
                              if (last != null &&
                                  last.senderId == widget.currentUser.id) ...[
                                Icon(
                                  Icons.done_all_rounded,
                                  size: 15,
                                  color: last.readAt != null
                                      ? MineProColors.readBlue
                                      : MineProColors.textSecondary,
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
                                        ? MineProColors.textPrimary
                                        : MineProColors.textSecondary,
                                    fontWeight: thread.unreadCount > 0
                                        ? FontWeight.w500
                                        : FontWeight.w400,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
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
                                    style: const TextStyle(
                                      color: MineProColors.canvasDark,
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
