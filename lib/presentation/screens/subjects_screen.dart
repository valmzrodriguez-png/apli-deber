import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/dialogs.dart';
import '../../data/models/academic_task.dart';
import '../../data/models/subject.dart';
import '../controllers/activity_controller.dart';
import '../widgets/empty_state.dart';
import '../widgets/section_header.dart';
import 'schedule_import_screen.dart';
import 'subject_form_screen.dart';

class SubjectsScreen extends StatelessWidget {
  const SubjectsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ActivityController controller = context.watch<ActivityController>();
    final int pending = controller.pendingTasks.length;
    final int overallPercent = (controller.overallProgress * 100).round();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Materias'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Importar horario desde foto',
            onPressed: () => showScheduleImporter(context),
            icon: const Icon(Icons.document_scanner_rounded),
          ),
          IconButton(
            tooltip: 'Agregar materia',
            onPressed: () => showSubjectEditor(context),
            icon: const Icon(Icons.add_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'subjects-create',
        onPressed: () => showSubjectEditor(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nueva materia'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 110),
        children: <Widget>[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              children: <Widget>[
                _Stat(
                  icon: Icons.menu_book_rounded,
                  color: theme.colorScheme.primary,
                  value: '${controller.subjects.length}',
                  label: 'Materias',
                ),
                _divider(theme),
                _Stat(
                  icon: Icons.pending_actions_rounded,
                  color: AppTheme.warning,
                  value: '$pending',
                  label: 'Pendientes',
                ),
                _divider(theme),
                _Stat(
                  icon: Icons.trending_up_rounded,
                  color: AppTheme.success,
                  value: '$overallPercent%',
                  label: 'Avance',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () => showScheduleImporter(context),
                  icon: const Icon(Icons.document_scanner_rounded, size: 17),
                  label: const Text(
                    'Importar horario',
                    style: TextStyle(fontSize: 11.5),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () => showSubjectEditor(context, isExtra: true),
                  icon: const Icon(Icons.extension_rounded, size: 17),
                  label: const Text(
                    'Materia extra',
                    style: TextStyle(fontSize: 11.5),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          SectionHeader(
            title: 'Tus materias',
            subtitle: controller.subjects.isEmpty
                ? 'Aún no has registrado materias'
                : '${controller.subjects.length} ${controller.subjects.length == 1 ? 'materia registrada' : 'materias registradas'}',
          ),
          if (controller.subjects.isEmpty)
            EmptyState(
              icon: Icons.menu_book_rounded,
              title: 'Crea tu primera materia',
              message:
                  'Registra tus materias, sus días de clase y su horario para organizar mejor tus tareas.',
              actionLabel: 'Agregar materia',
              onAction: () => showSubjectEditor(context),
            )
          else
            ...controller.subjects.map((Subject subject) {
              final List<AcademicTask> subjectTasks = controller
                  .tasksForSubject(subject.id);
              return _SubjectCard(
                subject: subject,
                tasks: subjectTasks,
                onEdit: () => showSubjectEditor(context, subject: subject),
                onDelete: () =>
                    _deleteSubject(context, subject, subjectTasks.length),
              );
            }),
        ],
      ),
    );
  }

  Widget _divider(ThemeData theme) {
    return Container(
      width: 1,
      height: 42,
      color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
    );
  }

  Future<void> _deleteSubject(
    BuildContext context,
    Subject subject,
    int taskCount,
  ) async {
    final String message = taskCount == 0
        ? '¿Deseas eliminar "${subject.name}"?'
        : '¿Deseas eliminar "${subject.name}"? También se eliminarán $taskCount ${taskCount == 1 ? 'tarea asociada' : 'tareas asociadas'}.';
    final bool confirmed = await showConfirmDialog(
      context,
      title: 'Eliminar materia',
      message: message,
    );
    if (!confirmed || !context.mounted) return;
    await context.read<ActivityController>().deleteSubject(subject.id);
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final Color color;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Expanded(
      child: Column(
        children: <Widget>[
          Icon(icon, color: color, size: 21),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.onSurface,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _SubjectCard extends StatelessWidget {
  const _SubjectCard({
    required this.subject,
    required this.tasks,
    required this.onEdit,
    required this.onDelete,
  });

  final Subject subject;
  final List<AcademicTask> tasks;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final int done = tasks
        .where((AcademicTask task) => task.isCompleted)
        .length;
    final int pending = tasks.length - done;
    final double progress = tasks.isEmpty ? 0 : done / tasks.length;
    final String initial = subject.name.trim().isEmpty
        ? '?'
        : subject.name.trim()[0].toUpperCase();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: subject.color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Center(
                  child: Text(
                    initial,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: subject.color,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            subject.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                        if (subject.isExtra)
                          Container(
                            margin: const EdgeInsets.only(left: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.warning.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Extra',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.warning,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subject.scheduleLabel,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.3,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                onSelected: (String value) {
                  if (value == 'edit') {
                    onEdit();
                  } else if (value == 'delete') {
                    onDelete();
                  }
                },
                itemBuilder: (BuildContext context) {
                  return const <PopupMenuEntry<String>>[
                    PopupMenuItem<String>(value: 'edit', child: Text('Editar')),
                    PopupMenuItem<String>(
                      value: 'delete',
                      child: Text('Eliminar'),
                    ),
                  ];
                },
              ),
            ],
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 7,
                          backgroundColor: subject.color.withValues(
                            alpha: 0.14,
                          ),
                          color: subject.color,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '$done/${tasks.length}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    tasks.isEmpty
                        ? 'Sin tareas registradas'
                        : (pending == 0
                              ? 'Todas las tareas completadas'
                              : '$pending ${pending == 1 ? 'tarea pendiente' : 'tareas pendientes'}'),
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
