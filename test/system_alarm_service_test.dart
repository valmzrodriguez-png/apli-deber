import 'package:aplideber/services/system_alarm_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const MethodChannel channel = MethodChannel('com.aplideber.app/system_alarm');
  final TestDefaultBinaryMessengerBinding binding =
      TestDefaultBinaryMessengerBinding.instance;

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });

  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('envía la hora y la etiqueta de la tarea al Reloj del sistema', () async {
    Map<dynamic, dynamic>? arguments;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (MethodCall call) async {
        expect(call.method, 'open');
        arguments = call.arguments as Map<dynamic, dynamic>;
        return <String, Object?>{'status': 'opened'};
      },
    );

    final SystemAlarmResult result = await SystemAlarmService.instance
        .openClockAlarm(
          time: DateTime(2026, 11, 22, 7, 5),
          label: ' Resolver álgebra ',
        );

    expect(result.didOpen, isTrue);
    expect(arguments!['hour'], 7);
    expect(arguments!['minute'], 5);
    expect(arguments!['label'], 'Resolver álgebra');
  });

  test('convierte la ausencia de Reloj en un mensaje amigable', () async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (MethodCall call) async {
        throw PlatformException(
          code: 'NO_CLOCK_APP',
          message: 'No hay una app de Reloj compatible.',
        );
      },
    );

    final SystemAlarmResult result = await SystemAlarmService.instance
        .openClockAlarm(
          time: DateTime(2026, 11, 22, 18, 30),
          label: 'Tarea',
        );

    expect(result.didOpen, isFalse);
    expect(result.message, 'No hay una app de Reloj compatible.');
  });
}
