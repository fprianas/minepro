import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/group_models.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/theme/minepro_theme.dart';
import 'package:minepro_app/widgets/minepro_logo.dart';
import 'package:minepro_app/widgets/post_card.dart';

/// Opens modal bottom sheet to create a hierarchical monitoring group.
/// Creator is automatically assigned as Level 1 (root).
Future<MonitoringGroup?> showCreateGroupSheet(
  BuildContext context, {
  required ApiClient api,
}) {
  return showModalBottomSheet<MonitoringGroup>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.minePro.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => _CreateGroupSheet(api: api),
  );
}

class _CreateGroupSheet extends StatefulWidget {
  final ApiClient api;

  const _CreateGroupSheet({required this.api});

  @override
  State<_CreateGroupSheet> createState() => _CreateGroupSheetState();
}

class _CreateGroupSheetState extends State<_CreateGroupSheet> {
  final _nameCtrl = TextEditingController();
  final _siteCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _roleCtrl = TextEditingController(text: 'Pimpinan Grup');
  int _maxLevels = 3;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _siteCtrl.dispose();
    _descCtrl.dispose();
    _roleCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Nama grup wajib diisi.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final group = await widget.api.createGroup(
        name: name,
        description: _descCtrl.text.trim(),
        siteLocation: _siteCtrl.text.trim(),
        maxLevels: _maxLevels,
        roleTitle: _roleCtrl.text.trim(),
      );
      if (mounted) Navigator.pop(context, group);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: p.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Buat Grup Monitoring',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Anda otomatis menjadi Level 1 (Pimpinan Tertinggi) untuk menambah dan memantau cabang di bawahnya.',
              style: TextStyle(color: p.textSecondary, fontSize: 12.5),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _nameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nama Grup *',
                hintText: 'Misal: Operasional Pit A',
                prefixIcon: Icon(Icons.account_tree_outlined),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _roleCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Jabatan Anda (Level 1)',
                prefixIcon: Icon(Icons.badge_outlined),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _siteCtrl,
              decoration: const InputDecoration(
                labelText: 'Lokasi / Site (Opsional)',
                prefixIcon: Icon(Icons.location_on_outlined),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _descCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Deskripsi Singkat (Opsional)',
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.cardElevated,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: p.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Jumlah Level Hierarki',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                            Text(
                              'Level 1 → Level 2 → dst.',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton.outlined(
                        visualDensity: VisualDensity.compact,
                        onPressed: _maxLevels > 1
                            ? () => setState(() => _maxLevels--)
                            : null,
                        icon: const Icon(Icons.remove_rounded, size: 18),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          '$_maxLevels',
                          style: TextStyle(
                            color: p.accentText,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton.outlined(
                        visualDensity: VisualDensity.compact,
                        onPressed: _maxLevels < 10
                            ? () => setState(() => _maxLevels++)
                            : null,
                        icon: const Icon(Icons.add_rounded, size: 18),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (int lvl = 1; lvl <= _maxLevels; lvl++)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: lvl == 1
                                ? p.accent.withValues(alpha: 0.16)
                                : p.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: lvl == 1 ? p.accent : p.border,
                            ),
                          ),
                          child: Text(
                            lvl == 1 ? 'Lvl 1 (Anda)' : 'Lvl $lvl',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: lvl == 1 ? p.accentText : p.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: TextStyle(color: p.danger, fontSize: 12.5)),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _saving ? null : _submit,
              icon: _saving
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: p.onAccent,
                      ),
                    )
                  : const Icon(Icons.check_circle_outline_rounded, size: 18),
              label: const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('Buat Grup Sekarang'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Reusable state holder & form widgets for job desk creation (used in both Add Member and Create Task).
class _JobDeskFormController {
  final titleCtrl = TextEditingController();
  final descCtrl = TextEditingController();
  final daysCtrl = TextEditingController(text: '3');
  final intervalDaysCtrl = TextEditingController(text: '3');

  String priority = 'normal';
  String deadlineType = 'relative'; // relative, date, none
  DateTime? pickedDate;
  String recurrence = 'none'; // none, daily, weekly, monthly, custom_days

  void dispose() {
    titleCtrl.dispose();
    descCtrl.dispose();
    daysCtrl.dispose();
    intervalDaysCtrl.dispose();
  }

  Map<String, dynamic> toPayload() {
    final days = int.tryParse(daysCtrl.text.trim()) ?? 3;
    final intervalDays = int.tryParse(intervalDaysCtrl.text.trim()) ?? 3;
    return {
      'title': titleCtrl.text.trim(),
      'description': descCtrl.text.trim(),
      'priority': priority,
      'deadline_type': deadlineType,
      'deadline_days': deadlineType == 'relative' ? days : 0,
      if (deadlineType == 'date' && pickedDate != null)
        'due_at': pickedDate!.toUtc().toIso8601String(),
      'recurrence': recurrence,
      'recurrence_interval_days': recurrence == 'custom_days' ? intervalDays : 0,
    };
  }
}

class _JobDeskFormFields extends StatelessWidget {
  final _JobDeskFormController ctrl;
  final VoidCallback onChanged;

  const _JobDeskFormFields({required this.ctrl, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: ctrl.titleCtrl,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Judul Job Desk *',
            hintText: 'Misal: Inspeksi Safety Pit & P2H HD785',
            prefixIcon: Icon(Icons.assignment_outlined),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: ctrl.descCtrl,
          maxLines: 3,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Detail Job Desk (Free Text)',
            hintText: 'Jelaskan target pekerjaan atau SOP yang harus dipenuhi...',
          ),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: ctrl.priority,
          decoration: const InputDecoration(labelText: 'Prioritas'),
          items: const [
            DropdownMenuItem(value: 'low', child: Text('Rendah (Low)')),
            DropdownMenuItem(value: 'normal', child: Text('Normal')),
            DropdownMenuItem(value: 'high', child: Text('Tinggi (High)')),
            DropdownMenuItem(value: 'critical', child: Text('Kritis / Darurat')),
          ],
          onChanged: (v) {
            if (v != null) {
              ctrl.priority = v;
              onChanged();
            }
          },
        ),
        const SizedBox(height: 12),
        Text(
          'Batas Waktu (Deadline)',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: p.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            ChoiceChip(
              label: const Text('Durasi Hari'),
              selected: ctrl.deadlineType == 'relative',
              onSelected: (_) {
                ctrl.deadlineType = 'relative';
                onChanged();
              },
            ),
            ChoiceChip(
              label: const Text('Pilih Tanggal'),
              selected: ctrl.deadlineType == 'date',
              onSelected: (_) {
                ctrl.deadlineType = 'date';
                ctrl.pickedDate ??= DateTime.now().add(const Duration(days: 3));
                onChanged();
              },
            ),
            ChoiceChip(
              label: const Text('Tanpa Batas'),
              selected: ctrl.deadlineType == 'none',
              onSelected: (_) {
                ctrl.deadlineType = 'none';
                onChanged();
              },
            ),
          ],
        ),
        if (ctrl.deadlineType == 'relative') ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [1, 3, 7, 14]
                .map(
                  (d) => ActionChip(
                    label: Text('$d Hari'),
                    onPressed: () {
                      ctrl.daysCtrl.text = '$d';
                      onChanged();
                    },
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: ctrl.daysCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Jumlah Hari (misal 3)',
              suffixText: 'hari dari sekarang',
              isDense: true,
            ),
          ),
        ] else if (ctrl.deadlineType == 'date') ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              final now = DateTime.now();
              final date = await showDatePicker(
                context: context,
                initialDate: ctrl.pickedDate ?? now.add(const Duration(days: 1)),
                firstDate: now,
                lastDate: now.add(const Duration(days: 365 * 3)),
              );
              if (date == null || !context.mounted) return;
              final time = await showTimePicker(
                context: context,
                initialTime: const TimeOfDay(hour: 17, minute: 0),
              );
              final t = time ?? const TimeOfDay(hour: 17, minute: 0);
              ctrl.pickedDate = DateTime(
                date.year,
                date.month,
                date.day,
                t.hour,
                t.minute,
              );
              onChanged();
            },
            icon: const Icon(Icons.calendar_today_rounded, size: 17),
            label: Text(
              ctrl.pickedDate == null
                  ? 'Pilih Tanggal & Jam Selesai'
                  : 'Target: ${ctrl.pickedDate!.day}/${ctrl.pickedDate!.month}/${ctrl.pickedDate!.year} '
                      '${ctrl.pickedDate!.hour.toString().padLeft(2, '0')}:${ctrl.pickedDate!.minute.toString().padLeft(2, '0')}',
            ),
          ),
        ],
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: ctrl.recurrence,
          decoration: const InputDecoration(
            labelText: 'Opsi Tugas Berulang',
            prefixIcon: Icon(Icons.repeat_rounded),
          ),
          items: const [
            DropdownMenuItem(value: 'none', child: Text('Sekali Jalan (Tidak Berulang)')),
            DropdownMenuItem(value: 'daily', child: Text('Harian (Setiap Hari)')),
            DropdownMenuItem(value: 'weekly', child: Text('Mingguan (Setiap Minggu)')),
            DropdownMenuItem(value: 'monthly', child: Text('Bulanan (Setiap Bulan)')),
            DropdownMenuItem(value: 'custom_days', child: Text('Setiap N Hari Sekali')),
          ],
          onChanged: (v) {
            if (v != null) {
              ctrl.recurrence = v;
              onChanged();
            }
          },
        ),
        if (ctrl.recurrence == 'custom_days') ...[
          const SizedBox(height: 8),
          TextField(
            controller: ctrl.intervalDaysCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Ulangi Setiap Berapa Hari?',
              suffixText: 'hari',
              isDense: true,
            ),
          ),
        ],
      ],
    );
  }
}

/// Adds a subordinate at [nextLevel] by choosing from friends or entering a 5-char user code / username,
/// optionally assigning their first job desk at the same time.
Future<bool> showAddGroupMemberSheet(
  BuildContext context, {
  required ApiClient api,
  required String groupId,
  required int nextLevel,
  required Set<String> existingUserIds,
}) async {
  final res = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.minePro.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => _AddGroupMemberSheet(
      api: api,
      groupId: groupId,
      nextLevel: nextLevel,
      existingUserIds: existingUserIds,
    ),
  );
  return res == true;
}

class _AddGroupMemberSheet extends StatefulWidget {
  final ApiClient api;
  final String groupId;
  final int nextLevel;
  final Set<String> existingUserIds;

  const _AddGroupMemberSheet({
    required this.api,
    required this.groupId,
    required this.nextLevel,
    required this.existingUserIds,
  });

  @override
  State<_AddGroupMemberSheet> createState() => _AddGroupMemberSheetState();
}

class _AddGroupMemberSheetState extends State<_AddGroupMemberSheet> {
  final _codeOrUsernameCtrl = TextEditingController();
  final _roleCtrl = TextEditingController();
  final _taskCtrl = _JobDeskFormController();

  List<UserProfile> _friends = [];
  bool _loadingFriends = true;
  String _selectedFriendId = '';
  bool _useCodeInput = false;
  bool _assignInitialTask = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadFriends();
  }

  @override
  void dispose() {
    _codeOrUsernameCtrl.dispose();
    _roleCtrl.dispose();
    _taskCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadFriends() async {
    try {
      final list = await widget.api.fetchFriends();
      if (!mounted) return;
      final available = list
          .where((u) => !widget.existingUserIds.contains(u.id))
          .toList();
      setState(() {
        _friends = available;
        _loadingFriends = false;
        if (available.isNotEmpty) {
          _selectedFriendId = available.first.id;
        } else {
          _useCodeInput = true;
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadingFriends = false;
          _useCodeInput = true;
        });
      }
    }
  }

  Future<void> _submit() async {
    String userId = '';
    String userCode = '';
    String username = '';

    if (!_useCodeInput) {
      if (_selectedFriendId.isEmpty) {
        setState(() => _error = 'Pilih teman terlebih dahulu atau masukkan kode 5 digit.');
        return;
      }
      userId = _selectedFriendId;
    } else {
      final raw = _codeOrUsernameCtrl.text.trim();
      if (raw.isEmpty) {
        setState(() => _error = 'Masukkan kode 5 digit atau @username pekerja.');
        return;
      }
      final cleaned = raw.replaceFirst('#', '').trim();
      if (!cleaned.startsWith('@') &&
          cleaned.length == 5 &&
          RegExp(r'^[A-Za-z0-9]{5}$').hasMatch(cleaned)) {
        userCode = cleaned.toUpperCase();
      } else {
        username = cleaned.replaceFirst('@', '').toLowerCase();
      }
    }

    if (_assignInitialTask && _taskCtrl.titleCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Judul job desk awal wajib diisi (atau matikan sakelar job desk).');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await widget.api.addGroupMember(
        widget.groupId,
        userId: userId,
        userCode: userCode,
        username: username,
        roleTitle: _roleCtrl.text.trim(),
        initialTask: _assignInitialTask ? _taskCtrl.toPayload() : null,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: p.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Tambah Anggota Level ${widget.nextLevel}',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Anggota ini akan berada tepat di bawah struktur Anda dan melapor ke Anda.',
              style: TextStyle(color: p.textSecondary, fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Dari Daftar Teman'),
                  selected: !_useCodeInput,
                  onSelected: (_) => setState(() => _useCodeInput = false),
                ),
                ChoiceChip(
                  label: const Text('Kode 5 Digit / Username'),
                  selected: _useCodeInput,
                  onSelected: (_) => setState(() => _useCodeInput = true),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (!_useCodeInput) ...[
              if (_loadingFriends)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_friends.isEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: p.cardElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.border),
                  ),
                  child: Text(
                    'Semua teman sudah masuk grup atau belum ada teman. Gunakan tab "Kode 5 Digit / Username".',
                    style: TextStyle(color: p.textSecondary, fontSize: 12.5),
                  ),
                )
              else
                DropdownButtonFormField<String>(
                  initialValue: _selectedFriendId,
                  decoration: const InputDecoration(
                    labelText: 'Pilih Kontak / Teman',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                  items: _friends
                      .map(
                        (f) => DropdownMenuItem(
                          value: f.id,
                          child: Text(
                            '${f.fullName}${f.userCode.isNotEmpty ? ' (${f.userCode})' : ''}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _selectedFriendId = v);
                  },
                ),
            ] else
              TextField(
                controller: _codeOrUsernameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Kode 5 Digit (misal K7M4P) atau @username',
                  prefixIcon: Icon(Icons.qr_code_rounded),
                ),
              ),
            const SizedBox(height: 10),
            TextField(
              controller: _roleCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: 'Jabatan di Grup (Opsional)',
                hintText: 'Misal: Supervisor / Operator Level ${widget.nextLevel}',
                prefixIcon: const Icon(Icons.engineering_outlined),
              ),
            ),
            const SizedBox(height: 10),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Sekaligus Beri Job Desk Awal',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
              value: _assignInitialTask,
              onChanged: (v) => setState(() => _assignInitialTask = v),
            ),
            if (_assignInitialTask) ...[
              const SizedBox(height: 6),
              _JobDeskFormFields(
                ctrl: _taskCtrl,
                onChanged: () => setState(() {}),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: TextStyle(color: p.danger, fontSize: 12.5)),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _saving ? null : _submit,
              icon: _saving
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: p.onAccent,
                      ),
                    )
                  : const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('Tambahkan ke Struktur'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Assigns a new job desk to a specific subordinate below the caller in the tree.
Future<bool> showCreateGroupTaskSheet(
  BuildContext context, {
  required ApiClient api,
  required String groupId,
  required GroupMember assignee,
}) async {
  final res = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.minePro.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => _CreateGroupTaskSheet(
      api: api,
      groupId: groupId,
      assignee: assignee,
    ),
  );
  return res == true;
}

class _CreateGroupTaskSheet extends StatefulWidget {
  final ApiClient api;
  final String groupId;
  final GroupMember assignee;

  const _CreateGroupTaskSheet({
    required this.api,
    required this.groupId,
    required this.assignee,
  });

  @override
  State<_CreateGroupTaskSheet> createState() => _CreateGroupTaskSheetState();
}

class _CreateGroupTaskSheetState extends State<_CreateGroupTaskSheet> {
  final _ctrl = _JobDeskFormController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_ctrl.titleCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Judul job desk wajib diisi.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final payload = _ctrl.toPayload();
      await widget.api.createGroupTask(
        widget.groupId,
        assigneeId: widget.assignee.user.id,
        title: payload['title'] as String,
        description: payload['description'] as String,
        priority: payload['priority'] as String,
        deadlineType: payload['deadline_type'] as String,
        deadlineDays: payload['deadline_days'] as int,
        dueAtIso: (payload['due_at'] ?? '').toString(),
        recurrence: payload['recurrence'] as String,
        recurrenceIntervalDays: payload['recurrence_interval_days'] as int,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: p.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Beri Job Desk Baru',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: p.cardElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: p.border),
              ),
              child: Row(
                children: [
                  MineProAvatar(
                    fullName: widget.assignee.user.fullName,
                    avatarUrl: widget.assignee.user.avatarUrl,
                    radius: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.assignee.user.fullName,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          'Level ${widget.assignee.level}${widget.assignee.roleTitle.isNotEmpty ? ' · ${widget.assignee.roleTitle}' : ''}',
                          style: TextStyle(color: p.textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _JobDeskFormFields(ctrl: _ctrl, onChanged: () => setState(() {})),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: TextStyle(color: p.danger, fontSize: 12.5)),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _saving ? null : _submit,
              icon: _saving
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: p.onAccent,
                      ),
                    )
                  : const Icon(Icons.send_rounded, size: 18),
              label: const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('Kirim Job Desk & Notifikasi'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Modal to submit completion report or constraint ("not_completed") with optional field photo proof.
Future<bool> showTaskUpdateSheet(
  BuildContext context, {
  required ApiClient api,
  required String groupId,
  required GroupTask task,
  required String nextStatus, // 'completed' or 'not_completed'
}) async {
  final res = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.minePro.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => _TaskUpdateSheet(
      api: api,
      groupId: groupId,
      task: task,
      nextStatus: nextStatus,
    ),
  );
  return res == true;
}

class _TaskUpdateSheet extends StatefulWidget {
  final ApiClient api;
  final String groupId;
  final GroupTask task;
  final String nextStatus;

  const _TaskUpdateSheet({
    required this.api,
    required this.groupId,
    required this.task,
    required this.nextStatus,
  });

  @override
  State<_TaskUpdateSheet> createState() => _TaskUpdateSheetState();
}

class _TaskUpdateSheetState extends State<_TaskUpdateSheet> {
  final _noteCtrl = TextEditingController();
  final _picker = ImagePicker();
  XFile? _image;
  Uint8List? _bytes;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isFailed = widget.nextStatus == 'not_completed';
    if (isFailed && _noteCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Tuliskan alasan/kendala agar atasan langsung tahu.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      String evidenceUrl = '';
      if (_image != null) {
        evidenceUrl = await widget.api.uploadMedia(_image!);
      }
      await widget.api.updateGroupTaskStatus(
        widget.groupId,
        widget.task.id,
        status: widget.nextStatus,
        note: _noteCtrl.text.trim(),
        evidenceUrl: evidenceUrl,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    final isCompleted = widget.nextStatus == 'completed';

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: p.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              isCompleted
                  ? 'Laporkan Tugas Selesai'
                  : 'Laporkan Tidak Selesai / Kendala',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: isCompleted ? MineProColors.safetyGreen : p.danger,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Notifikasi laporan ini otomatis dikirim ke atasan di atas Anda.',
              style: TextStyle(color: p.textSecondary, fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteCtrl,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: isCompleted
                    ? 'Catatan Penyelesaian (Opsional)'
                    : 'Alasan Kendala / Belum Selesai *',
                hintText: isCompleted
                    ? 'Contoh: Unit sudah beroperasi normal & aman.'
                    : 'Contoh: Menunggu sparepart filter hidrolik dari gudang.',
              ),
            ),
            if (_bytes != null) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(_bytes!, height: 140, fit: BoxFit.cover),
              ),
            ],
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _saving
                  ? null
                  : () async {
                      final picked = await _picker.pickImage(
                        source: ImageSource.gallery,
                        maxWidth: 1600,
                        imageQuality: 85,
                      );
                      if (picked != null) {
                        final b = await picked.readAsBytes();
                        setState(() {
                          _image = picked;
                          _bytes = b;
                        });
                      }
                    },
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(
                _bytes == null ? 'Lampirkan Foto Bukti' : 'Ganti Foto Bukti',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: p.danger, fontSize: 12.5)),
            ],
            const SizedBox(height: 14),
            FilledButton(
              style: isCompleted
                  ? null
                  : FilledButton.styleFrom(
                      backgroundColor: p.danger,
                      foregroundColor: Colors.white,
                    ),
              onPressed: _saving ? null : _submit,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        isCompleted
                            ? 'Konfirmasi Selesai & Kirim Notif'
                            : 'Kirim Laporan Kendala ke Atasan',
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows job desk full text, cycle logs, and live supervisor/member discussion comments.
Future<void> showTaskLogsSheet(
  BuildContext context, {
  required ApiClient api,
  required String groupId,
  required GroupTask task,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.minePro.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => _TaskLogsSheet(api: api, groupId: groupId, task: task),
  );
}

class _TaskLogsSheet extends StatefulWidget {
  final ApiClient api;
  final String groupId;
  final GroupTask task;

  const _TaskLogsSheet({
    required this.api,
    required this.groupId,
    required this.task,
  });

  @override
  State<_TaskLogsSheet> createState() => _TaskLogsSheetState();
}

class _TaskLogsSheetState extends State<_TaskLogsSheet> {
  final _commentCtrl = TextEditingController();
  List<GroupTaskLog> _logs = [];
  bool _loading = true;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list =
          await widget.api.fetchGroupTaskLogs(widget.groupId, widget.task.id);
      if (mounted) {
        setState(() {
          _logs = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendComment() async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty || _submitting) return;
    setState(() => _submitting = true);
    try {
      await widget.api.addGroupTaskComment(
        widget.groupId,
        widget.task.id,
        note: text,
      );
      _commentCtrl.clear();
      await _load();
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _eventLabel(String event) {
    switch (event) {
      case 'assigned':
        return 'Ditugaskan';
      case 'started':
        return 'Mulai dikerjakan';
      case 'completed':
        return 'Diselesaikan';
      case 'not_completed':
        return 'Dilaporkan tidak selesai / kendala';
      case 'overdue':
        return 'Melewati batas waktu';
      case 'cycle_renewed':
        return 'Lanjut siklus berulang baru';
      default:
        return 'Komentar progres';
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.minePro;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (_, scrollCtrl) => Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 10,
          bottom: MediaQuery.of(context).viewInsets.bottom + 14,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: p.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              widget.task.title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            if (widget.task.description.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                widget.task.description,
                style: TextStyle(color: p.textSecondary, fontSize: 13),
              ),
            ],
            const SizedBox(height: 10),
            const Divider(height: 1),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _logs.isEmpty
                      ? Center(
                          child: Text(
                            'Belum ada histori aktivitas.',
                            style: TextStyle(color: p.textSecondary),
                          ),
                        )
                      : ListView.separated(
                          controller: scrollCtrl,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          itemCount: _logs.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (_, i) {
                            final log = _logs[i];
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  MineProAvatar(
                                    fullName: log.actor.fullName,
                                    avatarUrl: log.actor.avatarUrl,
                                    radius: 16,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                log.actor.fullName,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ),
                                            Text(
                                              'Siklus #${log.cycleNumber} · ${formatRelativeTime(log.createdAt)}',
                                              style: TextStyle(
                                                color: p.textSecondary,
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ),
                                        Text(
                                          _eventLabel(log.eventType),
                                          style: TextStyle(
                                            color: p.accentText,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        if (log.note.isNotEmpty) ...[
                                          const SizedBox(height: 3),
                                          Text(
                                            log.note,
                                            style: const TextStyle(fontSize: 13),
                                          ),
                                        ],
                                        if (log.evidenceUrl.isNotEmpty) ...[
                                          const SizedBox(height: 6),
                                          ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            child: Image.network(
                                              log.evidenceUrl,
                                              height: 110,
                                              width: double.infinity,
                                              fit: BoxFit.cover,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
            ),
            const SizedBox(height: 8),
            if (widget.task.status == 'completed')
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: MineProColors.safetyGreen.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: MineProColors.safetyGreen.withValues(alpha: 0.4),
                  ),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.check_circle_outline_rounded,
                      size: 18,
                      color: MineProColors.safetyGreen,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Tugas sudah selesai dikerjakan — laporan ditutup (hanya pantau).',
                        style: TextStyle(
                          color: MineProColors.safetyGreen,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _commentCtrl,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendComment(),
                      decoration: const InputDecoration(
                        hintText: 'Tulis update atau arahan...',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _submitting ? null : _sendComment,
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
