import 'package:aplideber/services/system_alarm_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAlarmScheduler implements AlarmScheduler {
  bool permissionsGranted = true;
  bool failOnSchedule = false;
  int permissionRequests = 0;
  final List<({int id, DateTime time, String label})> scheduled =
      <({int id, DateTime time, String label})>[];
  final List<int> cancelled = <int>[];

  @override
  Future<bool> ensurePermissions() async {
    permissionRequests++;
    return permissionsGranted;
  }

  @override
  Future<void> schedule({
    required int id,
    required DateTime time,
    required String label,
  }) async {
    if (failOnSchedule) throw PlatformException(code: 'SCHEDULE_FAILED');
    scheduled.add((id: id, time: time, label: label));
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

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    scheduler = FakeAlarmScheduler();
    service = PlatformSystemAlarmService(scheduler: scheduler);
  });

  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('programa la alarma sonora con fecha completa y etiqueta limpia',
      () async {
    final SystemAlarmResult result = await service.openClockAlarm(
      time: alarmTime,
      label: ' Resolver álgebra ',
    );

    expect(result.isScheduled, isTrue);
    expect(result.didOpen, isTrue);
    expect(result.message, 'Alarma programada para las 07:05.');
    expect(scheduler.permissionRequests, 1);
    expect(scheduler.scheduled, hasLength(1));
    expect(scheduler.scheduled.single.time, alarmTime);
    expect(scheduler.scheduled.single.label, 'Resolver álgebra');
    expect(
      scheduler.scheduled.single.id,
      PlatformSystemAlarmService.alarmIdFor(alarmTime),
    );
  });

  test('usa etiqueta por defecto si la tarea no tiene nombre', () async {
    await service.scheduleAlarm(time: alarmTime, label: '   ', id: 42);

    expect(scheduler.scheduled.single.id, 42);
    expect(scheduler.scheduled.single.label, 'Tarea de ApliDeber');
  });

  test('no programa alarmas en el pasado', () async {
    final SystemAlarmResult result = await service.scheduleAlarm(
      time: DateTime.now().subtract(const Duration(minutes: 1)),
      label: 'Tarea',
    );

    expect(result.isScheduled, isFalse);
    expect(result.message, contains('ya pasó'));
    expect(scheduler.scheduled, isEmpty);
  });

  test('avisa si se negaron las notificaciones', () async {
    scheduler.permissionsGranted = false;

    final SystemAlarmResult result = await service.scheduleAlarm(
      time: alarmTime,
      label: 'Tarea',
    );

    expect(result.isScheduled, isFalse);
    expect(result.message, contains('Activa las notificaciones'));
    expect(scheduler.scheduled, isEmpty);
  });

  test('si falla la programación abre el Reloj como respaldo', () async {
    scheduler.failOnSchedule = true;
    Map<dynamic, dynamic>? arguments;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (MethodCall call) async {
        expect(call.method, 'open');
        arguments = call.arguments as Map<dynamic, dynamic>;
        return <String, Object?>{'status': 'opened'};
      },
    );

    final SystemAlarmResult result = await service.openClockAlarm(
      time: alarmTime,
      label: ' Resolver álgebra ',
    );

    expect(result.status, SystemAlarmStatus.opened);
    expect(arguments!['hour'], 7);
    expect(arguments!['minute'], 5);
    expect(arguments!['label'], 'Resolver álgebra');
  });

  test('convierte la ausencia de Reloj en un mensaje amigable', () async {
    scheduler.failOnSchedule = true;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (MethodCall call) async {
        throw PlatformException(
          code: 'NO_CLOCK_APP',
          message: 'No hay una app de Reloj compatible.',
        );
      },
    );

    final SystemAlarmResult result = await service.openClockAlarm(
      time: alarmTime,
      label: 'Tarea',
    );

    expect(result.didOpen, isFalse);
    expect(result.message, 'No hay una app de Reloj compatible.');
  });

  test('cancela una alarma por id', () async {
    await service.cancelAlarm(42);

    expect(scheduler.cancelled, <int>[42]);
  });
}
