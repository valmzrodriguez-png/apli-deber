import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/app_date_utils.dart';
import '../../core/utils/dialogs.dart';
import '../../data/models/academic_task.dart';
import '../../data/models/subject.dart';
import '../controllers/activity_controller.dart';
import '../widgets/empty_state.dart';
import '../widgets/task_tile.dart';
import 'add_edit_task_screen.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  String _status = 'all';
  String? _subjectFilter;
  TaskScope? _scopeFilter;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ActivityController controller = context.watch<ActivityController>();
    final List<AcademicTask> filtered =
        controller.visibleTasks.where((task) {
          if (_status == 'pending' && task.isCompleted) return false;
          if (_status == 'completed' && !task.isCompleted) return false;
          if (_subjectFilter != null && task.subjectId != _subjectFilter) {
            return false;
          }
          if (_scopeFilter != null && task.scope != _scopeFilter) {
            return false;
          }
          return true;
        }).toList()..sort(
          (AcademicTask a, AcademicTask b) => a.dueAt.compareTo(b.dueAt),
        );

    final List<Widget> listChildren = <Widget>[];
    DateTime? lastDay;
    for (final AcademicTask task in filtered) {
      final DateTime day = AppDateUtils.dateOnly(task.dueAt);
      if (lastDay == null || !AppDateUtils.isSameDay(lastDay, day)) {
        listChildren.add(
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 8),
            child: Text(
              AppDateUtils.formatLongDate(day),
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        );
        lastDay = day;
      }
      listChildren.add(
        TaskTile(
          task: task,
          subject: controller.subjectById(task.subjectId),
          onToggle: () => controller.toggleTask(task.id),
          onEdit: () => showTaskEditor(context, task: task),
          onDelete: () => _deleteTask(context, task),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tareas'),
        actions: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: Text(
                '${filtered.length}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'tasks-create-task',
        onPressed: () => showTaskEditor(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nueva tarea'),
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      _statusChip('all', 'Todas'),
                      const SizedBox(width: 8),
                      _statusChip('pending', 'Pendientes'),
                      const SizedBox(width: 8),
                      _statusChip('completed', 'Completadas'),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      ChoiceChip(
                        label: const Text('Todas las tareas'),
                        selected: _scopeFilter == null,
                        onSelected: (_) {
                          setState(() => _scopeFilter = null);
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Individuales'),
                        selected: _scopeFilter == TaskScope.individual,
                        onSelected: (_) {
                          setState(() => _scopeFilter = TaskScope.individual);
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Grupales'),
                        selected: _scopeFilter == TaskScope.group,
                        onSelected: (_) {
                          setState(() => _scopeFilter = TaskScope.group);
                        },
                      ),
                    ],
                  ),
                ),
                if (controller.subjects.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        FilterChip(
                          label: const Text('Todas las materias'),
                          selected: _subjectFilter == null,
                          onSelected: (_) {
                            setState(() => _subjectFilter = null);
                          },
                        ),
                        ...controller.subjects.map((Subject subject) {
                          return Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: FilterChip(
                              label: Text(subject.name),
                              selected: _subjectFilter == subject.id,
                              onSelected: (bool selected) {
                                setState(() {
                                  _subjectFilter = selected ? subject.id : null;
                                });
                              },
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? ListView(
                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 110),
                    children: <Widget>[
                      EmptyState(
                        icon: Icons.filter_alt_off_rounded,
                        title: 'No hay tareas con este filtro',
                        message: _status == 'completed'
                            ? 'Aún no has completado tareas con los filtros seleccionados.'
                            : 'Crea una nueva tarea o cambia los filtros para ver más resultados.',
                        actionLabel: 'Nueva tarea',
                        onAction: () => showTaskEditor(context),
                      ),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 110),
                    children: listChildren,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _statusChip(String value, String label) {
    return ChoiceChip(
      label: Text(label),
      selected: _status == value,
      onSelected: (_) {
        setState(() => _status = value);
      },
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
