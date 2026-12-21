import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/focus_blocker_service.dart';

/// Lo que hace el gato mientras estudias.
enum FocusCatState {
  studying('Estudiando contigo', '📚'),
  eating('Comiendo croquetas', '🐟'),
  playing('Jugando con su ovillo', '🧶'),
  sleeping('Durmiendo una siesta', '💤');

  const FocusCatState(this.label, this.emoji);

  final String label;
  final String emoji;
}

/// Modo estudio: temporizador + lista de apps bloqueadas.
class FocusController extends ChangeNotifier {
  FocusController({FocusBlockerService? blocker})
    : _blocker = blocker ?? FocusBlockerService();

  static const String _minutesKey = 'aplideber_focus_minutes_v1';
  static const String _packagesKey = 'aplideber_focus_packages_v1';
  static const String _endsAtKey = 'aplideber_focus_ends_at_v1';
  static const String _startedAtKey = 'aplideber_focus_started_at_v1';

  /// Cada cuánto cambia el gato de actividad.
  static const Duration stateDuration = Duration(seconds: 45);

  final FocusBlockerService _blocker;
  SharedPreferences? _preferences;
  Timer? _ticker;

  int _minutes = 25;
  Set<String> _blockedPackages = <String>{};
  DateTime? _startedAt;
  DateTime? _endsAt;
  bool _justFinished = false;

  bool get isSupported => _blocker.isSupported;
  int get minutes => _minutes;
  Set<String> get blockedPackages => Set<String>.unmodifiable(_blockedPackages);
  bool get isActive => _endsAt != null && DateTime.now().isBefore(_endsAt!);
  DateTime? get endsAt => _endsAt;

  /// true justo después de que el temporizador terminó solo.
  bool get justFinished => _justFinished;

  Duration get remaining {
    final DateTime? end = _endsAt;
    if (end == null) return Duration.zero;
    final Duration left = end.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  double get progress {
    final DateTime? start = _startedAt;
    final DateTime? end = _endsAt;
    if (start == null || end == null) return 0;
    final int total = end.difference(start).inMilliseconds;
    if (total <= 0) return 1;
    return (DateTime.now().difference(start).inMilliseconds / total).clamp(
      0.0,
      1.0,
    );
  }

  FocusCatState get catState {
    final DateTime? start = _startedAt;
    if (start == null) return FocusCatState.studying;
    final int step =
        DateTime.now().difference(start).inSeconds ~/ stateDuration.inSeconds;
    return FocusCatState.values[step % FocusCatState.values.length];
  }

  Future<void> initialize() async {
    _preferences = await SharedPreferences.getInstance();
    _minutes = _preferences!.getInt(_minutesKey) ?? 25;
    _blockedPackages = (_preferences!.getStringList(_packagesKey) ?? <String>[])
        .toSet();
    final int? endsAtMs = _preferences!.getInt(_endsAtKey);
    if (endsAtMs != null) {
      DateTime end = DateTime.fromMillisecondsSinceEpoch(endsAtMs);
      // Con la app cerrada, el gato pudo alargar la sesión.
      final DateTime? nativeEnd = await _blocker.sessionEndsAt();
      if (nativeEnd != null && nativeEnd.isAfter(end)) {
        end = nativeEnd;
        await _preferences!.setInt(_endsAtKey, end.millisecondsSinceEpoch);
      }
      if (end.isAfter(DateTime.now())) {
        _endsAt = end;
        final int? startedMs = _preferences!.getInt(_startedAtKey);
        _startedAt = startedMs == null
            ? end.subtract(Duration(minutes: _minutes))
            : DateTime.fromMillisecondsSinceEpoch(startedMs);
        _startTicker();
      } else {
        await _preferences!.remove(_endsAtKey);
        await _blocker.stop();
      }
    }
    notifyListeners();
  }

  Future<void> setMinutes(int value) async {
    _minutes = value.clamp(1, 240);
    await _preferences?.setInt(_minutesKey, _minutes);
    notifyListeners();
  }

  Future<void> toggleBlocked(String packageName, bool blocked) async {
    if (blocked) {
      _blockedPackages.add(packageName);
    } else {
      _blockedPackages.remove(packageName);
    }
    await _preferences?.setStringList(_packagesKey, _blockedPackages.toList());
    await resyncBlocker();
    notifyListeners();
  }

  Future<void> start({required String catName}) async {
    _catName = catName;
    _justFinished = false;
    _startedAt = DateTime.now();
    _endsAt = _startedAt!.add(Duration(minutes: _minutes));
    await _preferences?.setInt(_endsAtKey, _endsAt!.millisecondsSinceEpoch);
    await _preferences?.setInt(
      _startedAtKey,
      _startedAt!.millisecondsSinceEpoch,
    );
    await _pushToNative();
    _startTicker();
    notifyListeners();
  }

  Future<void> stop() => _finish(completed: false);

  String _catName = 'Gatito';

  Future<void> _pushToNative() => _blocker.start(
    packages: _blockedPackages,
    endsAt: _endsAt ?? DateTime.now(),
    catName: _catName,
  );

  Future<void> _finish({required bool completed}) async {
    _ticker?.cancel();
    _ticker = null;
    _startedAt = null;
    _endsAt = null;
    _justFinished = completed;
    await _preferences?.remove(_endsAtKey);
    await _blocker.stop();
    notifyListeners();
  }

  void clearFinished() {
    if (!_justFinished) return;
    _justFinished = false;
    notifyListeners();
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (Timer timer) async {
      await _applyPenalties();
      if (!timer.isActive) return;
      if (isActive) {
        notifyListeners();
      } else {
        unawaited(_finish(completed: true));
      }
    });
  }

  /// Recoge los minutos de castigo que el lado nativo sumó a la sesión.
  Future<void> _applyPenalties() async {
    final DateTime? current = _endsAt;
    if (current == null) return;
    final DateTime? nativeEnd = await _blocker.sessionEndsAt();
    // La sesión pudo terminar o cambiar mientras se consultaba.
    if (nativeEnd == null || _endsAt != current) return;
    // El lado nativo trabaja en milisegundos.
    if (nativeEnd.millisecondsSinceEpoch <= current.millisecondsSinceEpoch) {
      return;
    }
    _endsAt = nativeEnd;
    await _preferences?.setInt(_endsAtKey, nativeEnd.millisecondsSinceEpoch);
  }

  Future<FocusPermissions> permissions() => _blocker.permissions();

  /// Vuelve a enviar la sesión activa al lado nativo (p. ej. tras conceder
  /// los permisos con el Modo estudio ya encendido) para arrancar el bloqueo.
  Future<void> resyncBlocker() async {
    await _applyPenalties();
    if (isActive) await _pushToNative();
  }

  Future<void> openUsageAccessSettings() => _blocker.openUsageAccessSettings();

  Future<void> openOverlaySettings() => _blocker.openOverlaySettings();

  Future<void> openAppDetailsSettings() => _blocker.openAppDetailsSettings();

  Future<List<InstalledApp>> installedApps() => _blocker.installedApps();

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}
