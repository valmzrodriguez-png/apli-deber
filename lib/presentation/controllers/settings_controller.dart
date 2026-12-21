import 'package:flutter/foundation.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/frame_safe_notifier.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/app_user.dart';
import '../../data/models/cat_style.dart';
import '../../services/storage_service.dart';

class SettingsController extends ChangeNotifier with FrameSafeNotifier {
  SettingsController();

  StorageService? _storage;
  AppSettings _settings = const AppSettings();
  bool _isLoading = true;

  AppSettings get settings => _settings;

  bool get isLoading => _isLoading;

  Future<void> initialize() async {
    try {
      _storage = await StorageService.create();
      _settings = _storage!.loadSettings().sanitized();
    } catch (error) {
      _settings = const AppSettings();
      debugPrint('No se pudo cargar la configuración: $error');
    } finally {
      _isLoading = false;
      _notifySafe();
    }
  }

  Future<void> setSession(AppUser? user) async {
    StorageService.setActiveAccount(user?.id);
    try {
      _storage ??= await StorageService.create();
      _settings = _storage!.loadSettings().sanitized();
    } catch (error) {
      _settings = const AppSettings();
      debugPrint('No se pudo recargar la configuración: $error');
    } finally {
      _notifySafe();
    }
  }

  Future<void> update(AppSettings settings) async {
    _settings = settings.sanitized();
    _notifySafe();
    try {
      await _storage?.saveSettings(_settings);
    } catch (error) {
      debugPrint('No se pudo guardar la configuración: $error');
    }
  }

  Future<void> setDefaultReminderMinutes(int minutes) async {
    await update(_settings.copyWith(defaultReminderMinutes: minutes));
  }

  Future<void> setNotificationTone(String tone) async {
    await update(_settings.copyWith(notificationTone: tone));
  }

  Future<void> setReminderMessageTemplate(String template) async {
    await update(_settings.copyWith(reminderMessageTemplate: template));
  }

  Future<void> setVibrationEnabled(bool enabled) async {
    await update(_settings.copyWith(vibrationEnabled: enabled));
  }

  Future<void> setAlarmsEnabled(bool enabled) async {
    await update(_settings.copyWith(alarmsEnabled: enabled));
  }

  Future<void> setAlarmTarget(String target) async {
    await update(_settings.copyWith(alarmTarget: target));
  }

  Future<void> setClockSkipUi(bool value) async {
    await update(_settings.copyWith(clockSkipUi: value));
  }

  Future<void> setWidgetColor(int colorValue) async {
    await update(_settings.copyWith(widgetColorValue: colorValue));
  }

  Future<void> setWidgetSize(String size) async {
    await update(_settings.copyWith(widgetSize: size));
  }

  Future<void> setWidgetShowTasks(bool value) async {
    await update(_settings.copyWith(widgetShowTasks: value));
  }

  Future<void> setWidgetShowProgress(bool value) async {
    await update(_settings.copyWith(widgetShowProgress: value));
  }

  Future<void> setWidgetShowUser(bool value) async {
    await update(_settings.copyWith(widgetShowUser: value));
  }

  Future<void> setAlarmSound(String sound) async {
    await update(_settings.copyWith(alarmSound: sound));
  }

  Future<void> setCustomAlarmPath(String path) async {
    await update(_settings.copyWith(customAlarmPath: path));
  }

  Future<void> clearCustomAlarmPath() async {
    await update(_settings.copyWith(clearCustomAlarmPath: true));
  }

  Future<void> setCatColorStyle(CatColorStyle style) async {
    await update(_settings.copyWith(catColorStyle: style));
  }

  Future<void> setCatName(String name) async {
    await update(_settings.copyWith(catName: name));
  }

  static List<int> get widgetColors => AppConstants.subjectColors;

  static List<String> get notificationTones => AppSettings.notificationTones;

  static Map<String, String> get alarmSounds => AppSettings.alarmSounds;

  static List<String> get widgetSizes => AppSettings.widgetSizes;

  void _notifySafe() => notifyListeners();
}
