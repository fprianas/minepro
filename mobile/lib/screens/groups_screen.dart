import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/group_models.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/screens/group_detail_screen.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/services/chat_socket.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/group_sheets.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';

class GroupsScreen extends StatefulWidget {
  final ApiClient api;
  final ChatSocketService socket;
  final UserProfile currentUser;
  final ValueListenable<int>? refreshSignal;
  final void Function(int totalUnreadAlerts)? onUnreadAlertsChanged;

  const GroupsScreen({
    super.key,
    required this.api,
    required this.socket,
    required this.currentUser,
    this.refreshSignal,
    this.onUnreadAlertsChanged,
  });

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  final _searchController = TextEditingController();
  late Future<List<MonitoringGroup>> _groupsFuture;
  StreamSubscription<Map<String, dynamic>>? _wsSub;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _groupsFuture = _loadGroups();
    widget.refreshSignal?.addListener(_reload);
    _wsSub = widget.socket.events.listen((event) {
      if (event['type'] == 'group_notification') {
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

  Future<List<MonitoringGroup>> _loadGroups() async {
    final list = await widget.api.fetchGroups();
    final totalUnread = list.fold<int>(0, (sum, g) => sum + g.unreadAlerts);
    widget.onUnreadAlertsChanged?.call(totalUnread);
    return list;
  }

  void _reload() {
    if (!mounted) return;
    setState(() {
      _groupsFuture = _loadGroups();
    });
  }

  Future<void> _openCreateGroup() async {
    final created = await showCreateGroupSheet(context, api: widget.api);
    if (created == null || !mounted) return;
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
                'Grup Monitoring',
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
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_create_group',
        onPressed: _openCreateGroup,
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Buat Grup',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          Container(
            decoration: BoxDecoration(
              color: p.surface,
              border: Border(bottom: BorderSide(color: p.border)),
            ),
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
              decoration: const InputDecoration(
                hintText: 'Cari nama grup atau lokasi site...',
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<MonitoringGroup>>(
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
                                'Buat struktur tim berjenjang (Level 1, Level 2, dst.), tentukan job desk berulang & batas waktu, serta pantau laporan bawahan secara real-time.',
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
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 92),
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
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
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
                                          borderRadius:
                                              BorderRadius.circular(12),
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
                                    _GroupBadge(
                                      label: '${g.openTasks} Aktif',
                                      color: p.softTileIcon,
                                    ),
                                    _GroupBadge(
                                      label: '${g.completedTasks} Selesai',
                                      color: MineProColors.safetyGreen,
                                    ),
                                    if (issueCount > 0)
                                      _GroupBadge(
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
            ),
          ),
        ],
      ),
    );
  }
}

class _GroupBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _GroupBadge({required this.label, required this.color});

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
