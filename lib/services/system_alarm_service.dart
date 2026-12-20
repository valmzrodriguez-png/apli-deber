import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum SystemAlarmStatus { opened, openedList, unavailable }

class SystemAlarmResult {
  const SystemAlarmResult({
    required this.status,
    required this.message,
  });

  final SystemAlarmStatus status;
  final String message;

  bool get didOpen => status != SystemAlarmStatus.unavailable;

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

abstract class SystemAlarmService {
  static const SystemAlarmService instance = _PlatformSystemAlarmService();

  Future<SystemAlarmResult> openClockAlarm({
    required DateTime time,
    required String label,
  });
}

class _PlatformSystemAlarmService implements SystemAlarmService {
  const _PlatformSystemAlarmService();

  static const MethodChannel _channel = MethodChannel(
    'com.aplideber.app/system_alarm',
  );

  @override
  Future<SystemAlarmResult> openClockAlarm({
    required DateTime time,
    required String label,
  }) async {
    final String effectiveLabel = label.trim().isEmpty
        ? 'Tarea de ApliDeber'
        : label.trim();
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
          'label': effectiveLabel,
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
