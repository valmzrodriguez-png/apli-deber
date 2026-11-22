import 'dart:math' as math;

class CatPosition {
  const CatPosition({this.x = defaultX, this.y = defaultY});

  static const double defaultX = 0.92;
  static const double defaultY = 0;

  final double x;
  final double y;

  CatPosition get clamped => CatPosition(
    x: _clamp(x),
    y: _clamp(y),
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'x': x,
    'y': y,
  };

  factory CatPosition.fromJson(Map<String, dynamic> json) {
    return CatPosition(
      x: _read(json['x'], defaultX),
      y: _read(json['y'], defaultY),
    ).clamped;
  }

  CatPosition copyWith({double? x, double? y}) =>
      CatPosition(x: x ?? this.x, y: y ?? this.y).clamped;

  static double _read(Object? value, double fallback) {
    final double parsed = value is num
        ? value.toDouble()
        : double.tryParse(value?.toString() ?? '') ?? fallback;
    return parsed.isFinite ? parsed : fallback;
  }

  static double _clamp(double value) =>
      math.min(1.0, math.max(0.0, value.isFinite ? value : 0.0));
}
