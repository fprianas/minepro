import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/group_models.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/services/chat_socket.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/group_sheets.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';
import 'package:minepro_app/widgets/post_card.dart';

class GroupDetailScreen extends StatefulWidget {
  final ApiClient api;
  final UserProfile currentUser;
  final String groupId;
  final ChatSocketService? chatSocket;

  const GroupDetailScreen({
    super.key,
    required this.api,
    required this.currentUser,
    required this.groupId,
    this.chatSocket,
  });

  @override
  State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends State<GroupDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  GroupDetailBundle? _bundle;
  bool _loading = true;
  String? _error;
  String _taskFilter = 'all'; // all, mine, subordinates, alerts, completed
  String? _branchFilterUserId;
  StreamSubscription<Map<String, dynamic>>? _wsSub;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _reload();
    _wsSub = widget.chatSocket?.events.listen((event) {
      if (!mounted) return;
      if (event['type'] == 'group_notification' &&
          event['group_id']?.toString() == widget.groupId) {
        _reload(silent: true);
      }
    });
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _reload({bool silent = false}) async {
    if (!silent && _bundle == null) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final data = await widget.api.fetchGroupDetail(widget.groupId);
      if (!mounted) return;
      setState(() {
        _bundle = data;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_bundle == null) _error = e.toString();
      });
    }
  }

  Set<String> _collectSubtreeIds(String rootId, List<GroupMember> members) {
    final children = <String, List<String>>{};
    for (final m in members) {
      final pid = m.parentUserId;
      if (pid != null) {
        children.putIfAbsent(pid, () => []).add(m.user.id);
      }
    }
    final res = <String>{rootId};
    final queue = <String>[rootId];
    while (queue.isNotEmpty) {
      final cur = queue.removeAt(0);
      for (final ch in children[cur] ?? const <String>[]) {
        if (res.add(ch)) queue.add(ch);
      }
    }
    return res;
  }

  List<(GroupMember, int)> _flattenTree(List<GroupMember> members) {
    final byParent = <String?, List<GroupMember>>{};
    final memberIds = members.map((m) => m.user.id).toSet();
    for (final m in members) {
      final key = (m.parentUserId != null && memberIds.contains(m.parentUserId))
          ? m.parentUserId
          : null;
      byParent.putIfAbsent(key, () => []).add(m);
    }
    final ordered = <(GroupMember, int)>[];
    void walk(String? parentId, int depth) {
      for (final m in byParent[parentId] ?? const <GroupMember>[]) {
        ordered.add((m, depth));
        walk(m.user.id, depth + 1);
      }
    }

    walk(null, 0);
    return ordered;
  }

  Future<void> _handleAddSubordinate(GroupDetailBundle bundle) async {
    final existingIds = bundle.members.map((m) => m.user.id).toSet();
    final added = await showAddGroupMemberSheet(
      context,
      api: widget.api,
      groupId: bundle.group.id,
      nextLevel: bundle.group.myLevel + 1,
      existingUserIds: existingIds,
    );
    if (added) {
      _reload(silent: true);
    }
  }

  Future<void> _handleRemoveMember(
    GroupDetailBundle bundle,
    GroupMember member,
  ) async {
    final subtreeCount = _collectSubtreeIds(member.user.id, bundle.members).length;
    final hasChildren = subtreeCount > 1;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Anggota dari Struktur?'),
        content: Text(
          hasChildren
              ? '${member.user.fullName} membawahi ${subtreeCount - 1} anggota di bawahnya. Menghapus anggota ini juga akan menghapus seluruh cabang dan tugas di bawahnya.'
              : 'Keluarkan ${member.user.fullName} dari struktur grup ${bundle.group.name}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await widget.api.removeGroupMember(
        bundle.group.id,
        member.user.id,
        cascade: hasChildren,
      );
      if (_branchFilterUserId == member.user.id) {
        _branchFilterUserId = null;
      }
      _reload(silent: true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menghapus: $e')),
        );
      }
    }
  }

  Future<void> _handleDeleteGroup(GroupDetailBundle bundle) async {
    final p = context.minePro;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Grup Monitoring?'),
        content: Text(
          'Grup "${bundle.group.name}" beserta seluruh struktur anggota, job desk, dan riwayat notifikasinya akan dihapus permanen.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: p.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus Grup'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await widget.api.deleteGroup(bundle.group.id);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menghapus grup: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    final bundle = _bundle;

    return Scaffold(
      appBar: AppBar(
        title: Text(bundle?.group.name ?? 'Grup Monitoring'),
        actions: [
          if (bundle != null && bundle.group.myLevel < bundle.group.maxLevels)
            IconButton(
              tooltip: 'Tambah Level ${bundle.group.myLevel + 1}',
              onPressed: () => _handleAddSubordinate(bundle),
              icon: const Icon(Icons.person_add_alt_1_rounded),
            ),
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: _reload,
            icon: const Icon(Icons.refresh_rounded),
          ),
          if (bundle != null && bundle.group.creatorId == widget.currentUser.id)
            PopupMenuButton<String>(
              tooltip: 'Opsi grup',
              onSelected: (value) {
                if (value == 'delete') {
                  _handleDeleteGroup(bundle);
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem<String>(
                  value: 'delete',
                  child: Row(
                    children: [
                      Icon(Icons.delete_outline_rounded, size: 19, color: p.danger),
                      const SizedBox(width: 8),
                      Text(
                        'Hapus Grup',
                        style: TextStyle(
                          color: p.danger,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null || bundle == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Gagal memuat grup: $_error'),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: _reload,
                          child: const Text('Coba Lagi'),
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  children: [
                    _buildMonitoringHeader(context, bundle),
                    Container(
                      color: p.surface,
                      child: TabBar(
                        controller: _tabController,
                        labelColor: p.accentText,
                        unselectedLabelColor: p.textSecondary,
                        indicatorColor: p.accent,
                        tabs: [
                          Tab(
                            text: 'Pohon (${bundle.members.length})',
                          ),
                          Tab(
                            text: 'Job Desk (${bundle.tasks.length})',
                          ),
                          Tab(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Flexible(
                                  child: Text(
                                    'Notif',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (bundle.group.unreadAlerts > 0) ...[
                                  const SizedBox(width: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: MineProColors.brandRed,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '${bundle.group.unreadAlerts}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: TabBarView(
                        controller: _tabController,
                        children: [
                          _buildTreeTab(context, bundle),
                          _buildTasksTab(context, bundle),
                          _buildNotificationsTab(context, bundle),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildMonitoringHeader(BuildContext context, GroupDetailBundle bundle) {
    final p = context.minePro;
    final g = bundle.group;
    final total = g.totalTasks;
    final ratio = total > 0 ? g.completedTasks / total : 0.0;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(bottom: BorderSide(color: p.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: p.accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: p.accent.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    'Level ${g.myLevel} / ${g.maxLevels}${g.myLevel == 1 ? ' · Pimpinan' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: p.accentText,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              if (g.siteLocation.isNotEmpty) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: Row(
                    children: [
                      Icon(
                        Icons.location_on_outlined,
                        size: 14,
                        color: p.textSecondary,
                      ),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          g.siteLocation,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else
                const Spacer(),
              const SizedBox(width: 6),
              Text(
                '${(ratio * 100).round()}% tuntas',
                style: TextStyle(
                  color: p.accentText,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _KpiTile(
                  label: 'Aktif',
                  value: g.openTasks,
                  color: p.softTileIcon,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _KpiTile(
                  label: 'Selesai',
                  value: g.completedTasks,
                  color: MineProColors.safetyGreen,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _KpiTile(
                  label: 'Kendala',
                  value: g.failedTasks,
                  color: MineProColors.brandGoldDeep,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _KpiTile(
                  label: 'Terlambat',
                  value: g.overdueTasks,
                  color: p.danger,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTreeTab(BuildContext context, GroupDetailBundle bundle) {
    final p = context.minePro;
    final flattened = _flattenTree(bundle.members);
    final mySubtree = _collectSubtreeIds(widget.currentUser.id, bundle.members);
    final canAddBelow = bundle.group.myLevel < bundle.group.maxLevels;

    return RefreshIndicator(
      onRefresh: () => _reload(silent: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
        children: [
          if (bundle.group.description.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                bundle.group.description,
                style: TextStyle(color: p.textSecondary, fontSize: 12.5),
              ),
            ),
          ...flattened.map((entry) {
            final member = entry.$1;
            final depth = entry.$2;
            final isMe = member.user.id == widget.currentUser.id;
            final isSubordinate = !isMe && mySubtree.contains(member.user.id);
            final canRemove =
                isSubordinate &&
                (bundle.group.myLevel == 1 ||
                    member.parentUserId == widget.currentUser.id);

            return Padding(
              padding: EdgeInsets.only(
                left: (depth * 16.0).clamp(0, 64),
                bottom: 8,
              ),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (depth > 0)
                            Padding(
                              padding: const EdgeInsets.only(right: 6, top: 8),
                              child: Icon(
                                Icons.subdirectory_arrow_right_rounded,
                                size: 16,
                                color: p.textSecondary,
                              ),
                            ),
                          MineProAvatar(
                            fullName: member.user.fullName,
                            avatarUrl: member.user.avatarUrl,
                            radius: 20,
                            showBorder: member.level == 1,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: member.user.fullName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14,
                                        ),
                                      ),
                                      if (isMe)
                                        TextSpan(
                                          text: ' (Anda)',
                                          style: TextStyle(
                                            color: p.accentText,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12.5,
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
                                    'Level ${member.level}',
                                    if (member.roleTitle.isNotEmpty)
                                      member.roleTitle,
                                    if (member.user.userCode.isNotEmpty)
                                      'ID: ${member.user.userCode}',
                                  ].join(' · '),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.textSecondary,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (isSubordinate)
                            PopupMenuButton<String>(
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 30,
                                minHeight: 30,
                              ),
                              onSelected: (v) {
                                if (v == 'monitor') {
                                  setState(() {
                                    _branchFilterUserId = member.user.id;
                                    _taskFilter = 'all';
                                  });
                                  _tabController.animateTo(1);
                                } else if (v == 'remove') {
                                  _handleRemoveMember(bundle, member);
                                }
                              },
                              itemBuilder: (_) => [
                                const PopupMenuItem(
                                  value: 'monitor',
                                  child: Text('Pantau Tugas Cabang Ini'),
                                ),
                                if (canRemove)
                                  PopupMenuItem(
                                    value: 'remove',
                                    child: Text(
                                      'Hapus Anggota',
                                      style: TextStyle(color: p.danger),
                                    ),
                                  ),
                              ],
                            ),
                        ],
                      ),
                      if (mySubtree.contains(member.user.id)) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _MiniCountChip(
                              label: '${member.openTasks} aktif',
                              color: p.softTileIcon,
                            ),
                            _MiniCountChip(
                              label: '${member.completedTasks} selesai',
                              color: MineProColors.safetyGreen,
                            ),
                            if (member.overdueTasks > 0)
                              _MiniCountChip(
                                label: '${member.overdueTasks} kendala/telat',
                                color: p.danger,
                              ),
                          ],
                        ),
                      ],
                      if (isMe && canAddBelow || isSubordinate) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            if (isMe && canAddBelow)
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                ),
                                onPressed: () => _handleAddSubordinate(bundle),
                                icon: const Icon(
                                  Icons.person_add_alt_1_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  'Tambah Level ${bundle.group.myLevel + 1}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            if (isSubordinate) ...[
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                ),
                                onPressed: () async {
                                  final created =
                                      await showCreateGroupTaskSheet(
                                    context,
                                    api: widget.api,
                                    groupId: bundle.group.id,
                                    assignee: member,
                                  );
                                  if (created) _reload(silent: true);
                                },
                                icon: const Icon(
                                  Icons.add_task_rounded,
                                  size: 16,
                                ),
                                label: const Text(
                                  'Beri Job Desk',
                                  style: TextStyle(fontSize: 12),
                                ),
                              ),
                              TextButton.icon(
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () {
                                  setState(() {
                                    _branchFilterUserId = member.user.id;
                                    _taskFilter = 'all';
                                  });
                                  _tabController.animateTo(1);
                                },
                                icon: const Icon(
                                  Icons.visibility_outlined,
                                  size: 16,
                                ),
                                label: const Text(
                                  'Pantau Cabang',
                                  style: TextStyle(fontSize: 12),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildTasksTab(BuildContext context, GroupDetailBundle bundle) {
    final p = context.minePro;
    List<GroupTask> list = bundle.tasks;

    if (_branchFilterUserId != null) {
      final branchIds = _collectSubtreeIds(_branchFilterUserId!, bundle.members);
      list = list.where((t) => branchIds.contains(t.assigneeId)).toList();
    }

    switch (_taskFilter) {
      case 'mine':
        list = list.where((t) => t.assigneeId == widget.currentUser.id).toList();
      case 'subordinates':
        list = list.where((t) => t.assigneeId != widget.currentUser.id).toList();
      case 'alerts':
        list = list
            .where(
              (t) => t.status == 'overdue' || t.status == 'not_completed',
            )
            .toList();
      case 'completed':
        list = list
            .where((t) => t.status == 'completed' || t.completedAt != null)
            .toList();
    }

    String? filteredMemberName;
    if (_branchFilterUserId != null) {
      for (final m in bundle.members) {
        if (m.user.id == _branchFilterUserId) {
          filteredMemberName = m.user.fullName;
          break;
        }
      }
    }

    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Row(
            children: [
              for (final opt in const [
                ('all', 'Semua'),
                ('mine', 'Tugas Saya'),
                ('subordinates', 'Bawahan'),
                ('alerts', 'Telat / Kendala'),
                ('completed', 'Selesai'),
              ]) ...[
                ChoiceChip(
                  label: Text(opt.$2),
                  selected: _taskFilter == opt.$1,
                  onSelected: (_) => setState(() => _taskFilter = opt.$1),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        if (filteredMemberName != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: p.accent.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: p.accent.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  Icon(Icons.filter_alt_outlined, size: 16, color: p.accentText),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Memantau cabang: $filteredMemberName',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.accentText,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _branchFilterUserId = null),
                    child: const Text('Reset'),
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: list.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Belum ada job desk pada filter ini.\nBuka tab Pohon untuk menambah bawahan dan memberi job desk.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: p.textSecondary),
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: () => _reload(silent: true),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 32),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => _buildTaskCard(context, bundle, list[i]),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildTaskCard(
    BuildContext context,
    GroupDetailBundle bundle,
    GroupTask task,
  ) {
    final p = context.minePro;
    final (statusLabel, statusColor) = switch (task.status) {
      'completed' => ('Selesai', MineProColors.safetyGreen),
      'in_progress' => ('Dikerjakan', p.softTileIcon),
      'not_completed' => ('Tidak Selesai', p.danger),
      'overdue' => ('Terlambat', p.danger),
      _ => ('Pending', p.accentText),
    };

    final recurrenceLabel = switch (task.recurrence) {
      'daily' => 'Berulang: Harian',
      'weekly' => 'Berulang: Mingguan',
      'monthly' => 'Berulang: Bulanan',
      'custom_days' => 'Berulang: Tiap ${task.recurrenceIntervalDays} Hari',
      _ => '',
    };

    final isAssignee = task.assigneeId == widget.currentUser.id;
    final isSupervisor = !isAssignee &&
        (bundle.group.myLevel == 1 ||
            _collectSubtreeIds(widget.currentUser.id, bundle.members)
                .contains(task.assigneeId));
    final canAdvanceCycle = isAssignee &&
        task.isRecurring &&
        (task.status == 'not_completed' || task.status == 'overdue');

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => showTaskLogsSheet(
          context,
          api: widget.api,
          groupId: bundle.group.id,
          task: task,
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: statusColor.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Text(
                            statusLabel,
                            style: TextStyle(
                              color: statusColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (task.priority == 'high' ||
                            task.priority == 'critical')
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: p.danger.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              task.priority == 'critical'
                                  ? 'Kritis'
                                  : 'Prioritas Tinggi',
                              style: TextStyle(
                                color: p.danger,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (task.dueAt != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      _formatDeadline(task.dueAt!),
                      style: TextStyle(
                        color: task.dueAt!.isBefore(DateTime.now()) &&
                                task.status != 'completed'
                            ? p.danger
                            : p.textSecondary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text(
                task.title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
              if (task.description.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  task.description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.textSecondary, fontSize: 13),
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Pelaksana: ${task.assignee.fullName} (Lvl ${task.assigneeLevel})',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (recurrenceLabel.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: p.softTileBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.repeat_rounded,
                            size: 12,
                            color: p.softTileIcon,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              '$recurrenceLabel · Siklus #${task.cycleNumber}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.softTileIcon,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              if (task.completionNote.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: p.cardElevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: p.border),
                  ),
                  child: Text(
                    'Laporan terakhir: ${task.completionNote}',
                    style: TextStyle(color: p.textSecondary, fontSize: 12),
                  ),
                ),
              ],
              if (isAssignee || isSupervisor) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (isAssignee &&
                        (task.status == 'pending' ||
                            task.status == 'overdue'))
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () async {
                          await widget.api.updateGroupTaskStatus(
                            bundle.group.id,
                            task.id,
                            status: 'in_progress',
                          );
                          _reload(silent: true);
                        },
                        icon: const Icon(Icons.play_arrow_rounded, size: 17),
                        label: const Text('Mulai'),
                      ),
                    if (isAssignee && task.status != 'completed')
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          backgroundColor: MineProColors.safetyGreen,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () async {
                          final ok = await showTaskUpdateSheet(
                            context,
                            api: widget.api,
                            groupId: bundle.group.id,
                            task: task,
                            nextStatus: 'completed',
                          );
                          if (ok) _reload(silent: true);
                        },
                        icon: const Icon(Icons.check_rounded, size: 16),
                        label: Text(
                          task.isRecurring
                              ? 'Selesai (Siklus #${task.cycleNumber})'
                              : 'Selesai',
                        ),
                      ),
                    if (isAssignee &&
                        task.status != 'completed' &&
                        task.status != 'not_completed')
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          foregroundColor: p.danger,
                          side: BorderSide(color: p.danger.withValues(alpha: 0.5)),
                        ),
                        onPressed: () async {
                          final ok = await showTaskUpdateSheet(
                            context,
                            api: widget.api,
                            groupId: bundle.group.id,
                            task: task,
                            nextStatus: 'not_completed',
                          );
                          if (ok) _reload(silent: true);
                        },
                        icon: const Icon(Icons.report_problem_outlined, size: 16),
                        label: const Text('Tidak Selesai'),
                      ),
                    if (canAdvanceCycle)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () async {
                          await widget.api.updateGroupTaskStatus(
                            bundle.group.id,
                            task.id,
                            status: 'advance_cycle',
                          );
                          _reload(silent: true);
                        },
                        icon: const Icon(Icons.next_plan_outlined, size: 16),
                        label: const Text('Lanjut Siklus Baru'),
                      ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => showTaskLogsSheet(
                        context,
                        api: widget.api,
                        groupId: bundle.group.id,
                        task: task,
                      ),
                      icon: const Icon(Icons.history_rounded, size: 16),
                      label: const Text('Histori'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNotificationsTab(BuildContext context, GroupDetailBundle bundle) {
    final p = context.minePro;
    final notifs = bundle.notifications;

    return Column(
      children: [
        if (bundle.group.unreadAlerts > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () async {
                  await widget.api.markGroupNotificationsRead(bundle.group.id);
                  _reload(silent: true);
                },
                icon: const Icon(Icons.done_all_rounded, size: 16),
                label: const Text('Tandai Semua Sudah Dibaca'),
              ),
            ),
          ),
        Expanded(
          child: notifs.isEmpty
              ? Center(
                  child: Text(
                    'Belum ada notifikasi aktivitas atau laporan tugas.',
                    style: TextStyle(color: p.textSecondary),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: notifs.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final n = notifs[i];
                    final (icon, color) = switch (n.eventType) {
                      'task_completed' => (
                        Icons.check_circle_rounded,
                        MineProColors.safetyGreen,
                      ),
                      'task_not_completed' || 'task_overdue' => (
                        Icons.warning_amber_rounded,
                        p.danger,
                      ),
                      'member_added' => (
                        Icons.person_add_alt_1_rounded,
                        p.softTileIcon,
                      ),
                      _ => (Icons.notifications_active_rounded, p.accentText),
                    };

                    return Card(
                      color: n.isRead ? p.card : p.cardElevated,
                      child: ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(icon, color: color, size: 20),
                        ),
                        title: Text(
                          n.title,
                          style: TextStyle(
                            fontWeight:
                                n.isRead ? FontWeight.w600 : FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(n.body, style: const TextStyle(fontSize: 12.5)),
                              const SizedBox(height: 4),
                              Text(
                                formatRelativeTime(n.createdAt),
                                style: TextStyle(
                                  color: p.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  String _formatDeadline(DateTime due) {
    final local = due.toLocal();
    final diff = local.difference(DateTime.now());
    final dateStr =
        '${local.day}/${local.month} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    if (diff.isNegative) {
      final hrs = diff.inHours.abs();
      return hrs >= 24 ? 'Telat ${diff.inDays.abs()}h · $dateStr' : 'Telat ${hrs}j · $dateStr';
    }
    if (diff.inDays >= 1) {
      return 'Sisa ${diff.inDays}h · $dateStr';
    }
    return 'Sisa ${diff.inHours.clamp(0, 23)}j · $dateStr';
  }
}

class _KpiTile extends StatelessWidget {
  final String label;
  final int value;
  final Color color;

  const _KpiTile({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
      decoration: BoxDecoration(
        color: p.cardElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      child: Column(
        children: [
          Text(
            '$value',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: p.textSecondary, fontSize: 10.5),
          ),
        ],
      ),
    );
  }
}

class _MiniCountChip extends StatelessWidget {
  final String label;
  final Color color;

  const _MiniCountChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
