import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/app_date_utils.dart';
import '../../data/models/subject.dart';
import '../../services/schedule_import_service.dart';
import '../controllers/activity_controller.dart';
import '../widgets/empty_state.dart';

Future<void> showScheduleImporter(BuildContext context) async {
  await Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const ScheduleImportScreen()));
}

class ScheduleImportScreen extends StatefulWidget {
  const ScheduleImportScreen({super.key});

  @override
  State<ScheduleImportScreen> createState() => _ScheduleImportScreenState();
}

class _ScheduleImportScreenState extends State<ScheduleImportScreen> {
  final ScheduleImportService _service = const ScheduleImportService();
  final ImagePicker _picker = ImagePicker();
  final List<_ScheduleDraft> _drafts = <_ScheduleDraft>[];

  File? _image;
  String? _rawText;
  String? _error;
  bool _busy = false;
  bool _saving = false;

  @override
  void dispose() {
    for (final _ScheduleDraft draft in _drafts) {
      draft.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Importar horario')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        Icons.document_scanner_rounded,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Sube una foto de tu horario',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'La app lee la imagen, detecta materias, días y horas, y te deja revisar el resultado antes de guardarlo.',
                            style: TextStyle(
                              fontSize: 11.8,
                              height: 1.35,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _busy ? null : _pickImage,
                        icon: const Icon(Icons.photo_library_rounded),
                        label: const Text('Elegir foto'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    IconButton.filledTonal(
                      tooltip: 'Pegar texto del horario',
                      onPressed: _busy ? null : _importFromText,
                      icon: const Icon(Icons.content_paste_rounded),
                    ),
                  ],
                ),
                if (_busy) ...<Widget>[
                  const SizedBox(height: 16),
                  const LinearProgressIndicator(),
                  const SizedBox(height: 8),
                  Text(
                    'Leyendo y organizando el horario…',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                if (_image != null) ...<Widget>[
                  const SizedBox(height: 16),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Image.file(
                      _image!,
                      height: 190,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                ],
                if (_error != null) ...<Widget>[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.error.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          Icons.info_outline_rounded,
                          size: 18,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _error!,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.35,
                              color: theme.colorScheme.error,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (_rawText != null && _rawText!.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 18),
            Text(
              'Texto detectado',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              constraints: const BoxConstraints(maxHeight: 120),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.45,
                  ),
                ),
              ),
              child: SingleChildScrollView(
                child: Text(
                  _rawText!,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.4,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Materias detectadas',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              if (_drafts.isNotEmpty)
                IconButton.filledTonal(
                  tooltip: 'Agregar materia manual',
                  onPressed: _addEmptyDraft,
                  icon: const Icon(Icons.add_rounded),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (_drafts.isEmpty)
            EmptyState(
              icon: Icons.event_note_rounded,
              title: 'Aún no hay materias detectadas',
              message:
                  'Elige una foto de tu horario o pega el texto para extraer automáticamente las materias. También puedes agregarlas manualmente.',
              actionLabel: 'Agregar manualmente',
              onAction: _addEmptyDraft,
            )
          else
            ...List<Widget>.generate(
              _drafts.length,
              (int index) => _buildDraftCard(context, index),
            ),
          if (_drafts.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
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
              label: Text(
                _saving
                    ? 'Guardando…'
                    : 'Agregar ${_drafts.length} ${_drafts.length == 1 ? 'materia' : 'materias'}',
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _pickImage() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final XFile? picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2200,
        imageQuality: 90,
      );
      if (picked == null) {
        setState(() => _busy = false);
        return;
      }
      setState(() => _image = File(picked.path));
      final ScheduleImportResult result = await _service.extractFromImage(
        picked.path,
      );
      if (!mounted) return;
      _applyResult(result);
      if (result.subjects.isEmpty) {
        setState(() {
          _error =
              'No se pudo reconocer el formato del horario. Revisa el texto detectado o agrega las materias manualmente.';
        });
      }
    } on ScheduleImportException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error =
            'No se pudo procesar la imagen. Intenta de nuevo o escribe las materias manualmente.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importFromText() async {
    final TextEditingController controller = TextEditingController();
    final String? text = await showDialog<String>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Texto del horario'),
          content: TextField(
            controller: controller,
            maxLines: 10,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText:
                  'Ejemplo:\nLunes 07:00 - 08:30 Matemáticas\nMartes 09:00 - 10:30 Física',
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(controller.text),
              child: const Text('Extraer'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (text == null || text.trim().isEmpty) return;
    final ScheduleImportResult result = _service.extractFromText(text);
    _applyResult(result);
    if (result.subjects.isEmpty) {
      setState(
        () => _error =
            'No se detectaron materias. Usa líneas como "Lunes 07:00 - 08:30 Matemáticas".',
      );
    }
  }

  void _applyResult(ScheduleImportResult result) {
    for (final _ScheduleDraft draft in _drafts) {
      draft.dispose();
    }
    _drafts
      ..clear()
      ..addAll(
        result.subjects.map(
          (Subject subject) => _ScheduleDraft.fromSubject(subject),
        ),
      );
    _rawText = result.rawText;
    setState(() {
      _error = _drafts.isEmpty
          ? 'No se detectaron materias en el texto. Puedes agregarlas manualmente.'
          : null;
    });
  }

  void _addEmptyDraft() {
    setState(() {
      _drafts.add(
        _ScheduleDraft(
          colorValue:
              AppConstants.subjectColors[_drafts.length %
                  AppConstants.subjectColors.length],
        ),
      );
    });
  }

  Widget _buildDraftCard(BuildContext context, int index) {
    final ThemeData theme = Theme.of(context);
    final _ScheduleDraft draft = _drafts[index];
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: Color(draft.colorValue).withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: Color(draft.colorValue).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: Text(
                    '${index + 1}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Color(draft.colorValue),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: draft.nameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Materia',
                    isDense: true,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Quitar',
                onPressed: () {
                  setState(() {
                    _drafts.removeAt(index).dispose();
                  });
                },
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: List<int>.generate(7, (int i) => i + 1).map((int day) {
              final bool selected = draft.days.contains(day);
              return FilterChip(
                label: Text(AppConstants.weekdayShort[day - 1]),
                selected: selected,
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onSelected: (bool value) {
                  setState(() {
                    if (value) {
                      draft.days.add(day);
                    } else {
                      draft.days.remove(day);
                    }
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 42),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () => _pickTime(draft, isStart: true),
                  icon: const Icon(Icons.login_rounded, size: 16),
                  label: Text(
                    'Inicio ${AppDateUtils.formatTimeOfDay(draft.start)}',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 42),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () => _pickTime(draft, isStart: false),
                  icon: const Icon(Icons.logout_rounded, size: 16),
                  label: Text(
                    'Fin ${AppDateUtils.formatTimeOfDay(draft.end)}',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickTime(_ScheduleDraft draft, {required bool isStart}) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: isStart ? draft.start : draft.end,
      helpText: isStart ? 'Hora de inicio' : 'Hora de fin',
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        draft.start = picked;
      } else {
        draft.end = picked;
      }
      draft.daySchedules.clear();
    });
  }

  Future<void> _save() async {
    final List<_ScheduleDraft> valid = _drafts
        .where(
          (_ScheduleDraft draft) =>
              draft.nameController.text.trim().isNotEmpty &&
              draft.days.isNotEmpty,
        )
        .toList();
    if (valid.isEmpty) {
      _showMessage('Agrega al menos una materia con nombre y días de clase.');
      return;
    }
    final bool invalidTime = valid.any((_ScheduleDraft draft) {
      final int start = draft.start.hour * 60 + draft.start.minute;
      final int end = draft.end.hour * 60 + draft.end.minute;
      return end <= start;
    });
    if (invalidTime) {
      _showMessage('La hora de fin debe ser mayor que la hora de inicio.');
      return;
    }

    setState(() => _saving = true);
    final ActivityController controller = context.read<ActivityController>();
    final NavigatorState navigator = Navigator.of(context);
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final List<Subject> subjects = valid.map((_ScheduleDraft draft) {
      final String start = AppDateUtils.formatTimeOfDay(draft.start);
      final String end = AppDateUtils.formatTimeOfDay(draft.end);
      final SubjectTimeSlot fallback = SubjectTimeSlot(
        startTime: start,
        endTime: end,
      );
      final Map<int, SubjectTimeSlot> schedules = <int, SubjectTimeSlot>{
        for (final int day in draft.days)
          day: draft.daySchedules[day] ?? fallback,
      };
      return Subject(
        id: controller.newId(),
        name: draft.nameController.text.trim(),
        colorValue: draft.colorValue,
        weekdays: draft.days.toList()..sort(),
        startTime: start,
        endTime: end,
        isExtra: draft.isExtra,
        daySchedules: schedules,
      );
    }).toList();

    try {
      await controller.addSubjects(subjects);
      if (!mounted) return;
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${subjects.length} ${subjects.length == 1 ? 'materia agregada' : 'materias agregadas'} al horario.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showMessage('No se pudieron guardar las materias.');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _ScheduleDraft {
  _ScheduleDraft({required this.colorValue})
    : nameController = TextEditingController(),
      isExtra = false,
      days = <int>{1, 3, 5},
      daySchedules = <int, SubjectTimeSlot>{};

  _ScheduleDraft.fromSubject(Subject subject)
    : nameController = TextEditingController(text: subject.name),
      colorValue = subject.colorValue,
      isExtra = subject.isExtra,
      days = Set<int>.from(subject.weekdays),
      daySchedules = Map<int, SubjectTimeSlot>.from(subject.daySchedules),
      start = _parseTime(
        subject.startTime,
        const TimeOfDay(hour: 7, minute: 0),
      ),
      end = _parseTime(subject.endTime, const TimeOfDay(hour: 8, minute: 30));

  final TextEditingController nameController;
  final int colorValue;
  final bool isExtra;
  final Set<int> days;
  final Map<int, SubjectTimeSlot> daySchedules;
  TimeOfDay start = const TimeOfDay(hour: 7, minute: 0);
  TimeOfDay end = const TimeOfDay(hour: 8, minute: 30);

  static TimeOfDay _parseTime(String raw, TimeOfDay fallback) {
    final List<String> parts = raw.split(':');
    if (parts.length != 2) return fallback;
    final int? hour = int.tryParse(parts[0]);
    final int? minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return fallback;
    return TimeOfDay(hour: hour.clamp(0, 23), minute: minute.clamp(0, 59));
  }

  void dispose() => nameController.dispose();
}
