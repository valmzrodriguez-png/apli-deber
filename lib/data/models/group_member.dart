import 'cat_style.dart';
import 'group_cat_comment.dart';

class GroupMember {
  const GroupMember({
    required this.id,
    required this.name,
    required this.email,
    required this.updatedAt,
    DateTime? lastSeen,
    this.catName = 'Gatito',
    this.catStyleId = 'black',
    this.catComments = const <GroupCatComment>[],
  }) : lastSeen = lastSeen ?? updatedAt;

  final String id;
  final String name;
  final String email;
  final DateTime updatedAt;
  final DateTime lastSeen;
  final String catName;
  final String catStyleId;
  final List<GroupCatComment> catComments;

  CatColorStyle get catStyle => CatColorStyleInfo.fromId(catStyleId);

  String get displayName {
    final String trimmed = name.trim();
    if (trimmed.isNotEmpty) return trimmed;
    final String mail = email.trim();
    if (mail.isEmpty) return 'Estudiante';
    return mail.split('@').first;
  }

  String get initials {
    final String label = displayName.trim();
    if (label.isEmpty) return 'A';
    final List<String> parts = label.split(RegExp(r'\s+'));
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  String get displayCatName {
    final String trimmed = catName.trim();
    return trimmed.isEmpty ? 'Gatito' : trimmed;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'email': email,
    'updatedAt': updatedAt.toIso8601String(),
    'lastSeen': lastSeen.toIso8601String(),
    'catName': catName,
    'catStyleId': catStyleId,
    'catComments': catComments
        .map((GroupCatComment comment) => comment.toJson())
        .toList(),
  };

  factory GroupMember.fromJson(Map<String, dynamic> json) {
    final DateTime updatedAt =
        DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
        DateTime.now();
    final List<dynamic> rawComments =
        json['catComments'] is List<dynamic>
        ? json['catComments'] as List<dynamic>
        : const <dynamic>[];
    return GroupMember(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      email: json['email'] as String? ?? '',
      updatedAt: updatedAt,
      lastSeen:
          DateTime.tryParse(json['lastSeen'] as String? ?? '') ?? updatedAt,
      catName: json['catName'] as String? ?? 'Gatito',
      catStyleId: CatColorStyleInfo.fromId(json['catStyleId'] as String?).id,
      catComments: rawComments
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (Map<dynamic, dynamic> item) => GroupCatComment.fromJson(
              Map<String, dynamic>.from(item),
            ),
          )
          .where((GroupCatComment comment) => comment.text.trim().isNotEmpty)
          .toList(),
    );
  }

  GroupMember copyWith({
    String? id,
    String? name,
    String? email,
    DateTime? updatedAt,
    DateTime? lastSeen,
    String? catName,
    String? catStyleId,
    List<GroupCatComment>? catComments,
  }) {
    return GroupMember(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      updatedAt: updatedAt ?? this.updatedAt,
      lastSeen: lastSeen ?? this.lastSeen,
      catName: catName ?? this.catName,
      catStyleId: catStyleId ?? this.catStyleId,
      catComments: catComments ?? this.catComments,
    );
  }
}
