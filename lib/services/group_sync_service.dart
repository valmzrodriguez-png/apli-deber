import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/utils/group_code.dart';
import '../data/models/academic_task.dart';
import '../data/models/cat_style.dart';
import '../data/models/group_cat_comment.dart';
import '../data/models/group_chat_message.dart';
import '../data/models/group_member.dart';
import '../data/models/group_snapshot.dart';

enum GroupSyncFailure {
  unknown,
  groupMissing,
  memberMissing,
  taskMissing,
  unauthorized,
  network,
  server,
  validation,
}

class GroupSyncException implements Exception {
  const GroupSyncException(
    this.message, {
    this.statusCode,
    this.reason = GroupSyncFailure.unknown,
  });

  final String message;
  final int? statusCode;
  final GroupSyncFailure reason;

  @override
  String toString() => message;
}

/// Cliente del backend de grupos.
///
/// El servidor se configura una sola vez por dispositivo y puede cambiarse
/// desde la pantalla "Plan grupal" sin recompilar la app. Sin servidor, la app
/// mantiene un modo local explícito para pruebas en un mismo teléfono.
class GroupSyncService {
  GroupSyncService({String? baseUrl, String? apiKey, http.Client? client})
    : _baseUrl = _cleanBaseUrl(baseUrl ?? _environmentBaseUrl),
      _apiKey = (apiKey ?? _environmentApiKey).trim(),
      _client = client ?? http.Client();

  static const String defaultBaseUrl =
      'https://aplideber-grupos.valmzrodriguez.workers.dev';
  static const String _environmentBaseUrl = String.fromEnvironment(
    'APLIDEBER_API_URL',
    defaultValue: defaultBaseUrl,
  );
  static const String defaultApiKey = 'grupo2026';
  static const String _environmentApiKey = String.fromEnvironment(
    'APLIDEBER_API_KEY',
    defaultValue: defaultApiKey,
  );

  static String get environmentBaseUrl => _environmentBaseUrl;

  bool get usesEnvironmentBaseUrl =>
      _baseUrl.isNotEmpty && _baseUrl == _cleanBaseUrl(_environmentBaseUrl);
  static const String _baseUrlPreference = 'aplideber_group_api_url_v1';
  static const String _apiKeyPreference = 'aplideber_group_api_key_v1';
  static const String _localTasksPrefix = 'aplideber_group_tasks_v1_';
  static const String _localMembersPrefix = 'aplideber_group_members_v1_';
  static const String _localMessagesPrefix = 'aplideber_group_messages_v1_';

  final http.Client _client;
  String _baseUrl;
  String _apiKey;
  bool _initialized = false;
  bool _disposed = false;

  bool get isRemote => _baseUrl.isNotEmpty;

  String get baseUrl => _baseUrl;

  String get apiKey => _apiKey;

  bool get hasApiKey => _apiKey.isNotEmpty;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    if (preferences.containsKey(_baseUrlPreference)) {
      final String storedRawUrl =
          preferences.getString(_baseUrlPreference) ?? '';
      String storedUrl = _cleanBaseUrl(storedRawUrl);
      if (_isKnownWorkerUrl(storedRawUrl) &&
          storedRawUrl.trim() != defaultBaseUrl) {
        storedUrl = defaultBaseUrl;
        await preferences.setString(_baseUrlPreference, storedUrl);
      }
      _baseUrl = storedUrl.isEmpty
          ? _cleanBaseUrl(_environmentBaseUrl)
          : storedUrl;
    }
    if (preferences.containsKey(_apiKeyPreference)) {
      final String storedKey = (preferences.getString(_apiKeyPreference) ?? '')
          .trim();
      _apiKey = storedKey.isEmpty ? _environmentApiKey.trim() : storedKey;
    }
  }

  Future<void> configure({required String baseUrl, String apiKey = ''}) async {
    final String normalizedUrl = _cleanBaseUrl(baseUrl);
    final String normalizedKey = apiKey.trim();
    if (normalizedUrl.isNotEmpty && !isValidBaseUrl(normalizedUrl)) {
      throw const GroupSyncException(
        'Escribe una URL válida, por ejemplo https://tu-servidor.com',
        reason: GroupSyncFailure.validation,
      );
    }
    _initialized = true;
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    if (normalizedUrl.isEmpty) {
      await preferences.remove(_baseUrlPreference);
      _baseUrl = _cleanBaseUrl(_environmentBaseUrl);
    } else {
      await preferences.setString(_baseUrlPreference, normalizedUrl);
      _baseUrl = normalizedUrl;
    }
    if (normalizedKey.isEmpty) {
      await preferences.remove(_apiKeyPreference);
      _apiKey = _environmentApiKey.trim();
    } else {
      await preferences.setString(_apiKeyPreference, normalizedKey);
      _apiKey = normalizedKey;
    }
  }

  Future<void> testConnection({String? baseUrl, String? apiKey}) async {
    final String candidateUrl = _cleanBaseUrl(baseUrl ?? _baseUrl);
    if (candidateUrl.isEmpty || !isValidBaseUrl(candidateUrl)) {
      throw const GroupSyncException(
        'Escribe una URL válida, por ejemplo https://tu-servidor.com',
        reason: GroupSyncFailure.validation,
      );
    }
    await _send(
      'GET',
      '/health',
      baseUrl: candidateUrl,
      apiKey: (apiKey ?? _apiKey).trim(),
    );
  }

  static bool isValidBaseUrl(String value) {
    final Uri? uri = Uri.tryParse(_cleanBaseUrl(value));
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty &&
        uri.query.isEmpty &&
        uri.fragment.isEmpty;
  }

  String normalizeGroupCode(String value) => GroupCode.normalize(value);

  GroupMember _freshMember(GroupMember member) {
    final String id = member.id.trim();
    if (id.isEmpty) {
      throw const GroupSyncException('El miembro no tiene identidad.');
    }
    final String name = member.displayName.trim();
    final String catName = member.catName.trim();
    final List<GroupCatComment> comments = member.catComments
        .where((GroupCatComment comment) => comment.text.trim().isNotEmpty)
        .map(
          (GroupCatComment comment) => GroupCatComment(
            id: comment.id,
            memberId: comment.memberId.trim(),
            memberName: comment.memberName.trim().isEmpty
                ? 'Estudiante'
                : _limit(comment.memberName.trim(), 40),
            text: _limit(comment.text.trim(), 300),
            createdAt: comment.createdAt,
          ),
        )
        .toList();
    return GroupMember(
      id: id,
      name: name.isEmpty ? 'Estudiante' : _limit(name, 40),
      email: member.email.trim(),
      updatedAt: member.updatedAt,
      lastSeen: DateTime.now().toUtc(),
      catName: catName.isEmpty ? 'Gatito' : _limit(catName, 24),
      catStyleId: CatColorStyleInfo.fromId(member.catStyleId).id,
      catComments: comments,
      catColor: CatColorStyleInfo.fromId(member.catStyleId).id,
      catMessage: comments.isEmpty ? '' : comments.last.text,
    );
  }

  static String _limit(String value, int max) =>
      value.length > max ? value.substring(0, max) : value;

  Map<String, dynamic> _memberPayload(GroupMember member) {
    final Map<String, dynamic> payload = _freshMember(member).toJson()
      ..remove('catComments');
    return payload;
  }

  GroupSnapshot _parseSnapshot(Map<String, dynamic> json, String fallbackCode) {
    try {
      return GroupSnapshot.fromJson(json, fallbackCode: fallbackCode);
    } catch (error) {
      debugPrint('Snapshot de grupo incompatible: $error');
      throw const GroupSyncException(
        'El servidor devolvió datos de grupo incompatibles. '
        'Actualiza el backend e inténtalo de nuevo.',
        reason: GroupSyncFailure.validation,
      );
    }
  }

  Future<GroupSnapshot> syncGroup(String groupCode, GroupMember member) async {
    final String code = _requireCode(groupCode);
    final GroupMember payload = _freshMember(member);
    if (!isRemote) return _localSync(code, payload);

    final Map<String, dynamic> json = await _send(
      'POST',
      '/groups/$code/sync',
      body: <String, dynamic>{
        'member': _memberPayload(member),
        'actorId': payload.id,
      },
    );
    return _parseSnapshot(json, code);
  }

  Future<GroupSnapshot> createGroup(GroupMember member) async {
    if (!isRemote) {
      throw const GroupSyncException(
        'Configura un servidor para generar códigos únicos en línea.',
      );
    }
    final GroupMember payload = _freshMember(member);
    final Map<String, dynamic> json = await _send(
      'POST',
      '/groups',
      body: <String, dynamic>{
        'member': _memberPayload(payload),
        'actorId': payload.id,
      },
    );
    final GroupSnapshot snapshot = _parseSnapshot(json, '');
    final String code = normalizeGroupCode(snapshot.code);
    if (!GroupCode.isValid(code)) {
      throw const GroupSyncException(
        'El servidor devolvió un código de grupo inválido.',
        reason: GroupSyncFailure.server,
      );
    }
    return snapshot;
  }

  Future<GroupSnapshot> fetchSnapshot(String groupCode) async {
    final String code = _requireCode(groupCode);
    if (!isRemote) {
      return GroupSnapshot(
        code: code,
        revision: DateTime.now().millisecondsSinceEpoch,
        members: await _localMembers(code),
        tasks: await _localTasks(code),
        syncedAt: DateTime.now(),
        memberTtlSeconds: 180,
        messages: await _localMessages(code),
      );
    }
    final Map<String, dynamic> json = await _send(
      'GET',
      '/groups/$code/snapshot',
    );
    return _parseSnapshot(json, code);
  }

  Stream<int> groupRevisions(String groupCode) async* {
    final String code = _requireCode(groupCode);
    if (!isRemote) return;
    Duration retry = const Duration(seconds: 1);
    while (!_disposed) {
      try {
        final http.Request request = http.Request(
          'GET',
          _uri('/groups/$code/events'),
        );
        request.headers.addAll(_headers());
        request.headers['Accept'] = 'text/event-stream';
        final http.StreamedResponse response = await _client.send(request);
        if (response.statusCode == 401) {
          await response.stream.drain<List<int>>();
          throw const GroupSyncException(
            'El servidor rechazó la API key del grupo.',
            statusCode: 401,
            reason: GroupSyncFailure.unauthorized,
          );
        }
        if (response.statusCode == 404) {
          final String body = await response.stream.bytesToString();
          final String message = _errorMessageFromBody(body, 404);
          throw GroupSyncException(
            _notFoundMessage('/groups/$code/events', message),
            statusCode: 404,
            reason: _isMissingGroupMessage(message)
                ? GroupSyncFailure.groupMissing
                : GroupSyncFailure.server,
          );
        }
        if (response.statusCode < 200 || response.statusCode >= 300) {
          await response.stream.drain<List<int>>();
          throw GroupSyncException(
            'No se pudo abrir el canal del grupo (${response.statusCode}).',
            statusCode: response.statusCode,
            reason: response.statusCode == 401
                ? GroupSyncFailure.unauthorized
                : GroupSyncFailure.network,
          );
        }
        retry = const Duration(seconds: 1);
        String buffer = '';
        await for (final List<int> chunk in response.stream) {
          buffer += utf8.decode(chunk, allowMalformed: true);
          int newline = buffer.indexOf('\n');
          while (newline >= 0) {
            final String line = buffer.substring(0, newline).trimRight();
            buffer = buffer.substring(newline + 1);
            if (line.startsWith('data:')) {
              if (_disposed) return;
              final int? revision = _revisionFromEvent(line.substring(5));
              if (revision != null) yield revision;
            }
            newline = buffer.indexOf('\n');
          }
          if (buffer.length > 65536) buffer = '';
        }
      } catch (error) {
        debugPrint('Canal de eventos del grupo interrumpido: $error');
      }
      await Future<void>.delayed(retry);
      if (_disposed) return;
      final int next = retry.inSeconds * 2;
      retry = Duration(seconds: next > 30 ? 30 : next);
    }
  }

  int? _revisionFromEvent(String data) {
    try {
      final dynamic decoded = jsonDecode(data.trim());
      if (decoded is Map<dynamic, dynamic>) {
        return (decoded['revision'] as num?)?.toInt();
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<AcademicTask> upsertTask(String groupCode, AcademicTask task) async {
    final String code = _requireCode(groupCode);
    if (!task.isGroup) {
      throw const GroupSyncException(
        'Las tareas individuales nunca se envían al grupo.',
      );
    }
    if (!isRemote) {
      await _saveLocalTask(code, task);
      return task;
    }
    final Map<String, dynamic> json = await _send(
      'POST',
      '/groups/$code/tasks',
      body: <String, dynamic>{
        ...task.toJson(),
        'groupId': code,
        'scope': TaskScope.group.name,
      },
    );
    return AcademicTask.fromJson(json);
  }

  Future<void> deleteTask(String groupCode, String taskId) async {
    final String code = _requireCode(groupCode);
    if (!isRemote) {
      final List<AcademicTask> tasks = await _localTasks(code);
      tasks.removeWhere((AcademicTask task) => task.id == taskId);
      await _saveLocalTasks(code, tasks);
      return;
    }
    try {
      await _send('DELETE', '/groups/$code/tasks/$taskId');
    } on GroupSyncException catch (error) {
      if (error.statusCode == 404) return;
      rethrow;
    }
  }

  Future<void> leaveGroup(String groupCode, String memberId) async {
    final String code = _requireCode(groupCode);
    if (!isRemote) {
      final List<GroupMember> members = await _localMembers(code);
      members.removeWhere((GroupMember member) => member.id == memberId);
      await _saveLocalMembers(code, members);
      return;
    }
    try {
      final String encodedId = Uri.encodeComponent(memberId.trim());
      await _send(
        'DELETE',
        '/groups/$code/members/$encodedId?actorId=$encodedId',
      );
    } on GroupSyncException catch (error) {
      if (error.statusCode == 404) return;
      rethrow;
    }
  }

  Future<GroupChatMessage> sendMessage(
    String groupCode,
    GroupMember member,
    String text, {
    String? id,
    bool isCat = false,
  }) async {
    final String code = _requireCode(groupCode);
    final String clean = text.trim();
    if (clean.isEmpty) {
      throw const GroupSyncException('Escribe un mensaje antes de enviarlo.');
    }
    final GroupMember sender = _freshMember(member);
    final String generatedId =
        '${DateTime.now().microsecondsSinceEpoch}-${sender.id}';
    final String messageId = (id ?? generatedId).trim().isEmpty
        ? generatedId
        : (id ?? generatedId).trim();
    final GroupChatMessage message = GroupChatMessage(
      id: messageId,
      memberId: sender.id,
      memberName: sender.displayName,
      text: _limit(clean, 500),
      createdAt: DateTime.now().toUtc(),
      isCat: isCat,
      catColor: sender.remoteCatColor,
    );
    if (!isRemote) {
      await _saveLocalMessage(code, message);
      return message;
    }
    final Map<String, dynamic> chatBody = <String, dynamic>{
      ...message.toJson(),
      'senderId': sender.id,
      'senderName': sender.displayName,
      'catColor': sender.remoteCatColor,
      'catStyle': sender.remoteCatStyle,
      'actorId': sender.id,
    };
    late Map<String, dynamic> response;
    try {
      response = await _send('POST', '/groups/$code/chat', body: chatBody);
    } on GroupSyncException catch (error) {
      if (error.statusCode != 404) rethrow;
      response = await _send(
        'POST',
        '/groups/$code/messages',
        body: <String, dynamic>{
          'message': message.toJson(),
          'actorId': sender.id,
        },
      );
    }
    final Map<String, dynamic> payload = _payloadMap(response, 'message');
    if ((payload['id']?.toString() ?? '').isEmpty &&
        (payload['text']?.toString() ?? '').isEmpty) {
      throw const GroupSyncException(
        'El servidor no confirmó el mensaje enviado.',
        reason: GroupSyncFailure.server,
      );
    }
    return GroupChatMessage.fromJson(payload);
  }

  Future<List<GroupChatMessage>> fetchChat(String groupCode) async {
    final String code = _requireCode(groupCode);
    if (!isRemote) return _localMessages(code);
    late dynamic decoded;
    try {
      decoded = await _sendDynamic('GET', '/groups/$code/chat');
    } on GroupSyncException catch (error) {
      if (error.statusCode != 404) rethrow;
      decoded = await _sendDynamic('GET', '/groups/$code/messages');
    }
    final List<dynamic> raw = decoded is List<dynamic>
        ? decoded
        : decoded is Map<String, dynamic> &&
              decoded['messages'] is List<dynamic>
        ? decoded['messages'] as List<dynamic>
        : const <dynamic>[];
    return raw
        .whereType<Map<dynamic, dynamic>>()
        .map(
          (Map<dynamic, dynamic> item) =>
              GroupChatMessage.fromJson(Map<String, dynamic>.from(item)),
        )
        .where(
          (GroupChatMessage message) =>
              message.id.isNotEmpty && message.text.trim().isNotEmpty,
        )
        .toList()
      ..sort(
        (GroupChatMessage a, GroupChatMessage b) =>
            a.createdAt.compareTo(b.createdAt),
      );
  }

  /// Fija o desfija un mensaje para todo el grupo.
  Future<void> setMessagePinned(
    String groupCode,
    String actorId,
    String messageId,
    bool pinned,
  ) async {
    final String code = _requireCode(groupCode);
    if (!isRemote) {
      final List<GroupChatMessage> messages = await _localMessages(code);
      await _saveLocalMessages(
        code,
        messages
            .map(
              (GroupChatMessage item) =>
                  item.id == messageId ? item.copyWith(pinned: pinned) : item,
            )
            .toList(),
      );
      return;
    }
    await _messageChange('POST', code, messageId, <String, dynamic>{
      'actorId': actorId,
      'pinned': pinned,
    });
  }

  /// Elimina un mensaje del chat para todo el grupo.
  Future<void> deleteMessage(
    String groupCode,
    String actorId,
    String messageId,
  ) async {
    final String code = _requireCode(groupCode);
    if (!isRemote) {
      final List<GroupChatMessage> messages = await _localMessages(code);
      messages.removeWhere((GroupChatMessage item) => item.id == messageId);
      await _saveLocalMessages(code, messages);
      return;
    }
    try {
      await _messageChange('DELETE', code, messageId, <String, dynamic>{
        'actorId': actorId,
      });
    } on GroupSyncException catch (error) {
      // Ya no existe: el resultado es el mismo que eliminarlo.
      if (error.statusCode == 404 &&
          error.reason == GroupSyncFailure.validation) {
        return;
      }
      rethrow;
    }
  }

  Future<void> _messageChange(
    String method,
    String code,
    String messageId,
    Map<String, dynamic> body,
  ) async {
    final String actor = Uri.encodeComponent(body['actorId']?.toString() ?? '');
    try {
      await _send(
        method,
        '/groups/$code/messages/${Uri.encodeComponent(messageId)}'
        '?actorId=$actor',
        body: body,
      );
    } on GroupSyncException catch (error) {
      if (error.statusCode == 405 ||
          (error.statusCode == 404 &&
              error.reason == GroupSyncFailure.server)) {
        throw const GroupSyncException(
          'El servidor del grupo no permite fijar ni eliminar mensajes. '
          'Vuelve a desplegar el backend (server/cloudflare_worker.mjs).',
          statusCode: 405,
          reason: GroupSyncFailure.server,
        );
      }
      rethrow;
    }
  }

  Future<GroupMember> updateMemberCat(
    String groupCode,
    GroupMember member,
  ) async {
    final String code = _requireCode(groupCode);
    final GroupMember payload = _freshMember(member);
    if (!isRemote) {
      final List<GroupMember> members = await _localMembers(code);
      final int index = members.indexWhere(
        (GroupMember item) => item.id == payload.id,
      );
      if (index >= 0) {
        members[index] = payload;
      } else {
        members.add(payload);
      }
      await _saveLocalMembers(code, members);
      return payload;
    }
    final Map<String, dynamic> memberPayload = _memberPayload(payload);
    late Map<String, dynamic> memberJson;
    try {
      final Map<String, dynamic> response = await _send(
        'POST',
        '/groups/$code/members',
        body: <String, dynamic>{
          ...memberPayload,
          'member': memberPayload,
          'memberId': payload.id,
          'actorId': payload.id,
        },
      );
      memberJson = _payloadMap(response, 'member');
    } on GroupSyncException catch (error) {
      if (error.statusCode != 404) rethrow;
      final Map<String, dynamic> snapshotJson = await _send(
        'POST',
        '/groups/$code/sync',
        body: <String, dynamic>{'member': memberPayload, 'actorId': payload.id},
      );
      final GroupSnapshot snapshot = _parseSnapshot(snapshotJson, code);
      final GroupMember stored = snapshot.members.firstWhere(
        (GroupMember item) =>
            item.id.trim().toLowerCase() == payload.id.toLowerCase(),
        orElse: () => payload,
      );
      memberJson = stored.toJson();
    }
    memberJson.putIfAbsent('id', () => payload.id);
    memberJson.putIfAbsent(
      'catComments',
      () => payload.catComments
          .map((GroupCatComment comment) => comment.toJson())
          .toList(),
    );
    return GroupMember.fromJson(memberJson);
  }

  Future<GroupCatComment> addCatComment(
    String groupCode,
    GroupMember member,
    String ownerMemberId,
    String text, {
    String? id,
  }) async {
    final String code = _requireCode(groupCode);
    final String ownerId = ownerMemberId.trim();
    if (ownerId.isEmpty) {
      throw const GroupSyncException('El gato elegido ya no está disponible.');
    }
    final String clean = text.trim();
    if (clean.isEmpty) {
      throw const GroupSyncException(
        'Escribe un comentario antes de guardarlo.',
      );
    }
    final GroupMember sender = _freshMember(member);
    if (sender.id.trim().toLowerCase() != ownerId.toLowerCase()) {
      throw const GroupSyncException(
        'Solo puedes cambiar el comentario de tu propio gato.',
        reason: GroupSyncFailure.validation,
      );
    }
    final String generatedId =
        '${DateTime.now().microsecondsSinceEpoch}-${sender.id}';
    final String commentId = (id ?? generatedId).trim().isEmpty
        ? generatedId
        : (id ?? generatedId).trim();
    final GroupCatComment comment = GroupCatComment(
      id: commentId,
      memberId: sender.id,
      memberName: sender.displayName,
      text: _limit(clean, 300),
      createdAt: DateTime.now().toUtc(),
    );
    if (!isRemote) {
      final List<GroupMember> members = await _localMembers(code);
      final int index = members.indexWhere(
        (GroupMember item) =>
            item.id.trim().toLowerCase() == ownerId.toLowerCase(),
      );
      if (index < 0) {
        throw const GroupSyncException('Este miembro ya no está en el grupo.');
      }
      final GroupMember owner = members[index];
      members[index] = owner.copyWith(
        catComments: <GroupCatComment>[...owner.catComments, comment],
      );
      await _saveLocalMembers(code, members);
      return comment;
    }
    final GroupMember updated = sender.copyWith(
      catComments: <GroupCatComment>[...sender.catComments, comment],
      catMessage: comment.text,
    );
    try {
      final Map<String, dynamic> response = await _send(
        'POST',
        '/groups/$code/cats/${Uri.encodeComponent(ownerId)}/comments',
        body: <String, dynamic>{
          'comment': comment.toJson(),
          'actorId': sender.id,
        },
      );
      return GroupCatComment.fromJson(_payloadMap(response, 'comment'));
    } on GroupSyncException catch (error) {
      if (error.statusCode != 404 ||
          error.reason == GroupSyncFailure.memberMissing) {
        rethrow;
      }
      await _send(
        'POST',
        '/groups/$code/sync',
        body: <String, dynamic>{
          'member': _memberPayload(updated),
          'actorId': sender.id,
        },
      );
      return comment;
    }
  }

  Map<String, dynamic> _payloadMap(Map<String, dynamic> json, String key) {
    final Object? value = json[key];
    if (value is Map) return Map<String, dynamic>.from(value);
    return json;
  }

  String _notFoundMessage(String path, String serverMessage) {
    if (_isMissingChatMessage(path, serverMessage)) {
      return 'Ese mensaje ya no existe en el chat.';
    }
    if (_isMissingGroupMessage(serverMessage)) {
      if (path.contains('/cats/')) {
        return 'El gato de ese miembro ya no está disponible. '
            'Actualiza el grupo e inténtalo de nuevo.';
      }
      if (path.contains('/tasks/')) {
        return 'Esa tarea ya no está en el grupo.';
      }
      return 'El código de grupo no existe o ya no está disponible.';
    }
    if (serverMessage.toLowerCase().contains('ruta no encontrada')) {
      return 'La URL del servidor no es correcta o el backend no tiene '
          'los endpoints del grupo. Revisa la URL configurada.';
    }
    return serverMessage;
  }

  bool _isMissingChatMessage(String path, String message) =>
      path.contains('/messages/') && message.toLowerCase().contains('mensaje');

  bool _isMissingGroupMessage(String message) {
    final String lower = message.toLowerCase();
    if (lower.contains('ruta no encontrada')) return false;
    return lower.contains('no existe') ||
        lower.contains('no encontrad') ||
        lower.contains('not found');
  }

  Future<GroupSnapshot> _localSync(String code, GroupMember member) async {
    final List<GroupMember> members = await _localMembers(code);
    final int index = members.indexWhere(
      (GroupMember item) => item.id == member.id,
    );
    final GroupMember stored = GroupMember(
      id: member.id,
      name: member.name,
      email: member.email,
      updatedAt: member.updatedAt,
      lastSeen: member.lastSeen,
      catName: member.catName,
      catStyleId: member.catStyleId,
      catComments: member.catComments,
      catColor: member.catColor,
      catMessage: member.catMessage,
    );
    if (index >= 0) {
      members[index] = stored;
    } else {
      members.add(stored);
    }
    await _saveLocalMembers(code, members);
    return GroupSnapshot(
      code: code,
      revision: DateTime.now().millisecondsSinceEpoch,
      members: members,
      tasks: await _localTasks(code),
      syncedAt: DateTime.now(),
      messages: await _localMessages(code),
    );
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? baseUrl,
    String? apiKey,
  }) async {
    final dynamic decoded = await _sendDynamic(
      method,
      path,
      body: body,
      baseUrl: baseUrl,
      apiKey: apiKey,
    );
    if (decoded is Map<String, dynamic>) return decoded;
    throw const GroupSyncException(
      'El servidor devolvió una respuesta inesperada.',
      reason: GroupSyncFailure.validation,
    );
  }

  Future<dynamic> _sendDynamic(
    String method,
    String path, {
    Map<String, dynamic>? body,
    String? baseUrl,
    String? apiKey,
  }) async {
    final Uri uri = _uri(path, baseUrl: baseUrl);
    final Map<String, String> headers = _headers(apiKey: apiKey);
    try {
      late http.Response response;
      final String encodedBody = body == null ? '' : jsonEncode(body);
      switch (method) {
        case 'GET':
          response = await _client
              .get(uri, headers: headers)
              .timeout(const Duration(seconds: 12));
          break;
        case 'POST':
          response = await _client
              .post(uri, headers: headers, body: encodedBody)
              .timeout(const Duration(seconds: 12));
          break;
        case 'DELETE':
          response = await _client
              .delete(uri, headers: headers, body: encodedBody)
              .timeout(const Duration(seconds: 12));
          break;
        default:
          throw GroupSyncException('Método HTTP no soportado: $method');
      }

      if (response.statusCode == 401) {
        throw const GroupSyncException(
          'El servidor rechazó la API key del grupo.',
          statusCode: 401,
          reason: GroupSyncFailure.unauthorized,
        );
      }
      if (response.statusCode == 403) {
        throw GroupSyncException(
          _errorMessage(response),
          statusCode: 403,
          reason: GroupSyncFailure.unauthorized,
        );
      }
      if (response.statusCode == 404) {
        final String message = _errorMessage(response);
        throw GroupSyncException(
          _notFoundMessage(path, message),
          statusCode: 404,
          reason: _isMissingChatMessage(path, message)
              ? GroupSyncFailure.validation
              : _isMissingGroupMessage(message)
              ? (path.contains('/cats/') || path.contains('/tasks/')
                    ? GroupSyncFailure.memberMissing
                    : GroupSyncFailure.groupMissing)
              : GroupSyncFailure.server,
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw GroupSyncException(
          _errorMessage(response),
          statusCode: response.statusCode,
          reason: response.statusCode >= 400 && response.statusCode < 500
              ? GroupSyncFailure.validation
              : GroupSyncFailure.server,
        );
      }
      if (response.body.trim().isEmpty) return <String, dynamic>{};
      final dynamic decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map<dynamic, dynamic>) {
        return Map<String, dynamic>.from(decoded);
      }
      return decoded;
    } on GroupSyncException {
      rethrow;
    } on TimeoutException {
      throw const GroupSyncException(
        'El servidor de grupos tardó demasiado en responder.',
        reason: GroupSyncFailure.network,
      );
    } on FormatException {
      throw const GroupSyncException(
        'El servidor de grupos devolvió una respuesta no válida.',
        reason: GroupSyncFailure.validation,
      );
    } on TypeError catch (error) {
      debugPrint('Respuesta de grupo con tipos inesperados: $error');
      throw const GroupSyncException(
        'El servidor de grupos devolvió datos incompatibles.',
        reason: GroupSyncFailure.validation,
      );
    } catch (error) {
      debugPrint('Error de sincronización de grupo: $error');
      throw const GroupSyncException(
        'No se pudo conectar con el servidor de grupos. '
        'Revisa la URL, la red y que el backend esté encendido.',
        reason: GroupSyncFailure.network,
      );
    }
  }

  String _errorMessage(http.Response response) =>
      _errorMessageFromBody(response.body, response.statusCode);

  String _errorMessageFromBody(String body, int statusCode) {
    try {
      final dynamic decoded = jsonDecode(body);
      if (decoded is Map<dynamic, dynamic>) {
        final String message = (decoded['error'] as String? ?? '').trim();
        if (message.isNotEmpty) return message;
      }
    } catch (_) {
      // Se usa el mensaje genérico de abajo.
    }
    return 'El servidor de grupos respondió con estado $statusCode.';
  }

  Uri _uri(String path, {String? baseUrl}) {
    final String normalizedPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('${baseUrl ?? _baseUrl}$normalizedPath');
  }

  Map<String, String> _headers({String? apiKey}) {
    final String key = apiKey ?? _apiKey;
    return <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
      if (key.isNotEmpty) 'Authorization': 'Bearer $key',
    };
  }

  String _requireCode(String value) {
    final String code = normalizeGroupCode(value);
    if (!GroupCode.isValid(code)) {
      throw const GroupSyncException(
        'El código debe tener entre 4 y 12 letras o números.',
        reason: GroupSyncFailure.validation,
      );
    }
    return code;
  }

  static String _cleanBaseUrl(String value) {
    String result = value.trim();
    if (result.isEmpty) return '';
    final bool hadScheme = result.contains('://');
    if (!hadScheme) {
      final String lower = result.toLowerCase();
      final bool isLocalHost = RegExp(
        r'^(localhost|127\.0\.0\.1|\[::1\])(?:[:/]|$)',
      ).hasMatch(lower);
      result = '${isLocalHost ? 'http' : 'https'}://$result';
    }
    final Uri? uri = Uri.tryParse(result);
    if (uri == null || uri.host.isEmpty) {
      return result.replaceAll(RegExp(r'/+$'), '');
    }
    final String scheme = uri.scheme.toLowerCase();
    if (hadScheme && scheme != 'http' && scheme != 'https') {
      return result.replaceAll(RegExp(r'/+$'), '');
    }
    if (_isKnownWorkerUrl(result)) return defaultBaseUrl;
    final bool usesDefaultPort =
        uri.port == 0 ||
        (scheme == 'http' && uri.port == 80) ||
        (scheme == 'https' && uri.port == 443);
    final String authority = usesDefaultPort
        ? uri.host
        : '${uri.host}:${uri.port}';
    return '$scheme://$authority';
  }

  static bool _isKnownWorkerUrl(String value) {
    final String candidate = value.contains('://')
        ? value
        : 'https://${value.trim()}';
    final String host = (Uri.tryParse(candidate)?.host ?? '').toLowerCase();
    return host.contains('aplideber-grupos');
  }

  Future<List<AcademicTask>> _localTasks(String code) async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    final String? raw = preferences.getString('$_localTasksPrefix$code');
    if (raw == null || raw.isEmpty) return <AcademicTask>[];
    try {
      final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (Map<dynamic, dynamic> item) =>
                AcademicTask.fromJson(Map<String, dynamic>.from(item)),
          )
          .where((AcademicTask task) => task.id.isNotEmpty)
          .toList();
    } catch (_) {
      return <AcademicTask>[];
    }
  }

  Future<void> _saveLocalTask(String code, AcademicTask task) async {
    final List<AcademicTask> tasks = await _localTasks(code);
    final int index = tasks.indexWhere(
      (AcademicTask item) => item.id == task.id,
    );
    if (index >= 0) {
      tasks[index] = task;
    } else {
      tasks.add(task);
    }
    await _saveLocalTasks(code, tasks);
  }

  Future<void> _saveLocalTasks(String code, List<AcademicTask> tasks) async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      '$_localTasksPrefix$code',
      jsonEncode(tasks.map((AcademicTask task) => task.toJson()).toList()),
    );
  }

  Future<List<GroupChatMessage>> _localMessages(String code) async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    final String? raw = preferences.getString('$_localMessagesPrefix$code');
    if (raw == null || raw.isEmpty) return <GroupChatMessage>[];
    try {
      final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (Map<dynamic, dynamic> item) =>
                GroupChatMessage.fromJson(Map<String, dynamic>.from(item)),
          )
          .where(
            (GroupChatMessage message) =>
                message.id.isNotEmpty && message.text.trim().isNotEmpty,
          )
          .toList();
    } catch (_) {
      return <GroupChatMessage>[];
    }
  }

  Future<void> _saveLocalMessage(String code, GroupChatMessage message) async {
    final List<GroupChatMessage> messages = await _localMessages(code);
    messages.add(message);
    await _saveLocalMessages(code, messages);
  }

  Future<void> _saveLocalMessages(
    String code,
    List<GroupChatMessage> messages,
  ) async {
    final List<GroupChatMessage> trimmed = messages.length > 200
        ? messages.sublist(messages.length - 200)
        : messages;
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      '$_localMessagesPrefix$code',
      jsonEncode(
        trimmed.map((GroupChatMessage item) => item.toJson()).toList(),
      ),
    );
  }

  Future<List<GroupMember>> _localMembers(String code) async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    final String? raw = preferences.getString('$_localMembersPrefix$code');
    if (raw == null || raw.isEmpty) return <GroupMember>[];
    try {
      final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (Map<dynamic, dynamic> item) =>
                GroupMember.fromJson(Map<String, dynamic>.from(item)),
          )
          .where((GroupMember member) => member.id.isNotEmpty)
          .toList();
    } catch (_) {
      return <GroupMember>[];
    }
  }

  Future<void> _saveLocalMembers(String code, List<GroupMember> members) async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      '$_localMembersPrefix$code',
      jsonEncode(members.map((GroupMember member) => member.toJson()).toList()),
    );
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _client.close();
  }
}
