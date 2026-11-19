import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/dialogs.dart';
import '../../data/models/academic_task.dart';
import '../controllers/activity_controller.dart';
import '../widgets/empty_state.dart';
import '../widgets/section_header.dart';
import '../widgets/task_tile.dart';
import 'add_edit_task_screen.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late DateTime _focusedDay;
  late DateTime _selectedDay;

  @override
  void initState() {
    super.initState();
    final DateTime today = DateTime.now();
    _focusedDay = today;
    _selectedDay = AppDateUtils.dateOnly(today);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ActivityController controller = context.watch<ActivityController>();
    final List<AcademicTask> dayTasks = controller
        .tasksForDate(_selectedDay)
        .where((AcademicTask task) => !task.isCompleted)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Calendario'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Ir a hoy',
            onPressed: () {
              final DateTime today = AppDateUtils.dateOnly(DateTime.now());
              setState(() {
                _selectedDay = today;
                _focusedDay = today;
              });
              controller.selectDate(today);
            },
            icon: const Icon(Icons.today_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'calendar-create-task',
        onPressed: () => showTaskEditor(context, initialDate: _selectedDay),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nueva tarea'),
      ),
      body: Column(
        children: <Widget>[
          Container(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: TableCalendar<AcademicTask>(
              locale: 'es',
              firstDay: DateTime(2020, 1, 1),
              lastDay: DateTime(2040, 12, 31),
              focusedDay: _focusedDay,
              selectedDayPredicate: (DateTime day) =>
                  AppDateUtils.isSameDay(day, _selectedDay),
              calendarFormat: CalendarFormat.month,
              availableCalendarFormats: const <CalendarFormat, String>{
                CalendarFormat.month: 'Mes',
              },
              startingDayOfWeek: StartingDayOfWeek.monday,
              eventLoader: (DateTime date) => controller
                  .tasksForDate(date)
                  .where((AcademicTask task) => !task.isCompleted)
                  .toList(),
              onDaySelected: (DateTime selectedDay, DateTime focusedDay) {
                setState(() {
                  _selectedDay = selectedDay;
                  _focusedDay = focusedDay;
                });
                controller.selectDate(selectedDay);
              },
              onPageChanged: (DateTime focusedDay) {
                _focusedDay = focusedDay;
              },
              headerStyle: const HeaderStyle(
                formatButtonVisible: false,
                titleCentered: true,
                leftChevronIcon: Icon(Icons.chevron_left_rounded),
                rightChevronIcon: Icon(Icons.chevron_right_rounded),
              ),
              daysOfWeekStyle: DaysOfWeekStyle(
                weekdayStyle: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                weekendStyle: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              calendarStyle: CalendarStyle(
                outsideDaysVisible: false,
                cellMargin: const EdgeInsets.all(4),
                todayDecoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                todayTextStyle: TextStyle(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
                selectedDecoration: BoxDecoration(
                  color: theme.colorScheme.primary,
                  shape: BoxShape.circle,
                ),
                selectedTextStyle: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
                markersMaxCount: 4,
              ),
              calendarBuilders: CalendarBuilders<AcademicTask>(
                markerBuilder:
                    (
                      BuildContext context,
                      DateTime date,
                      List<AcademicTask> events,
                    ) {
                      if (events.isEmpty) return null;
                      return Positioned(
                        bottom: 3,
                        child: Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: AppTheme.warning,
                            shape: BoxShape.circle,
                          ),
                        ),
                      );
                    },
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 110),
              children: <Widget>[
                Text(
                  AppDateUtils.formatLongDate(_selectedDay),
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 18),
                SectionHeader(
                  title: 'Tareas pendientes',
                  subtitle: dayTasks.isEmpty
                      ? 'Sin entregas pendientes este día'
                      : '${dayTasks.length} ${dayTasks.length == 1 ? 'pendiente' : 'pendientes'}',
                ),
                if (dayTasks.isEmpty)
                  const EmptyState(
                    compact: true,
                    icon: Icons.check_circle_outline_rounded,
                    title: 'Sin pendientes este día',
                    message:
                        'Puedes crear una tarea con esta fecha desde el botón Nueva tarea.',
                  )
                else
                  ...dayTasks.map(
                    (AcademicTask task) => TaskTile(
                      task: task,
                      subject: controller.subjectById(task.subjectId),
                      showDate: false,
                      onToggle: () => controller.toggleTask(task.id),
                      onEdit: () => showTaskEditor(context, task: task),
                      onDelete: () => _deleteTask(context, task),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteTask(BuildContext context, AcademicTask task) async {
    final bool confirmed = await showConfirmDialog(
      context,
      title: 'Eliminar tarea',
      message: '¿Deseas eliminar "${task.title}"?',
    );
    if (!confirmed || !context.mounted) return;
    await context.read<ActivityController>().deleteTask(task.id);
  }
}
