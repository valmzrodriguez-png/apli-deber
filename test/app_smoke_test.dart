import 'dart:convert';

import 'package:aplideber/app.dart';
import 'package:aplideber/data/models/academic_task.dart';
import 'package:aplideber/data/models/app_user.dart';
import 'package:aplideber/data/models/subject.dart';
import 'package:aplideber/presentation/controllers/activity_controller.dart';
import 'package:aplideber/presentation/controllers/auth_controller.dart';
import 'package:aplideber/presentation/controllers/cat_position_controller.dart';
import 'package:aplideber/presentation/controllers/focus_controller.dart';
import 'package:aplideber/presentation/controllers/settings_controller.dart';
import 'package:aplideber/presentation/controllers/study_controller.dart';
import 'package:aplideber/presentation/screens/settings_screen.dart';
import 'package:aplideber/services/home_widget_service.dart';
import 'package:aplideber/services/notification_service.dart';
import 'package:aplideber/services/storage_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SilentNotificationService extends NotificationService {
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

class _SilentHomeWidgetService extends HomeWidgetService {
  @override
  Future<void> update({
    required List<AcademicTask> tasks,
    required List<Subject> subjects,
    required DateTime date,
  }) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('es');
  });

  setUp(() {
    StorageService.resetActiveAccount();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<ActivityController> buildController() async {
    final ActivityController controller = ActivityController(
      notificationService: _SilentNotificationService(),
      homeWidgetService: _SilentHomeWidgetService(),
    );
    await controller.initialize();
    return controller;
  }

  Future<Widget> buildApp(ActivityController activity) async {
    final AuthController auth = AuthController();
    await auth.initialize();
    await auth.signIn(name: 'Ana', email: 'ana@example.com');
    final SettingsController settings = SettingsController();
    await settings.initialize();
    final StudyController study = StudyController();
    await study.initialize();
    final CatPositionController catPosition = CatPositionController();
    final FocusController focus = FocusController();
    await catPosition.initialize();

    return MultiProvider(
      providers: <ChangeNotifierProvider<ChangeNotifier>>[
        ChangeNotifierProvider<ActivityController>.value(value: activity),
        ChangeNotifierProvider<AuthController>.value(value: auth),
        ChangeNotifierProvider<SettingsController>.value(value: settings),
        ChangeNotifierProvider<StudyController>.value(value: study),
        ChangeNotifierProvider<CatPositionController>.value(
          value: catPosition,
        ),
        ChangeNotifierProvider<FocusController>.value(value: focus),
      ],
      child: const ApliDeberApp(),
    );
  }

  testWidgets('muestra el onboarding cuando no hay configuración', (
    WidgetTester tester,
  ) async {
    final ActivityController controller = await buildController();

    await tester.pumpWidget(await buildApp(controller));
    await tester.pumpAndSettle();

    expect(find.text('Bienvenido a ApliDeber'), findsOneWidget);
    expect(find.text('¿Cuántas materias tienes?'), findsOneWidget);
    expect(find.byType(MaterialApp), findsOneWidget);
  });

  testWidgets('muestra la pantalla principal tras completar el onboarding', (
    WidgetTester tester,
  ) async {
    final ActivityController controller = await buildController();
    await controller.completeOnboarding(<Subject>[
      const Subject(
        id: 'subject-1',
        name: 'Matemáticas',
        colorValue: 0xFF5B4BDB,
        weekdays: <int>[1, 2, 3, 4, 5],
        startTime: '07:00',
        endTime: '08:30',
      ),
    ]);

    await tester.pumpWidget(await buildApp(controller));
    await tester.pumpAndSettle();

    expect(find.text('Bienvenido a ApliDeber'), findsNothing);
    expect(find.byType(MaterialApp), findsOneWidget);
  });

  testWidgets('abre configuración aunque haya ajustes antiguos', (
    WidgetTester tester,
  ) async {
    const AppUser savedUser = AppUser(
      id: 'ana-id',
      name: 'Ana',
      email: 'ana@example.com',
    );
    SharedPreferences.setMockInitialValues(<String, Object>{
      'aplideber_user_v1': jsonEncode(savedUser.toJson()),
      'aplideber_accounts_v1': jsonEncode(<String, dynamic>{
        'email:ana@example.com': savedUser.toJson(),
      }),
      'aplideber_settings_v1_acc_ana-id': jsonEncode(<String, dynamic>{
        'defaultReminderMinutes': 15,
        'notificationTone': 'tono-antiguo',
        'alarmSound': 'personalizado',
        'widgetSize': 'gigante',
      }),
    });
    final ActivityController controller = await buildController();
    await controller.completeOnboarding(<Subject>[
      const Subject(
        id: 'subject-1',
        name: 'Matemáticas',
        colorValue: 0xFF5B4BDB,
        weekdays: <int>[1, 2, 3, 4, 5],
        startTime: '07:00',
        endTime: '08:30',
      ),
    ]);

    await tester.pumpWidget(await buildApp(controller));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Más'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Configuración'));
    await tester.pumpAndSettle();

    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text('Recordatorios'), findsOneWidget);
    final Finder settingsScroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Mascota gato'),
      300,
      scrollable: settingsScroll,
    );
    expect(find.text('Mascota gato'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Color del gato'),
      300,
      scrollable: settingsScroll,
    );
    expect(find.text('Color del gato'), findsOneWidget);
  });
}
