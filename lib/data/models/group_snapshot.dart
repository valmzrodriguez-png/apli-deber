import 'academic_task.dart';
import 'group_chat_message.dart';
import 'group_member.dart';

class GroupSnapshot {
  const GroupSnapshot({
    required this.code,
    required this.revision,
    required this.members,
    required this.tasks,
    required this.syncedAt,
    this.memberTtlSeconds = 180,
    this.messages = const <GroupChatMessage>[],
  });

  final String code;
  final int revision;
  final List<GroupMember> members;
  final List<AcademicTask> tasks;
  final DateTime syncedAt;
  final int memberTtlSeconds;
  final List<GroupChatMessage> messages;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'code': code,
    'revision': revision,
    'serverTime': syncedAt.toIso8601String(),
    'memberTtlSeconds': memberTtlSeconds,
    'members': members.map((GroupMember member) => member.toJson()).toList(),
    'tasks': tasks.map((AcademicTask task) => task.toJson()).toList(),
    'messages': messages
        .map((GroupChatMessage message) => message.toJson())
        .toList(),
  };

  factory GroupSnapshot.fromJson(
    Map<String, dynamic> json, {
    required String fallbackCode,
  }) {
    final List<dynamic> rawMembers =
        json['members'] as List<dynamic>? ?? const <dynamic>[];
    final List<dynamic> rawTasks =
        json['tasks'] as List<dynamic>? ?? const <dynamic>[];
    final List<dynamic> rawMessages =
        json['messages'] is List<dynamic>
        ? json['messages'] as List<dynamic>
        : const <dynamic>[];
    return GroupSnapshot(
      code: (json['code'] as String?)?.trim().toUpperCase() ?? fallbackCode,
      revision: (json['revision'] as num?)?.toInt() ?? 0,
      members: rawMembers
          .map(
            (dynamic item) => GroupMember.fromJson(
              Map<String, dynamic>.from(item as Map<dynamic, dynamic>),
            ),
          )
          .where((GroupMember member) => member.id.isNotEmpty)
          .toList(),
      tasks: rawTasks
          .map(
            (dynamic item) => AcademicTask.fromJson(
              Map<String, dynamic>.from(item as Map<dynamic, dynamic>),
            ),
          )
          .where((AcademicTask task) => task.id.isNotEmpty && task.isGroup)
          .toList(),
      syncedAt:
          DateTime.tryParse(json['serverTime'] as String? ?? '') ??
          DateTime.now(),
      memberTtlSeconds: (json['memberTtlSeconds'] as num?)?.toInt() ?? 180,
      messages: rawMessages
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (Map<dynamic, dynamic> item) =>
                GroupChatMessage.fromJson(Map<String, dynamic>.from(item)),
          )
          .where(
            (GroupChatMessage message) =>
                message.id.isNotEmpty && message.text.trim().isNotEmpty,
          )
          .toList(),
    );
  }
}
