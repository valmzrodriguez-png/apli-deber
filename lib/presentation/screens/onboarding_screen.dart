import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/app_date_utils.dart';
import '../../data/models/subject.dart';
import '../controllers/activity_controller.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final List<_SubjectDraft> _drafts = <_SubjectDraft>[];

  int _subjectCount = 4;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _syncDrafts();
  }

  @override
  void dispose() {
    _pageController.dispose();
    for (final _SubjectDraft draft in _drafts) {
      draft.dispose();
    }
    super.dispose();
  }

  void _syncDrafts() {
    while (_drafts.length < _subjectCount) {
      _drafts.add(_SubjectDraft(index: _drafts.length));
    }
    while (_drafts.length > _subjectCount) {
      _drafts.removeLast().dispose();
    }
  }

  void _goToPage(int page) {
    _pageController.animateToPage(
      page,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void _changeCount(int delta) {
    final int next = (_subjectCount + delta).clamp(1, 12).toInt();
    if (next == _subjectCount) return;
    setState(() {
      _subjectCount = next;
      _syncDrafts();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: PageView(
          controller: _pageController,
          physics: const NeverScrollableScrollPhysics(),
          children: <Widget>[
            _buildWelcome(context),
            _buildSubjectsStep(context),
          ],
        ),
      ),
    );
  }

  Widget _buildWelcome(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
      child: Column(
        children: <Widget>[
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                children: <Widget>[
                  const SizedBox(height: 12),
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(26),
                      gradient: const LinearGradient(
                        colors: <Color>[Color(0xFF5B4BDB), Color(0xFF8E7CFF)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: const Color(0xFF5B4BDB).withValues(alpha: 0.3),
                          blurRadius: 24,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.school_rounded,
                      color: Colors.white,
                      size: 44,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Bienvenido a ApliDeber',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Organiza tus materias, tareas y recordatorios en un solo lugar.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.4,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 24),
                  const _FeatureRow(
                    icon: Icons.calendar_month_rounded,
                    title: 'Horario semanal automático',
                    subtitle:
                        'Tu calendario se genera con los días de clase de cada materia.',
                  ),
                  const SizedBox(height: 12),
                  const _FeatureRow(
                    icon: Icons.notifications_active_rounded,
                    title: 'Recordatorios inteligentes',
                    subtitle:
                        'Notificaciones locales antes de cada fecha límite.',
                  ),
                  const SizedBox(height: 12),
                  const _FeatureRow(
                    icon: Icons.widgets_rounded,
                    title: 'Widget del día',
                    subtitle:
                        'Consulta las tareas de hoy desde la pantalla de inicio.',
                  ),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: theme.colorScheme.outlineVariant.withValues(
                          alpha: 0.45,
                        ),
                      ),
                    ),
                    child: Column(
                      children: <Widget>[
                        Text(
                          '¿Cuántas materias tienes?',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Podrás ajustar el horario y agregar más materias después.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: <Widget>[
                            IconButton.filledTonal(
                              onPressed: _subjectCount > 1
                                  ? () => _changeCount(-1)
                                  : null,
                              icon: const Icon(Icons.remove_rounded),
                            ),
                            SizedBox(
                              width: 110,
                              child: Column(
                                children: <Widget>[
                                  Text(
                                    '$_subjectCount',
                                    style: TextStyle(
                                      fontSize: 42,
                                      height: 1,
                                      fontWeight: FontWeight.w800,
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _subjectCount == 1 ? 'materia' : 'materias',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton.filledTonal(
                              onPressed: _subjectCount < 12
                                  ? () => _changeCount(1)
                                  : null,
                              icon: const Icon(Icons.add_rounded),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => _goToPage(1),
            icon: const Icon(Icons.arrow_forward_rounded),
            label: const Text('Continuar'),
          ),
        ],
      ),
    );
  }

  Widget _buildSubjectsStep(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              IconButton(
                onPressed: () => _goToPage(0),
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Configura tus materias',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    Text(
                      'Paso 2 de 2 · $_subjectCount ${_subjectCount == 1 ? 'materia' : 'materias'}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: Form(
              key: _formKey,
              child: ListView.builder(
                padding: const EdgeInsets.only(bottom: 12),
                itemCount: _drafts.length,
                itemBuilder: (BuildContext context, int index) {
                  return _buildSubjectCard(context, index);
                },
              ),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _saving ? null : _finish,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.check_circle_rounded),
            label: Text(_saving ? 'Creando horario...' : 'Crear horario'),
          ),
        ],
      ),
    );
  }

  Widget _buildSubjectCard(BuildContext context, int index) {
    final ThemeData theme = Theme.of(context);
    final _SubjectDraft draft = _drafts[index];
    final Color color = Color(draft.colorValue);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: Text(
                    '${index + 1}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: color,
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
                    labelText: 'Nombre de la materia',
                    hintText: 'Ej. Matemáticas',
                    isDense: true,
                  ),
                  validator: (String? value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Escribe un nombre';
                    }
                    return null;
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Días de clase',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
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
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () => _pickTime(draft, isStart: true),
                  icon: const Icon(Icons.login_rounded, size: 16),
                  label: Text(
                    'Inicio ${AppDateUtils.formatTimeOfDay(draft.start)}',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () => _pickTime(draft, isStart: false),
                  icon: const Icon(Icons.logout_rounded, size: 16),
                  label: Text(
                    'Fin ${AppDateUtils.formatTimeOfDay(draft.end)}',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickTime(_SubjectDraft draft, {required bool isStart}) async {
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
    });
  }

  Future<void> _finish() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_drafts.any((_SubjectDraft draft) => draft.days.isEmpty)) {
      _showMessage('Selecciona al menos un día de clase para cada materia.');
      return;
    }
    if (_drafts.any((_SubjectDraft draft) {
      final int start = draft.start.hour * 60 + draft.start.minute;
      final int end = draft.end.hour * 60 + draft.end.minute;
      return end <= start;
    })) {
      _showMessage(
        'La hora de fin debe ser mayor que la hora de inicio en todas las materias.',
      );
      return;
    }

    setState(() => _saving = true);
    final ActivityController controller = context.read<ActivityController>();
    final List<Subject> subjects = <Subject>[];

    for (final _SubjectDraft draft in _drafts) {
      subjects.add(
        Subject(
          id: controller.newId(),
          name: draft.nameController.text.trim(),
          colorValue: draft.colorValue,
          weekdays: draft.days.toList()..sort(),
          startTime: AppDateUtils.formatTimeOfDay(draft.start),
          endTime: AppDateUtils.formatTimeOfDay(draft.end),
        ),
      );
    }

    try {
      await controller.completeOnboarding(subjects);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showMessage('No se pudo crear el horario. Inténtalo de nuevo.');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _SubjectDraft {
  _SubjectDraft({required int index})
    : nameController = TextEditingController(text: 'Materia ${index + 1}'),
      colorValue =
          AppConstants.subjectColors[index % AppConstants.subjectColors.length];

  final TextEditingController nameController;
  final int colorValue;
  final Set<int> days = <int>{1, 3, 5};
  TimeOfDay start = const TimeOfDay(hour: 7, minute: 0);
  TimeOfDay end = const TimeOfDay(hour: 8, minute: 30);

  void dispose() => nameController.dispose();
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: theme.colorScheme.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 21, color: theme.colorScheme.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.35,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
