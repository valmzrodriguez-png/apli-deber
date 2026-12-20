import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

enum SystemAlarmStatus { scheduled, opened, openedList, unavailable }

class SystemAlarmResult {
  const SystemAlarmResult({
    required this.status,
    required this.message,
  });

  final SystemAlarmStatus status;
  final String message;

  bool get didOpen => status != SystemAlarmStatus.unavailable;

  bool get isScheduled => status == SystemAlarmStatus.scheduled;

  factory SystemAlarmResult.scheduled(DateTime time) {
    final String hh = time.hour.toString().padLeft(2, '0');
    final String mm = time.minute.toString().padLeft(2, '0');
    return SystemAlarmResult(
      status: SystemAlarmStatus.scheduled,
      message: 'Alarma programada para las $hh:$mm.',
    );
  }

  factory SystemAlarmResult.fromPlatform(Object? response) {
    final Map<dynamic, dynamic>? data = response is Map ? response : null;
    final String? status = data?['status'] as String?;
    final String? detail = data?['message'] as String?;
    return switch (status) {
      'opened' => SystemAlarmResult(
        status: SystemAlarmStatus.opened,
        message: detail ?? 'Tarea guardada. Confirma la alarma en Reloj.',
      ),
      'openedList' => SystemAlarmResult(
        status: SystemAlarmStatus.openedList,
        message:
            detail ?? 'Se abrió Reloj. Crea la alarma con la hora de la tarea.',
      ),
      _ => SystemAlarmResult.unavailable(detail),
    };
  }

  factory SystemAlarmResult.unavailable([String? detail]) {
    final String message = detail?.trim() ?? '';
    return SystemAlarmResult(
      status: SystemAlarmStatus.unavailable,
      message: message.isNotEmpty
          ? message
          : 'No encontramos una app de Reloj compatible. Crea la alarma manualmente.',
    );
  }
}

/// Programa alarmas sonoras propias de la app (funcionan con la app cerrada).
abstract class AlarmScheduler {
  /// Pide permisos de notificaciones, alarma exacta y pantalla completa.
  /// Devuelve `false` si el usuario negó las notificaciones.
  Future<bool> ensurePermissions();

  Future<void> schedule({
    required int id,
    required DateTime time,
    required String label,
  });

  Future<void> cancel(int id);
}

class LocalNotificationsAlarmScheduler implements AlarmScheduler {
  LocalNotificationsAlarmScheduler([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  /// Canal nuevo: Android no actualiza el sonido de un canal ya creado.
  static const String channelId = 'apli_deber_alarma_sonora';
  static const String channelName = 'Alarmas de tareas';

  /// FLAG_INSISTENT: el sonido se repite hasta que el usuario lo atienda.
  static const int _flagInsistent = 4;

  final FlutterLocalNotificationsPlugin _plugin;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<bool> ensurePermissions() async {
    final AndroidFlutterLocalNotificationsPlugin? android = _android;
    if (android == null) return false;
    final bool notifications =
        await android.requestNotificationsPermission() ?? false;
    await android.requestExactAlarmsPermission();
    await android.requestFullScreenIntentPermission();
    return notifications;
  }

  @override
  Future<void> schedule({
    required int id,
    required DateTime time,
    required String label,
  }) async {
    final AndroidNotificationDetails android = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: 'Suena a la hora de tus tareas y entregas.',
      icon: '@mipmap/ic_launcher',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      playSound: true,
      enableVibration: true,
      fullScreenIntent: true,
      visibility: NotificationVisibility.public,
      ongoing: true,
      autoCancel: false,
      additionalFlags: Int32List.fromList(<int>[_flagInsistent]),
    );
    await _plugin.zonedSchedule(
      id,
      'Alarma de ApliDeber',
      label,
      // Instante absoluto en UTC: no depende de la zona configurada.
      tz.TZDateTime.from(time.toUtc(), tz.UTC),
      NotificationDetails(android: android),
      androidScheduleMode: AndroidScheduleMode.alarmClock,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: 'alarm:$id',
    );
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id);
}

abstract class SystemAlarmService {
  static SystemAlarmService instance = PlatformSystemAlarmService();

  Future<SystemAlarmResult> openClockAlarm({
    required DateTime time,
    required String label,
  });
}

class PlatformSystemAlarmService implements SystemAlarmService {
  PlatformSystemAlarmService({AlarmScheduler? scheduler})
    : _scheduler = scheduler ?? LocalNotificationsAlarmScheduler();

  static const MethodChannel _channel = MethodChannel(
    'com.aplideber.app/system_alarm',
  );

  final AlarmScheduler _scheduler;

  static String _cleanLabel(String label) =>
      label.trim().isEmpty ? 'Tarea de ApliDeber' : label.trim();

  /// Id estable por minuto: reprogramar la misma hora reemplaza la alarma.
  static int alarmIdFor(DateTime time) =>
      (time.millisecondsSinceEpoch ~/ 60000) & 0x7fffffff;

  /// Programa la alarma sonora propia. No abre el Reloj.
  Future<SystemAlarmResult> scheduleAlarm({
    required DateTime time,
    required String label,
    int? id,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return SystemAlarmResult.unavailable(
        'Las alarmas sonoras solo están disponibles en Android.',
      );
    }
    if (!time.isAfter(DateTime.now())) {
      return SystemAlarmResult.unavailable(
        'La hora de la alarma ya pasó. Elige una hora futura.',
      );
    }
    try {
      final bool allowed = await _scheduler.ensurePermissions();
      if (!allowed) {
        return SystemAlarmResult.unavailable(
          'Activa las notificaciones de ApliDeber para que la alarma suene.',
        );
      }
      await _scheduler.schedule(
        id: id ?? alarmIdFor(time),
        time: time,
        label: _cleanLabel(label),
      );
      return SystemAlarmResult.scheduled(time);
    } catch (error) {
      debugPrint('No se pudo programar la alarma: $error');
      return SystemAlarmResult.unavailable(
        'No se pudo programar la alarma en este dispositivo.',
      );
    }
  }

  Future<void> cancelAlarm(int id) => _scheduler.cancel(id);

  /// Programa la alarma propia; si falla, abre el Reloj como respaldo.
  @override
  Future<SystemAlarmResult> openClockAlarm({
    required DateTime time,
    required String label,
  }) async {
    final SystemAlarmResult scheduled = await scheduleAlarm(
      time: time,
      label: label,
    );
    if (scheduled.isScheduled) return scheduled;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return SystemAlarmResult.unavailable(
        'Este dispositivo no permite abrir el Reloj desde ApliDeber. '
        'Crea la alarma manualmente.',
      );
    }
    try {
      final Object? response = await _channel.invokeMethod<Object?>(
        'open',
        <String, Object?>{
          'hour': time.hour,
          'minute': time.minute,
          'label': _cleanLabel(label),
        },
      );
      return SystemAlarmResult.fromPlatform(response);
    } on PlatformException catch (error) {
      final String detail = error.message?.trim() ?? '';
      return SystemAlarmResult.unavailable(detail.isEmpty ? null : detail);
    } catch (error) {
      debugPrint('No se pudo abrir la alarma del sistema: $error');
      return SystemAlarmResult.unavailable();
    }
  }
}
