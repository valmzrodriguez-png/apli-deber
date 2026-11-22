import 'dart:typed_data';
import 'dart:ui' as ui;

import '../../data/models/cat_style.dart';
import '../../presentation/widgets/cat_mascot_widget.dart';

class CatNotificationIcon {
  CatNotificationIcon._();

  static const double _size = 128;
  static final Map<CatColorStyle, Uint8List?> _cache =
      <CatColorStyle, Uint8List?>{};

  static Future<Uint8List?> bytesFor(CatColorStyle style) async {
    if (_cache.containsKey(style)) return _cache[style];
    try {
      final ui.PictureRecorder recorder = ui.PictureRecorder();
      final ui.Canvas canvas = ui.Canvas(recorder);
      CatMascotPainter(
        style: style,
        isDark: false,
        happy: true,
      ).paint(canvas, const ui.Size(_size, _size));
      final ui.Picture picture = recorder.endRecording();
      final ui.Image image = await picture.toImage(
        _size.toInt(),
        _size.toInt(),
      );
      final ByteData? data = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      image.dispose();
      final Uint8List? bytes = data?.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      _cache[style] = bytes;
      return bytes;
    } catch (_) {
      _cache[style] = null;
      return null;
    }
  }
}
