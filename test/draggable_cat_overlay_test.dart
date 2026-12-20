import 'package:aplideber/data/models/academic_task.dart';
import 'package:aplideber/data/models/subject.dart';
import 'package:aplideber/presentation/controllers/activity_controller.dart';
import 'package:aplideber/presentation/controllers/cat_position_controller.dart';
import 'package:aplideber/presentation/widgets/draggable_cat_overlay.dart';
import 'package:aplideber/services/home_widget_service.dart';
import 'package:aplideber/services/notification_service.dart';
import 'package:aplideber/services/storage_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SilentNotifications extends NotificationService {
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

class _SilentHomeWidget extends HomeWidgetService {
  @override
  Future<void> update({
    required List<AcademicTask> tasks,
    required List<Subject> subjects,
    required DateTime date,
  }) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    StorageService.resetActiveAccount();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('el gato se arrastra y guarda su posición', (
    WidgetTester tester,
  ) async {
    final ActivityController activity = ActivityController(
      notificationService: _SilentNotifications(),
      homeWidgetService: _SilentHomeWidget(),
    );
    await activity.initialize();
    final CatPositionController positions = CatPositionController();
    await positions.initialize();

    await tester.pumpWidget(
      MultiProvider(
        providers: <ChangeNotifierProvider<ChangeNotifier>>[
          ChangeNotifierProvider<ActivityController>.value(value: activity),
          ChangeNotifierProvider<CatPositionController>.value(
            value: positions,
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: Stack(children: <Widget>[DraggableCatOverlay()])),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final double initialX = positions.position.x;
    await tester.drag(
      find.bySemanticsLabel('Mascota de ApliDeber'),
      const Offset(-120, 160),
    );
    await tester.pumpAndSettle();

    expect(positions.position.x, lessThan(initialX));
    expect(positions.position.y, greaterThan(0));

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('aplideber_cat_position_v1'), isNotNull);
  });

  testWidgets('el gato alterna la burbuja sin borrar su mensaje', (
    WidgetTester tester,
  ) async {
    final ActivityController activity = ActivityController(
      notificationService: _SilentNotifications(),
      homeWidgetService: _SilentHomeWidget(),
    );
    await activity.initialize();
    final CatPositionController positions = CatPositionController();
    await positions.initialize();

    await tester.pumpWidget(
      MultiProvider(
        providers: <ChangeNotifierProvider<ChangeNotifier>>[
          ChangeNotifierProvider<ActivityController>.value(value: activity),
          ChangeNotifierProvider<CatPositionController>.value(
            value: positions,
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: Stack(children: <Widget>[DraggableCatOverlay()])),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('¡Miau!'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Mascota de ApliDeber'));
    await tester.pumpAndSettle();
    expect(find.textContaining('¡Miau!'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Mascota de ApliDeber'));
    await tester.pumpAndSettle();
    expect(find.textContaining('¡Miau!'), findsOneWidget);
  });
}
