import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';

/// Horario de una materia para un día concreto de la semana.
class SubjectTimeSlot {
  const SubjectTimeSlot({required this.startTime, required this.endTime});

  final String startTime;
  final String endTime;

  String get label => '$startTime - $endTime';

  int get startMinutes => _minutesOf(startTime);

  int get endMinutes => _minutesOf(endTime);

  static int _minutesOf(String value) {
    final List<String> parts = value.split(':');
    if (parts.length != 2) return 0;
    return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'startTime': startTime,
    'endTime': endTime,
  };

  factory SubjectTimeSlot.fromJson(Map<String, dynamic> json) {
    return SubjectTimeSlot(
      startTime: json['startTime'] as String? ?? '07:00',
      endTime: json['endTime'] as String? ?? '08:30',
    );
  }
}

class Subject {
  const Subject({
    required this.id,
    required this.name,
    required this.colorValue,
    required this.weekdays,
    required this.startTime,
    required this.endTime,
    this.isExtra = false,
    this.daySchedules = const <int, SubjectTimeSlot>{},
  });

  final String id;
  final String name;
  final int colorValue;
  final bool isExtra;

  /// Días de la semana en formato ISO: 1 = lunes, 7 = domingo.
  final List<int> weekdays;

  /// Hora de inicio por defecto en formato HH:mm.
  final String startTime;

  /// Hora de fin por defecto en formato HH:mm.
  final String endTime;

  /// Horario específico por día. Permite que una materia tenga horas
  /// distintas de lunes a viernes.
  final Map<int, SubjectTimeSlot> daySchedules;

  Color get color => Color(colorValue);

  String get daysLabel =>
      effectiveWeekdays.map((int day) => AppConstants.weekdayShort[day - 1]).join(', ');

  String get timeLabel => '$startTime - $endTime';

  String get scheduleLabel {
    if (daySchedules.isEmpty) return '$daysLabel · $timeLabel';
    return effectiveWeekdays
        .map(
          (int day) =>
              '${AppConstants.weekdayShort[day - 1]} ${scheduleForDay(day).label}',
        )
        .join(' · ');
  }

  /// Días válidos, priorizando [daySchedules] cuando está definido.
  List<int> get effectiveWeekdays {
    if (daySchedules.isEmpty) return weekdays;
    final List<int> days = daySchedules.keys
        .where((int day) => day >= 1 && day <= 7)
        .toList()
      ..sort();
    return days.isEmpty ? weekdays : days;
  }

  SubjectTimeSlot scheduleForDay(int weekday) {
    final SubjectTimeSlot? slot = daySchedules[weekday];
    if (slot != null) return slot;
    return SubjectTimeSlot(startTime: startTime, endTime: endTime);
  }

  String timeLabelForDay(int weekday) => scheduleForDay(weekday).label;

  String scheduleLabelForDay(int weekday) {
    if (weekday < 1 || weekday > 7) return scheduleLabel;
    return '${AppConstants.weekdayShort[weekday - 1]} · ${timeLabelForDay(weekday)}';
  }

  int get startMinutes => startMinutesForDay(
    effectiveWeekdays.isEmpty ? DateTime.monday : effectiveWeekdays.first,
  );

  int get endMinutes => endMinutesForDay(
    effectiveWeekdays.isEmpty ? DateTime.monday : effectiveWeekdays.first,
  );

  int startMinutesForDay(int weekday) => scheduleForDay(weekday).startMinutes;

  int endMinutesForDay(int weekday) => scheduleForDay(weekday).endMinutes;

  /// Hora de inicio más temprana de la semana. Sirve para ordenar listas.
  int get earliestStartMinutes {
    if (daySchedules.isEmpty) return startMinutes;
    int earliest = 24 * 60;
    for (final SubjectTimeSlot slot in daySchedules.values) {
      if (slot.startMinutes < earliest) earliest = slot.startMinutes;
    }
    return earliest == 24 * 60 ? startMinutes : earliest;
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'colorValue': colorValue,
      'weekdays': weekdays,
      'startTime': startTime,
      'endTime': endTime,
      'isExtra': isExtra,
      'daySchedules': daySchedules.map(
        (int day, SubjectTimeSlot slot) =>
            MapEntry<String, dynamic>('$day', slot.toJson()),
      ),
    };
  }

  factory Subject.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawDays =
        (json['weekdays'] as List<dynamic>?) ?? const <dynamic>[];
    final Map<int, SubjectTimeSlot> schedules = <int, SubjectTimeSlot>{};
    final Object? rawSchedules = json['daySchedules'];
    if (rawSchedules is Map) {
      rawSchedules.forEach((Object? key, Object? value) {
        final int? day = int.tryParse('$key');
        if (day == null || day < 1 || day > 7) return;
        if (value is Map) {
          schedules[day] = SubjectTimeSlot.fromJson(
            Map<String, dynamic>.from(value),
          );
        }
      });
    }
    final List<int> days = <int>{
      ...rawDays
          .whereType<num>()
          .map((num day) => day.toInt())
          .where((int day) => day >= 1 && day <= 7),
      ...schedules.keys,
    }.toList()
      ..sort();
    return Subject(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'Materia',
      colorValue:
          (json['colorValue'] as num?)?.toInt() ??
          AppConstants.subjectColors.first,
      weekdays: days,
      startTime: json['startTime'] as String? ?? '07:00',
      endTime: json['endTime'] as String? ?? '08:30',
      isExtra: json['isExtra'] as bool? ?? false,
      daySchedules: schedules,
    );
  }

  Subject copyWith({
    String? name,
    int? colorValue,
    List<int>? weekdays,
    String? startTime,
    String? endTime,
    bool? isExtra,
    Map<int, SubjectTimeSlot>? daySchedules,
  }) {
    return Subject(
      id: id,
      name: name ?? this.name,
      colorValue: colorValue ?? this.colorValue,
      weekdays: weekdays ?? this.weekdays,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      isExtra: isExtra ?? this.isExtra,
      daySchedules: daySchedules ?? this.daySchedules,
    );
  }
}
