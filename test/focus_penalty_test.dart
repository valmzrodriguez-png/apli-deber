import 'package:aplideber/presentation/controllers/focus_controller.dart';
import 'package:aplideber/services/focus_blocker_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBlocker extends FocusBlockerService {
  DateTime? nativeEnd;

  @override
  Future<DateTime?> sessionEndsAt() async => nativeEnd;

  @override
  Future<void> start({
    required Set<String> packages,
    required DateTime endsAt,
    required String catName,
  }) async => nativeEnd = endsAt;

  @override
  Future<void> stop() async => nativeEnd = null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('el castigo nativo alarga la sesión y no se pierde al editar', () async {
    final _FakeBlocker blocker = _FakeBlocker();
    final FocusController focus = FocusController(blocker: blocker);
    addTearDown(focus.dispose);
    await focus.initialize();
    await focus.start(catName: 'Michi');
    final DateTime punished = focus.endsAt!.add(const Duration(minutes: 5));
    blocker.nativeEnd = punished;

    await focus.toggleBlocked('com.example.app', true);

    expect(focus.endsAt, punished);
    expect(blocker.nativeEnd, punished);
  });

  test('al reabrir la app se conserva el castigo aunque venciera el tiempo '
      'original', () async {
    final DateTime now = DateTime.now();
    SharedPreferences.setMockInitialValues(<String, Object>{
      'aplideber_focus_ends_at_v1': now
          .subtract(const Duration(minutes: 1))
          .millisecondsSinceEpoch,
    });
    final _FakeBlocker blocker = _FakeBlocker()
      ..nativeEnd = now.add(const Duration(minutes: 4));
    final FocusController focus = FocusController(blocker: blocker);
    addTearDown(focus.dispose);

    await focus.initialize();

    expect(focus.isActive, isTrue);
    expect(focus.endsAt, blocker.nativeEnd);
  });
}
