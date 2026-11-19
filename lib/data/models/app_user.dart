class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    this.groupCode,
    this.groupMode = false,
  });

  final String id;
  final String name;
  final String email;
  final String? groupCode;
  final bool groupMode;

  String get displayName {
    final String trimmedName = name.trim();
    if (trimmedName.isNotEmpty) return trimmedName;
    final String trimmedEmail = email.trim();
    if (trimmedEmail.isEmpty) return 'Estudiante';
    return trimmedEmail.split('@').first;
  }

  String get initials {
    final String label = displayName.trim();
    if (label.isEmpty) return 'A';
    final List<String> parts = label.split(RegExp(r'\s+'));
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'email': email,
      'groupCode': groupCode,
      'groupMode': groupMode,
    };
  }

  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      email: json['email'] as String? ?? '',
      groupCode: json['groupCode'] as String?,
      groupMode: json['groupMode'] as bool? ?? false,
    );
  }

  AppUser copyWith({
    String? id,
    String? name,
    String? email,
    String? groupCode,
    bool clearGroupCode = false,
    bool? groupMode,
  }) {
    return AppUser(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      groupCode: clearGroupCode ? null : (groupCode ?? this.groupCode),
      groupMode: groupMode ?? this.groupMode,
    );
  }
}
