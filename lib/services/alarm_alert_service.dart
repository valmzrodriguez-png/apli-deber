import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class AlarmAlert {
  const AlarmAlert({
    required this.taskId,
    required this.sound,
    required this.vibration,
    required this.alarm,
    this.tone = 'alarma',
    this.path = '',
    this.title = 'Alarma de tarea',
    this.body = '',
  });

  static const String actionStop = 'stop_alarm';

  final String taskId;
  final bool sound;
  final bool vibration;
  final bool alarm;
  final String tone;
  final String path;
  final String title;
  final String body;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'k': 'alarm',
    't': taskId,
    's': sound,
    'v': vibration,
    'a': alarm,
    'o': tone,
    'p': path,
    'ti': title,
    'bo': body,
  };

  String toPayload() => jsonEncode(toJson());

  static AlarmAlert? fromPayload(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    if (!payload.trimLeft().startsWith('{')) {
      return AlarmAlert(
        taskId: payload,
        sound: true,
        vibration: true,
        alarm: true,
      );
    }
    try {
      final Object? decoded = jsonDecode(payload);
      if (decoded is! Map<String, dynamic>) {
        return AlarmAlert(
          taskId: payload,
          sound: true,
          vibration: true,
          alarm: true,
        );
      }
      if (decoded['k'] != 'alarm') {
        return AlarmAlert(
          taskId: (decoded['t'] as String?) ?? payload,
          sound: true,
          vibration: true,
          alarm: true,
        );
      }
      return AlarmAlert(
        taskId: (decoded['t'] as String?) ?? '',
        sound: decoded['s'] as bool? ?? true,
        vibration: decoded['v'] as bool? ?? true,
        alarm: decoded['a'] as bool? ?? true,
        tone: (decoded['o'] as String?) ?? 'alarma',
        path: (decoded['p'] as String?) ?? '',
        title: (decoded['ti'] as String?) ?? 'Alarma de tarea',
        body: (decoded['bo'] as String?) ?? '',
      );
    } catch (error) {
      debugPrint('Payload de alarma no válido, usando como ID: $error');
      return AlarmAlert(
        taskId: payload,
        sound: true,
        vibration: true,
        alarm: true,
      );
    }
  }
}

class AlarmAlertService {
  AlarmAlertService._();

  static final AlarmAlertService instance = AlarmAlertService._();

  static const String channelName = 'com.aplideber.app/alarm_alert';
  static const MethodChannel _channel = MethodChannel(channelName);
  static const List<int> vibrationPattern = <int>[
    0,
    450,
    200,
    450,
    200,
    900,
  ];

  Future<void> start(AlarmAlert alert) async {
    try {
      await _channel.invokeMethod<void>('start', <String, Object?>{
        'sound': alert.sound,
        'vibration': alert.vibration,
        'tone': alert.tone,
        'path': alert.path,
        'pattern': vibrationPattern,
      });
    } catch (error) {
      debugPrint('No se pudo iniciar sonido/vibración de alarma: $error');
    }
  }

  Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } catch (error) {
      debugPrint('No se pudo detener la alarma: $error');
    }
  }

  Future<void> openNotificationSettings() async {
    try {
      await _channel.invokeMethod<void>('openNotificationSettings');
    } catch (error) {
      debugPrint('No se pudieron abrir los ajustes de notificaciones: $error');
    }
  }

  Future<void> openExactAlarmSettings() async {
    try {
      await _channel.invokeMethod<void>('openExactAlarmSettings');
    } catch (error) {
      debugPrint('No se pudieron abrir los ajustes de alarmas exactas: $error');
    }
  }
}
