import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:minepro_app/models/group_models.dart';
import 'package:minepro_app/models/models.dart';
import 'package:minepro_app/screens/group_detail_screen.dart';
import 'package:minepro_app/services/api_client.dart';
import 'package:minepro_app/theme/minepro_theme.dart';

class _FakeGroupApiClient extends ApiClient {
  bool deleted = false;

  @override
  Future<void> deleteGroup(String groupId) async {
    deleted = true;
  }

  @override
  Future<List<GroupTaskLog>> fetchGroupTaskLogs(
    String groupId,
    String taskId,
  ) async {
    return [];
  }

  @override
  Future<GroupDetailBundle> fetchGroupDetail(String groupId) async {
    final now = DateTime.now();
    return GroupDetailBundle(
      group: MonitoringGroup(
        id: 'grp-1',
        name: 'Operasional Pit A',
        description: 'Monitoring harian K3 & alat berat',
        siteLocation: 'Pit Sangatta',
        maxLevels: 3,
        creatorId: 'u-1',
        myLevel: 1,
        membersCount: 3,
        openTasks: 1,
        overdueTasks: 0,
        completedTasks: 1,
        failedTasks: 0,
        unreadAlerts: 1,
        createdAt: now,
        updatedAt: now,
      ),
      members: [
        GroupMember(
          id: 'm-1',
          groupId: 'grp-1',
          user: const UserProfile(
            id: 'u-1',
            username: 'leader_pit',
            userCode: 'K7M4P',
            fullName: 'Pak Budi Pimpinan',
          ),
          parentUserId: null,
          level: 1,
          roleTitle: 'Kepala Tambang',
          createdAt: now,
        ),
        GroupMember(
          id: 'm-2',
          groupId: 'grp-1',
          user: const UserProfile(
            id: 'u-2',
            username: 'foreman_pit',
            userCode: 'B3N9Q',
            fullName: 'Andi Foreman',
          ),
          parentUserId: 'u-1',
          level: 2,
          roleTitle: 'Foreman Shift 1',
          openTasks: 1,
          createdAt: now,
        ),
        GroupMember(
          id: 'm-3',
          groupId: 'grp-1',
          user: const UserProfile(
            id: 'u-3',
            username: 'op_hd785',
            userCode: 'W4X2Z',
            fullName: 'Rizal Operator',
          ),
          parentUserId: 'u-2',
          level: 3,
          roleTitle: 'Operator HD785',
          overdueTasks: 1,
          createdAt: now,
        ),
      ],
      tasks: [
        GroupTask(
          id: 't-1',
          groupId: 'grp-1',
          assigneeId: 'u-2',
          assignerId: 'u-1',
          assignee: const PostAuthor(
            id: 'u-2',
            username: 'foreman_pit',
            userCode: 'B3N9Q',
            fullName: 'Andi Foreman',
            avatarUrl: '',
            jobTitle: 'Foreman',
            companyName: '',
            siteLocation: '',
            isVerified: false,
          ),
          assigner: const PostAuthor(
            id: 'u-1',
            username: 'leader_pit',
            userCode: 'K7M4P',
            fullName: 'Pak Budi Pimpinan',
            avatarUrl: '',
            jobTitle: 'KTT',
            companyName: '',
            siteLocation: '',
            isVerified: true,
          ),
          assigneeLevel: 2,
          title: 'Inspeksi Jalan Hauling Blok B',
          description: 'Cek kemiringan jalan dan rambu tikungan',
          priority: 'high',
          deadlineType: 'relative',
          deadlineDays: 3,
          dueAt: now.add(const Duration(days: 3)),
          recurrence: 'weekly',
          status: 'completed',
          cycleNumber: 1,
          createdAt: now,
          updatedAt: now,
        ),
      ],
      notifications: [
        GroupNotificationItem(
          id: 'n-1',
          groupId: 'grp-1',
          taskId: 't-1',
          actorName: 'Rizal Operator',
          eventType: 'task_overdue',
          title: 'Tugas Terlambat · Operasional Pit A',
          body: 'Rizal Operator belum menyelesaikan P2H Unit.',
          isRead: false,
          createdAt: now,
        ),
      ],
    );
  }
}

void main() {
  testWidgets(
    'GroupDetailScreen renders tree hierarchy, job desks, and alerts cleanly at 320px width',
    (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildMineProLightTheme(),
          home: GroupDetailScreen(
            api: _FakeGroupApiClient(),
            currentUser: const UserProfile(
              id: 'u-1',
              username: 'leader_pit',
              userCode: 'K7M4P',
              fullName: 'Pak Budi Pimpinan',
            ),
            groupId: 'grp-1',
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Operasional Pit A'), findsOneWidget);
      expect(find.textContaining('Andi Foreman'), findsOneWidget);
      expect(find.textContaining('Rizal Operator'), findsOneWidget);

      await tester.tap(find.text('Job Desk (1)'));
      await tester.pumpAndSettle();

      expect(find.text('Inspeksi Jalan Hauling Blok B'), findsOneWidget);
      expect(find.textContaining('Berulang: Mingguan'), findsOneWidget);

      // Level 1 supervisor monitoring Level 2 must NOT see execution buttons
      expect(find.text('Mulai'), findsNothing);
      expect(find.text('Tidak Selesai'), findsNothing);

      // Completed task history must lock/hide reply input box
      await tester.ensureVisible(find.text('Histori'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Histori'));
      await tester.pumpAndSettle();

      expect(find.text('Tulis update atau arahan...'), findsNothing);
      expect(
        find.text(
          'Tugas sudah selesai dikerjakan — laporan ditutup (hanya pantau).',
        ),
        findsOneWidget,
      );
      Navigator.of(tester.element(find.text('Inspeksi Jalan Hauling Blok B').last)).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Notif'));
      await tester.pumpAndSettle();

      expect(find.text('Tugas Terlambat · Operasional Pit A'), findsOneWidget);

      // Creator (Level 1) can open Hapus Grup menu and confirm deletion
      await tester.tap(find.byTooltip('Opsi grup'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus Grup'));
      await tester.pumpAndSettle();
      expect(find.text('Hapus Grup Monitoring?'), findsOneWidget);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    },
  );
}
