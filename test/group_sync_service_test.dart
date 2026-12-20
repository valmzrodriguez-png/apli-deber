import 'dart:convert';

import 'package:aplideber/data/models/academic_task.dart';
import 'package:aplideber/data/models/group_chat_message.dart';
import 'package:aplideber/data/models/group_member.dart';
import 'package:aplideber/services/group_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final GroupMember ana = GroupMember(
    id: 'ana-id',
    name: 'Ana',
    email: 'ana@example.com',
    updatedAt: _fixedDate,
  );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('configura y persiste la URL del servidor entre instancias', () async {
    final GroupSyncService first = GroupSyncService(
      client: MockClient((http.Request request) async {
        return http.Response('{}', 200);
      }),
    );
    await first.initialize();
    await first.configure(baseUrl: 'localhost:8080/', apiKey: 'clave');

    expect(first.isRemote, isTrue);
    expect(first.baseUrl, 'http://localhost:8080');
    expect(first.apiKey, 'clave');

    final GroupSyncService second = GroupSyncService(
      client: MockClient((http.Request request) async {
        return http.Response('{}', 200);
      }),
    );
    await second.initialize();
    expect(second.baseUrl, 'http://localhost:8080');
    expect(second.apiKey, 'clave');
  });

  test('usa el servidor de grupos real como valor por defecto', () async {
    final GroupSyncService service = GroupSyncService(
      client: MockClient((http.Request request) async {
        expect(request.url.host, 'aplideber-grupos.valmzrodriguez.workers.dev');
        expect(request.url.path, '/groups/N5AAH3/sync');
        return http.Response('{}', 200);
      }),
    );
    await service.initialize();

    expect(service.baseUrl, GroupSyncService.defaultBaseUrl);
    expect(service.isRemote, isTrue);
    expect(
      GroupSyncService.defaultBaseUrl,
      'https://aplideber-grupos.valmzrodriguez.workers.dev',
    );
    expect(GroupSyncService.defaultApiKey, 'grupo2026');
    expect(service.apiKey, 'grupo2026');
  });

  test('fetchChat usa /chat y entiende los campos del Worker', () async {
    final GroupSyncService service = GroupSyncService(
      baseUrl: 'https://groups.example.com',
      apiKey: 'secreta',
      client: MockClient((http.Request request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/groups/WTGDED/chat');
        expect(request.headers['Authorization'], 'Bearer secreta');
        return http.Response(
          jsonEncode(<Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'm-1',
              'senderId': 'ana-id',
              'senderName': 'Ana',
              'catColor': 'orange',
              'isCat': true,
              'text': 'Hola',
              'createdAt': '2026-01-01T12:00:00.000Z',
            },
          ]),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );
    await service.initialize();

    final List<GroupChatMessage> messages = await service.fetchChat('wtgded');

    expect(messages.single.id, 'm-1');
    expect(messages.single.memberId, 'ana-id');
    expect(messages.single.memberName, 'Ana');
    expect(messages.single.senderId, 'ana-id');
    expect(messages.single.senderName, 'Ana');
    expect(messages.single.catColor, 'orange');
    expect(messages.single.isCat, isTrue);
  });

  test('normaliza URLs guardadas con rutas duplicadas', () async {
    SharedPreferences.resetStatic();
    SharedPreferences.setMockInitialValues(<String, Object>{
      'aplideber_group_api_url_v1':
          'https://aplideber-grupos.valmzrodriguez.workers.dev/groups/',
    });
    final GroupSyncService service = GroupSyncService(
      client: MockClient((http.Request request) async {
        expect(request.url.path, '/groups/N5AAH3/snapshot');
        return http.Response(
          jsonEncode(<String, dynamic>{
            'code': 'N5AAH3',
            'revision': 1,
            'members': <dynamic>[],
            'tasks': <dynamic>[],
            'messages': <dynamic>[],
          }),
          200,
        );
      }),
    );
    await service.initialize();

    expect(service.baseUrl, GroupSyncService.defaultBaseUrl);
    await service.fetchSnapshot('N5AAH3');
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    expect(
      preferences.getString('aplideber_group_api_url_v1'),
      GroupSyncService.defaultBaseUrl,
    );
  });

  test('rechaza URLs inválidas', () async {
    final GroupSyncService service = GroupSyncService(
      client: MockClient((http.Request request) async {
        return http.Response('{}', 200);
      }),
    );
    await service.initialize();

    await expectLater(
      service.configure(baseUrl: 'ftp://servidor'),
      throwsA(isA<GroupSyncException>()),
    );
  });

  test('syncGroup envía identidad y parsea miembros y tareas', () async {
    late Map<String, dynamic> sentMember;
    final GroupSyncService service = GroupSyncService(
      baseUrl: 'https://groups.example.com',
      apiKey: 'secreta',
      client: MockClient((http.Request request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/groups/WTGDED/sync');
        expect(request.headers['Authorization'], 'Bearer secreta');
        sentMember = jsonDecode(request.body)['member'] as Map<String, dynamic>;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'code': 'WTGDED',
            'revision': 7,
            'serverTime': '2026-01-01T12:00:00.000Z',
            'memberTtlSeconds': 45,
            'members': <Map<String, dynamic>>[
              ana.toJson(),
              GroupMember(
                id: 'beto-id',
                name: 'Beto',
                email: 'beto@example.com',
                updatedAt: _fixedDate,
              ).toJson(),
            ],
            'tasks': <Map<String, dynamic>>[
              _taskJson(id: 'task-1', ownerId: 'ana-id'),
            ],
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );
    await service.initialize();

    final snapshot = await service.syncGroup('wtgded', ana);

    expect(sentMember['id'], 'ana-id');
    expect(sentMember.containsKey('catComments'), isFalse);
    expect(snapshot.code, 'WTGDED');
    expect(snapshot.revision, 7);
    expect(snapshot.members.map((GroupMember m) => m.id), <String>[
      'ana-id',
      'beto-id',
    ]);
    expect(snapshot.tasks.single.id, 'task-1');
    expect(snapshot.tasks.single.isGroup, isTrue);
  });

  test('syncGroup envía id estable, nombre visible y lastSeen', () async {
    late Map<String, dynamic> sentMember;
    final GroupSyncService service = GroupSyncService(
      baseUrl: 'https://groups.example.com',
      client: MockClient((http.Request request) async {
        sentMember = jsonDecode(request.body)['member'] as Map<String, dynamic>;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'code': 'WTGDED',
            'revision': 1,
            'members': <dynamic>[],
            'tasks': <dynamic>[],
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );
    await service.initialize();

    await service.syncGroup(
      'wtgded',
      GroupMember(
        id: '  ana-id  ',
        name: '',
        email: 'ana@example.com',
        updatedAt: _fixedDate,
      ),
    );

    expect(sentMember['id'], 'ana-id');
    expect(sentMember['name'], 'ana');
    expect(sentMember['email'], 'ana@example.com');
    expect(DateTime.tryParse(sentMember['lastSeen'] as String), isNotNull);
    expect(DateTime.tryParse(sentMember['updatedAt'] as String), _fixedDate);
    expect(sentMember['catColor'], 'black');
    expect(sentMember['catStyle'], 'Gatito');
    expect(sentMember['catMessage'], '');
  });

  test('un código inexistente devuelve un mensaje controlado', () async {
    final GroupSyncService service = GroupSyncService(
      baseUrl: 'https://groups.example.com',
      client: MockClient((http.Request request) async {
        return http.Response(
          jsonEncode(<String, String>{'error': 'Grupo no encontrado'}),
          404,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );
    await service.initialize();

    await expectLater(
      service.syncGroup('NOPE', ana),
      throwsA(
        isA<GroupSyncException>().having(
          (GroupSyncException error) => error.message,
          'message',
          contains('no existe'),
        ),
      ),
    );
  });

  test('un error remoto no cae silenciosamente al modo local', () async {
    final GroupSyncService remote = GroupSyncService(
      baseUrl: 'https://groups.example.com',
      client: MockClient((http.Request request) async {
        return http.Response(
          jsonEncode(<String, String>{'error': 'Servidor caído'}),
          503,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );
    await remote.initialize();

    await expectLater(
      remote.upsertTask('WTGDED', _task(id: 'task-1')),
      throwsA(
        isA<GroupSyncException>().having(
          (GroupSyncException error) => error.statusCode,
          'statusCode',
          503,
        ),
      ),
    );

    final GroupSyncService local = GroupSyncService(
      baseUrl: '',
      client: MockClient((http.Request request) async {
        return http.Response('{}', 200);
      }),
    );
    await local.initialize();
    final snapshot = await local.syncGroup('WTGDED', ana);
    expect(snapshot.tasks, isEmpty);
  });

  test('las tareas individuales nunca se envían al servidor', () async {
    final GroupSyncService service = GroupSyncService(
      baseUrl: 'https://groups.example.com',
      client: MockClient((http.Request request) async {
        fail('No debería hacerse ninguna petición HTTP.');
      }),
    );
    await service.initialize();

    await expectLater(
      service.upsertTask(
        'WTGDED',
        _task(id: 'private', scope: TaskScope.individual),
      ),
      throwsA(isA<GroupSyncException>()),
    );
  });

  test('groupRevisions interpreta los eventos SSE del grupo', () async {
    final GroupSyncService service = GroupSyncService(
      baseUrl: 'https://groups.example.com',
      client: MockClient.streaming((
        http.BaseRequest request,
        http.ByteStream bodyStream,
      ) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/groups/WTGDED/events');
        expect(request.headers['Accept'], 'text/event-stream');
        return http.StreamedResponse(
          Stream<List<int>>.fromIterable(<List<int>>[
            utf8.encode('retry: 2000\n\n'),
            utf8.encode('event: revision\ndata: {"revision":4}\n\n'),
          ]),
          200,
          headers: <String, String>{
            'content-type': 'text/event-stream; charset=utf-8',
          },
        );
      }),
    );
    await service.initialize();

    final int revision = await service.groupRevisions('WTGDED').first;

    expect(revision, 4);
  });

  test('el modo local conserva tareas y miembros en el dispositivo', () async {
    final GroupSyncService service = GroupSyncService(
      baseUrl: '',
      client: MockClient((http.Request request) async {
        fail('El modo local no debe usar HTTP.');
      }),
    );
    await service.initialize();

    await service.syncGroup('WTGDED', ana);
    await service.upsertTask('WTGDED', _task(id: 'local-task'));
    final snapshot = await service.syncGroup('WTGDED', ana);

    expect(snapshot.members.single.id, 'ana-id');
    expect(snapshot.tasks.single.id, 'local-task');
  });

  test('envía mensajes, comentarios y el gato al servidor', () async {
    final Map<String, Map<String, dynamic>> sentBodies =
        <String, Map<String, dynamic>>{};
    final GroupSyncService service = GroupSyncService(
      baseUrl: 'https://groups.example.com',
      client: MockClient((http.Request request) async {
        sentBodies[request.url.path] =
            jsonDecode(request.body) as Map<String, dynamic>;
        final Map<String, dynamic> body =
            sentBodies[request.url.path] ?? <String, dynamic>{};
        if (request.url.path.endsWith('/chat')) {
          return http.Response(
            request.method == 'GET'
                ? jsonEncode(<dynamic>[body])
                : jsonEncode(body),
            200,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }
        if (request.url.path.contains('/cats/')) {
          return http.Response(
            jsonEncode(body['comment']),
            200,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode(body),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );
    await service.initialize();

    final message = await service.sendMessage(
      'WTGDED',
      ana,
      'Hola equipo',
      id: 'message-1',
      isCat: true,
    );
    final comment = await service.addCatComment(
      'WTGDED',
      ana,
      'ana-id',
      'Buen trabajo',
      id: 'comment-1',
    );
    final member = await service.updateMemberCat(
      'WTGDED',
      GroupMember(
        id: ana.id,
        name: ana.name,
        email: ana.email,
        updatedAt: _fixedDate,
        catName: 'Misu',
        catStyleId: 'orange',
      ),
    );

    expect(message.text, 'Hola equipo');
    expect(message.isCat, isTrue);
    expect(comment.text, 'Buen trabajo');
    expect(member.catName, 'Misu');
    expect(sentBodies, containsPair('/groups/WTGDED/chat', anything));
    expect(
      sentBodies,
      containsPair('/groups/WTGDED/cats/ana-id/comments', anything),
    );
    expect(sentBodies, containsPair('/groups/WTGDED/members', anything));

    final Map<String, dynamic> messageBody =
        sentBodies['/groups/WTGDED/chat']!;
    final Map<String, dynamic> commentBody =
        sentBodies['/groups/WTGDED/cats/ana-id/comments']!;
    final Map<String, dynamic> memberBody = sentBodies['/groups/WTGDED/members']!;
    expect(messageBody['actorId'], 'ana-id');
    expect(messageBody['senderId'], 'ana-id');
    expect(messageBody['senderName'], 'Ana');
    expect(messageBody['catColor'], isNotEmpty);
    expect(messageBody['isCat'], isTrue);
    expect(commentBody['actorId'], 'ana-id');
    expect(commentBody['comment']['memberId'], 'ana-id');
    expect(memberBody['memberId'], 'ana-id');
    expect(memberBody['actorId'], 'ana-id');
    expect(memberBody['catStyleId'], 'orange');
    expect(memberBody.containsKey('catComments'), isFalse);
  });

  test('prueba la conexión sin cambiar la configuración guardada', () async {
    late Uri requestedUri;
    final GroupSyncService service = GroupSyncService(
      baseUrl: 'https://servidor-antiguo.example.com',
      client: MockClient((http.Request request) async {
        requestedUri = request.url;
        return http.Response(
          jsonEncode(<String, dynamic>{'version': 4}),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );
    await service.initialize();

    await service.testConnection(
      baseUrl: 'http://localhost:8787/',
      apiKey: 'temporal',
    );

    expect(requestedUri.path, '/health');
    expect(requestedUri.host, 'localhost');
    expect(requestedUri.port, 8787);
    expect(service.baseUrl, 'https://servidor-antiguo.example.com');
    expect(service.apiKey, GroupSyncService.defaultApiKey);
  });

  test('distingue errores de gato, permisos y grupo', () async {
    final GroupSyncService service = GroupSyncService(
      baseUrl: 'https://groups.example.com',
      client: MockClient((http.Request request) async {
        if (request.url.path.contains('/cats/')) {
          return http.Response(
            jsonEncode(<String, String>{
              'error': 'El gato de ese miembro no existe.',
            }),
            404,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }
        return http.Response(
          jsonEncode(<String, String>{
            'error': 'Solo el dueño puede editar este gato.',
          }),
          403,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }),
    );
    await service.initialize();

    await expectLater(
      service.addCatComment('WTGDED', ana, 'ana-id', 'Hola'),
      throwsA(
        isA<GroupSyncException>()
            .having(
              (GroupSyncException error) => error.reason,
              'reason',
              GroupSyncFailure.memberMissing,
            )
            .having(
              (GroupSyncException error) => error.message,
              'message',
              isNot(contains('código de grupo')),
            ),
      ),
    );
    await expectLater(
      service.updateMemberCat('WTGDED', ana),
      throwsA(
        isA<GroupSyncException>().having(
          (GroupSyncException error) => error.reason,
          'reason',
          GroupSyncFailure.unauthorized,
        ),
      ),
    );
  });

  test('rechaza comentarios en el gato de otro miembro sin consultar la red', () async {
    bool requested = false;
    final GroupSyncService service = GroupSyncService(
      baseUrl: 'https://groups.example.com',
      client: MockClient((http.Request request) async {
        requested = true;
        return http.Response('{}', 200);
      }),
    );
    await service.initialize();

    await expectLater(
      service.addCatComment('WTGDED', ana, 'otro-id', 'Hola'),
      throwsA(
        isA<GroupSyncException>().having(
          (GroupSyncException error) => error.reason,
          'reason',
          GroupSyncFailure.validation,
        ),
      ),
    );
    expect(requested, isFalse);
  });
}

final DateTime _fixedDate = DateTime.utc(2026, 1, 1, 12);

AcademicTask _task({required String id, TaskScope scope = TaskScope.group}) {
  return AcademicTask(
    id: id,
    title: 'Tarea $id',
    description: '',
    subjectId: 'math',
    dueAt: _fixedDate.add(const Duration(days: 1)),
    isCompleted: false,
    completedAt: null,
    reminderMinutesBefore: 30,
    notificationId: 1,
    createdAt: _fixedDate,
    scope: scope,
    ownerId: 'ana-id',
    ownerName: 'Ana',
    groupId: scope == TaskScope.group ? 'WTGDED' : null,
  );
}

Map<String, dynamic> _taskJson({required String id, required String ownerId}) {
  return <String, dynamic>{
    'id': id,
    'title': 'Tarea $id',
    'description': '',
    'subjectId': 'math',
    'dueAt': '2026-01-02T12:00:00.000Z',
    'isCompleted': false,
    'completedAt': null,
    'reminderMinutesBefore': 30,
    'notificationId': 1,
    'createdAt': '2026-01-01T12:00:00.000Z',
    'scope': 'group',
    'ownerId': ownerId,
    'ownerName': 'Ana',
    'groupId': 'WTGDED',
  };
}
