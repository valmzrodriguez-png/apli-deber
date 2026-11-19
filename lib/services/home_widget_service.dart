import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../core/utils/app_date_utils.dart';
import '../data/models/academic_task.dart';
import '../data/models/app_settings.dart';
import '../data/models/subject.dart';

class HomeWidgetService {
  static const String androidWidgetName = 'TodayTasksWidgetProvider';
  static const String iosWidgetName = 'TodayTasksWidget';

  AppSettings settings = const AppSettings();
  String? userName;

  Future<void> update({
    required List<AcademicTask> tasks,
    required List<Subject> subjects,
    required DateTime date,
  }) async {
    final Map<String, String> subjectNames = <String, String>{
      for (final Subject subject in subjects) subject.id: subject.name,
    };

    final List<Map<String, dynamic>> payload = tasks.map((AcademicTask task) {
      return <String, dynamic>{
        'title': task.title,
        'subject': subjectNames[task.subjectId] ?? 'Materia',
        'time': AppDateUtils.formatTime(task.dueAt),
        'completed': task.isCompleted,
        'group': task.isGroup,
      };
    }).toList();

    try {
      await HomeWidget.saveWidgetData<String>(
        'today_date',
        AppDateUtils.formatLongDate(date),
      );
      await HomeWidget.saveWidgetData<String>(
        'today_tasks_json',
        jsonEncode(payload),
      );
      await HomeWidget.saveWidgetData<int>('today_total', tasks.length);
      await HomeWidget.saveWidgetData<int>(
        'today_pending',
        tasks.where((AcademicTask task) => !task.isCompleted).length,
      );
      await HomeWidget.saveWidgetData<String>(
        'widget_user',
        userName ?? '',
      );
      await HomeWidget.saveWidgetData<int>(
        'widget_bg_color',
        settings.widgetColorValue,
      );
      await HomeWidget.saveWidgetData<String>(
        'widget_size',
        settings.widgetSize,
      );
      await HomeWidget.saveWidgetData<bool>(
        'widget_show_tasks',
        settings.widgetShowTasks,
      );
      await HomeWidget.saveWidgetData<bool>(
        'widget_show_progress',
        settings.widgetShowProgress,
      );
      await HomeWidget.saveWidgetData<bool>(
        'widget_show_user',
        settings.widgetShowUser,
      );
      await HomeWidget.updateWidget(
        androidName: androidWidgetName,
        iOSName: iosWidgetName,
      );
    } catch (error) {
      debugPrint('No se pudo actualizar el widget de inicio: $error');
    }
  }
}
