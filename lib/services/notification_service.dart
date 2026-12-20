import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../core/constants/app_constants.dart';
import '../core/utils/cat_notification_icon.dart';
import '../data/models/cat_style.dart';
import 'alarm_alert_service.dart';

enum SchedulePermissionStatus { ok, notifications, exactAlarms, both }

@pragma('vm:entry-point')
void backgroundNotificationResponseCallback(NotificationResponse response) {
  if (response.actionId == AlarmAlert.actionStop) {
    unawaited(AlarmAlertService.instance.stop());
  }
}

class NotificationService {
  NotificationService();

  static final NotificationService instance = NotificationService();

  static const String _nativeAlarmIdsKey = 'aplideber_native_alarm_ids_v1';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final ValueNotifier<AlarmAlert?> alertNotifier =
      ValueNotifier<AlarmAlert?>(null);

  bool _initialized = false;
  bool _permissionsRequested = false;
  bool _timezoneResolved = false;
  final Set<int> _nativeAlarmIds = <int>{};

  bool playSound = true;
  bool vibrationEnabled = true;
  bool alarmsEnabled = true;
  String alarmSound = 'alarma';
  String customAlarmPath = '';
  CatColorStyle catStyle = CatColorStyle.black;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    tz_data.initializeTimeZones();
    try {
      final dynamic localTimezone = await FlutterTimezone.getLocalTimezone();
      final String timezoneName = localTimezone is String
          ? localTimezone
          : localTimezone.name as String;
      tz.setLocalLocation(tz.getLocation(timezoneName));
      _timezoneResolved = true;
    } catch (error) {
      _timezoneResolved = false;
      tz.setLocalLocation(tz.getLocation('UTC'));
      debugPrint('Zona horaria local no disponible, usando UTC: $error');
    }

    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@drawable/ic_stat_notify');
    const DarwinInitializationSettings darwinSettings =
        DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        );
    const InitializationSettings settings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
    );

    try {
      await _plugin.initialize(
        settings,
        onDidReceiveNotificationResponse: handleResponse,
        onDidReceiveBackgroundNotificationResponse:
            backgroundNotificationResponseCallback,
      );
    } catch (error) {
      debugPrint('No se pudo inicializar las notificaciones: $error');
    }
    await _loadNativeAlarmIds();
  }

  Future<void> _loadNativeAlarmIds() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<String> stored =
          prefs.getStringList(_nativeAlarmIdsKey) ?? const <String>[];
      _nativeAlarmIds
        ..clear()
        ..addAll(
          stored.map(int.tryParse).whereType<int>(),
        );
    } catch (error) {
      debugPrint('No se pudo leer la lista de alarmas nativas: $error');
    }
  }

  Future<void> _persistNativeAlarmIds() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _nativeAlarmIdsKey,
        _nativeAlarmIds.map((int id) => id.toString()).toList(),
      );
    } catch (error) {
      debugPrint('No se pudo guardar la lista de alarmas nativas: $error');
    }
  }

  Future<void> consumeLaunchResponse() async {
    await initialize();
    try {
      final NotificationAppLaunchDetails? details =
          await _plugin.getNotificationAppLaunchDetails();
      final NotificationResponse? response = details?.notificationResponse;
      if (details?.didNotificationLaunchApp == true && response != null) {
        handleResponse(response);
      }
    } catch (error) {
      debugPrint('No se pudo leer el aviso que abrió la app: $error');
    }
  }

  void handleResponse(NotificationResponse response) {
    final AlarmAlert? alert = AlarmAlert.fromPayload(response.payload);
    if (alert == null) return;
    if (response.actionId == AlarmAlert.actionStop) {
      stopAlert();
      return;
    }
    if (alert.alarm) return;
    alertNotifier.value = alert;
    unawaited(AlarmAlertService.instance.start(alert));
  }

  void stopAlert() {
    alertNotifier.value = null;
    unawaited(AlarmAlertService.instance.stop());
  }

  Future<SchedulePermissionStatus> requestPermissionsAndCheck() async {
    await initialize();
    if (!_permissionsRequested) {
      _permissionsRequested = true;
      try {
        final AndroidFlutterLocalNotificationsPlugin? android = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        if (android != null) {
          if (await android.areNotificationsEnabled() != true) {
            await android.requestNotificationsPermission();
          }
          if (await android.canScheduleExactNotifications() != true) {
            await android.requestExactAlarmsPermission();
          }
        }
      } catch (error) {
        debugPrint('Permisos Android de notificaciones: $error');
      }

      try {
        final IOSFlutterLocalNotificationsPlugin? ios = _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
        await ios?.requestPermissions(alert: true, badge: true, sound: true);
      } catch (error) {
        debugPrint('Permisos iOS de notificaciones: $error');
      }
    }
    return checkPermissions();
  }

  Future<void> requestPermissions() async {
    await requestPermissionsAndCheck();
  }

  Future<SchedulePermissionStatus> checkPermissions() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return SchedulePermissionStatus.ok;
    }
    try {
      final AndroidFlutterLocalNotificationsPlugin? android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final bool notifications = await android?.areNotificationsEnabled() ?? false;
      final bool exact = await android?.canScheduleExactNotifications() ?? false;
      if (!notifications && !exact) return SchedulePermissionStatus.both;
      if (!notifications) return SchedulePermissionStatus.notifications;
      if (!exact) return SchedulePermissionStatus.exactAlarms;
    } catch (error) {
      debugPrint('No se pudieron verificar los permisos: $error');
    }
    return SchedulePermissionStatus.ok;
  }

  Future<void> openSystemSettings(SchedulePermissionStatus status) async {
    if (status == SchedulePermissionStatus.exactAlarms) {
      await AlarmAlertService.instance.openExactAlarmSettings();
    } else {
      await AlarmAlertService.instance.openNotificationSettings();
    }
  }

  Future<void> scheduleTaskReminder({
    required int id,
    required String title,
    required String body,
    required DateTime dateTime,
    String? payload,
  }) async {
    await initialize();
    if (!dateTime.isAfter(DateTime.now())) return;

    final AlarmAlert alert = AlarmAlert.fromPayload(payload) ??
        AlarmAlert(
          taskId: payload ?? '',
          sound: true,
          vibration: true,
          alarm: true,
        );
    final bool sound = alarmsEnabled && playSound && alert.sound;
    final bool vibration = alarmsEnabled && vibrationEnabled && alert.vibration;
    final bool isAlarm = alarmsEnabled && alert.alarm;
    final bool useCustomSound = sound &&
        customAlarmPath.trim().isNotEmpty &&
        File(customAlarmPath).existsSync();
    final String toneKey = useCustomSound
        ? 'custom_${customAlarmPath.hashCode.abs()}'
        : (sound ? alarmSound : 'silent');
    final AndroidNotificationSound? androidSound = !sound
        ? null
        : useCustomSound
        ? UriAndroidNotificationSound(Uri.file(customAlarmPath).toString())
        : RawResourceAndroidNotificationSound(alarmSound);
    final String channelId =
        '${AppConstants.notificationChannelId}_$toneKey'
        '_${vibration ? 'vib' : 'novib'}_${isAlarm ? 'alarm' : 'reminder'}';
    final String channelName = isAlarm
        ? 'Alarmas de tareas'
        : AppConstants.notificationChannelName;
    final Int64List? pattern = vibration
        ? Int64List.fromList(AlarmAlertService.vibrationPattern)
        : null;
    final Uint8List? catBytes = await CatNotificationIcon.bytesFor(catStyle);
    final AndroidBitmap<Object>? catLargeIcon = catBytes == null
        ? null
        : ByteArrayAndroidBitmap(catBytes);

    final AndroidFlutterLocalNotificationsPlugin? android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    try {
      await android?.createNotificationChannel(
        AndroidNotificationChannel(
          channelId,
          channelName,
          description: AppConstants.notificationChannelDescription,
          importance: Importance.max,
          playSound: sound,
          sound: androidSound,
          enableVibration: vibration,
          vibrationPattern: pattern,
          audioAttributesUsage: isAlarm
              ? AudioAttributesUsage.alarm
              : AudioAttributesUsage.notification,
        ),
      );
    } catch (error) {
      debugPrint('No se pudo crear el canal de notificaciones: $error');
    }

    final List<AndroidNotificationAction> actions =
        sound || vibration
            ? <AndroidNotificationAction>[
                const AndroidNotificationAction(
                  AlarmAlert.actionStop,
                  'Detener',
                  showsUserInterface: false,
                  cancelNotification: true,
                ),
              ]
            : <AndroidNotificationAction>[];
    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: AppConstants.notificationChannelDescription,
          importance: Importance.max,
          priority: Priority.high,
          ticker: title,
          icon: '@drawable/ic_stat_notify',
          largeIcon: catLargeIcon,
          playSound: sound,
          sound: androidSound,
          enableVibration: vibration,
          vibrationPattern: pattern,
          silent: !sound && !vibration,
          actions: actions,
          category: isAlarm
              ? AndroidNotificationCategory.alarm
              : AndroidNotificationCategory.reminder,
          audioAttributesUsage: isAlarm
              ? AudioAttributesUsage.alarm
              : AudioAttributesUsage.notification,
          fullScreenIntent: isAlarm && sound,
          visibility: NotificationVisibility.public,
          onlyAlertOnce: false,
          autoCancel: true,
        );
    final NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(
        presentSound: sound,
        presentAlert: true,
      ),
    );

    final tz.TZDateTime scheduledDate = _timezoneResolved
        ? tz.TZDateTime.from(dateTime, tz.local)
        : tz.TZDateTime.from(dateTime.toUtc(), tz.UTC);
    final String effectivePayload = AlarmAlert(
      taskId: alert.taskId,
      sound: sound,
      vibration: vibration,
      alarm: isAlarm,
      tone: useCustomSound ? 'custom' : alarmSound,
      path: useCustomSound ? customAlarmPath : '',
      title: title,
      body: body,
    ).toPayload();

    try {
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        scheduledDate,
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: effectivePayload,
      );
    } catch (error) {
      debugPrint('Alarma exacta no disponible, usando modo inexacto: $error');
      try {
        await _plugin.zonedSchedule(
          id,
          title,
          body,
          scheduledDate,
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          payload: effectivePayload,
        );
      } catch (fallbackError) {
        debugPrint('No se pudo programar el recordatorio: $fallbackError');
      }
    }
  }

  Future<void> cancel(int id) async {
    await initialize();
    if (_nativeAlarmIds.remove(id)) {
      await AlarmAlertService.instance.cancelNative(id);
      await _persistNativeAlarmIds();
    }
    try {
      await _plugin.cancel(id);
    } catch (error) {
      debugPrint('No se pudo cancelar la notificación $id: $error');
    }
  }

  Future<void> cancelAll() async {
    await initialize();
    if (_nativeAlarmIds.isNotEmpty) {
      await AlarmAlertService.instance.cancelAllNative(_nativeAlarmIds.toList());
      _nativeAlarmIds.clear();
      await _persistNativeAlarmIds();
    }
    try {
      await _plugin.cancelAll();
    } catch (error) {
      debugPrint('No se pudieron cancelar las notificaciones: $error');
    }
  }
}
