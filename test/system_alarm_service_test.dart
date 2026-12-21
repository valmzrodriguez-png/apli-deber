import 'package:aplideber/services/system_alarm_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAlarmScheduler implements AlarmScheduler {
  Set<AlarmPermission> missing = <AlarmPermission>{};
  bool failOnSchedule = false;
  bool exact = true;
  final List<AlarmPermission> requested = <AlarmPermission>[];
  final List<({int id, DateTime time, String label, String body})> scheduled =
      <({int id, DateTime time, String label, String body})>[];
  final List<int> cancelled = <int>[];

  @override
  Future<AlarmPermissionState> checkPermissions() async =>
      AlarmPermissionState(missing);

  @override
  Future<void> requestPermission(AlarmPermission permission) async =>
      requested.add(permission);

  @override
  Future<bool> schedule({
    required int id,
    required DateTime time,
    required String label,
    required String body,
    String tone = 'alarma',
    String customPath = '',
    bool vibration = true,
  }) async {
    if (failOnSchedule) throw PlatformException(code: 'SCHEDULE_FAILED');
    scheduled.add((id: id, time: time, label: label, body: body));
    return exact;
  }

  @override
  Future<void> cancel(int id) async => cancelled.add(id);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const MethodChannel channel = MethodChannel('com.aplideber.app/system_alarm');
  final TestDefaultBinaryMessengerBinding binding =
      TestDefaultBinaryMessengerBinding.instance;

  late FakeAlarmScheduler scheduler;
  late PlatformSystemAlarmService service;
  final DateTime future = DateTime.now().add(const Duration(days: 2));
  final DateTime alarmTime = DateTime(
    future.year,
    future.month,
    future.day,
    7,
    5,
  );

  void mockClock(Future<Object?>? Function(MethodCall call) handler) {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, handler);
  }

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    scheduler = FakeAlarmScheduler();
    service = PlatformSystemAlarmService(scheduler: scheduler);
  });

  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('programa la alarma interna con el nombre de la tarea', () async {
    final SystemAlarmResult result = await service.scheduleTaskAlarm(
      id: 42,
      time: alarmTime,
      label: ' Resolver álgebra ',
    );

    expect(result.isScheduled, isTrue);
    expect(result.didOpen, isTrue);
    expect(result.needsPermissions, isFalse);
    expect(result.message, 'Alarma programada para las 07:05.');
    expect(scheduler.scheduled.single.id, 42);
    expect(scheduler.scheduled.single.time, alarmTime);
    expect(scheduler.scheduled.single.label, 'Resolver álgebra');
    expect(scheduler.scheduled.single.body, 'Es hora de: Resolver álgebra');
  });

  test('usa etiqueta por defecto si la tarea no tiene nombre', () async {
    await service.scheduleTaskAlarm(id: 42, time: alarmTime, label: '   ');

    expect(scheduler.scheduled.single.label, 'Tarea de ApliDeber');
  });

  test('no programa alarmas en el pasado', () async {
    final SystemAlarmResult result = await service.scheduleTaskAlarm(
      id: 1,
      time: DateTime.now().subtract(const Duration(minutes: 1)),
      label: 'Tarea',
    );

    expect(result.didOpen, isFalse);
    expect(result.message, contains('ya pasó'));
    expect(scheduler.scheduled, isEmpty);
  });

  test('programa aunque falten permisos y los reporta', () async {
    scheduler.missing = <AlarmPermission>{AlarmPermission.notifications};
    scheduler.exact = false;

    final SystemAlarmResult result = await service.scheduleTaskAlarm(
      id: 1,
      time: alarmTime,
      label: 'Tarea',
    );

    expect(result.isScheduled, isTrue);
    expect(
      result.missing,
      <AlarmPermission>{
        AlarmPermission.notifications,
        AlarmPermission.exactAlarms,
      },
    );
  });

  test('si falla la alarma interna abre el Reloj como respaldo', () async {
    scheduler.failOnSchedule = true;
    Map<dynamic, dynamic>? arguments;
    mockClock((MethodCall call) async {
      expect(call.method, 'open');
      arguments = call.arguments as Map<dynamic, dynamic>;
      return <String, Object?>{'status': 'opened'};
    });

    final SystemAlarmResult result = await service.scheduleTaskAlarm(
      id: 1,
      time: alarmTime,
      label: ' Resolver álgebra ',
    );

    expect(result.status, SystemAlarmStatus.opened);
    expect(arguments!['hour'], 7);
    expect(arguments!['minute'], 5);
    expect(arguments!['label'], 'Resolver álgebra');
    expect(arguments!['skipUi'], isFalse);
  });

  test('modo Reloj envía skipUi y quita la alarma interna previa', () async {
    Map<dynamic, dynamic>? arguments;
    mockClock((MethodCall call) async {
      arguments = call.arguments as Map<dynamic, dynamic>;
      return <String, Object?>{'status': 'created'};
    });

    final SystemAlarmResult result = await service.scheduleTaskAlarm(
      id: 9,
      time: alarmTime,
      label: 'Examen',
      target: AlarmTarget.clock,
      skipClockUi: true,
    );

    expect(result.status, SystemAlarmStatus.created);
    expect(result.message, contains('07:05'));
    expect(arguments!['skipUi'], isTrue);
    expect(scheduler.scheduled, isEmpty);
    expect(scheduler.cancelled, <int>[9]);
  });

  test('sin Reloj compatible usa la alarma interna automáticamente', () async {
    mockClock((MethodCall call) async {
      throw PlatformException(code: 'NO_CLOCK_APP', message: 'Sin Reloj');
    });

    final SystemAlarmResult result = await service.scheduleTaskAlarm(
      id: 3,
      time: alarmTime,
      label: 'Tarea',
      target: AlarmTarget.clock,
    );

    expect(result.isScheduled, isTrue);
    expect(result.message, contains('usamos la alarma de ApliDeber'));
    expect(scheduler.scheduled.single.id, 3);
  });

  test('en modo no interactivo nunca abre el Reloj', () async {
    var clockOpened = false;
    mockClock((MethodCall call) async {
      clockOpened = true;
      return <String, Object?>{'status': 'opened'};
    });

    final SystemAlarmResult result = await service.scheduleTaskAlarm(
      id: 4,
      time: alarmTime,
      label: 'Tarea',
      target: AlarmTarget.clock,
      interactive: false,
    );

    expect(clockOpened, isFalse);
    expect(result.didOpen, isFalse);
    expect(scheduler.scheduled, isEmpty);
  });

  test('si todo falla devuelve un mensaje útil', () async {
    scheduler.failOnSchedule = true;
    mockClock((MethodCall call) async {
      throw PlatformException(code: 'NO_CLOCK_APP', message: 'Sin Reloj');
    });

    final SystemAlarmResult result = await service.scheduleTaskAlarm(
      id: 5,
      time: alarmTime,
      label: 'Tarea',
    );

    expect(result.didOpen, isFalse);
    expect(result.message, isNot(contains('manualmente')));
  });

  test('cancela una alarma por id', () async {
    await service.cancelAlarm(42);

    expect(scheduler.cancelled, <int>[42]);
  });

  test('pide permisos a través del programador nativo', () async {
    await service.requestPermission(AlarmPermission.batteryOptimization);

    expect(scheduler.requested, <AlarmPermission>[
      AlarmPermission.batteryOptimization,
    ]);
  });
}
