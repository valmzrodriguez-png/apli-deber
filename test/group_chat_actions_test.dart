import 'dart:convert';

import 'package:aplideber/data/models/group_chat_message.dart';
import 'package:aplideber/data/models/group_member.dart';
import 'package:aplideber/presentation/controllers/focus_controller.dart';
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
    updatedAt: DateTime.utc(2026, 1, 1),
  );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('el mensaje conserva "pinned" al serializarse', () {
    final GroupChatMessage message = GroupChatMessage(
      id: 'm1',
      memberId: 'ana-id',
      memberName: 'Ana',
      text: 'Examen el lunes',
      createdAt: DateTime.utc(2026, 1, 1),
    ).copyWith(pinned: true);

    final GroupChatMessage decoded = GroupChatMessage.fromJson(
      jsonDecode(jsonEncode(message.toJson())) as Map<String, dynamic>,
    );
    expect(decoded.pinned, isTrue);
    expect(GroupChatMessage.fromJson(<String, dynamic>{}).pinned, isFalse);
  });

  test('modo local: fija y elimina mensajes', () async {
    final GroupSyncService service = GroupSyncService(baseUrl: '');
    await service.initialize();
    await service.sendMessage('WTGDED', ana, 'Hola', id: 'm1');
    await service.sendMessage('WTGDED', ana, 'Chau', id: 'm2');

    await service.setMessagePinned('WTGDED', ana.id, 'm1', true);
    List<GroupChatMessage> chat = await service.fetchChat('WTGDED');
    expect(
      chat.firstWhere((GroupChatMessage m) => m.id == 'm1').pinned,
      isTrue,
    );

    await service.deleteMessage('WTGDED', ana.id, 'm2');
    chat = await service.fetchChat('WTGDED');
    expect(chat.map((GroupChatMessage m) => m.id), <String>['m1']);
  });

  test('servidor: envía pin y delete a /messages/:id con actorId', () async {
    final List<http.Request> requests = <http.Request>[];
    final GroupSyncService service = GroupSyncService(
      baseUrl: 'https://grupos.test',
      client: MockClient((http.Request request) async {
        requests.add(request);
        return http.Response('{"ok":true}', 200);
      }),
    );
    await service.setMessagePinned('WTGDED', ana.id, 'm1', true);
    await service.deleteMessage('WTGDED', ana.id, 'm1');

    expect(requests[0].method, 'POST');
    expect(requests[0].url.path, '/groups/WTGDED/messages/m1');
    expect(jsonDecode(requests[0].body), <String, dynamic>{
      'actorId': 'ana-id',
      'pinned': true,
    });
    expect(requests[1].method, 'DELETE');
    expect(requests[1].url.queryParameters['actorId'], 'ana-id');
  });

  test(
    'servidor antiguo sin la ruta: explica que hay que redesplegar',
    () async {
      final GroupSyncService service = GroupSyncService(
        baseUrl: 'https://grupos.test',
        client: MockClient(
          (http.Request request) async =>
              http.Response('{"error":"Método no permitido."}', 405),
        ),
      );
      expect(
        () => service.setMessagePinned('WTGDED', ana.id, 'm1', true),
        throwsA(
          isA<GroupSyncException>().having(
            (GroupSyncException e) => e.message,
            'message',
            contains('desplegar'),
          ),
        ),
      );
    },
  );

  test('borrar un mensaje que ya no existe no es un error', () async {
    final GroupSyncService service = GroupSyncService(
      baseUrl: 'https://grupos.test',
      client: MockClient(
        (http.Request request) async => http.Response(
          '{"error":"El mensaje no existe o ya fue eliminado."}',
          404,
        ),
      ),
    );
    await service.deleteMessage('WTGDED', ana.id, 'm1');
  });

  test(
    'modo estudio: temporizador, apps bloqueadas y estados del gato',
    () async {
      final FocusController focus = FocusController();
      await focus.initialize();
      expect(focus.isActive, isFalse);

      await focus.setMinutes(30);
      await focus.toggleBlocked('com.instagram.android', true);
      await focus.start(catName: 'Misu');

      expect(focus.isActive, isTrue);
      expect(focus.catState, FocusCatState.studying);
      expect(focus.remaining.inMinutes, inInclusiveRange(29, 30));
      expect(focus.blockedPackages, contains('com.instagram.android'));

      // Persistencia: otra instancia retoma la sesión activa.
      final FocusController restored = FocusController();
      await restored.initialize();
      expect(restored.isActive, isTrue);
      expect(restored.blockedPackages, contains('com.instagram.android'));

      await focus.stop();
      expect(focus.isActive, isFalse);
      focus.dispose();
      restored.dispose();
    },
  );
}
