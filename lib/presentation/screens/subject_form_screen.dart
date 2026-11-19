import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/app_date_utils.dart';
import '../../data/models/subject.dart';
import '../controllers/activity_controller.dart';

Future<void> showSubjectEditor(
  BuildContext context, {
  Subject? subject,
  bool isExtra = false,
}) async {
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SubjectFormScreen(subject: subject, isExtra: isExtra),
    ),
  );
}

class SubjectFormScreen extends StatefulWidget {
  const SubjectFormScreen({super.key, this.subject, this.isExtra = false});

  final Subject? subject;
  final bool isExtra;

  @override
  State<SubjectFormScreen> createState() => _SubjectFormScreenState();
}

class _SubjectFormScreenState extends State<SubjectFormScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late Set<int> _days;
  late TimeOfDay _startTime;
  late TimeOfDay _endTime;
  late Map<int, SubjectTimeSlot> _daySchedules;
  late int _colorValue;
  late bool _isExtra;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final Subject? subject = widget.subject;
    _nameController = TextEditingController(text: subject?.name ?? '');
    _days = subject != null ? Set<int>.from(subject.weekdays) : <int>{1, 3, 5};
    _startTime = _parseTime(
      subject?.startTime,
      const TimeOfDay(hour: 7, minute: 0),
    );
    _endTime = _parseTime(
      subject?.endTime,
      const TimeOfDay(hour: 8, minute: 30),
    );
    _daySchedules = <int, SubjectTimeSlot>{};
    if (subject != null) {
      for (final int day in _days) {
        _daySchedules[day] =
            subject.daySchedules[day] ??
            SubjectTimeSlot(
              startTime: subject.startTime,
              endTime: subject.endTime,
            );
      }
    } else {
      final String start = AppDateUtils.formatTimeOfDay(_startTime);
      final String end = AppDateUtils.formatTimeOfDay(_endTime);
      for (final int day in _days) {
        _daySchedules[day] = SubjectTimeSlot(startTime: start, endTime: end);
      }
    }
    _colorValue = subject?.colorValue ?? AppConstants.subjectColors.first;
    _isExtra = subject?.isExtra ?? widget.isExtra;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isEditing = widget.subject != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Editar materia' : 'Nueva materia'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: <Widget>[
            TextFormField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nombre de la materia',
                hintText: 'Ej. Matemáticas',
                prefixIcon: Icon(Icons.menu_book_rounded),
              ),
              validator: (String? value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Escribe el nombre de la materia';
                }
                return null;
              },
            ),
            const SizedBox(height: 20),
            Text(
              'Color de la materia',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: AppConstants.subjectColors.map((int value) {
                final bool selected = value == _colorValue;
                return InkWell(
                  borderRadius: BorderRadius.circular(30),
                  onTap: () => setState(() => _colorValue = value),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Color(value),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected
                            ? theme.colorScheme.onSurface
                            : Colors.transparent,
                        width: 3,
                      ),
                    ),
                    child: selected
                        ? const Icon(
                            Icons.check_rounded,
                            size: 20,
                            color: Colors.white,
                          )
                        : null,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),
            Text(
              'Días de clase',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: List<int>.generate(7, (int index) => index + 1).map((
                int day,
              ) {
                final bool selected = _days.contains(day);
                return FilterChip(
                  label: Text(AppConstants.weekdayShort[day - 1]),
                  selected: selected,
                  onSelected: (bool value) {
                    setState(() {
                      if (value) {
                        _days.add(day);
                        _daySchedules.putIfAbsent(
                          day,
                          () => SubjectTimeSlot(
                            startTime: AppDateUtils.formatTimeOfDay(_startTime),
                            endTime: AppDateUtils.formatTimeOfDay(_endTime),
                          ),
                        );
                      } else {
                        _days.remove(day);
                        _daySchedules.remove(day);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 20),
            Row(
              children: <Widget>[
                Expanded(
                  child: _TimeField(
                    label: 'Hora de inicio',
                    value: AppDateUtils.formatTimeOfDay(_startTime),
                    icon: Icons.login_rounded,
                    onTap: () => _pickTime(isStart: true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _TimeField(
                    label: 'Hora de fin',
                    value: AppDateUtils.formatTimeOfDay(_endTime),
                    icon: Icons.logout_rounded,
                    onTap: () => _pickTime(isStart: false),
                  ),
                ),
              ],
            ),
            if (_days.length > 1) ...<Widget>[
              const SizedBox(height: 18),
              Text(
                'Horario por día',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Toca un día para ajustar sus horas si son distintas al horario general.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              ...(_days.toList()..sort()).map((int day) {
                final SubjectTimeSlot slot =
                    _daySchedules[day] ??
                    SubjectTimeSlot(
                      startTime: AppDateUtils.formatTimeOfDay(_startTime),
                      endTime: AppDateUtils.formatTimeOfDay(_endTime),
                    );
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    radius: 16,
                    backgroundColor: Color(
                      _colorValue,
                    ).withValues(alpha: 0.14),
                    child: Text(
                      AppConstants.weekdayShort[day - 1].substring(0, 1),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Color(_colorValue),
                      ),
                    ),
                  ),
                  title: Text(
                    AppConstants.weekdayShort[day - 1],
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    slot.label,
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  trailing: const Icon(Icons.edit_rounded, size: 18),
                  onTap: () => _pickDayRange(day),
                );
              }),
            ],
            const SizedBox(height: 8),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _isExtra,
              onChanged: (bool value) {
                setState(() => _isExtra = value);
              },
              title: const Text('Materia extra'),
              subtitle: const Text(
                'Talleres, idiomas o actividades adicionales que también cuentan en tu gestión académica.',
              ),
              secondary: const Icon(Icons.extension_rounded),
            ),
            const SizedBox(height: 16),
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
              label: Text(isEditing ? 'Guardar cambios' : 'Crear materia'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickTime({required bool isStart}) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _startTime : _endTime,
      helpText: isStart ? 'Hora de inicio' : 'Hora de fin',
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startTime = picked;
      } else {
        _endTime = picked;
      }
      final String start = AppDateUtils.formatTimeOfDay(_startTime);
      final String end = AppDateUtils.formatTimeOfDay(_endTime);
      for (final int day in _days) {
        _daySchedules[day] = SubjectTimeSlot(startTime: start, endTime: end);
      }
    });
  }

  Future<void> _pickDayRange(int day) async {
    final SubjectTimeSlot current =
        _daySchedules[day] ??
        SubjectTimeSlot(
          startTime: AppDateUtils.formatTimeOfDay(_startTime),
          endTime: AppDateUtils.formatTimeOfDay(_endTime),
        );
    final TimeOfDay? start = await showTimePicker(
      context: context,
      initialTime: _parseTime(current.startTime, _startTime),
      helpText:
          'Inicio ${AppConstants.weekdayShort[day - 1]}',
    );
    if (start == null || !mounted) return;
    final TimeOfDay? end = await showTimePicker(
      context: context,
      initialTime: _parseTime(current.endTime, _endTime),
      helpText: 'Fin ${AppConstants.weekdayShort[day - 1]}',
    );
    if (end == null || !mounted) return;
    final int startMinutes = start.hour * 60 + start.minute;
    final int endMinutes = end.hour * 60 + end.minute;
    if (endMinutes <= startMinutes) {
      _showMessage('La hora de fin debe ser mayor que la hora de inicio.');
      return;
    }
    setState(() {
      _daySchedules[day] = SubjectTimeSlot(
        startTime: AppDateUtils.formatTimeOfDay(start),
        endTime: AppDateUtils.formatTimeOfDay(end),
      );
    });
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_days.isEmpty) {
      _showMessage('Selecciona al menos un día de clase.');
      return;
    }
    final int startMinutes = _startTime.hour * 60 + _startTime.minute;
    final int endMinutes = _endTime.hour * 60 + _endTime.minute;
    if (endMinutes <= startMinutes) {
      _showMessage('La hora de fin debe ser mayor que la hora de inicio.');
      return;
    }
    final List<int> sortedDays = _days.toList()..sort();
    final Map<int, SubjectTimeSlot> schedules = <int, SubjectTimeSlot>{};
    for (final int day in sortedDays) {
      final SubjectTimeSlot slot =
          _daySchedules[day] ??
          SubjectTimeSlot(
            startTime: AppDateUtils.formatTimeOfDay(_startTime),
            endTime: AppDateUtils.formatTimeOfDay(_endTime),
          );
      if (slot.endMinutes <= slot.startMinutes) {
        _showMessage(
          'Revisa el horario del ${AppConstants.weekdayShort[day - 1]}.',
        );
        return;
      }
      schedules[day] = slot;
    }

    setState(() => _saving = true);
    final ActivityController controller = context.read<ActivityController>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);

    final Subject subject = Subject(
      id: widget.subject?.id ?? controller.newId(),
      name: _nameController.text.trim(),
      colorValue: _colorValue,
      weekdays: sortedDays,
      startTime: AppDateUtils.formatTimeOfDay(_startTime),
      endTime: AppDateUtils.formatTimeOfDay(_endTime),
      isExtra: _isExtra,
      daySchedules: schedules,
    );

    try {
      if (widget.subject == null) {
        await controller.addSubject(subject);
      } else {
        await controller.updateSubject(subject);
      }
      if (!mounted) return;
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            widget.subject == null ? 'Materia creada.' : 'Materia actualizada.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showMessage('No se pudo guardar la materia.');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  static TimeOfDay _parseTime(String? raw, TimeOfDay fallback) {
    if (raw == null) return fallback;
    final List<String> parts = raw.split(':');
    if (parts.length != 2) return fallback;
    final int? hour = int.tryParse(parts[0]);
    final int? minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return fallback;
    return TimeOfDay(
      hour: hour < 0 ? 0 : (hour > 23 ? 23 : hour),
      minute: minute < 0 ? 0 : (minute > 59 ? 59 : minute),
    );
  }
}

class _TimeField extends StatelessWidget {
  const _TimeField({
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
