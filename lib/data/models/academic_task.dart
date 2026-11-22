enum TaskScope { individual, group }

extension TaskScopeLabel on TaskScope {
  String get label => this == TaskScope.group ? 'Grupal' : 'Individual';

  bool get isGroup => this == TaskScope.group;

  static TaskScope fromName(String? name) {
    return TaskScope.values.firstWhere(
      (TaskScope scope) => scope.name == name,
      orElse: () => TaskScope.individual,
    );
  }
}

int _readNotificationId(Map<String, dynamic> json) {
  final int stored = (json['notificationId'] as num?)?.toInt() ?? 0;
  if (stored > 0) return stored;
  final String id = (json['id'] as String? ?? '').trim();
  if (id.isEmpty) return 0;
  int hash = 0x811c9dc5;
  for (final int codeUnit in id.codeUnits) {
    hash = ((hash ^ codeUnit) * 0x01000193) & 0xffffffff;
  }
  final int generated = hash & 0x7fffffff;
  return generated == 0 ? 1 : generated;
}

class AcademicTask {
  const AcademicTask({
    required this.id,
    required this.title,
    required this.description,
    required this.subjectId,
    required this.dueAt,
    required this.isCompleted,
    required this.completedAt,
    required this.reminderMinutesBefore,
    required this.notificationId,
    required this.createdAt,
    this.scope = TaskScope.individual,
    this.ownerId = '',
    this.ownerName = 'Yo',
    this.groupId,
    this.isImportant = false,
    this.alarmEnabled = false,
    this.reminderMessage,
    this.completedBy = const <String>[],
  });

  final String id;
  final String title;
  final String description;
  final String subjectId;
  final DateTime dueAt;
  final bool isCompleted;
  final DateTime? completedAt;
  final int reminderMinutesBefore;
  final int notificationId;
  final DateTime createdAt;
  final TaskScope scope;
  final String ownerId;
  final String ownerName;
  final String? groupId;
  final bool isImportant;
  final bool alarmEnabled;
  final String? reminderMessage;
  final List<String> completedBy;

  bool get isGroup => scope == TaskScope.group;

  bool get isOverdue => !isCompleted && dueAt.isBefore(DateTime.now());

  bool get isDueToday {
    final DateTime now = DateTime.now();
    return dueAt.year == now.year &&
        dueAt.month == now.month &&
        dueAt.day == now.day;
  }

  DateTime get reminderDate =>
      dueAt.subtract(Duration(minutes: reminderMinutesBefore));

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'description': description,
      'subjectId': subjectId,
      'dueAt': dueAt.toIso8601String(),
      'isCompleted': isCompleted,
      'completedAt': completedAt?.toIso8601String(),
      'reminderMinutesBefore': reminderMinutesBefore,
      'notificationId': notificationId,
      'createdAt': createdAt.toIso8601String(),
      'scope': scope.name,
      'ownerId': ownerId,
      'ownerName': ownerName,
      'groupId': groupId,
      'isImportant': isImportant,
      'alarmEnabled': alarmEnabled,
      'reminderMessage': reminderMessage,
      'completedBy': completedBy,
    };
  }

  factory AcademicTask.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawCompletedBy =
        json['completedBy'] is List<dynamic>
        ? json['completedBy'] as List<dynamic>
        : const <dynamic>[];
    return AcademicTask(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'Tarea',
      description: json['description'] as String? ?? '',
      subjectId: json['subjectId'] as String? ?? '',
      dueAt:
          DateTime.tryParse(json['dueAt'] as String? ?? '') ?? DateTime.now(),
      isCompleted: json['isCompleted'] as bool? ?? false,
      completedAt: DateTime.tryParse(json['completedAt'] as String? ?? ''),
      reminderMinutesBefore:
          (json['reminderMinutesBefore'] as num?)?.toInt() ?? 30,
      notificationId: _readNotificationId(json),
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      scope: TaskScopeLabel.fromName(json['scope'] as String?),
      ownerId: json['ownerId'] as String? ?? '',
      ownerName: json['ownerName'] as String? ?? 'Yo',
      groupId: json['groupId'] as String?,
      isImportant: json['isImportant'] as bool? ?? false,
      alarmEnabled: json['alarmEnabled'] as bool? ?? false,
      reminderMessage: json['reminderMessage'] as String?,
      completedBy: rawCompletedBy
          .map((dynamic item) => item.toString().trim())
          .where((String id) => id.isNotEmpty)
          .toList(),
    );
  }

  AcademicTask copyWith({
    String? title,
    String? description,
    String? subjectId,
    DateTime? dueAt,
    bool? isCompleted,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    int? reminderMinutesBefore,
    int? notificationId,
    TaskScope? scope,
    String? ownerId,
    String? ownerName,
    String? groupId,
    bool clearGroupId = false,
    bool? isImportant,
    bool? alarmEnabled,
    String? reminderMessage,
    bool clearReminderMessage = false,
    List<String>? completedBy,
  }) {
    return AcademicTask(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      subjectId: subjectId ?? this.subjectId,
      dueAt: dueAt ?? this.dueAt,
      isCompleted: isCompleted ?? this.isCompleted,
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
      reminderMinutesBefore:
          reminderMinutesBefore ?? this.reminderMinutesBefore,
      notificationId: notificationId ?? this.notificationId,
      createdAt: createdAt,
      scope: scope ?? this.scope,
      ownerId: ownerId ?? this.ownerId,
      ownerName: ownerName ?? this.ownerName,
      groupId: clearGroupId ? null : (groupId ?? this.groupId),
      isImportant: isImportant ?? this.isImportant,
      alarmEnabled: alarmEnabled ?? this.alarmEnabled,
        reminderMessage: clearReminderMessage
            ? null
            : (reminderMessage ?? this.reminderMessage),
        completedBy: completedBy ?? this.completedBy,
    );
  }
}
