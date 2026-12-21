import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/app_date_utils.dart';
import '../../core/utils/dialogs.dart';
import '../../data/models/academic_task.dart';
import '../../data/models/app_user.dart';
import '../../data/models/subject.dart';
import '../controllers/activity_controller.dart';
import '../controllers/auth_controller.dart';
import '../widgets/empty_state.dart';
import '../widgets/focus_cat_card.dart';
import '../widgets/progress_overview_card.dart';
import '../widgets/section_header.dart';
import '../widgets/task_tile.dart';
import 'add_edit_task_screen.dart';
import 'profile_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ActivityController controller = context.watch<ActivityController>();
    final AuthController auth = context.watch<AuthController>();
    final AppUser? user = auth.user;
    final DateTime now = DateTime.now();
    final DateTime today = AppDateUtils.dateOnly(now);
    final List<AcademicTask> todayTasks = controller.tasksForDate(today);
    final List<Subject> todaySubjects = controller.subjectsForDate(today);
    final int completedToday = todayTasks
        .where((AcademicTask task) => task.isCompleted)
        .length;
    final double dailyProgress = controller.progressForDate(today);
    final double weeklyProgress = controller.weekProgress(today);
    final List<AcademicTask> upcoming = controller.visibleTasks
        .where(
          (AcademicTask task) =>
              !task.isCompleted &&
              AppDateUtils.dateOnly(task.dueAt).isAfter(today),
        )
        .take(4)
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              user == null ? 'ApliDeber' : 'Hola, ${user.displayName}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              AppDateUtils.formatLongDate(now),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          if (user != null)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ProfileScreen(),
                    ),
                  );
                },
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor: theme.colorScheme.primary.withValues(
                    alpha: 0.14,
                  ),
                  child: Text(
                    user.initials,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
              ),
            ),
          IconButton(
            tooltip: 'Actualizar widget',
            onPressed: () => controller.refreshHomeWidget(),
            icon: const Icon(Icons.widgets_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'home-create-task',
        onPressed: () => showTaskEditor(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nueva tarea'),
      ),
      body: RefreshIndicator(
        onRefresh: controller.refreshHomeWidget,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 110),
          children: <Widget>[
            const FocusCatCard(),
            ProgressOverviewCard(
              dailyProgress: dailyProgress,
              weeklyProgress: weeklyProgress,
              completedToday: completedToday,
              totalToday: todayTasks.length,
            ),
            const SizedBox(height: 22),
            SectionHeader(
              title: 'Materias de hoy',
              subtitle: todaySubjects.isEmpty
                  ? 'Día libre de clases'
                  : '${todaySubjects.length} ${todaySubjects.length == 1 ? 'clase programada' : 'clases programadas'}',
            ),
            if (todaySubjects.isEmpty)
              const EmptyState(
                compact: true,
                icon: Icons.free_breakfast_rounded,
                title: 'No tienes clases hoy',
                message: 'Aprovecha para adelantar tus tareas pendientes.',
              )
            else
              SizedBox(
                height: 122,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: todaySubjects.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (BuildContext context, int index) {
                    return _TodaySubjectCard(
                      subject: todaySubjects[index],
                      weekday: today.weekday,
                    );
                  },
                ),
              ),
            const SizedBox(height: 24),
            SectionHeader(
              title: 'Tareas de hoy',
              subtitle: todayTasks.isEmpty
                  ? 'Sin entregas para hoy'
                  : '$completedToday de ${todayTasks.length} completadas',
            ),
            if (todayTasks.isEmpty)
              EmptyState(
                icon: Icons.task_alt_rounded,
                title: 'Todo tranquilo por hoy',
                message:
                    'No tienes tareas con fecha límite para hoy. Puedes agregar una nueva cuando quieras.',
                actionLabel: 'Agregar tarea',
                onAction: () => showTaskEditor(context),
              )
            else
              ...todayTasks.map(
                (AcademicTask task) => TaskTile(
                  task: task,
                  subject: controller.subjectById(task.subjectId),
                  onToggle: () => controller.toggleTask(task.id),
                  onEdit: () => showTaskEditor(context, task: task),
                  onDelete: () => _deleteTask(context, task),
                ),
              ),
            if (upcoming.isNotEmpty) ...<Widget>[
              const SizedBox(height: 20),
              const SectionHeader(
                title: 'Próximas entregas',
                subtitle: 'Tareas pendientes de otros días',
              ),
              ...upcoming.map(
                (AcademicTask task) => TaskTile(
                  task: task,
                  subject: controller.subjectById(task.subjectId),
                  onToggle: () => controller.toggleTask(task.id),
                  onEdit: () => showTaskEditor(context, task: task),
                  onDelete: () => _deleteTask(context, task),
                ),
              ),
            ],
            const SizedBox(height: 16),
          ],
        ),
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

class _TodaySubjectCard extends StatelessWidget {
  const _TodaySubjectCard({required this.subject, required this.weekday});

  final Subject subject;
  final int weekday;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      width: 158,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: subject.color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: subject.color.withValues(alpha: 0.24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: subject.color,
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(
              Icons.menu_book_rounded,
              size: 17,
              color: Colors.white,
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                subject.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subject.timeLabelForDay(weekday),
                style: TextStyle(
                  fontSize: 11.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
