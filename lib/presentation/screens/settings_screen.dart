import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/dialogs.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/app_user.dart';
import '../../data/models/cat_style.dart';
import '../../services/alarm_sound_service.dart';
import '../../services/notification_service.dart';
import '../controllers/activity_controller.dart';
import '../controllers/auth_controller.dart';
import '../widgets/alarm_permissions_dialog.dart';
import '../controllers/settings_controller.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _messageController = TextEditingController();
  final TextEditingController _catNameController = TextEditingController();
  bool _messageInitialized = false;
  bool _importingAlarm = false;
  final AlarmSoundService _alarmSoundService = const AlarmSoundService();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_messageInitialized) return;
    final SettingsController controller = context.read<SettingsController>();
    _messageController.text = controller.settings.reminderMessageTemplate;
    _catNameController.text = controller.settings.catName;
    _messageInitialized = true;
  }

  @override
  void dispose() {
    _messageController.dispose();
    _catNameController.dispose();
    super.dispose();
  }

  Future<void> _ensureAlarmPermissions() async {
    final SchedulePermissionStatus status =
        await NotificationService.instance.requestPermissionsAndCheck();
    if (!mounted || status == SchedulePermissionStatus.ok) return;
    await showSchedulePermissionDialog(
      context,
      status: status,
      onOpenSettings: () =>
          NotificationService.instance.openSystemSettings(status),
    );
  }

  Future<void> _reviewAlarmPermissions() async {
    final ActivityController activity = context.read<ActivityController>();
    await showAlarmPermissionsDialog(
      context,
      check: activity.checkAlarmPermissions,
      request: activity.requestAlarmPermission,
      continueLabel: 'Listo',
    );
  }

  Future<void> _pickCustomAlarm() async {
    if (_importingAlarm) return;
    final SettingsController controller = context.read<SettingsController>();
    setState(() => _importingAlarm = true);
    try {
      final PlatformFile? result = await FilePicker.pickFile(
        dialogTitle: 'Elige el tono de alarma',
        type: FileType.custom,
        allowedExtensions: AlarmSoundService.supportedExtensions.toList(),
      );
      final String? sourcePath = result?.path;
      if (sourcePath == null || sourcePath.isEmpty) return;
      final String? imported = await _alarmSoundService.importSound(
        sourcePath,
        fileName: result!.name,
      );
      if (imported == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo copiar el audio elegido.')),
        );
        return;
      }
      final String previous = controller.settings.customAlarmPath;
      await controller.setCustomAlarmPath(imported);
      if (previous.isNotEmpty && previous != imported) {
        await _alarmSoundService.deleteSound(previous);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('¡Miauuu! Tono de alarma personalizado guardado.'),
        ),
      );
    } on FormatException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _importingAlarm = false);
    }
  }

  Future<void> _clearCustomAlarm() async {
    final SettingsController controller = context.read<SettingsController>();
    final String previous = controller.settings.customAlarmPath;
    await controller.clearCustomAlarmPath();
    await _alarmSoundService.deleteSound(previous);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Se usará el sonido de alarma integrado.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final SettingsController controller = context.watch<SettingsController>();
    final AppUser? user = context.watch<AuthController>().user;

    final AppSettings settings = controller.settings;

    return Scaffold(
      appBar: AppBar(title: const Text('Configuración')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: <Widget>[
          const _SectionTitle(
            icon: Icons.notifications_active_rounded,
            title: 'Recordatorios',
            subtitle: 'Elige cuándo y cómo quieres recibir tus avisos.',
          ),
          const SizedBox(height: 10),
          _SettingsCard(
            children: <Widget>[
              DropdownButtonFormField<int>(
                initialValue: settings.defaultReminderMinutes,
                decoration: const InputDecoration(
                  labelText: 'Aviso por defecto',
                  prefixIcon: Icon(Icons.schedule_rounded),
                ),
                items: AppConstants.reminderOptions.entries
                    .map(
                      (MapEntry<int, String> entry) => DropdownMenuItem<int>(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                    )
                    .toList(),
                onChanged: (int? value) {
                  if (value != null) {
                    controller.setDefaultReminderMinutes(value);
                  }
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: settings.notificationTone,
                decoration: const InputDecoration(
                  labelText: 'Tono de notificación',
                  prefixIcon: Icon(Icons.music_note_rounded),
                ),
                items: SettingsController.notificationTones
                    .map(
                      (String tone) => DropdownMenuItem<String>(
                        value: tone,
                        child: Text(_toneLabel(tone)),
                      ),
                    )
                    .toList(),
                onChanged: (String? value) {
                  if (value != null) {
                    controller.setNotificationTone(value);
                  }
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: settings.alarmSound,
                decoration: const InputDecoration(
                  labelText: 'Sonido de alarma',
                  prefixIcon: Icon(Icons.alarm_rounded),
                ),
                items: SettingsController.alarmSounds.entries
                    .map(
                      (MapEntry<String, String> entry) =>
                          DropdownMenuItem<String>(
                            value: entry.key,
                            child: Text(entry.value),
                          ),
                    )
                    .toList(),
                onChanged: (String? value) {
                  if (value != null) controller.setAlarmSound(value);
                },
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.audio_file_rounded),
                title: const Text('Tono de alarma personalizado'),
                subtitle: Text(
                  settings.customAlarmPath.isEmpty
                      ? 'Elige un MP3, WAV, M4A, AAC, OGG u OPUS de tu teléfono.'
                      : 'Sonido propio activo. El gato lo usará en tus alarmas.',
                ),
                trailing: settings.customAlarmPath.isEmpty
                    ? IconButton.filledTonal(
                        tooltip: 'Elegir tono de alarma',
                        onPressed: _importingAlarm ? null : _pickCustomAlarm,
                        icon: const Icon(Icons.upload_file_rounded),
                      )
                    : IconButton(
                        tooltip: 'Quitar tono personalizado',
                        onPressed: _importingAlarm ? null : _clearCustomAlarm,
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
              ),
              if (_importingAlarm) const LinearProgressIndicator(),
              const SizedBox(height: 4),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: settings.vibrationEnabled,
                onChanged: controller.setVibrationEnabled,
                title: const Text('Vibración'),
                subtitle: const Text('Vibrar al mostrar un recordatorio.'),
                secondary: const Icon(Icons.vibration_rounded),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: settings.alarmsEnabled,
                onChanged: (bool value) async {
                  await controller.setAlarmsEnabled(value);
                  if (value) await _ensureAlarmPermissions();
                },
                title: const Text('Alarmas de tareas importantes'),
                subtitle: const Text(
                  'Programa alarmas exactas para tareas marcadas como importantes.',
                ),
                secondary: const Icon(Icons.alarm_rounded),
              ),
              const SizedBox(height: 8),
              const Text(
                'Dónde crear la alarma',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const <ButtonSegment<String>>[
                  ButtonSegment<String>(
                    value: 'app',
                    icon: Icon(Icons.pets_rounded),
                    label: Text('ApliDeber'),
                  ),
                  ButtonSegment<String>(
                    value: 'clock',
                    icon: Icon(Icons.access_alarm_rounded),
                    label: Text('App Reloj'),
                  ),
                ],
                selected: <String>{settings.alarmTarget},
                onSelectionChanged: (Set<String> value) async {
                  await controller.setAlarmTarget(value.first);
                  if (value.first == 'app') await _reviewAlarmPermissions();
                },
              ),
              const SizedBox(height: 6),
              Text(
                settings.alarmTarget == 'clock'
                    ? 'Se crea en el Reloj del teléfono con el nombre de la tarea. '
                          'Si tu teléfono no tiene un Reloj compatible, ApliDeber '
                          'usará su propia alarma. Las alarmas del Reloj no se '
                          'borran solas al eliminar la tarea.'
                    : 'Recomendado. ApliDeber hace sonar la alarma con el nombre '
                          'de la tarea aunque la app esté cerrada o la pantalla '
                          'bloqueada, y la quita si borras o completas la tarea.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (settings.alarmTarget == 'clock')
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: settings.clockSkipUi,
                  onChanged: controller.setClockSkipUi,
                  title: const Text('Crear sin confirmar en Reloj'),
                  subtitle: const Text(
                    'La alarma se guarda directamente, sin abrir la pantalla '
                    'del Reloj (algunos fabricantes lo ignoran).',
                  ),
                  secondary: const Icon(Icons.flash_on_rounded),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.verified_user_rounded),
                title: const Text('Revisar permisos de alarma'),
                subtitle: const Text(
                  'Notificaciones, alarmas exactas, pantalla completa y batería.',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _reviewAlarmPermissions,
              ),
            ],
          ),
          const SizedBox(height: 22),
          const _SectionTitle(
            icon: Icons.chat_bubble_rounded,
            title: 'Mensaje de recordatorio',
            subtitle: 'Personaliza el texto de tus notificaciones.',
          ),
          const SizedBox(height: 10),
          _SettingsCard(
            children: <Widget>[
              TextField(
                controller: _messageController,
                maxLines: 3,
                minLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Mensaje',
                  alignLabelWithHint: true,
                  helperText:
                      'Usa {task} para la tarea y {subject} para la materia.',
                  helperMaxLines: 2,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  ActionChip(
                    label: const Text('{task}'),
                    onPressed: () => _insertPlaceholder('{task}'),
                  ),
                  ActionChip(
                    label: const Text('{subject}'),
                    onPressed: () => _insertPlaceholder('{subject}'),
                  ),
                  ActionChip(
                    label: const Text('{materia}'),
                    onPressed: () => _insertPlaceholder('{materia}'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                  onPressed: () async {
                    final ScaffoldMessengerState messenger =
                        ScaffoldMessenger.of(context);
                    await controller.setReminderMessageTemplate(
                      _messageController.text.trim(),
                    );
                    if (!mounted) return;
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text('Mensaje de recordatorio guardado.'),
                      ),
                    );
                  },
                  icon: const Icon(Icons.save_rounded, size: 18),
                  label: const Text('Guardar mensaje'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          const _SectionTitle(
            icon: Icons.widgets_rounded,
            title: 'Widget de inicio',
            subtitle: 'Diseña cómo se ve el widget en tu pantalla.',
          ),
          const SizedBox(height: 10),
          _SettingsCard(
            children: <Widget>[
              Text(
                'Color',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 9,
                runSpacing: 9,
                children: SettingsController.widgetColors.map((int value) {
                  final Color color = Color(value);
                  final bool selected = settings.widgetColorValue == value;
                  return InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => controller.setWidgetColor(value),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected
                              ? theme.colorScheme.onSurface
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: selected
                          ? const Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                              size: 18,
                            )
                          : null,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              Text(
                'Tamaño',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: SettingsController.widgetSizes
                      .map(
                        (String size) => ButtonSegment<String>(
                          value: size,
                          label: Text(
                            _sizeLabel(size),
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                      )
                      .toList(),
                  selected: <String>{settings.widgetSize},
                  onSelectionChanged: (Set<String> selection) {
                    controller.setWidgetSize(selection.first);
                  },
                ),
              ),
              const SizedBox(height: 4),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: settings.widgetShowTasks,
                onChanged: controller.setWidgetShowTasks,
                title: const Text('Mostrar tareas del día'),
                secondary: const Icon(Icons.checklist_rounded),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: settings.widgetShowProgress,
                onChanged: controller.setWidgetShowProgress,
                title: const Text('Mostrar progreso'),
                secondary: const Icon(Icons.trending_up_rounded),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: settings.widgetShowUser,
                onChanged: controller.setWidgetShowUser,
                title: const Text('Mostrar nombre'),
                secondary: const Icon(Icons.person_rounded),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _WidgetPreview(
            settings: settings,
            userName: user?.displayName ?? 'Estudiante',
          ),
          const SizedBox(height: 22),
          const _SectionTitle(
            icon: Icons.pets_rounded,
            title: 'Mascota gato',
            subtitle: 'Personaliza el color y los comentarios del gatito.',
          ),
          const SizedBox(height: 10),
          _SettingsCard(
            children: <Widget>[
              TextField(
                controller: _catNameController,
                autocorrect: false,
                maxLength: 24,
                onChanged: controller.setCatName,
                decoration: const InputDecoration(
                  labelText: 'Nombre del gato',
                  prefixIcon: Icon(Icons.pets_rounded),
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<CatColorStyle>(
                initialValue: settings.catColorStyle,
                decoration: const InputDecoration(
                  labelText: 'Color del gato',
                  prefixIcon: Icon(Icons.palette_rounded),
                ),
                items: CatColorStyle.values
                    .map(
                      (CatColorStyle style) => DropdownMenuItem<CatColorStyle>(
                        value: style,
                        child: Row(
                          children: <Widget>[
                            Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(
                                color: style.fur,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: style.stripe,
                                  width: 2,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(style.label),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (CatColorStyle? value) {
                  if (value != null) controller.setCatColorStyle(value);
                },
              ),
              const ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Comentarios del gato'),
                subtitle: Text(
                  'Los consejos y recordatorios de la mascota siempre están visibles.',
                ),
                leading: Icon(Icons.chat_bubble_outline_rounded),
              ),
            ],
          ),
          const SizedBox(height: 22),
          const _SectionTitle(
            icon: Icons.info_rounded,
            title: 'Acerca de ApliDeber',
            subtitle:
                'Organiza tus materias, tareas, grupos y estudio con IA. Versión 1.0.0.',
          ),
        ],
      ),
    );
  }

  void _insertPlaceholder(String value) {
    final TextSelection selection = _messageController.selection;
    final String text = _messageController.text;
    final int start = selection.start < 0 ? text.length : selection.start;
    final int end = selection.end < 0 ? text.length : selection.end;
    final String updated = text.replaceRange(start, end, value);
    _messageController.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: start + value.length),
    );
  }

  static String _toneLabel(String tone) {
    switch (tone) {
      case 'suave':
        return 'Suave';
      case 'silencioso':
        return 'Silencioso (sin sonido)';
      default:
        return 'Predeterminado';
    }
  }

  static String _sizeLabel(String size) {
    switch (size) {
      case 'compact':
        return 'Compacto';
      case 'expanded':
        return 'Amplio';
      default:
        return 'Mediano';
    }
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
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
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: theme.colorScheme.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 19, color: theme.colorScheme.primary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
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

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }
}

class _WidgetPreview extends StatelessWidget {
  const _WidgetPreview({required this.settings, required this.userName});

  final AppSettings settings;
  final String userName;

  @override
  Widget build(BuildContext context) {
    final Color color = Color(settings.widgetColorValue);
    final bool compact = settings.widgetSize == 'compact';
    final bool expanded = settings.widgetSize == 'expanded';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(22),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: color.withValues(alpha: 0.28),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.school_rounded, color: Colors.white, size: 18),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  settings.widgetShowUser ? 'Hoy · $userName' : 'Tareas de hoy',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                'Mié 12',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.82),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          if (settings.widgetShowProgress) ...<Widget>[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: 0.45,
                minHeight: 5,
                backgroundColor: Colors.white.withValues(alpha: 0.24),
                valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            ),
          ],
          if (settings.widgetShowTasks) ...<Widget>[
            const SizedBox(height: 10),
            for (final String task in <String>[
              'Entregar ensayo de historia',
              if (!compact) 'Estudiar para el examen de matemáticas',
              if (expanded) 'Preparar exposición de ciencias',
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.radio_button_unchecked_rounded,
                      size: 12,
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        task,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.92),
                          fontSize: 10.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
