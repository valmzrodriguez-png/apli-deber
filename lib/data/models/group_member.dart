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
    this.catColor = '',
    this.catMessage = '',
  }) : lastSeen = lastSeen ?? updatedAt;

  final String id;
  final String name;
  final String email;
  final DateTime updatedAt;
  final DateTime lastSeen;
  final String catName;
  final String catStyleId;
  final List<GroupCatComment> catComments;
  final String catColor;
  final String catMessage;

  CatColorStyle get catStyle => CatColorStyleInfo.fromId(catStyleId);

  String get remoteCatColor {
    final String value = catColor.trim();
    return value.isEmpty ? catStyleId : value;
  }

  String get remoteCatStyle {
    final String value = catName.trim();
    return value.isEmpty ? remoteCatColor : value;
  }

  String get remoteCatMessage {
    final String value = catMessage.trim();
    if (value.isNotEmpty) return value;
    if (catComments.isEmpty) return '';
    return catComments.last.text.trim();
  }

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
    'catColor': remoteCatColor,
    'catStyle': remoteCatStyle,
    'catMessage': remoteCatMessage,
    'catComments': catComments
        .map((GroupCatComment comment) => comment.toJson())
        .toList(),
  };

  factory GroupMember.fromJson(Map<String, dynamic> json) {
    final String rawId = json['id']?.toString() ?? '';
    final String rawName = json['name']?.toString() ?? '';
    final String rawEmail = json['email']?.toString() ?? '';
    final DateTime updatedAt =
        DateTime.tryParse(json['updatedAt']?.toString() ?? '') ??
        DateTime.now();
    final List<dynamic> rawComments =
        json['catComments'] is List<dynamic>
        ? json['catComments'] as List<dynamic>
        : const <dynamic>[];
    final String rawCatColor = (json['catColor'] ?? json['catStyleId'] ?? '')
        .toString()
        .trim();
    final String rawCatStyle = (json['catStyle'] ?? '').toString().trim();
    final String rawCatName = (json['catName'] ?? '').toString().trim();
    final String rawCatMessage = (json['catMessage'] ?? '').toString().trim();
    final String styleSource = rawCatColor.isNotEmpty ? rawCatColor : rawCatStyle;
    final String catStyleId = _isKnownStyle(styleSource)
        ? styleSource.toLowerCase()
        : CatColorStyle.black.id;
    final String catName =
        rawCatName.isNotEmpty
            ? rawCatName
            : (_isKnownStyle(rawCatStyle) ? '' : rawCatStyle);
    List<GroupCatComment> comments = rawComments
        .whereType<Map<dynamic, dynamic>>()
        .map(
          (Map<dynamic, dynamic> item) => GroupCatComment.fromJson(
            Map<String, dynamic>.from(item),
          ),
        )
        .where((GroupCatComment comment) => comment.text.trim().isNotEmpty)
        .toList();
    if (comments.isEmpty && rawCatMessage.isNotEmpty) {
      final String memberName = rawName.isNotEmpty
          ? rawName
          : (rawEmail.isEmpty ? 'Estudiante' : rawEmail.split('@').first);
      comments = <GroupCatComment>[
        GroupCatComment(
          id: 'cat-message-$rawId',
          memberId: rawId,
          memberName: memberName,
          text: rawCatMessage,
          createdAt: updatedAt,
        ),
      ];
    }
    return GroupMember(
      id: rawId,
      name: rawName,
      email: rawEmail,
      updatedAt: updatedAt,
      lastSeen:
          DateTime.tryParse(json['lastSeen']?.toString() ?? '') ?? updatedAt,
      catName: catName.isEmpty ? 'Gatito' : catName,
      catStyleId: catStyleId,
      catComments: comments,
      catColor: rawCatColor.isNotEmpty ? rawCatColor.toLowerCase() : '',
      catMessage: rawCatMessage,
    );
  }

  static bool _isKnownStyle(String value) {
    final String normalized = value.trim().toLowerCase();
    return CatColorStyle.values.any(
      (CatColorStyle style) => style.id == normalized,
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
    String? catColor,
    String? catMessage,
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
      catColor: catColor ?? this.catColor,
      catMessage: catMessage ?? this.catMessage,
    );
  }
}
