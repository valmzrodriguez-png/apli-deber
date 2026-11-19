import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../constants/app_constants.dart';

class AppDateUtils {
  AppDateUtils._();

  static DateTime dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static DateTime startOfWeek(DateTime date) {
    final DateTime day = dateOnly(date);
    return day.subtract(Duration(days: day.weekday - 1));
  }

  static String formatLongDate(DateTime date) {
    final String text = DateFormat("EEEE d 'de' MMMM", 'es').format(date);
    return _capitalize(text);
  }

  static String formatFullDate(DateTime date) {
    final String text = DateFormat(
      "EEEE d 'de' MMMM 'de' y",
      'es',
    ).format(date);
    return _capitalize(text);
  }

  static String formatShortDate(DateTime date) =>
      DateFormat('d MMM', 'es').format(date);

  static String formatMonthYear(DateTime date) =>
      _capitalize(DateFormat('MMMM y', 'es').format(date));

  static String formatTime(DateTime date) => DateFormat('HH:mm').format(date);

  static String formatTimeOfDay(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';

  static String weekdayName(int weekday) {
    if (weekday < 1 || weekday > 7) return '';
    return AppConstants.weekdayLong[weekday - 1];
  }

  static String weekdayShort(int weekday) {
    if (weekday < 1 || weekday > 7) return '';
    return AppConstants.weekdayShort[weekday - 1];
  }

  static String relativeDay(DateTime date) {
    final DateTime today = dateOnly(DateTime.now());
    final DateTime target = dateOnly(date);
    final int difference = target.difference(today).inDays;
    if (difference == 0) return 'Hoy';
    if (difference == 1) return 'Mañana';
    if (difference == -1) return 'Ayer';
    return formatShortDate(date);
  }

  static String timeAgo(DateTime date) {
    final Duration difference = DateTime.now().difference(date);
    if (difference.inMinutes < 1) return 'Hace un momento';
    if (difference.inHours < 1) return 'Hace ${difference.inMinutes} min';
    if (difference.inDays < 1) return 'Hace ${difference.inHours} h';
    if (difference.inDays == 1) return 'Ayer';
    if (difference.inDays < 7) return 'Hace ${difference.inDays} días';
    return formatShortDate(date);
  }

  static String _capitalize(String value) {
    if (value.isEmpty) return value;
    return '${value[0].toUpperCase()}${value.substring(1)}';
  }
}
