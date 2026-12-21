import '../../core/constants/app_constants.dart';
import 'cat_style.dart';

class AppSettings {
  const AppSettings({
    this.defaultReminderMinutes = 30,
    this.notificationTone = 'predeterminado',
    this.alarmSound = 'alarma',
    this.customAlarmPath = '',
    this.reminderMessageTemplate =
        '¡Hola! Recuerda entregar "{task}" de {subject}.',
    this.vibrationEnabled = true,
    this.alarmsEnabled = true,
    this.alarmTarget = 'app',
    this.clockSkipUi = false,
    this.widgetColorValue = 0xFF5B4BDB,
    this.widgetSize = 'medium',
    this.widgetShowTasks = true,
    this.widgetShowProgress = true,
    this.widgetShowUser = true,
    this.catColorStyle = CatColorStyle.black,
    this.catName = 'Gatito',
  });

  static const List<String> notificationTones = <String>[
    'predeterminado',
    'suave',
    'silencioso',
  ];

  static const Map<String, String> alarmSounds = <String, String>{
    'alarma': 'Alarma clásica',
    'campana': 'Campana',
    'gato': 'Maullido suave',
  };

  static const List<String> widgetSizes = <String>[
    'compact',
    'medium',
    'expanded',
  ];

  final int defaultReminderMinutes;
  final String notificationTone;
  final String alarmSound;
  final String customAlarmPath;
  final String reminderMessageTemplate;
  final bool vibrationEnabled;
  final bool alarmsEnabled;

  /// 'app': alarma interna de ApliDeber. 'clock': app de Reloj del teléfono.
  final String alarmTarget;

  /// Crear la alarma en Reloj sin pedir confirmación (EXTRA_SKIP_UI).
  final bool clockSkipUi;
  final int widgetColorValue;
  final String widgetSize;
  final bool widgetShowTasks;
  final bool widgetShowProgress;
  final bool widgetShowUser;
  final CatColorStyle catColorStyle;
  final String catName;

  bool get soundEnabled => notificationTone != 'silencioso';

  /// Corrige valores antiguos o corruptos para que la UI nunca reciba una
  /// opción que no exista en sus menús desplegables.
  AppSettings sanitized() {
    return AppSettings(
      defaultReminderMinutes:
          AppConstants.reminderOptions.containsKey(defaultReminderMinutes)
          ? defaultReminderMinutes
          : 30,
      notificationTone: notificationTones.contains(notificationTone)
          ? notificationTone
          : 'predeterminado',
      alarmSound: alarmSounds.containsKey(alarmSound) ? alarmSound : 'alarma',
      customAlarmPath: customAlarmPath.trim(),
      reminderMessageTemplate: reminderMessageTemplate,
      vibrationEnabled: vibrationEnabled,
      alarmsEnabled: alarmsEnabled,
      alarmTarget: alarmTarget == 'clock' ? 'clock' : 'app',
      clockSkipUi: clockSkipUi,
      widgetColorValue: AppConstants.subjectColors.contains(widgetColorValue)
          ? widgetColorValue
          : AppConstants.subjectColors.first,
      widgetSize: widgetSizes.contains(widgetSize) ? widgetSize : 'medium',
      widgetShowTasks: widgetShowTasks,
      widgetShowProgress: widgetShowProgress,
      widgetShowUser: widgetShowUser,
      catColorStyle: catColorStyle,
      catName: catName.trim().isEmpty ? 'Gatito' : catName.trim(),
    );
  }

  String buildReminderMessage({
    required String taskTitle,
    required String subjectName,
  }) {
    final String template = reminderMessageTemplate.trim().isEmpty
        ? 'Recordatorio: {task}'
        : reminderMessageTemplate.trim();
    return template
        .replaceAll('{task}', taskTitle)
        .replaceAll('{subject}', subjectName)
        .replaceAll('{materia}', subjectName);
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'defaultReminderMinutes': defaultReminderMinutes,
      'notificationTone': notificationTone,
      'alarmSound': alarmSound,
      'customAlarmPath': customAlarmPath,
      'reminderMessageTemplate': reminderMessageTemplate,
      'vibrationEnabled': vibrationEnabled,
      'alarmsEnabled': alarmsEnabled,
      'alarmTarget': alarmTarget,
      'clockSkipUi': clockSkipUi,
      'widgetColorValue': widgetColorValue,
      'widgetSize': widgetSize,
      'widgetShowTasks': widgetShowTasks,
      'widgetShowProgress': widgetShowProgress,
      'widgetShowUser': widgetShowUser,
      'catColorStyle': catColorStyle.id,
      'catName': catName,
    };
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      defaultReminderMinutes:
          (json['defaultReminderMinutes'] as num?)?.toInt() ?? 30,
      notificationTone: json['notificationTone'] as String? ?? 'predeterminado',
      alarmSound: json['alarmSound'] as String? ?? 'alarma',
      customAlarmPath: json['customAlarmPath'] as String? ?? '',
      reminderMessageTemplate:
          json['reminderMessageTemplate'] as String? ??
          '¡Hola! Recuerda entregar "{task}" de {subject}.',
      vibrationEnabled: json['vibrationEnabled'] as bool? ?? true,
      alarmsEnabled: json['alarmsEnabled'] as bool? ?? true,
      alarmTarget: json['alarmTarget'] as String? ?? 'app',
      clockSkipUi: json['clockSkipUi'] as bool? ?? false,
      widgetColorValue:
          (json['widgetColorValue'] as num?)?.toInt() ??
          AppConstants.subjectColors.first,
      widgetSize: json['widgetSize'] as String? ?? 'medium',
      widgetShowTasks: json['widgetShowTasks'] as bool? ?? true,
      widgetShowProgress: json['widgetShowProgress'] as bool? ?? true,
      widgetShowUser: json['widgetShowUser'] as bool? ?? true,
      catColorStyle: CatColorStyleInfo.fromId(json['catColorStyle'] as String?),
      catName: json['catName'] as String? ?? 'Gatito',
    ).sanitized();
  }

  AppSettings copyWith({
    int? defaultReminderMinutes,
    String? notificationTone,
    String? alarmSound,
    String? customAlarmPath,
    bool clearCustomAlarmPath = false,
    String? reminderMessageTemplate,
    bool? vibrationEnabled,
    bool? alarmsEnabled,
    String? alarmTarget,
    bool? clockSkipUi,
    int? widgetColorValue,
    String? widgetSize,
    bool? widgetShowTasks,
    bool? widgetShowProgress,
    bool? widgetShowUser,
    CatColorStyle? catColorStyle,
    String? catName,
  }) {
    return AppSettings(
      defaultReminderMinutes:
          defaultReminderMinutes ?? this.defaultReminderMinutes,
      notificationTone: notificationTone ?? this.notificationTone,
      alarmSound: alarmSound ?? this.alarmSound,
      customAlarmPath: clearCustomAlarmPath
          ? ''
          : (customAlarmPath ?? this.customAlarmPath),
      reminderMessageTemplate:
          reminderMessageTemplate ?? this.reminderMessageTemplate,
      vibrationEnabled: vibrationEnabled ?? this.vibrationEnabled,
      alarmsEnabled: alarmsEnabled ?? this.alarmsEnabled,
      alarmTarget: alarmTarget ?? this.alarmTarget,
      clockSkipUi: clockSkipUi ?? this.clockSkipUi,
      widgetColorValue: widgetColorValue ?? this.widgetColorValue,
      widgetSize: widgetSize ?? this.widgetSize,
      widgetShowTasks: widgetShowTasks ?? this.widgetShowTasks,
      widgetShowProgress: widgetShowProgress ?? this.widgetShowProgress,
      widgetShowUser: widgetShowUser ?? this.widgetShowUser,
      catColorStyle: catColorStyle ?? this.catColorStyle,
      catName: catName ?? this.catName,
    );
  }
}
