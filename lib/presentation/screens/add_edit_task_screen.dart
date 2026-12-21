import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/dialogs.dart';
import '../../data/models/academic_task.dart';
import '../../data/models/app_user.dart';
import '../../data/models/subject.dart';
import '../controllers/activity_controller.dart';
import '../controllers/auth_controller.dart';
import '../../services/notification_service.dart';
import '../../services/system_alarm_service.dart';
import '../controllers/settings_controller.dart';
import '../widgets/alarm_permissions_dialog.dart';
import '../widgets/empty_state.dart';

Future<void> showTaskEditor(
  BuildContext context, {
  AcademicTask? task,
  DateTime? initialDate,
  TaskScope initialScope = TaskScope.individual,
}) async {
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => AddEditTaskScreen(
        task: task,
        initialDate: initialDate,
        initialScope: initialScope,
      ),
    ),
  );
}

class AddEditTaskScreen extends StatefulWidget {
  const AddEditTaskScreen({
    super.key,
    this.task,
    this.initialDate,
    this.initialScope = TaskScope.individual,
  });

  final AcademicTask? task;
  final DateTime? initialDate;
  final TaskScope initialScope;

  @override
  State<AddEditTaskScreen> createState() => _AddEditTaskScreenState();
}

class _AddEditTaskScreenState extends State<AddEditTaskScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late DateTime _dueDate;
  late TimeOfDay _dueTime;
  late int _reminderMinutes;
  late TaskScope _scope;
  late bool _isImportant;
  late bool _alarmEnabled;
  String? _subjectId;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final ActivityController controller = context.read<ActivityController>();
    final SettingsController settingsController = context.read<SettingsController>();
    final AcademicTask? task = widget.task;
    final DateTime baseDate =
        task?.dueAt ?? widget.initialDate ?? DateTime.now();

    _dueDate = DateTime(baseDate.year, baseDate.month, baseDate.day);
    _dueTime = task != null
        ? TimeOfDay.fromDateTime(task.dueAt)
        : const TimeOfDay(hour: 18, minute: 0);
    _reminderMinutes =
        task?.reminderMinutesBefore ??
        settingsController.settings.defaultReminderMinutes;
    _titleController = TextEditingController(text: task?.title ?? '');
    _descriptionController = TextEditingController(
      text: task?.description ?? '',
    );
    _scope = task?.scope ?? widget.initialScope;
    _isImportant = task?.isImportant ?? false;
    _alarmEnabled = task?.alarmEnabled ?? false;

    _subjectId = task?.subjectId;
    if (_subjectId == null || controller.subjectById(_subjectId!) == null) {
      _subjectId = controller.subjects.isNotEmpty
          ? controller.subjects.first.id
          : null;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ActivityController controller = context.watch<ActivityController>();
    final AuthController auth = context.watch<AuthController>();
    final AppUser? user = auth.user;
    final bool canUseGroup = user?.groupCode?.isNotEmpty ?? false;
    final bool isEditing = widget.task != null;

    if (controller.subjects.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Nueva tarea')),
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: EmptyState(
              icon: Icons.menu_book_rounded,
              title: 'Primero crea una materia',
              message:
                  'Las tareas deben estar asociadas a una materia. Crea una desde la pestaña Materias.',
              actionLabel: 'Entendido',
              onAction: () => Navigator.of(context).pop(),
            ),
          ),
        ),
      );
    }

    final Map<int, String> reminderOptions = Map<int, String>.from(
      AppConstants.reminderOptions,
    );
    reminderOptions.putIfAbsent(
      _reminderMinutes,
      () => '$_reminderMinutes minutos antes',
    );

    return Scaffold(
      appBar: AppBar(title: Text(isEditing ? 'Editar tarea' : 'Nueva tarea')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: <Widget>[
            TextFormField(
              controller: _titleController,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Título de la tarea',
                hintText: 'Ej. Resolver taller de álgebra',
                prefixIcon: Icon(Icons.edit_note_rounded),
              ),
              validator: (String? value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Escribe un título para la tarea';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _descriptionController,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Descripción (opcional)',
                hintText: 'Detalles, páginas o indicaciones',
                alignLabelWithHint: true,
                prefixIcon: Icon(Icons.notes_rounded),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '¿Para quién es esta tarea?',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<TaskScope>(
              segments: const <ButtonSegment<TaskScope>>[
                ButtonSegment<TaskScope>(
                  value: TaskScope.individual,
                  icon: Icon(Icons.person_outline_rounded, size: 17),
                  label: Text('Individual'),
                ),
                ButtonSegment<TaskScope>(
                  value: TaskScope.group,
                  icon: Icon(Icons.groups_rounded, size: 17),
                  label: Text('Grupal'),
                ),
              ],
              selected: <TaskScope>{_scope},
              onSelectionChanged: (Set<TaskScope> value) {
                final TaskScope next = value.first;
                if (next == TaskScope.group && !canUseGroup) {
                  _showMessage(
                    'Activa el modo grupal en tu perfil para compartir tareas.',
                  );
                  return;
                }
                setState(() => _scope = next);
              },
            ),
            const SizedBox(height: 6),
            Text(
              _scope == TaskScope.group
                  ? 'Visible para todos los miembros del grupo ${user?.groupCode ?? ''}.'
                  : 'Privada: solo tú podrás verla y completarla.',
              style: TextStyle(
                fontSize: 11.2,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: _subjectId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Materia',
                prefixIcon: Icon(Icons.menu_book_rounded),
              ),
              items: controller.subjects.map((Subject subject) {
                return DropdownMenuItem<String>(
                  value: subject.id,
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: subject.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          subject.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
              onChanged: (String? value) {
                setState(() => _subjectId = value);
              },
              validator: (String? value) =>
                  value == null ? 'Selecciona una materia' : null,
            ),
            const SizedBox(height: 14),
            Row(
              children: <Widget>[
                Expanded(
                  child: _PickerField(
                    label: 'Fecha límite',
                    value: AppDateUtils.formatShortDate(_dueDate),
                    icon: Icons.calendar_today_rounded,
                    onTap: _pickDate,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _PickerField(
                    label: 'Hora límite',
                    value: AppDateUtils.formatTimeOfDay(_dueTime),
                    icon: Icons.access_time_rounded,
                    onTap: _pickTime,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<int>(
              initialValue: _reminderMinutes,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Recordatorio',
                prefixIcon: Icon(Icons.notifications_active_rounded),
              ),
              items: reminderOptions.entries.map((MapEntry<int, String> entry) {
                return DropdownMenuItem<int>(
                  value: entry.key,
                  child: Text(entry.value),
                );
              }).toList(),
              onChanged: (int? value) {
                if (value != null) {
                  setState(() => _reminderMinutes = value);
                }
              },
            ),
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.45,
                  ),
                ),
              ),
              child: Column(
                children: <Widget>[
                  SwitchListTile.adaptive(
                    value: _isImportant,
                    onChanged: (bool value) {
                      setState(() {
                        _isImportant = value;
                        if (!value) _alarmEnabled = false;
                      });
                    },
                    title: const Text('Tarea importante'),
                    subtitle: const Text(
                      'Destácala en tu lista y usa una alarma especial.',
                    ),
                    secondary: const Icon(Icons.star_rounded),
                  ),
                  const Divider(height: 1),
                  SwitchListTile.adaptive(
                    value: _alarmEnabled,
                    onChanged: _isImportant
                        ? (bool value) => setState(() => _alarmEnabled = value)
                        : null,
                    title: const Text('Alarma activa'),
                    subtitle: Text(
                      context.watch<ActivityController>().alarmTarget ==
                              AlarmTarget.clock
                          ? 'Crea la alarma en la app de Reloj del teléfono '
                                'con la hora y el nombre de esta tarea.'
                          : 'Suena a la hora de la tarea con su nombre, '
                                'aunque la app esté cerrada o la pantalla bloqueada.',
                    ),
                    secondary: const Icon(Icons.alarm_rounded),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _alarmEnabled
                          ? (context.watch<ActivityController>().alarmTarget ==
                                    AlarmTarget.clock
                                ? 'Al guardar, ApliDeber abrirá la app de Reloj con la hora '
                                      'y el nombre de la tarea. Si no hay un Reloj compatible, '
                                      'usará su propia alarma automáticamente.'
                                : 'Al guardar, ApliDeber programará una alarma con el nombre '
                                      'de la tarea. Sonará con la pantalla bloqueada o la app '
                                      'cerrada (no con el teléfono apagado).')
                          :'Programaremos una notificación local para recordarte esta tarea. '
                              'En Android necesitas permitir notificaciones y alarmas exactas.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.save_rounded),
              label: Text(isEditing ? 'Guardar cambios' : 'Crear tarea'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDate() async {
    final DateTime now = DateTime.now();
    final DateTime firstDate = DateTime(now.year - 1);
    final DateTime lastDate = DateTime(now.year + 6, 12, 31);
    final DateTime initialDate = _dueDate.isBefore(firstDate)
        ? now
        : (_dueDate.isAfter(lastDate) ? lastDate : _dueDate);
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: 'Selecciona la fecha límite',
    );
    if (picked == null || !mounted) return;
    setState(() => _dueDate = picked);
  }


  Future<void> _pickTime() async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: _dueTime,
      helpText: 'Selecciona la hora límite',
    );
    if (picked == null || !mounted) return;
    setState(() => _dueTime = picked);
  }


  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final String? subjectId = _subjectId;
    if (subjectId == null) {
      _showMessage('Selecciona una materia.');
      return;
    }

    final DateTime dueAt = DateTime(
      _dueDate.year,
      _dueDate.month,
      _dueDate.day,
      _dueTime.hour,
      _dueTime.minute,
    );
    final AppUser? user = context.read<AuthController>().user;
    if (_scope == TaskScope.group &&
        (user?.groupCode == null || user!.groupCode!.isEmpty)) {
      _showMessage(
        'Activa el modo grupal en tu perfil para crear tareas compartidas.',
      );
      return;
    }

    final AcademicTask? existing = widget.task;
    final bool isPending = existing == null || !existing.isCompleted;
    if (isPending && !dueAt.isAfter(DateTime.now())) {
      _showMessage('La fecha y hora límite deben ser posteriores a ahora.');
      return;
    }

    final ActivityController activity = context.read<ActivityController>();
    if (_alarmEnabled && activity.alarmTarget == AlarmTarget.app) {
      final AlarmPermissionState permissions =
          await activity.checkAlarmPermissions();
      if (!permissions.allGranted && mounted) {
        await showAlarmPermissionsDialog(
          context,
          initial: permissions,
          check: activity.checkAlarmPermissions,
          request: activity.requestAlarmPermission,
          continueLabel: 'Guardar tarea',
        );
        if (!mounted) return;
      }
    }

    if (!_alarmEnabled) {
      final SchedulePermissionStatus permissionStatus =
          await NotificationService.instance.requestPermissionsAndCheck();
      if (permissionStatus != SchedulePermissionStatus.ok && mounted) {
        await showSchedulePermissionDialog(
          context,
          status: permissionStatus,
          onOpenSettings: () => NotificationService.instance.openSystemSettings(
            permissionStatus,
          ),
        );
      }
    }
    if (!mounted) return;

    setState(() => _saving = true);
    final ActivityController controller = context.read<ActivityController>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);

    try {
      final AcademicTask savedTask;
      if (existing == null) {
        savedTask = AcademicTask(
          id: controller.newId(),
          title: _titleController.text.trim(),
          description: _descriptionController.text.trim(),
          subjectId: subjectId,
          dueAt: dueAt,
          isCompleted: false,
          completedAt: null,
          reminderMinutesBefore: _reminderMinutes,
          notificationId: controller.newNotificationId(),
          createdAt: DateTime.now(),
          scope: _scope,
          ownerId: user?.id ?? '',
          ownerName: user?.displayName ?? 'Yo',
          groupId: _scope == TaskScope.group ? user?.groupCode : null,
          isImportant: _isImportant,
          alarmEnabled: _alarmEnabled,
        );
        await controller.addTask(savedTask);
      } else {
        savedTask = existing.copyWith(
          title: _titleController.text.trim(),
          description: _descriptionController.text.trim(),
          subjectId: subjectId,
          dueAt: dueAt,
          reminderMinutesBefore: _reminderMinutes,
          scope: _scope,
          groupId: _scope == TaskScope.group ? user?.groupCode : null,
          clearGroupId: _scope != TaskScope.group,
          isImportant: _isImportant,
          alarmEnabled: _alarmEnabled,
        );
        await controller.updateTask(savedTask);
      }
      if (!mounted) return;
      SystemAlarmResult? alarmResult;
      if (_alarmEnabled) {
        alarmResult = await _scheduleAlarmWithRetry(controller, savedTask);
      }
      if (!mounted) return;
      navigator.pop();
      final String message = switch (alarmResult) {
        null => existing == null
            ? 'Tarea creada y recordatorio programado.'
            : 'Tarea actualizada.',
        final SystemAlarmResult result when result.didOpen =>
          result.needsPermissions && result.isScheduled
              ? '${result.message} Algunos permisos siguen desactivados: '
                    'revísalos en Ajustes > Alarmas.'
              : result.message,
        _ => 'Tarea guardada sin alarma.',
      };
      messenger.showSnackBar(SnackBar(content: Text(message)));
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showMessage('No se pudo guardar la tarea. Inténtalo de nuevo.');
    }
  }

  /// Programa la alarma; si falla, ofrece reintentar o revisar permisos en
  /// lugar de mostrar un error genérico.
  Future<SystemAlarmResult?> _scheduleAlarmWithRetry(
    ActivityController controller,
    AcademicTask task,
  ) async {
    while (true) {
      final SystemAlarmResult result = await controller.scheduleAlarmFor(task);
      if (result.didOpen || !mounted) return result;
      final String? choice = await showDialog<String>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          icon: const Icon(Icons.alarm_off_rounded),
          title: const Text('No se pudo crear la alarma'),
          content: Text(
            '${result.message}\n\nLa tarea "${task.title}" ya está guardada.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop('skip'),
              child: const Text('Continuar sin alarma'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop('permissions'),
              child: const Text('Configurar permisos'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop('retry'),
              child: const Text('Reintentar'),
            ),
          ],
        ),
      );
      if (!mounted) return result;
      switch (choice) {
        case 'retry':
          continue;
        case 'permissions':
          await showAlarmPermissionsDialog(
            context,
            check: controller.checkAlarmPermissions,
            request: controller.requestAlarmPermission,
            continueLabel: 'Reintentar',
          );
          if (!mounted) return result;
          continue;
        default:
          return result;
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _PickerField extends StatelessWidget {
  const _PickerField({
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
        child: Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}

