import 'package:aplideber/services/alarm_alert_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('serializa y restaura sonido, vibración y alarma', () {
    const AlarmAlert alert = AlarmAlert(
      taskId: 'task-1',
      sound: false,
      vibration: true,
      alarm: true,
      tone: 'campana',
      title: 'Aviso',
      body: 'Entregar tarea',
    );

    final AlarmAlert? restored = AlarmAlert.fromPayload(alert.toPayload());

    expect(restored, isNotNull);
    expect(restored!.taskId, 'task-1');
    expect(restored.sound, isFalse);
    expect(restored.vibration, isTrue);
    expect(restored.alarm, isTrue);
    expect(restored.tone, 'campana');
    expect(restored.title, 'Aviso');
    expect(restored.body, 'Entregar tarea');
  });

  test('acepta payloads de versiones anteriores como ID de tarea', () {
    final AlarmAlert? restored = AlarmAlert.fromPayload('legacy-task-id');

    expect(restored, isNotNull);
    expect(restored!.taskId, 'legacy-task-id');
    expect(restored.sound, isTrue);
    expect(restored.vibration, isTrue);
    expect(restored.alarm, isTrue);
  });

  test('un payload vacío no produce alerta', () {
    expect(AlarmAlert.fromPayload(null), isNull);
    expect(AlarmAlert.fromPayload(''), isNull);
  });
}
