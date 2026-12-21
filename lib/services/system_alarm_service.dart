import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Dónde se crea la alarma de una tarea.
enum AlarmTarget {
  /// Alarma propia de ApliDeber (AlarmManager.setAlarmClock + servicio).
  app,

  /// App de Reloj del teléfono (AlarmClock.ACTION_SET_ALARM).
  clock;

  static AlarmTarget fromId(String? id) =>
      id == 'clock' ? AlarmTarget.clock : AlarmTarget.app;

  String get id => name;
}

/// Permisos que necesita la alarma interna para sonar con la app cerrada.
enum AlarmPermission {
  notifications(
    'Notificaciones',
    'Para mostrar la alarma y el botón "Detener".',
  ),
  exactAlarms(
    'Alarmas y recordatorios',
    'Para que suene a la hora exacta, incluso en reposo (Doze).',
  ),
  fullScreen(
    'Pantalla completa',
    'Para encender la pantalla y mostrar la alarma sobre el bloqueo.',
  ),
  batteryOptimization(
    'Sin restricción de batería',
    'Evita que el ahorro de batería del fabricante cancele la alarma.',
  );

  const AlarmPermission(this.title, this.description);

  final String title;
  final String description;
}

class AlarmPermissionState {
  const AlarmPermissionState(this.missing);

  static const AlarmPermissionState granted = AlarmPermissionState(
    <AlarmPermission>{},
  );

  final Set<AlarmPermission> missing;

  bool isGranted(AlarmPermission permission) => !missing.contains(permission);

  bool get allGranted => missing.isEmpty;

  /// Sin estos dos la alarma podría no sonar o no poder detenerse.
  bool get hasCriticalMissing =>
      missing.contains(AlarmPermission.notifications) ||
      missing.contains(AlarmPermission.exactAlarms);
}

enum SystemAlarmStatus {
  /// Alarma interna programada.
  scheduled,

  /// Se abrió el Reloj con la alarma prellenada (el usuario confirma).
  opened,

  /// El Reloj creó la alarma directamente (EXTRA_SKIP_UI).
  created,

  /// Solo se pudo abrir la lista de alarmas del Reloj.
  openedList,

  unavailable,
}

class SystemAlarmResult {
  const SystemAlarmResult({
    required this.status,
    required this.message,
    this.missing = const <AlarmPermission>{},
  });

  final SystemAlarmStatus status;
  final String message;

  /// Permisos pendientes que pueden hacer que la alarma interna falle.
  final Set<AlarmPermission> missing;

  bool get didOpen => status != SystemAlarmStatus.unavailable;

  bool get isScheduled => status == SystemAlarmStatus.scheduled;

  bool get needsPermissions => missing.isNotEmpty;

  static String _hhmm(DateTime time) =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';

  factory SystemAlarmResult.scheduled(
    DateTime time, {
    Set<AlarmPermission> missing = const <AlarmPermission>{},
    String? note,
  }) {
    final String base = 'Alarma programada para las ${_hhmm(time)}.';
    return SystemAlarmResult(
      status: SystemAlarmStatus.scheduled,
      message: note == null ? base : '$note $base',
      missing: missing,
    );
  }

  factory SystemAlarmResult.fromPlatform(Object? response, DateTime time) {
    final Map<dynamic, dynamic>? data = response is Map ? response : null;
    final String? status = data?['status'] as String?;
    return switch (status) {
      'created' => SystemAlarmResult(
        status: SystemAlarmStatus.created,
        message: 'Alarma creada en Reloj para las ${_hhmm(time)}.',
      ),
      'opened' => const SystemAlarmResult(
        status: SystemAlarmStatus.opened,
        message: 'Tarea guardada. Confirma la alarma en Reloj.',
      ),
      'openedList' => SystemAlarmResult(
        status: SystemAlarmStatus.openedList,
        message:
            'Se abrió Reloj. Crea la alarma para las ${_hhmm(time)} '
            'con el nombre de la tarea.',
      ),
      _ => SystemAlarmResult.unavailable(),
    };
  }

  factory SystemAlarmResult.unavailable([String? detail]) {
    final String message = detail?.trim() ?? '';
    return SystemAlarmResult(
      status: SystemAlarmStatus.unavailable,
      message: message.isNotEmpty
          ? message
          : 'No se pudo programar la alarma. Revisa los permisos e inténtalo de nuevo.',
    );
  }
}

/// Puente con el programador nativo de alarmas (inyectable para pruebas).
abstract class AlarmScheduler {
  Future<AlarmPermissionState> checkPermissions();

  /// Pide el permiso o abre la pantalla de ajustes correspondiente.
  Future<void> requestPermission(AlarmPermission permission);

  /// Programa la alarma. Devuelve `true` si quedó exacta.
  Future<bool> schedule({
    required int id,
    required DateTime time,
    required String label,
    required String body,
    String tone = 'alarma',
    String customPath = '',
    bool vibration = true,
  });

  Future<void> cancel(int id);
}

class NativeAlarmScheduler implements AlarmScheduler {
  NativeAlarmScheduler([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const MethodChannel _channel = MethodChannel(
    'com.aplideber.app/alarm_scheduler',
  );
  static const List<int> _pattern = <int>[0, 450, 200, 450, 200, 900];

  final FlutterLocalNotificationsPlugin _plugin;

  @override
  Future<AlarmPermissionState> checkPermissions() async {
    final Map<dynamic, dynamic>? state = await _channel
        .invokeMethod<Map<dynamic, dynamic>>('permissionState');
    if (state == null) return AlarmPermissionState.granted;
    return AlarmPermissionState(<AlarmPermission>{
      for (final AlarmPermission permission in AlarmPermission.values)
        if (state[permission.name] == false) permission,
    });
  }

  @override
  Future<void> requestPermission(AlarmPermission permission) async {
    switch (permission) {
      case AlarmPermission.notifications:
        final AndroidFlutterLocalNotificationsPlugin? android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        final bool granted =
            await android?.requestNotificationsPermission() ?? false;
        // Si el usuario ya lo negó antes, Android no vuelve a preguntar:
        // abrimos los ajustes de notificaciones de la app.
        if (!granted) await _channel.invokeMethod<void>('openNotificationSettings');
      case AlarmPermission.exactAlarms:
        await _channel.invokeMethod<void>('openExactAlarmSettings');
      case AlarmPermission.fullScreen:
        await _channel.invokeMethod<void>('openFullScreenSettings');
      case AlarmPermission.batteryOptimization:
        await _channel.invokeMethod<void>('requestIgnoreBatteryOptimizations');
    }
  }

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
    final Map<dynamic, dynamic>? response = await _channel
        .invokeMethod<Map<dynamic, dynamic>>('schedule', <String, Object?>{
          'alarmId': id,
          'triggerAtMillis': time.millisecondsSinceEpoch,
          'title': label,
          'body': body,
          'payload': 'alarm:$id',
          'sound': true,
          'vibration': vibration,
          'tone': customPath.isNotEmpty ? 'custom' : tone,
          'path': customPath,
          'pattern': _pattern,
        });
    return response?['mode'] == 'exact';
  }

  @override
  Future<void> cancel(int id) =>
      _channel.invokeMethod<void>('cancel', <String, Object?>{'alarmId': id});
}

abstract class SystemAlarmService {
  static SystemAlarmService instance = PlatformSystemAlarmService();

  /// Crea la alarma de una tarea con su nombre como etiqueta.
  ///
  /// Con [AlarmTarget.app] programa la alarma interna; si falla, intenta el
  /// Reloj. Con [AlarmTarget.clock] abre el Reloj; si no hay uno compatible,
  /// programa la alarma interna automáticamente.
  ///
  /// Con [interactive] en `false` (re-sincronización en segundo plano) nunca
  /// abre el Reloj: solo programa o actualiza la alarma interna.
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
  });

  Future<void> cancelAlarm(int id);

  Future<AlarmPermissionState> checkPermissions();

  Future<void> requestPermission(AlarmPermission permission);
}

class PlatformSystemAlarmService implements SystemAlarmService {
  PlatformSystemAlarmService({AlarmScheduler? scheduler})
    : _scheduler = scheduler ?? NativeAlarmScheduler();

  static const MethodChannel _clockChannel = MethodChannel(
    'com.aplideber.app/system_alarm',
  );

  final AlarmScheduler _scheduler;

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static String cleanLabel(String label) =>
      label.trim().isEmpty ? 'Tarea de ApliDeber' : label.trim();

  @override
  Future<AlarmPermissionState> checkPermissions() async {
    if (!_isAndroid) return AlarmPermissionState.granted;
    try {
      return await _scheduler.checkPermissions();
    } catch (error) {
      debugPrint('No se pudieron revisar los permisos de alarma: $error');
      return AlarmPermissionState.granted;
    }
  }

  @override
  Future<void> requestPermission(AlarmPermission permission) async {
    if (!_isAndroid) return;
    try {
      await _scheduler.requestPermission(permission);
    } catch (error) {
      debugPrint('No se pudo pedir el permiso $permission: $error');
    }
  }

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
    if (!_isAndroid) {
      return SystemAlarmResult.unavailable(
        'Las alarmas solo están disponibles en la app de Android.',
      );
    }
    if (!time.isAfter(DateTime.now())) {
      return SystemAlarmResult.unavailable(
        'La hora de la alarma ya pasó. Elige una hora futura.',
      );
    }
    final String name = cleanLabel(label);

    if (!interactive) {
      if (target == AlarmTarget.clock) return SystemAlarmResult.unavailable();
      return _scheduleInternal(
        id: id,
        time: time,
        label: name,
        tone: tone,
        customPath: customPath,
        vibration: vibration,
      );
    }

    if (target == AlarmTarget.clock) {
      final SystemAlarmResult clock = await openClockAlarm(
        time: time,
        label: name,
        skipUi: skipClockUi,
      );
      if (clock.didOpen) {
        // La alarma del Reloj no se puede cancelar desde aquí: quitamos
        // cualquier alarma interna previa de esta tarea para no duplicar.
        await _cancelInternal(id);
        return clock;
      }
      return _scheduleInternal(
        id: id,
        time: time,
        label: name,
        tone: tone,
        customPath: customPath,
        vibration: vibration,
        note: 'No se pudo abrir Reloj; usamos la alarma de ApliDeber.',
      );
    }

    final SystemAlarmResult internal = await _scheduleInternal(
      id: id,
      time: time,
      label: name,
      tone: tone,
      customPath: customPath,
      vibration: vibration,
    );
    if (internal.isScheduled) return internal;
    // Respaldo: si el programador interno falló, intentamos el Reloj.
    final SystemAlarmResult clock = await openClockAlarm(
      time: time,
      label: name,
      skipUi: skipClockUi,
    );
    return clock.didOpen ? clock : internal;
  }

  Future<SystemAlarmResult> _scheduleInternal({
    required int id,
    required DateTime time,
    required String label,
    required String tone,
    required String customPath,
    required bool vibration,
    String? note,
  }) async {
    try {
      final bool exact = await _scheduler.schedule(
        id: id,
        time: time,
        label: label,
        body: 'Es hora de: $label',
        tone: tone,
        customPath: customPath,
        vibration: vibration,
      );
      final AlarmPermissionState permissions = await checkPermissions();
      final Set<AlarmPermission> missing = <AlarmPermission>{
        ...permissions.missing,
        if (!exact) AlarmPermission.exactAlarms,
      };
      return SystemAlarmResult.scheduled(time, missing: missing, note: note);
    } catch (error) {
      debugPrint('No se pudo programar la alarma interna: $error');
      return SystemAlarmResult.unavailable(
        'No se pudo programar la alarma en este dispositivo.',
      );
    }
  }

  Future<void> _cancelInternal(int id) async {
    try {
      await _scheduler.cancel(id);
    } catch (error) {
      debugPrint('No se pudo cancelar la alarma $id: $error');
    }
  }

  /// Abre la app de Reloj con la hora y el nombre de la tarea.
  Future<SystemAlarmResult> openClockAlarm({
    required DateTime time,
    required String label,
    bool skipUi = false,
  }) async {
    if (!_isAndroid) {
      return SystemAlarmResult.unavailable(
        'Este dispositivo no permite abrir el Reloj desde ApliDeber.',
      );
    }
    try {
      final Object? response = await _clockChannel.invokeMethod<Object?>(
        'open',
        <String, Object?>{
          'hour': time.hour,
          'minute': time.minute,
          'label': cleanLabel(label),
          'skipUi': skipUi,
        },
      );
      return SystemAlarmResult.fromPlatform(response, time);
    } on PlatformException catch (error) {
      final String detail = error.message?.trim() ?? '';
      return SystemAlarmResult.unavailable(detail.isEmpty ? null : detail);
    } catch (error) {
      debugPrint('No se pudo abrir la alarma del sistema: $error');
      return SystemAlarmResult.unavailable();
    }
  }

  @override
  Future<void> cancelAlarm(int id) async {
    if (!_isAndroid) return;
    await _cancelInternal(id);
  }
}
