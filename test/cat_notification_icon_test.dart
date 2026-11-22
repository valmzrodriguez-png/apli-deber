import 'package:aplideber/core/utils/cat_notification_icon.dart';
import 'package:aplideber/data/models/cat_style.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('genera un PNG del gato para la notificación', () async {
    final List<int>? bytes = await CatNotificationIcon.bytesFor(
      CatColorStyle.orange,
    );

    expect(bytes, isNotNull);
    expect(bytes!.length, greaterThan(8));
    expect(bytes.sublist(0, 4), <int>[137, 80, 78, 71]);
  });
}
