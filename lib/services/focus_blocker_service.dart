import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class InstalledApp {
  const InstalledApp({required this.packageName, required this.label});

  final String packageName;
  final String label;
}

/// Permisos que necesita el bloqueo de apps en Android.
class FocusPermissions {
  const FocusPermissions({
    this.usageAccess = false,
    this.overlay = false,
    this.sdkInt = 0,
  });

  /// "Acceso a datos de uso": saber qué app está al frente.
  final bool usageAccess;

  /// "Mostrar sobre otras apps": dibujar al gato encima de la app bloqueada.
  final bool overlay;

  final int sdkInt;

  bool get allGranted => usageAccess && overlay;

  /// Android 13+ puede pedir "Permitir ajustes restringidos" en APKs
  /// instalados fuera de la Play Store.
  bool get mayNeedRestrictedSettings => sdkInt >= 33;
}

/// Puente con el bloqueo nativo del Modo estudio (Android).
///
/// Un servicio en primer plano mira con UsageStatsManager qué app está al
/// frente y, si está bloqueada, la tapa con una capa del gato
/// (SYSTEM_ALERT_WINDOW). En otras plataformas solo funciona el temporizador.
class FocusBlockerService {
  FocusBlockerService({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('com.aplideber.app/focus');

  final MethodChannel _channel;

  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<List<InstalledApp>> installedApps() async {
    if (!isSupported) return const <InstalledApp>[];
    try {
      final List<dynamic> raw =
          await _channel.invokeMethod<List<dynamic>>('installedApps') ??
          const <dynamic>[];
      return raw
          .whereType<Map<dynamic, dynamic>>()
          .map(
            (Map<dynamic, dynamic> item) => InstalledApp(
              packageName: item['packageName']?.toString() ?? '',
              label: item['label']?.toString() ?? '',
            ),
          )
          .where((InstalledApp app) => app.packageName.isNotEmpty)
          .toList();
    } on PlatformException catch (error) {
      debugPrint('No se pudo leer la lista de apps: $error');
      return const <InstalledApp>[];
    } on MissingPluginException {
      return const <InstalledApp>[];
    }
  }

  Future<FocusPermissions> permissions() async {
    if (!isSupported) return const FocusPermissions();
    try {
      final Map<dynamic, dynamic> raw =
          await _channel.invokeMethod<Map<dynamic, dynamic>>('permissions') ??
          const <dynamic, dynamic>{};
      return FocusPermissions(
        usageAccess: raw['usageAccess'] == true,
        overlay: raw['overlay'] == true,
        sdkInt: (raw['sdkInt'] as num?)?.toInt() ?? 0,
      );
    } on PlatformException {
      return const FocusPermissions();
    } on MissingPluginException {
      return const FocusPermissions();
    }
  }

  Future<void> openUsageAccessSettings() => _open('openUsageAccessSettings');

  Future<void> openOverlaySettings() => _open('openOverlaySettings');

  /// Ficha de la app en Ajustes: ahí está "⋮ > Permitir ajustes restringidos".
  Future<void> openAppDetailsSettings() => _open('openAppDetailsSettings');

  Future<void> _open(String method) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<bool>(method);
    } on PlatformException catch (error) {
      debugPrint('No se pudieron abrir los ajustes ($method): $error');
    } on MissingPluginException {
      return;
    }
  }

  Future<void> start({
    required Set<String> packages,
    required DateTime endsAt,
    required String catName,
  }) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('start', <String, dynamic>{
        'packages': packages.toList(),
        'endsAt': endsAt.millisecondsSinceEpoch,
        'catName': catName,
      });
    } on PlatformException catch (error) {
      debugPrint('No se pudo activar el bloqueo: $error');
    } on MissingPluginException {
      return;
    }
  }

  /// Fin de la sesión según el lado nativo, que la alarga cuando el gato
  /// castiga. null si no hay sesión nativa.
  Future<DateTime?> sessionEndsAt() async {
    if (!isSupported) return null;
    try {
      final int millis = await _channel.invokeMethod<int>('endsAt') ?? 0;
      return millis > 0 ? DateTime.fromMillisecondsSinceEpoch(millis) : null;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> stop() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('stop');
    } on PlatformException catch (error) {
      debugPrint('No se pudo desactivar el bloqueo: $error');
    } on MissingPluginException {
      return;
    }
  }
}
