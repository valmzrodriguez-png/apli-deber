class GroupChatMessage {
  const GroupChatMessage({
    required this.id,
    required this.memberId,
    required this.memberName,
    required this.text,
    required this.createdAt,
    this.isCat = false,
  });

  final String id;
  final String memberId;
  final String memberName;
  final String text;
  final DateTime createdAt;
  final bool isCat;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'memberId': memberId,
    'memberName': memberName,
    'text': text,
    'createdAt': createdAt.toIso8601String(),
    'isCat': isCat,
  };

  factory GroupChatMessage.fromJson(Map<String, dynamic> json) {
    return GroupChatMessage(
      id: json['id'] as String? ?? '',
      memberId: json['memberId'] as String? ?? '',
      memberName: json['memberName'] as String? ?? 'Estudiante',
      text: json['text'] as String? ?? '',
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      isCat: json['isCat'] == true || json['isCat'] == 'true',
    );
  }
}
