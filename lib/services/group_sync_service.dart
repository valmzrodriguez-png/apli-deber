import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models/academic_task.dart';
import '../data/models/cat_style.dart';
import '../data/models/group_cat_comment.dart';
import '../data/models/group_chat_message.dart';
import '../data/models/group_member.dart';
import '../data/models/group_snapshot.dart';

class GroupSyncException implements Exception {
  const GroupSyncException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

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

  static const String _environmentBaseUrl = String.fromEnvironment(
    'APLIDEBER_API_URL',
  );
  static const String _environmentApiKey = String.fromEnvironment(
    'APLIDEBER_API_KEY',
  );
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
      _baseUrl = _cleanBaseUrl(preferences.getString(_baseUrlPreference) ?? '');
    }
    if (preferences.containsKey(_apiKeyPreference)) {
      _apiKey = (preferences.getString(_apiKeyPreference) ?? '').trim();
    }
  }

  Future<void> configure({required String baseUrl, String apiKey = ''}) async {
    final String normalizedUrl = _cleanBaseUrl(baseUrl);
    if (normalizedUrl.isNotEmpty && !isValidBaseUrl(normalizedUrl)) {
      throw const GroupSyncException(
        'Escribe una URL válida, por ejemplo https://tu-servidor.com',
      );
    }
    _baseUrl = normalizedUrl;
    _apiKey = apiKey.trim();
    _initialized = true;
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    await preferences.setString(_baseUrlPreference, _baseUrl);
    await preferences.setString(_apiKeyPreference, _apiKey);
  }

  static bool isValidBaseUrl(String value) {
    final Uri? uri = Uri.tryParse(_cleanBaseUrl(value));
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty &&
        uri.query.isEmpty &&
        uri.fragment.isEmpty;
  }

  String normalizeGroupCode(String value) =>
      value.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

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
    );
  }

  static String _limit(String value, int max) =>
      value.length > max ? value.substring(0, max) : value;

  Future<GroupSnapshot> syncGroup(String groupCode, GroupMember member) async {
    final String code = _requireCode(groupCode);
    final GroupMember payload = _freshMember(member);
    if (!isRemote) return _localSync(code, payload);

    final Map<String, dynamic> json = await _send(
      'POST',
      '/groups/$code/sync',
      body: <String, dynamic>{'member': payload.toJson()},
    );
    return GroupSnapshot.fromJson(json, fallbackCode: code);
  }

  Future<GroupSnapshot> createGroup(GroupMember member) async {
    if (!isRemote) {
      throw const GroupSyncException(
        'Configura un servidor para generar códigos únicos en línea.',
      );
    }
    final Map<String, dynamic> json = await _send(
      'POST',
      '/groups',
      body: <String, dynamic>{'member': _freshMember(member).toJson()},
    );
    final GroupSnapshot snapshot = GroupSnapshot.fromJson(
      json,
      fallbackCode: '',
    );
    final String code = normalizeGroupCode(snapshot.code);
    if (code.length < 4 || code.length > 12) {
      throw const GroupSyncException(
        'El servidor devolvió un código de grupo inválido.',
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
        messages: await _localMessages(code),
      );
    }
    final Map<String, dynamic> json = await _send(
      'GET',
      '/groups/$code/snapshot',
    );
    return GroupSnapshot.fromJson(json, fallbackCode: code);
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
        request.headers.addAll(_headers);
        request.headers['Accept'] = 'text/event-stream';
        final http.StreamedResponse response = await _client.send(request);
        if (response.statusCode == 401) {
          await response.stream.drain<List<int>>();
          throw const GroupSyncException(
            'El servidor rechazó la API key del grupo.',
            statusCode: 401,
          );
        }
        if (response.statusCode == 404) {
          await response.stream.drain<List<int>>();
          throw const GroupSyncException(
            'El código de grupo no existe o ya no está disponible.',
            statusCode: 404,
          );
        }
        if (response.statusCode < 200 || response.statusCode >= 300) {
          await response.stream.drain<List<int>>();
          throw GroupSyncException(
            'No se pudo abrir el canal del grupo (${response.statusCode}).',
            statusCode: response.statusCode,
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
      await _send('DELETE', '/groups/$code/members/$memberId');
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
    );
    if (!isRemote) {
      await _saveLocalMessage(code, message);
      return message;
    }
    final Map<String, dynamic> response = await _send(
      'POST',
      '/groups/$code/messages',
      body: <String, dynamic>{'message': message.toJson()},
    );
    return GroupChatMessage.fromJson(_payloadMap(response, 'message'));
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
    final Map<String, dynamic> response = await _send(
      'POST',
      '/groups/$code/members',
      body: payload.toJson(),
    );
    return GroupMember.fromJson(_payloadMap(response, 'member'));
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
      throw const GroupSyncException('Escribe un comentario antes de guardarlo.');
    }
    final GroupMember sender = _freshMember(member);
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
        throw const GroupSyncException(
          'Este miembro ya no está en el grupo.',
        );
      }
      final GroupMember owner = members[index];
      members[index] = owner.copyWith(
        catComments: <GroupCatComment>[...owner.catComments, comment],
      );
      await _saveLocalMembers(code, members);
      return comment;
    }
    final Map<String, dynamic> response = await _send(
      'POST',
      '/groups/$code/cats/${Uri.encodeComponent(ownerId)}/comments',
      body: <String, dynamic>{'comment': comment.toJson()},
    );
    return GroupCatComment.fromJson(_payloadMap(response, 'comment'));
  }

  Map<String, dynamic> _payloadMap(Map<String, dynamic> json, String key) {
    final Object? value = json[key];
    if (value is Map) return Map<String, dynamic>.from(value);
    return json;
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
  }) async {
    final Uri uri = _uri(path);
    try {
      late http.Response response;
      final String encodedBody = body == null ? '' : jsonEncode(body);
      switch (method) {
        case 'GET':
          response = await _client
              .get(uri, headers: _headers)
              .timeout(const Duration(seconds: 12));
          break;
        case 'POST':
          response = await _client
              .post(uri, headers: _headers, body: encodedBody)
              .timeout(const Duration(seconds: 12));
          break;
        case 'DELETE':
          response = await _client
              .delete(uri, headers: _headers, body: encodedBody)
              .timeout(const Duration(seconds: 12));
          break;
        default:
          throw GroupSyncException('Método HTTP no soportado: $method');
      }

      if (response.statusCode == 401) {
        throw const GroupSyncException(
          'El servidor rechazó la API key del grupo.',
          statusCode: 401,
        );
      }
      if (response.statusCode == 404) {
        throw const GroupSyncException(
          'El código de grupo no existe o ya no está disponible.',
          statusCode: 404,
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw GroupSyncException(
          _errorMessage(response),
          statusCode: response.statusCode,
        );
      }
      if (response.body.trim().isEmpty) return <String, dynamic>{};
      final dynamic decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map<dynamic, dynamic>) {
        return Map<String, dynamic>.from(decoded);
      }
      throw const GroupSyncException(
        'El servidor devolvió una respuesta inesperada.',
      );
    } on GroupSyncException {
      rethrow;
    } on TimeoutException {
      throw const GroupSyncException(
        'El servidor de grupos tardó demasiado en responder.',
      );
    } catch (error) {
      debugPrint('Error de sincronización de grupo: $error');
      throw const GroupSyncException(
        'No se pudo conectar con el servidor de grupos. '
        'Revisa la URL, la red y que el backend esté encendido.',
      );
    }
  }

  String _errorMessage(http.Response response) {
    try {
      final dynamic decoded = jsonDecode(response.body);
      if (decoded is Map<dynamic, dynamic>) {
        final String message = (decoded['error'] as String? ?? '').trim();
        if (message.isNotEmpty) return message;
      }
    } catch (_) {
      // Se usa el mensaje genérico de abajo.
    }
    return 'El servidor de grupos respondió con estado ${response.statusCode}.';
  }

  Uri _uri(String path) {
    final String normalizedPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$_baseUrl$normalizedPath');
  }

  Map<String, String> get _headers => <String, String>{
    'Content-Type': 'application/json; charset=utf-8',
    'Accept': 'application/json',
    if (_apiKey.isNotEmpty) 'Authorization': 'Bearer $_apiKey',
  };

  String _requireCode(String value) {
    final String code = normalizeGroupCode(value);
    if (code.length < 4 || code.length > 12) {
      throw const GroupSyncException(
        'El código debe tener entre 4 y 12 letras o números.',
      );
    }
    return code;
  }

  static String _cleanBaseUrl(String value) {
    String result = value.trim();
    if (result.isEmpty) return '';
    if (!result.contains('://')) result = 'http://$result';
    while (result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }

  Future<List<AcademicTask>> _localTasks(String code) async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    final String? raw = preferences.getString('$_localTasksPrefix$code');
    if (raw == null || raw.isEmpty) return <AcademicTask>[];
    try {
      final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map(
            (dynamic item) => AcademicTask.fromJson(
              Map<String, dynamic>.from(item as Map<dynamic, dynamic>),
            ),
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
            (Map<dynamic, dynamic> item) => GroupChatMessage.fromJson(
              Map<String, dynamic>.from(item),
            ),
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

  Future<void> _saveLocalMessage(
    String code,
    GroupChatMessage message,
  ) async {
    final List<GroupChatMessage> messages = await _localMessages(code);
    messages.add(message);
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
          .map(
            (dynamic item) => GroupMember.fromJson(
              Map<String, dynamic>.from(item as Map<dynamic, dynamic>),
            ),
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
