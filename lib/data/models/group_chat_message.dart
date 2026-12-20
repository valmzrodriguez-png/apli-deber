class GroupChatMessage {
  const GroupChatMessage({
    required this.id,
    required this.memberId,
    required this.memberName,
    required this.text,
    required this.createdAt,
    this.isCat = false,
    this.catColor = '',
  });

  final String id;
  final String memberId;
  final String memberName;
  final String text;
  final DateTime createdAt;
  final bool isCat;
  final String catColor;

  String get senderId => memberId;

  String get senderName => memberName;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'senderId': memberId,
    'senderName': memberName,
    'catColor': catColor,
    'memberId': memberId,
    'memberName': memberName,
    'text': text,
    'createdAt': createdAt.toIso8601String(),
    'isCat': isCat,
  };

  factory GroupChatMessage.fromJson(Map<String, dynamic> json) {
    final String id = json['id']?.toString() ?? '';
    final String senderId =
        (json['senderId'] ?? json['memberId'] ?? json['actorId'] ?? '')
            .toString();
    final String senderName =
        (json['senderName'] ?? json['memberName'] ?? 'Estudiante').toString();
    final String text = json['text']?.toString() ?? '';
    final String catColor =
        (json['catColor'] ?? json['catStyle'] ?? '').toString();
    final Object? createdAt = json['createdAt'];
    return GroupChatMessage(
      id: id,
      memberId: senderId,
      memberName: senderName.isEmpty ? 'Estudiante' : senderName,
      text: text,
      createdAt:
          DateTime.tryParse(createdAt?.toString() ?? '') ?? DateTime.now(),
      isCat: json['isCat'] == true || json['isCat'] == 'true',
      catColor: catColor,
    );
  }
}
