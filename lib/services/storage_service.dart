import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models/academic_task.dart';
import '../data/models/app_settings.dart';
import '../data/models/app_user.dart';
import '../data/models/cat_position.dart';
import '../data/models/study_material.dart';
import '../data/models/subject.dart';

class StorageService {
  StorageService._(this._preferences);

  static const String _subjectsKey = 'aplideber_subjects_v1';
  static const String _tasksKey = 'aplideber_tasks_v1';
  static const String _onboardingKey = 'aplideber_onboarding_v1';
  static const String _userKey = 'aplideber_user_v1';
  static const String _settingsKey = 'aplideber_settings_v1';
  static const String _catPositionKey = 'aplideber_cat_position_v1';
  static const String _studyMaterialsKey = 'aplideber_study_materials_v1';
  static const String _accountsKey = 'aplideber_accounts_v1';

  /// Cuenta activa. Todas las instancias comparten el mismo espacio de datos
  /// para que Activity, Settings y Study apunten al mismo usuario.
  static String? _activeAccountId;

  final SharedPreferences _preferences;

  static Future<StorageService> create() async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    return StorageService._(preferences);
  }

  static void setActiveAccount(String? accountId) {
    final String value = (accountId ?? '').trim();
    _activeAccountId = value.isEmpty ? null : value;
  }

  static void resetActiveAccount() => _activeAccountId = null;

  String _key(String base) =>
      _activeAccountId == null ? base : '${base}_acc_$_activeAccountId';

  bool _hasScopedData() =>
      _preferences.containsKey(_key(_subjectsKey)) ||
      _preferences.containsKey(_key(_tasksKey)) ||
      _preferences.containsKey(_key(_onboardingKey));

  /// Copia los datos de la versión anterior (sin cuentas) a la primera cuenta
  /// que inicia sesión, sin borrar el respaldo original.
  Future<void> migrateLegacyDataIfNeeded() async {
    if (_activeAccountId == null || _hasScopedData()) return;
    final Map<String, String> legacyKeys = <String, String>{
      _subjectsKey: _key(_subjectsKey),
      _tasksKey: _key(_tasksKey),
      _settingsKey: _key(_settingsKey),
      _catPositionKey: _key(_catPositionKey),
      _studyMaterialsKey: _key(_studyMaterialsKey),
    };
    bool migrated = false;
    for (final MapEntry<String, String> entry in legacyKeys.entries) {
      final String? raw = _preferences.getString(entry.key);
      if (raw != null && raw.isNotEmpty) {
        await _preferences.setString(entry.value, raw);
        migrated = true;
      }
    }
    final bool? onboarding = _preferences.getBool(_onboardingKey);
    if (onboarding != null) {
      await _preferences.setBool(_key(_onboardingKey), onboarding);
      migrated = true;
    }
    if (migrated) {
      debugPrint('Datos locales migrados a la cuenta $_activeAccountId');
    }
  }

  Map<String, AppUser> loadAccounts() {
    final String? raw = _preferences.getString(_accountsKey);
    if (raw == null || raw.isEmpty) return <String, AppUser>{};
    try {
      final Map<String, dynamic> decoded =
          jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map(
        (String key, dynamic value) => MapEntry<String, AppUser>(
          key,
          AppUser.fromJson(Map<String, dynamic>.from(value as Map<dynamic, dynamic>)),
        ),
      );
    } catch (_) {
      return <String, AppUser>{};
    }
  }

  Future<void> saveAccounts(Map<String, AppUser> accounts) async {
    await _preferences.setString(
      _accountsKey,
      jsonEncode(
        accounts.map(
          (String key, AppUser user) =>
              MapEntry<String, dynamic>(key, user.toJson()),
        ),
      ),
    );
  }

  bool loadOnboardingCompleted() =>
      _preferences.getBool(_key(_onboardingKey)) ?? false;

  Future<void> saveOnboardingCompleted(bool value) async {
    await _preferences.setBool(_key(_onboardingKey), value);
  }

  List<Subject> loadSubjects() {
    final String? raw = _preferences.getString(_key(_subjectsKey));
    if (raw == null || raw.isEmpty) return <Subject>[];
    try {
      final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map(
            (dynamic item) => Subject.fromJson(
              Map<String, dynamic>.from(item as Map<dynamic, dynamic>),
            ),
          )
          .where((Subject subject) => subject.id.isNotEmpty)
          .toList();
    } catch (_) {
      return <Subject>[];
    }
  }

  Future<void> saveSubjects(List<Subject> subjects) async {
    final List<Map<String, dynamic>> payload = subjects
        .map((Subject subject) => subject.toJson())
        .toList();
    await _preferences.setString(_key(_subjectsKey), jsonEncode(payload));
  }

  List<AcademicTask> loadTasks() {
    final String? raw = _preferences.getString(_key(_tasksKey));
    if (raw == null || raw.isEmpty) return <AcademicTask>[];
    try {
      final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map(
            (dynamic item) => AcademicTask.fromJson(
              Map<String, dynamic>.from(item as Map<dynamic, dynamic>),
            ),
          )
          .where((AcademicTask task) => task.id.isNotEmpty)
          .toList();
    } catch (_) {
      return <AcademicTask>[];
    }
  }

  Future<void> saveTasks(List<AcademicTask> tasks) async {
    final List<Map<String, dynamic>> payload = tasks
        .map((AcademicTask task) => task.toJson())
        .toList();
    await _preferences.setString(_key(_tasksKey), jsonEncode(payload));
  }

  AppUser? loadUser() {
    final String? raw = _preferences.getString(_userKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final Map<String, dynamic> json = Map<String, dynamic>.from(
        jsonDecode(raw) as Map<dynamic, dynamic>,
      );
      final AppUser user = AppUser.fromJson(json);
      return user.id.isEmpty ? null : user;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveUser(AppUser? user) async {
    if (user == null) {
      await _preferences.remove(_userKey);
      return;
    }
    await _preferences.setString(_userKey, jsonEncode(user.toJson()));
  }

  AppSettings loadSettings() {
    final String? raw = _preferences.getString(_key(_settingsKey));
    if (raw == null || raw.isEmpty) return const AppSettings();
    try {
      final Map<String, dynamic> json = Map<String, dynamic>.from(
        jsonDecode(raw) as Map<dynamic, dynamic>,
      );
      return AppSettings.fromJson(json);
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> saveSettings(AppSettings settings) async {
    await _preferences.setString(_key(_settingsKey), jsonEncode(settings.toJson()));
  }

  CatPosition loadCatPosition() {
    final String? raw = _preferences.getString(_key(_catPositionKey));
    if (raw == null || raw.isEmpty) return const CatPosition();
    try {
      final Map<String, dynamic> json = Map<String, dynamic>.from(
        jsonDecode(raw) as Map<dynamic, dynamic>,
      );
      return CatPosition.fromJson(json);
    } catch (_) {
      return const CatPosition();
    }
  }

  Future<void> saveCatPosition(CatPosition position) async {
    await _preferences.setString(
      _key(_catPositionKey),
      jsonEncode(position.clamped.toJson()),
    );
  }

  List<StudyMaterial> loadStudyMaterials() {
    final String? raw = _preferences.getString(_key(_studyMaterialsKey));
    if (raw == null || raw.isEmpty) return <StudyMaterial>[];
    try {
      final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map(
            (dynamic item) => StudyMaterial.fromJson(
              Map<String, dynamic>.from(item as Map<dynamic, dynamic>),
            ),
          )
          .where((StudyMaterial material) => material.id.isNotEmpty)
          .toList();
    } catch (_) {
      return <StudyMaterial>[];
    }
  }

  Future<void> saveStudyMaterials(List<StudyMaterial> materials) async {
    final List<Map<String, dynamic>> payload = materials
        .map((StudyMaterial material) => material.toJson())
        .toList();
    await _preferences.setString(_key(_studyMaterialsKey), jsonEncode(payload));
  }
}
