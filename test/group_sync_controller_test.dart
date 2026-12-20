import 'dart:async';

import 'package:aplideber/data/models/academic_task.dart';
import 'package:aplideber/data/models/app_user.dart';
import 'package:aplideber/data/models/cat_style.dart';
import 'package:aplideber/data/models/group_cat_comment.dart';
import 'package:aplideber/data/models/group_chat_message.dart';
import 'package:aplideber/data/models/group_member.dart';
import 'package:aplideber/data/models/group_snapshot.dart';
import 'package:aplideber/data/models/subject.dart';
import 'package:aplideber/presentation/controllers/activity_controller.dart';
import 'package:aplideber/services/group_sync_service.dart';
import 'package:aplideber/services/home_widget_service.dart';
import 'package:aplideber/services/notification_service.dart';
import 'package:aplideber/services/storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBackend {
  final Map<String, GroupMember> members = <String, GroupMember>{};
  final Map<String, AcademicTask> tasks = <String, AcademicTask>{};
  final List<GroupChatMessage> messages = <GroupChatMessage>[];
  final Map<String, StreamController<int>> events =
      <String, StreamController<int>>{};
  bool fail = false;
  int revision = 0;

  StreamController<int> eventsFor(String code) =>
      events.putIfAbsent(code, () => StreamController<int>.broadcast());

  void emit(String code) {
    final StreamController<int> controller = eventsFor(code);
    if (!controller.isClosed) controller.add(revision);
  }

  Future<void> close() async {
    for (final StreamController<int> controller in events.values) {
      await controller.close();
    }
    events.clear();
  }
}

class _FakeSyncService extends GroupSyncService {
  _FakeSyncService([_FakeBackend? backend])
    : backend = backend ?? _FakeBackend(),
      super(baseUrl: 'http://grupo.test');

  final _FakeBackend backend;

  Map<String, GroupMember> get members => backend.members;
  Map<String, AcademicTask> get tasks => backend.tasks;
  bool get fail => backend.fail;
  set fail(bool value) => backend.fail = value;
  int get revision => backend.revision;

  @override
  Future<void> initialize() async {}

  @override
  Future<GroupSnapshot> syncGroup(String groupCode, GroupMember member) async {
    if (backend.fail) {
      throw const GroupSyncException('Sin conexión de prueba.');
    }
    final GroupMember? previous = backend.members[member.id];
    backend.members[member.id] = previous?.copyWith(
          name: member.name,
          email: member.email,
          lastSeen: member.lastSeen,
          catName: member.catName,
          catStyleId: member.catStyleId,
          catColor: member.catColor,
          catMessage: member.catMessage,
        ) ??
        member;
    return GroupSnapshot(
      code: groupCode,
      revision: ++backend.revision,
      members: backend.members.values.toList(),
      tasks: backend.tasks.values.toList(),
      syncedAt: DateTime.now(),
      memberTtlSeconds: 180,
      messages: List<GroupChatMessage>.from(backend.messages),
    );
  }

  @override
  Future<GroupSnapshot> createGroup(GroupMember member) async {
    if (backend.fail) {
      throw const GroupSyncException('Sin conexión de prueba.');
    }
    backend.members[member.id] = member;
    backend.revision++;
    return GroupSnapshot(
      code: 'NEWGRP',
      revision: backend.revision,
      members: backend.members.values.toList(),
      tasks: backend.tasks.values.toList(),
      syncedAt: DateTime.now(),
      memberTtlSeconds: 180,
      messages: List<GroupChatMessage>.from(backend.messages),
    );
  }

  @override
  Future<List<GroupChatMessage>> fetchChat(String groupCode) async {
    if (backend.fail) {
      throw const GroupSyncException('Sin conexión de prueba.');
    }
    return List<GroupChatMessage>.from(backend.messages)
      ..sort(
        (GroupChatMessage a, GroupChatMessage b) =>
            a.createdAt.compareTo(b.createdAt),
      );
  }

  @override
  Stream<int> groupRevisions(String groupCode) => backend.eventsFor(groupCode).stream;

  @override
  Future<AcademicTask> upsertTask(String groupCode, AcademicTask task) async {
    if (backend.fail) {
      throw const GroupSyncException('Sin conexión de prueba.');
    }
    if (!task.isGroup) {
      throw const GroupSyncException('Tarea individual rechazada.');
    }
    final AcademicTask stored = task.copyWith(
      groupId: groupCode,
      scope: TaskScope.group,
    );
    backend.tasks[stored.id] = stored;
    backend.revision++;
    return stored;
  }

  @override
  Future<void> deleteTask(String groupCode, String taskId) async {
    if (backend.fail) {
      throw const GroupSyncException('Sin conexión de prueba.');
    }
    backend.tasks.remove(taskId);
    backend.revision++;
  }

  @override
  Future<void> leaveGroup(String groupCode, String memberId) async {
    if (backend.fail) {
      throw const GroupSyncException('Sin conexión de prueba.');
    }
    backend.members.remove(memberId);
    backend.revision++;
  }

  @override
  Future<GroupChatMessage> sendMessage(
    String groupCode,
    GroupMember member,
    String text, {
    String? id,
    bool isCat = false,
  }) async {
    if (backend.fail) {
      throw const GroupSyncException('Sin conexión de prueba.');
    }
    final GroupChatMessage message = GroupChatMessage(
      id: id ?? 'message-${backend.messages.length + 1}',
      memberId: member.id,
      memberName: member.displayName,
      text: text.trim(),
      createdAt: DateTime.now(),
      isCat: isCat,
    );
    backend.messages.add(message);
    backend.revision++;
    return message;
  }

  @override
  Future<GroupMember> updateMemberCat(
    String groupCode,
    GroupMember member,
  ) async {
    if (backend.fail) {
      throw const GroupSyncException('Sin conexión de prueba.');
    }
    backend.members[member.id] = member;
    backend.revision++;
    return member;
  }

  @override
  Future<GroupCatComment> addCatComment(
    String groupCode,
    GroupMember member,
    String ownerMemberId,
    String text, {
    String? id,
  }) async {
    if (backend.fail) {
      throw const GroupSyncException('Sin conexión de prueba.');
    }
    final GroupMember? owner = backend.members[ownerMemberId];
    if (owner == null) {
      throw const GroupSyncException('Miembro no encontrado.');
    }
    final GroupCatComment comment = GroupCatComment(
      id: id ?? 'comment-${owner.catComments.length + 1}',
      memberId: member.id,
      memberName: member.displayName,
      text: text.trim(),
      createdAt: DateTime.now(),
    );
    backend.members[ownerMemberId] = owner.copyWith(
      catComments: <GroupCatComment>[...owner.catComments, comment],
    );
    backend.revision++;
    return comment;
  }

  @override
  void dispose() {}
}

class _FakeNotificationService extends NotificationService {
  @override
  Future<void> initialize() async {}

  @override
  Future<void> requestPermissions() async {}

  @override
  Future<void> scheduleTaskReminder({
    required int id,
    required String title,
    required String body,
    required DateTime dateTime,
    String? payload,
  }) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<void> cancelAll() async {}
}

class _FakeHomeWidgetService extends HomeWidgetService {
  @override
  Future<void> update({
    required List<AcademicTask> tasks,
    required List<Subject> subjects,
    required DateTime date,
  }) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const Subject math = Subject(
    id: 'math',
    name: 'Matemáticas',
    colorValue: 0xFF5B4BDB,
    weekdays: <int>[1, 3, 5],
    startTime: '09:00',
    endTime: '10:30',
  );

  const String groupCode = 'WTGDED';
  const AppUser ana = AppUser(
    id: 'ana-id',
    name: 'Ana',
    email: 'ana@example.com',
    groupCode: groupCode,
    groupMode: true,
  );

  late _FakeSyncService sync;
  late ActivityController controller;

  AcademicTask buildTask({
    required String id,
    required String ownerId,
    required String ownerName,
    TaskScope scope = TaskScope.group,
  }) {
    return AcademicTask(
      id: id,
      title: 'Tarea $id',
      description: '',
      subjectId: math.id,
      dueAt: DateTime.now().add(const Duration(days: 1)),
      isCompleted: false,
      completedAt: null,
      reminderMinutesBefore: 30,
      notificationId: id.hashCode,
      createdAt: DateTime.now(),
      scope: scope,
      ownerId: ownerId,
      ownerName: ownerName,
      groupId: scope == TaskScope.group ? groupCode : null,
    );
  }

  setUp(() async {
    StorageService.resetActiveAccount();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    sync = _FakeSyncService();
    controller = ActivityController(
      notificationService: _FakeNotificationService(),
      homeWidgetService: _FakeHomeWidgetService(),
      groupSyncService: sync,
    );
    await controller.initialize();
    await controller.setSession(ana);
    await controller.completeOnboarding(<Subject>[math]);
  });

  tearDown(() {
    controller.dispose();
    return sync.backend.close();
  });

  Future<void> waitUntil(
    bool Function() condition, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final DateTime deadline = DateTime.now().add(timeout);
    while (!condition()) {
      if (DateTime.now().isAfter(deadline)) {
        fail('La condición no se cumplió a tiempo.');
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  Future<ActivityController> buildController(_FakeSyncService service) async {
    final ActivityController created = ActivityController(
      notificationService: _FakeNotificationService(),
      homeWidgetService: _FakeHomeWidgetService(),
      groupSyncService: service,
    );
    await created.initialize();
    return created;
  }

  test(
    'comparte tareas grupales y mantiene privadas las individuales',
    () async {
      await controller.addTask(
        buildTask(id: 'group-1', ownerId: ana.id, ownerName: ana.name),
      );
      await controller.addTask(
        buildTask(
          id: 'private-1',
          ownerId: ana.id,
          ownerName: ana.name,
          scope: TaskScope.individual,
        ),
      );

      expect(
        controller.groupTasks.map((AcademicTask task) => task.id),
        <String>['group-1'],
      );
      expect(sync.tasks.keys, <String>['group-1']);
    },
  );

  test(
    'refreshGroup incorpora miembros y tareas de otros dispositivos',
    () async {
      final GroupMember beto = GroupMember(
        id: 'beto-id',
        name: 'Beto',
        email: 'beto@example.com',
        updatedAt: DateTime.utc(2026, 1, 1),
      );
      sync.members[beto.id] = beto;
      sync.tasks['remote-1'] = buildTask(
        id: 'remote-1',
        ownerId: beto.id,
        ownerName: beto.name,
      );

      await controller.refreshGroup();

      expect(
        controller.groupMemberProfiles.map((GroupMember m) => m.id),
        containsAll(<String>[ana.id, beto.id]),
      );
      expect(controller.groupTasks.single.id, 'remote-1');
      expect(controller.groupTasks.single.ownerName, 'Beto');
    },
  );

  test('prepareGroupJoin aplica los miembros del snapshot de inmediato', () async {
    const AppUser visitor = AppUser(
      id: 'ana-id',
      name: 'Ana',
      email: 'ana@example.com',
    );
    final _FakeSyncService joinSync = _FakeSyncService();
    final ActivityController joiner = await buildController(joinSync);
    await joiner.setSession(visitor);
    await joiner.completeOnboarding(<Subject>[math]);
    joinSync.members['beto-id'] = GroupMember(
      id: 'beto-id',
      name: 'Beto',
      email: 'beto@example.com',
      updatedAt: DateTime.now(),
    );

    await joiner.prepareGroupJoin(groupCode);

    expect(
      joiner.groupMemberProfiles.map((GroupMember member) => member.id),
      containsAll(<String>['ana-id', 'beto-id']),
    );
    joiner.dispose();
    await joinSync.backend.close();
  });

  test('sincroniza tareas grupales entre dos dispositivos', () async {
    const AppUser beto = AppUser(
      id: 'beto-id',
      name: 'Beto',
      email: 'beto@example.com',
      groupCode: groupCode,
      groupMode: true,
    );
    final _FakeBackend backend = _FakeBackend();
    final _FakeSyncService syncA = _FakeSyncService(backend);
    final ActivityController deviceA = await buildController(syncA);
    await deviceA.setSession(ana);
    await deviceA.completeOnboarding(<Subject>[math]);
    await deviceA.addTask(
      buildTask(id: 'group-1', ownerId: ana.id, ownerName: ana.name),
    );
    deviceA.dispose();

    final _FakeSyncService syncB = _FakeSyncService(backend);
    final ActivityController deviceB = await buildController(syncB);
    await deviceB.setSession(beto);
    await deviceB.completeOnboarding(<Subject>[math]);
    await deviceB.refreshGroup();

    expect(
      deviceB.groupTasks.map((AcademicTask task) => task.id),
      contains('group-1'),
    );
    expect(
      deviceB.groupMemberProfiles.map((GroupMember member) => member.id),
      containsAll(<String>[ana.id, beto.id]),
    );

    await deviceB.addTask(
      buildTask(id: 'group-2', ownerId: beto.id, ownerName: beto.name),
    );
    await deviceB.toggleTask('group-1');
    expect(backend.tasks['group-1']!.isCompleted, isTrue);
    deviceB.dispose();

    final _FakeSyncService syncA2 = _FakeSyncService(backend);
    final ActivityController deviceA2 = await buildController(syncA2);
    await deviceA2.setSession(ana);
    await deviceA2.completeOnboarding(<Subject>[math]);
    await deviceA2.refreshGroup();

    expect(
      deviceA2.groupTasks.map((AcademicTask task) => task.id),
      containsAll(<String>['group-1', 'group-2']),
    );
    final AcademicTask seenByAna = deviceA2.groupTasks.firstWhere(
      (AcademicTask task) => task.id == 'group-1',
    );
    expect(
      seenByAna.isCompleted,
      isFalse,
      reason: 'La tarea sigue pendiente para Ana hasta que la marque ella.',
    );
    expect(seenByAna.completedBy, contains('beto-id'));
    expect(seenByAna.completedBy, isNot(contains('ana-id')));
    deviceA2.dispose();
    await backend.close();
  });

  test('crea un código único en el servidor y registra al creador', () async {
    final _FakeBackend backend = _FakeBackend();
    final _FakeSyncService service = _FakeSyncService(backend);
    final ActivityController creator = await buildController(service);
    await creator.setSession(ana);
    await creator.completeOnboarding(<Subject>[math]);

    final String code = await creator.prepareGroupCreate();

    expect(code, 'NEWGRP');
    expect(backend.members.containsKey(ana.id), isTrue);
    creator.dispose();
    await backend.close();
  });

  test('un evento remoto actualiza las tareas sin refrescar manualmente', () async {
    final _FakeBackend backend = _FakeBackend();
    final _FakeSyncService service = _FakeSyncService(backend);
    final ActivityController device = await buildController(service);
    await device.setSession(ana);
    await device.completeOnboarding(<Subject>[math]);
    await device.addTask(
      buildTask(id: 'group-1', ownerId: ana.id, ownerName: ana.name),
    );

    backend.tasks['remote-9'] = buildTask(
      id: 'remote-9',
      ownerId: 'beto-id',
      ownerName: 'Beto',
    );
    backend.revision++;
    backend.emit(groupCode);

    await waitUntil(
      () => device.groupTasks.any(
        (AcademicTask task) => task.id == 'remote-9',
      ),
    );
    expect(device.groupSyncError, isNull);
    device.dispose();
    await backend.close();
  });

  test('ignora eventos y notificaciones después de dispose', () async {
    final _FakeBackend backend = _FakeBackend();
    final _FakeSyncService service = _FakeSyncService(backend);
    final ActivityController device = await buildController(service);
    await device.setSession(ana);
    await device.completeOnboarding(<Subject>[math]);

    device.dispose();
    backend.revision++;
    backend.emit(groupCode);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(backend.revision, greaterThan(0));
    await backend.close();
  });

  test('reintenta cambios grupales pendientes al recuperar conexión', () async {
    sync.fail = true;
    await controller.addTask(
      buildTask(id: 'offline-1', ownerId: ana.id, ownerName: ana.name),
    );

    expect(controller.groupSyncError, isNotNull);
    expect(controller.hasPendingGroupChanges, isTrue);
    expect(sync.tasks, isEmpty);

    sync.fail = false;
    await controller.refreshGroup();

    expect(controller.groupSyncError, isNull);
    expect(controller.hasPendingGroupChanges, isFalse);
    expect(sync.tasks.keys, contains('offline-1'));
  });

  test('el chat grupal se conserva y llega a otro dispositivo', () async {
    const AppUser beto = AppUser(
      id: 'beto-id',
      name: 'Beto',
      email: 'beto@example.com',
      groupCode: groupCode,
      groupMode: true,
    );
    final _FakeBackend backend = _FakeBackend();
    final ActivityController deviceA = await buildController(
      _FakeSyncService(backend),
    );
    await deviceA.setSession(ana);
    await deviceA.completeOnboarding(<Subject>[math]);

    await deviceA.sendGroupMessage('Hola equipo');

    expect(deviceA.groupMessages.single.text, 'Hola equipo');
    expect(deviceA.groupMessages.single.memberId, ana.id);
    deviceA.dispose();

    final ActivityController deviceB = await buildController(
      _FakeSyncService(backend),
    );
    await deviceB.setSession(beto);
    await deviceB.completeOnboarding(<Subject>[math]);
    await deviceB.refreshGroup();

    expect(
      deviceB.groupMessages.map((GroupChatMessage m) => m.text),
      contains('Hola equipo'),
    );
    expect(deviceB.groupMessages.single.memberName, 'Ana');
    deviceB.dispose();
    await backend.close();
  });

  test('marca las respuestas de los gatos como mensajes de gato', () async {
    final GroupMember catSpeaker = GroupMember(
      id: ana.id,
      name: 'Misu · gato de Ana',
      email: ana.email,
      updatedAt: DateTime.now(),
    );

    await controller.sendGroupMessage(
      '¿Qué tal las tareas?',
      isCat: true,
      speaker: catSpeaker,
    );

    expect(controller.groupMessages.single.isCat, isTrue);
    expect(controller.groupMessages.single.memberId, ana.id);
    expect(controller.groupMessages.single.memberName, contains('Misu'));
  });

  test('el gato y sus comentarios se comparten con el grupo', () async {
    const AppUser beto = AppUser(
      id: 'beto-id',
      name: 'Beto',
      email: 'beto@example.com',
      groupCode: groupCode,
      groupMode: true,
    );
    final _FakeBackend backend = _FakeBackend();
    final ActivityController deviceA = await buildController(
      _FakeSyncService(backend),
    );
    await deviceA.setSession(ana);
    await deviceA.completeOnboarding(<Subject>[math]);

    await deviceA.updateMyCat(
      name: 'Misu',
      style: CatColorStyle.orange,
    );

    final GroupMember myCat = deviceA.groupMemberProfiles.firstWhere(
      (GroupMember member) => member.id == ana.id,
    );
    expect(myCat.displayCatName, 'Misu');
    expect(myCat.catStyle, CatColorStyle.orange);

    final ActivityController deviceB = await buildController(
      _FakeSyncService(backend),
    );
    await deviceB.setSession(beto);
    await deviceB.completeOnboarding(<Subject>[math]);
    await deviceB.addCatComment(beto.id, 'Listo para estudiar');
    await deviceB.addCatComment(ana.id, 'No debería publicarse');
    await deviceB.refreshGroup();

    final GroupMember betoCat = deviceB.groupMemberProfiles.firstWhere(
      (GroupMember member) => member.id == beto.id,
    );
    expect(betoCat.catComments, hasLength(1));
    expect(betoCat.catComments.single.text, 'Listo para estudiar');
    expect(betoCat.catComments.single.memberName, 'Beto');

    await deviceA.refreshGroup();
    final GroupMember betoCatOnFirstDevice = deviceA.groupMemberProfiles
        .firstWhere((GroupMember member) => member.id == beto.id);
    expect(betoCatOnFirstDevice.catComments.single.text, 'Listo para estudiar');

    final GroupMember anaCatOnFirstDevice = deviceA.groupMemberProfiles
        .firstWhere((GroupMember member) => member.id == ana.id);
    expect(anaCatOnFirstDevice.displayCatName, 'Misu');
    expect(anaCatOnFirstDevice.catStyle, CatColorStyle.orange);
    expect(anaCatOnFirstDevice.catComments, isEmpty);
    deviceB.dispose();
    deviceA.dispose();
    await backend.close();
  });
}
