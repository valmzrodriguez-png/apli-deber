class AppConstants {
  AppConstants._();

  static const String appName = 'ApliDeber';

  static const List<int> subjectColors = <int>[
    0xFF5B4BDB,
    0xFF00B894,
    0xFFE17055,
    0xFF0984E3,
    0xFFE84393,
    0xFFF39C12,
    0xFF6C5CE7,
    0xFF00CEC9,
  ];

  static const List<String> weekdayShort = <String>[
    'Lun',
    'Mar',
    'Mié',
    'Jue',
    'Vie',
    'Sáb',
    'Dom',
  ];

  static const List<String> weekdayLong = <String>[
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
    'Domingo',
  ];

  static const Map<int, String> reminderOptions = <int, String>{
    0: 'A la hora límite',
    10: '10 minutos antes',
    30: '30 minutos antes',
    60: '1 hora antes',
    120: '2 horas antes',
    1440: '1 día antes',
  };

  static const String notificationChannelId = 'task_reminders';
  static const String notificationChannelName = 'Recordatorios de tareas';
  static const String notificationChannelDescription =
      'Avisos antes de la fecha límite de tus tareas';
}
