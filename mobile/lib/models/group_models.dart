import 'package:minepro_app/models/models.dart';

class MonitoringGroup {
  final String id;
  final String name;
  final String description;
  final String siteLocation;
  final int maxLevels;
  final String creatorId;
  final int myLevel;
  final int membersCount;
  final int openTasks;
  final int overdueTasks;
  final int completedTasks;
  final int failedTasks;
  final int unreadAlerts;
  final DateTime createdAt;
  final DateTime updatedAt;

  const MonitoringGroup({
    required this.id,
    required this.name,
    this.description = '',
    this.siteLocation = '',
    required this.maxLevels,
    required this.creatorId,
    this.myLevel = 1,
    this.membersCount = 1,
    this.openTasks = 0,
    this.overdueTasks = 0,
    this.completedTasks = 0,
    this.failedTasks = 0,
    this.unreadAlerts = 0,
    required this.createdAt,
    required this.updatedAt,
  });

  int get totalTasks => openTasks + overdueTasks + completedTasks + failedTasks;

  factory MonitoringGroup.fromJson(Map<String, dynamic> json) {
    return MonitoringGroup(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      siteLocation: (json['site_location'] ?? '').toString(),
      maxLevels: (json['max_levels'] as num?)?.toInt() ?? 3,
      creatorId: (json['creator_id'] ?? '').toString(),
      myLevel: (json['my_level'] as num?)?.toInt() ?? 1,
      membersCount: (json['members_count'] as num?)?.toInt() ?? 1,
      openTasks: (json['open_tasks'] as num?)?.toInt() ?? 0,
      overdueTasks: (json['overdue_tasks'] as num?)?.toInt() ?? 0,
      completedTasks: (json['completed_tasks'] as num?)?.toInt() ?? 0,
      failedTasks: (json['failed_tasks'] as num?)?.toInt() ?? 0,
      unreadAlerts: (json['unread_alerts'] as num?)?.toInt() ?? 0,
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '').toString()) ??
              DateTime.now(),
      updatedAt:
          DateTime.tryParse((json['updated_at'] ?? '').toString()) ??
              DateTime.now(),
    );
  }
}

class GroupMember {
  final String id;
  final String groupId;
  final UserProfile user;
  final String? parentUserId;
  final int level;
  final String roleTitle;
  final int openTasks;
  final int completedTasks;
  final int overdueTasks;
  final DateTime createdAt;

  const GroupMember({
    required this.id,
    required this.groupId,
    required this.user,
    this.parentUserId,
    required this.level,
    this.roleTitle = '',
    this.openTasks = 0,
    this.completedTasks = 0,
    this.overdueTasks = 0,
    required this.createdAt,
  });

  factory GroupMember.fromJson(Map<String, dynamic> json) {
    final rawParent = json['parent_user_id']?.toString();
    return GroupMember(
      id: (json['id'] ?? '').toString(),
      groupId: (json['group_id'] ?? '').toString(),
      user: UserProfile.fromJson(
        (json['user'] as Map<String, dynamic>?) ?? const {},
      ),
      parentUserId:
          (rawParent == null || rawParent.isEmpty) ? null : rawParent,
      level: (json['level'] as num?)?.toInt() ?? 1,
      roleTitle: (json['role_title'] ?? '').toString(),
      openTasks: (json['open_tasks'] as num?)?.toInt() ?? 0,
      completedTasks: (json['completed_tasks'] as num?)?.toInt() ?? 0,
      overdueTasks: (json['overdue_tasks'] as num?)?.toInt() ?? 0,
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '').toString()) ??
              DateTime.now(),
    );
  }
}

class GroupTask {
  final String id;
  final String groupId;
  final String assigneeId;
  final String assignerId;
  final PostAuthor assignee;
  final PostAuthor assigner;
  final int assigneeLevel;
  final String title;
  final String description;
  final String priority;
  final String deadlineType;
  final int deadlineDays;
  final DateTime? dueAt;
  final String recurrence;
  final int recurrenceIntervalDays;
  final String status;
  final String completionNote;
  final String evidenceUrl;
  final DateTime? completedAt;
  final int cycleNumber;
  final DateTime createdAt;
  final DateTime updatedAt;

  const GroupTask({
    required this.id,
    required this.groupId,
    required this.assigneeId,
    required this.assignerId,
    required this.assignee,
    required this.assigner,
    this.assigneeLevel = 1,
    required this.title,
    this.description = '',
    this.priority = 'normal',
    this.deadlineType = 'relative',
    this.deadlineDays = 0,
    this.dueAt,
    this.recurrence = 'none',
    this.recurrenceIntervalDays = 0,
    this.status = 'pending',
    this.completionNote = '',
    this.evidenceUrl = '',
    this.completedAt,
    this.cycleNumber = 1,
    required this.createdAt,
    required this.updatedAt,
  });

  bool get isRecurring => recurrence != 'none' && recurrence.isNotEmpty;

  factory GroupTask.fromJson(Map<String, dynamic> json) {
    return GroupTask(
      id: (json['id'] ?? '').toString(),
      groupId: (json['group_id'] ?? '').toString(),
      assigneeId: (json['assignee_id'] ?? '').toString(),
      assignerId: (json['assigner_id'] ?? '').toString(),
      assignee: PostAuthor.fromJson(
        (json['assignee'] as Map<String, dynamic>?) ?? const {},
      ),
      assigner: PostAuthor.fromJson(
        (json['assigner'] as Map<String, dynamic>?) ?? const {},
      ),
      assigneeLevel: (json['assignee_level'] as num?)?.toInt() ?? 1,
      title: (json['title'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      priority: (json['priority'] ?? 'normal').toString(),
      deadlineType: (json['deadline_type'] ?? 'relative').toString(),
      deadlineDays: (json['deadline_days'] as num?)?.toInt() ?? 0,
      dueAt: json['due_at'] != null
          ? DateTime.tryParse(json['due_at'].toString())
          : null,
      recurrence: (json['recurrence'] ?? 'none').toString(),
      recurrenceIntervalDays:
          (json['recurrence_interval_days'] as num?)?.toInt() ?? 0,
      status: (json['status'] ?? 'pending').toString(),
      completionNote: (json['completion_note'] ?? '').toString(),
      evidenceUrl: (json['evidence_url'] ?? '').toString(),
      completedAt: json['completed_at'] != null
          ? DateTime.tryParse(json['completed_at'].toString())
          : null,
      cycleNumber: (json['cycle_number'] as num?)?.toInt() ?? 1,
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '').toString()) ??
              DateTime.now(),
      updatedAt:
          DateTime.tryParse((json['updated_at'] ?? '').toString()) ??
              DateTime.now(),
    );
  }
}

class GroupTaskLog {
  final String id;
  final String taskId;
  final String groupId;
  final PostAuthor actor;
  final String eventType;
  final String note;
  final String evidenceUrl;
  final int cycleNumber;
  final DateTime createdAt;

  const GroupTaskLog({
    required this.id,
    required this.taskId,
    required this.groupId,
    required this.actor,
    required this.eventType,
    this.note = '',
    this.evidenceUrl = '',
    this.cycleNumber = 1,
    required this.createdAt,
  });

  factory GroupTaskLog.fromJson(Map<String, dynamic> json) {
    return GroupTaskLog(
      id: (json['id'] ?? '').toString(),
      taskId: (json['task_id'] ?? '').toString(),
      groupId: (json['group_id'] ?? '').toString(),
      actor: PostAuthor.fromJson(
        (json['actor'] as Map<String, dynamic>?) ?? const {},
      ),
      eventType: (json['event_type'] ?? '').toString(),
      note: (json['note'] ?? '').toString(),
      evidenceUrl: (json['evidence_url'] ?? '').toString(),
      cycleNumber: (json['cycle_number'] as num?)?.toInt() ?? 1,
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '').toString()) ??
              DateTime.now(),
    );
  }
}

class GroupNotificationItem {
  final String id;
  final String groupId;
  final String? taskId;
  final String actorName;
  final String eventType;
  final String title;
  final String body;
  final bool isRead;
  final DateTime createdAt;

  const GroupNotificationItem({
    required this.id,
    required this.groupId,
    this.taskId,
    this.actorName = '',
    required this.eventType,
    required this.title,
    required this.body,
    this.isRead = false,
    required this.createdAt,
  });

  factory GroupNotificationItem.fromJson(Map<String, dynamic> json) {
    final tid = json['task_id']?.toString();
    return GroupNotificationItem(
      id: (json['id'] ?? '').toString(),
      groupId: (json['group_id'] ?? '').toString(),
      taskId: (tid == null || tid.isEmpty) ? null : tid,
      actorName: (json['actor_name'] ?? '').toString(),
      eventType: (json['event_type'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      body: (json['body'] ?? '').toString(),
      isRead: json['is_read'] == true,
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '').toString()) ??
              DateTime.now(),
    );
  }
}

class GroupDetailBundle {
  final MonitoringGroup group;
  final List<GroupMember> members;
  final List<GroupTask> tasks;
  final List<GroupNotificationItem> notifications;

  const GroupDetailBundle({
    required this.group,
    required this.members,
    required this.tasks,
    required this.notifications,
  });
}
