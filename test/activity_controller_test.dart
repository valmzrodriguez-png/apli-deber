import 'package:aplideber/core/utils/app_date_utils.dart';
import 'package:aplideber/data/models/academic_task.dart';
import 'package:aplideber/data/models/app_settings.dart';
import 'package:aplideber/data/models/cat_style.dart';
import 'package:aplideber/data/models/subject.dart';
import 'package:aplideber/presentation/controllers/activity_controller.dart';
import 'package:aplideber/services/alarm_alert_service.dart';
import 'package:aplideber/services/home_widget_service.dart';
import 'package:aplideber/services/notification_service.dart';
import 'package:aplideber/services/storage_service.dart';
import 'package:aplideber/services/system_alarm_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeNotificationService extends NotificationService {
  final List<int> scheduled = <int>[];
  final List<String> payloads = <String>[];
  final List<int> cancelled = <int>[];
  int permissionRequests = 0;
  int cancelAllCalls = 0;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> requestPermissions() async {
    permissionRequests++;
  }

  @override
  Future<void> scheduleTaskReminder({
    required int id,
    required String title,
    required String body,
    required DateTime dateTime,
    String? payload,
  }) async {
    scheduled.add(id);
    payloads.add(payload ?? '');
  }

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
    cancelled.clear();
  }
}

class _FakeSystemAlarmService implements SystemAlarmService {
  final List<int> ids = <int>[];
  final List<DateTime> times = <DateTime>[];
  final List<String> labels = <String>[];
  final List<bool> interactiveCalls = <bool>[];
  final List<int> cancelled = <int>[];

  @override
  Future<SystemAlarmResult> scheduleTaskAlarm({
    required int id,
    required DateTime time,
    required String label,
    AlarmTarget target = AlarmTarget.app,
    bool skipClockUi = false,
    String tone = 'alarma',
    String customPath = '',
    bool vibration = true,
    bool interactive = true,
  }) async {
    ids.add(id);
    times.add(time);
    labels.add(label);
    interactiveCalls.add(interactive);
    return SystemAlarmResult.scheduled(time);
  }

  @override
  Future<void> cancelAlarm(int id) async => cancelled.add(id);

  @override
  Future<AlarmPermissionState> checkPermissions() async =>
      AlarmPermissionState.granted;

  @override
  Future<void> requestPermission(AlarmPermission permission) async {}
}

class _FakeHomeWidgetService extends HomeWidgetService {
  int updates = 0;

  @override
  Future<void> update({
    required List<AcademicTask> tasks,
    required List<Subject> subjects,
    required DateTime date,
  }) async {
    updates++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeNotificationService notifications;
  late _FakeHomeWidgetService homeWidget;
  late _FakeSystemAlarmService systemAlarms;
  late ActivityController controller;

  const Subject math = Subject(
    id: 'math',
    name: 'Matemáticas',
    colorValue: 0xFF5B4BDB,
    weekdays: <int>[1, 3, 5],
    startTime: '09:00',
    endTime: '10:30',
  );

  const Subject physics = Subject(
    id: 'physics',
    name: 'Física',
    colorValue: 0xFF00B894,
    weekdays: <int>[2],
    startTime: '07:00',
    endTime: '08:30',
  );

  AcademicTask buildTask({
    required String id,
    required String subjectId,
    required DateTime dueAt,
    int notificationId = 1,
  }) {
    return AcademicTask(
      id: id,
      title: 'Tarea $id',
      description: '',
      subjectId: subjectId,
      dueAt: dueAt,
      isCompleted: false,
      completedAt: null,
      reminderMinutesBefore: 30,
      notificationId: notificationId,
      createdAt: DateTime.now(),
    );
  }

  setUp(() async {
    StorageService.resetActiveAccount();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    notifications = _FakeNotificationService();
    homeWidget = _FakeHomeWidgetService();
    systemAlarms = _FakeSystemAlarmService();
    controller = ActivityController(
      notificationService: notifications,
      homeWidgetService: homeWidget,
      systemAlarmService: systemAlarms,
    );
    await controller.initialize();
  });

  test('aplica el estilo del gato a las notificaciones', () async {
    await controller.setSettings(
      const AppSettings(catColorStyle: CatColorStyle.orange),
    );

    expect(notifications.catStyle, CatColorStyle.orange);
  });

  test('initialize deja el estado listo y sin configurar', () {
    expect(controller.isLoading, isFalse);
    expect(controller.isConfigured, isFalse);
    expect(controller.subjects, isEmpty);
    expect(controller.tasks, isEmpty);
    expect(controller.overallProgress, 0);
  });

  test(
    'completeOnboarding ordena materias, persiste y marca configurado',
    () async {
      await controller.completeOnboarding(<Subject>[math, physics]);

      expect(controller.isConfigured, isTrue);
      expect(controller.subjects.first.id, 'physics');
      expect(controller.subjects.last.id, 'math');
      expect(notifications.permissionRequests, 1);
      expect(homeWidget.updates, greaterThan(0));

      final StorageService storage = await StorageService.create();
      expect(storage.loadOnboardingCompleted(), isTrue);
      expect(storage.loadSubjects(), hasLength(2));
    },
  );

  test(
    'initialize recupera datos persistidos y reprograma recordatorios',
    () async {
      await controller.completeOnboarding(<Subject>[math]);
      final DateTime dueAt = DateTime.now().add(const Duration(days: 1));
      await controller.addTask(
        buildTask(id: 'persisted', subjectId: math.id, dueAt: dueAt),
      );

      final _FakeNotificationService freshNotifications =
          _FakeNotificationService();
      final ActivityController restored = ActivityController(
        notificationService: freshNotifications,
        homeWidgetService: _FakeHomeWidgetService(),
      );
      await restored.initialize();

      expect(restored.isConfigured, isTrue);
      expect(restored.subjects, hasLength(1));
      expect(restored.tasks, hasLength(1));
      expect(freshNotifications.cancelAllCalls, 1);
      expect(freshNotifications.scheduled, contains(1));
    },
  );

  test(
    'addTask programa recordatorio y toggle lo cancela o reactiva',
    () async {
      await controller.completeOnboarding(<Subject>[math]);
      final DateTime dueAt = DateTime.now().add(const Duration(days: 1));
      await controller.addTask(
        buildTask(
          id: 'task-1',
          subjectId: math.id,
          dueAt: dueAt,
          notificationId: 42,
        ),
      );

      expect(controller.tasks, hasLength(1));
      expect(notifications.scheduled, contains(42));
      expect(controller.pendingTasks, hasLength(1));

      await controller.toggleTask('task-1');
      expect(controller.tasks.single.isCompleted, isTrue);
      expect(controller.tasks.single.completedAt, isNotNull);
      expect(notifications.cancelled, contains(42));
      expect(controller.overallProgress, 1);

      await controller.toggleTask('task-1');
      expect(controller.tasks.single.isCompleted, isFalse);
      expect(controller.tasks.single.completedAt, isNull);
      expect(notifications.scheduled.where((int id) => id == 42), hasLength(2));
      expect(controller.overallProgress, 0);
    },
  );

  test('las tareas con alarma usan la alarma nativa y no avisos normales', () async {
    await controller.completeOnboarding(<Subject>[math]);
    final DateTime dueAt = DateTime.now().add(const Duration(days: 1));
    final AcademicTask alarmTask = buildTask(
      id: 'task-alarm',
      subjectId: math.id,
      dueAt: dueAt,
      notificationId: 11,
    ).copyWith(isImportant: true, alarmEnabled: true);
    await controller.addTask(alarmTask);
    await controller.addTask(
      buildTask(
        id: 'task-normal',
        subjectId: math.id,
        dueAt: dueAt,
        notificationId: 12,
      ),
    );

    final List<AlarmAlert> alerts = notifications.payloads
        .map(AlarmAlert.fromPayload)
        .whereType<AlarmAlert>()
        .toList();
    expect(alerts.any((AlarmAlert item) => item.taskId == 'task-alarm'), isFalse);
    final AlarmAlert normal = alerts.firstWhere(
      (AlarmAlert item) => item.taskId == 'task-normal',
    );
    expect(normal.alarm, isFalse);
    expect(normal.sound, isTrue);
    expect(normal.vibration, isTrue);

    // Al agregarla se sincroniza en segundo plano (sin abrir el Reloj).
    expect(systemAlarms.interactiveCalls, <bool>[false]);
    expect(systemAlarms.ids, <int>[11]);

    final SystemAlarmResult result = await controller.scheduleAlarmFor(
      alarmTask,
    );
    expect(result.isScheduled, isTrue);
    expect(systemAlarms.interactiveCalls.last, isTrue);
    expect(systemAlarms.times.last, dueAt);
    expect(systemAlarms.labels.last, 'Tarea task-alarm');

    await controller.deleteTask('task-alarm');
    expect(systemAlarms.cancelled, contains(11));
  });

  test('calcula progreso por día y por semana', () async {
    await controller.completeOnboarding(<Subject>[math]);
    final DateTime today = AppDateUtils.dateOnly(DateTime.now());
    final DateTime tomorrow = today.add(const Duration(days: 1));

    await controller.addTask(
      buildTask(
        id: 'a',
        subjectId: math.id,
        dueAt: tomorrow.add(const Duration(hours: 8)),
        notificationId: 1,
      ),
    );
    await controller.addTask(
      buildTask(
        id: 'b',
        subjectId: math.id,
        dueAt: tomorrow.add(const Duration(hours: 9)),
        notificationId: 2,
      ),
    );

    expect(controller.tasksForDate(tomorrow), hasLength(2));
    expect(controller.progressForDate(tomorrow), 0);

    await controller.toggleTask('a');
    expect(controller.progressForDate(tomorrow), 0.5);
    expect(controller.weekProgress(tomorrow), 0.5);
    expect(controller.upcomingTasks(), hasLength(1));
    expect(controller.upcomingTasks().single.id, 'b');
  });

  test('deleteSubject elimina sus tareas y cancela recordatorios', () async {
    await controller.completeOnboarding(<Subject>[math, physics]);
    final DateTime dueAt = DateTime.now().add(const Duration(days: 1));
    await controller.addTask(
      buildTask(
        id: 'math-task',
        subjectId: math.id,
        dueAt: dueAt,
        notificationId: 7,
      ),
    );
    await controller.addTask(
      buildTask(
        id: 'physics-task',
        subjectId: physics.id,
        dueAt: dueAt,
        notificationId: 8,
      ),
    );

    await controller.deleteSubject(math.id);

    expect(controller.subjects, hasLength(1));
    expect(controller.subjects.single.id, physics.id);
    expect(controller.tasks, hasLength(1));
    expect(controller.tasks.single.id, 'physics-task');
    expect(notifications.cancelled, contains(7));
  });

  test('updateSubject y updateTask reemplazan datos existentes', () async {
    await controller.completeOnboarding(<Subject>[math]);
    await controller.updateSubject(math.copyWith(name: 'Álgebra'));

    expect(controller.subjectById(math.id)?.name, 'Álgebra');

    final DateTime dueAt = DateTime.now().add(const Duration(days: 2));
    await controller.addTask(
      buildTask(
        id: 'task-1',
        subjectId: math.id,
        dueAt: dueAt,
        notificationId: 3,
      ),
    );
    await controller.updateTask(
      controller.tasks.single.copyWith(title: 'Tarea editada'),
    );

    expect(controller.tasks.single.title, 'Tarea editada');
    expect(notifications.cancelled, contains(3));
    expect(notifications.scheduled, contains(3));
  });
}
