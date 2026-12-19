import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/group_models.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/screens/chat_room_screen.dart';
import 'package:minepro_app/screens/group_detail_screen.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/services/chat_socket.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/group_sheets.dart';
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
  late Future<List<MonitoringGroup>> _groupsFuture;
  StreamSubscription<Map<String, dynamic>>? _wsSub;
  String _query = '';
  bool _showGroups = false;

  @override
  void initState() {
    super.initState();
    _threadsFuture = _loadThreads();
    _groupsFuture = widget.api.fetchGroups();
    widget.refreshSignal?.addListener(_reload);
    _wsSub = widget.socket.events.listen((event) {
      final type = event['type'];
      if (type == 'new_message' ||
          type == 'messages_read' ||
          type == 'group_notification') {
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
      _groupsFuture = widget.api.fetchGroups();
    });
  }

  Future<void> _openCreateGroup() async {
    final created = await showCreateGroupSheet(context, api: widget.api);
    if (created == null || !mounted) return;
    setState(() => _showGroups = true);
    _reload();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GroupDetailScreen(
          api: widget.api,
          currentUser: widget.currentUser,
          groupId: created.id,
          chatSocket: widget.socket,
        ),
      ),
    );
    _reload();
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
            Expanded(
              child: Text(
                'Mine Pro Chat & Grup',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: _openCreateGroup,
            icon: const Icon(Icons.group_add_outlined, size: 18),
            label: const Text('Buat Grup'),
          ),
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
              color: context.minePro.surface,
              border: Border(
                bottom: BorderSide(color: context.minePro.border),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  onChanged: (v) =>
                      setState(() => _query = v.trim().toLowerCase()),
                  decoration: InputDecoration(
                    hintText: _showGroups
                        ? 'Cari grup monitoring atau site...'
                        : 'Cari teman atau site untuk chat...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    ChoiceChip(
                      label: const Text('Chat Pribadi'),
                      selected: !_showGroups,
                      onSelected: (_) => setState(() => _showGroups = false),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Grup Monitoring'),
                      selected: _showGroups,
                      onSelected: (_) => setState(() => _showGroups = true),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _showGroups
                ? _buildGroupsList(context)
                : FutureBuilder<List<ChatThreadItem>>(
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
                                  color: context.minePro.accent
                                      .withValues(alpha: 0.14),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 38,
                                  color: context.minePro.accentText,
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
                                  color: context.minePro.textSecondary,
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
                      style: TextStyle(color: context.minePro.textSecondary),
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
                                      ? context.minePro.accentText
                                      : context.minePro.textSecondary,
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
                                      : context.minePro.textSecondary,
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
                                        ? context.minePro.textPrimary
                                        : context.minePro.textSecondary,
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
                                    style: TextStyle(
                                      color: context.minePro.onAccent,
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

  Widget _buildGroupsList(BuildContext context) {
    final p = context.minePro;
    return FutureBuilder<List<MonitoringGroup>>(
      future: _groupsFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Gagal memuat grup: ${snapshot.error}'),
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

        final allGroups = snapshot.data!;
        final filtered = _query.isEmpty
            ? allGroups
            : allGroups
                .where(
                  (g) =>
                      g.name.toLowerCase().contains(_query) ||
                      g.siteLocation.toLowerCase().contains(_query),
                )
                .toList();

        if (allGroups.isEmpty) {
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
                          Icons.account_tree_outlined,
                          size: 38,
                          color: p.accentText,
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Belum ada Grup Monitoring',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Buat struktur tim berjenjang (Level 1, Level 2, dst.), tentukan job desk berulang & tenggat waktu, serta pantau laporan secara real-time.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: p.textSecondary,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _openCreateGroup,
                        icon: const Icon(Icons.group_add_rounded),
                        label: const Text('Buat Grup Sekarang'),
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
              'Tidak ada grup yang cocok.',
              style: TextStyle(color: p.textSecondary),
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, index) {
              final g = filtered[index];
              final issueCount = g.overdueTasks + g.failedTasks;
              return Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => GroupDetailScreen(
                          api: widget.api,
                          currentUser: widget.currentUser,
                          groupId: g.id,
                          chatSocket: widget.socket,
                        ),
                      ),
                    );
                    _reload();
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: p.softTileBg,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.account_tree_rounded,
                                color: p.softTileIcon,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    g.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    [
                                      'Level ${g.myLevel}/${g.maxLevels}',
                                      '${g.membersCount} anggota',
                                      if (g.siteLocation.isNotEmpty)
                                        g.siteLocation,
                                    ].join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: p.textSecondary,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (g.unreadAlerts > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: MineProColors.brandRed,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  '${g.unreadAlerts}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            _GroupStatBadge(
                              label: '${g.openTasks} Aktif',
                              color: p.softTileIcon,
                            ),
                            _GroupStatBadge(
                              label: '${g.completedTasks} Selesai',
                              color: MineProColors.safetyGreen,
                            ),
                            if (issueCount > 0)
                              _GroupStatBadge(
                                label: '$issueCount Kendala/Telat',
                                color: p.danger,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _GroupStatBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _GroupStatBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
