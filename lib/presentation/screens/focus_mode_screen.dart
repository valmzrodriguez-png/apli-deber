import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/focus_blocker_service.dart';
import '../controllers/activity_controller.dart';
import '../controllers/focus_controller.dart';
import '../widgets/focus_cat_card.dart';

/// Configura y activa el Modo estudio: temporizador + apps bloqueadas.
class FocusModeScreen extends StatefulWidget {
  const FocusModeScreen({super.key});

  @override
  State<FocusModeScreen> createState() => _FocusModeScreenState();
}

class _FocusModeScreenState extends State<FocusModeScreen>
    with WidgetsBindingObserver {
  static const List<int> _presets = <int>[15, 25, 45, 60, 90];

  List<InstalledApp>? _apps;
  FocusPermissions _permissions = const FocusPermissions();
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Al volver de Ajustes, refresca el estado de los permisos.
    if (state == AppLifecycleState.resumed) _refreshPermission();
  }

  Future<void> _load() async {
    final FocusController focus = context.read<FocusController>();
    final List<InstalledApp> apps = await focus.installedApps();
    if (!mounted) return;
    setState(() => _apps = apps);
    await _refreshPermission();
  }

  Future<void> _refreshPermission() async {
    final FocusController focus = context.read<FocusController>();
    final FocusPermissions permissions = await focus.permissions();
    if (!mounted) return;
    final bool justGranted = permissions.allGranted && !_permissions.allGranted;
    setState(() => _permissions = permissions);
    if (justGranted) await focus.resyncBlocker();
  }

  Future<void> _toggle(bool enable) async {
    final FocusController focus = context.read<FocusController>();
    if (!enable) {
      await focus.stop();
      return;
    }
    if (focus.isSupported &&
        focus.blockedPackages.isNotEmpty &&
        !_permissions.allGranted) {
      final bool? goSettings = await showDialog<bool>(
        context: context,
        builder: (BuildContext dialogContext) => AlertDialog(
          icon: const Icon(Icons.lock_clock_rounded),
          title: const Text('Faltan permisos'),
          content: Text(
            !_permissions.usageAccess
                ? 'Para detectar las apps bloqueadas, activa ApliDeber en '
                      '"Acceso a datos de uso". Sin él, solo funcionará el '
                      'temporizador.'
                : 'Para mostrar al gato encima de las apps bloqueadas, '
                      'activa "Mostrar sobre otras apps". Sin él, solo '
                      'funcionará el temporizador.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Solo temporizador'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Abrir ajustes'),
            ),
          ],
        ),
      );
      if (goSettings == null || !mounted) return;
      if (goSettings) {
        if (!_permissions.usageAccess) {
          await focus.openUsageAccessSettings();
        } else {
          await focus.openOverlaySettings();
        }
        return;
      }
    }
    if (!mounted) return;
    await focus.start(catName: context.read<ActivityController>().myCatName);
  }

  @override
  Widget build(BuildContext context) {
    final FocusController focus = context.watch<FocusController>();
    final bool active = focus.isActive;
    final List<InstalledApp> apps = (_apps ?? const <InstalledApp>[])
        .where(
          (InstalledApp app) =>
              _query.isEmpty ||
              app.label.toLowerCase().contains(_query.toLowerCase()),
        )
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Modo estudio')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
        children: <Widget>[
          const FocusCatCard(openOnTap: false),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Modo estudio',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              active
                  ? 'Activo · quedan '
                        '${FocusCatCard.formatDuration(focus.remaining)}'
                  : 'Tu gato te acompaña y bloquea distracciones',
            ),
            value: active,
            onChanged: _toggle,
          ),
          const SizedBox(height: 8),
          Text(
            'Temporizador: ${focus.minutes} min',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          Slider(
            value: focus.minutes.toDouble().clamp(5, 180),
            min: 5,
            max: 180,
            divisions: 35,
            label: '${focus.minutes} min',
            onChanged: active
                ? null
                : (double v) => focus.setMinutes(v.round()),
          ),
          Wrap(
            spacing: 8,
            children: <Widget>[
              for (final int preset in _presets)
                ChoiceChip(
                  label: Text('$preset min'),
                  selected: focus.minutes == preset,
                  onSelected: active ? null : (_) => focus.setMinutes(preset),
                ),
            ],
          ),
          const SizedBox(height: 20),
          if (!focus.isSupported)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                  'El bloqueo de apps solo está disponible en Android. '
                  'En este dispositivo funciona el temporizador y el gato.',
                ),
              ),
            )
          else ...<Widget>[
            _PermissionsGuide(
              permissions: _permissions,
              onUsageAccess: focus.openUsageAccessSettings,
              onOverlay: focus.openOverlaySettings,
              onAppDetails: focus.openAppDetailsSettings,
            ),
            const SizedBox(height: 12),
            const Text(
              'Cada 3 avisos del gato por abrir una app bloqueada, tu sesión '
              'se alarga 5 min.',
              style: TextStyle(fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            Text(
              'Apps bloqueadas (${focus.blockedPackages.length})',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            TextField(
              decoration: const InputDecoration(
                isDense: true,
                prefixIcon: Icon(Icons.search_rounded),
                hintText: 'Buscar app',
              ),
              onChanged: (String value) => setState(() => _query = value),
            ),
            const SizedBox(height: 6),
            if (_apps == null)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (apps.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('No se encontraron apps.'),
              )
            else
              for (final InstalledApp app in apps)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(app.label),
                  subtitle: Text(
                    app.packageName,
                    style: const TextStyle(fontSize: 10.5),
                  ),
                  value: focus.blockedPackages.contains(app.packageName),
                  onChanged: (bool? value) =>
                      focus.toggleBlocked(app.packageName, value ?? false),
                ),
          ],
        ],
      ),
    );
  }
}

/// Guía corta para conceder "Acceso a datos de uso" y "Mostrar sobre otras
/// apps", con botones que abren directamente cada pantalla de Ajustes.
class _PermissionsGuide extends StatelessWidget {
  const _PermissionsGuide({
    required this.permissions,
    required this.onUsageAccess,
    required this.onOverlay,
    required this.onAppDetails,
  });

  final FocusPermissions permissions;
  final VoidCallback onUsageAccess;
  final VoidCallback onOverlay;
  final VoidCallback onAppDetails;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    if (permissions.allGranted) {
      return Card(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
        child: const ListTile(
          leading: Icon(Icons.verified_user_rounded),
          title: Text('Bloqueo de apps listo'),
          subtitle: Text('Solo detecta qué app se abre; no lee tu pantalla.'),
        ),
      );
    }
    return Card(
      color: theme.colorScheme.errorContainer.withValues(alpha: 0.6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Activa 2 permisos para bloquear apps',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            const Text(
              'Busca ApliDeber en cada pantalla y enciende el interruptor. '
              'Solo detecta qué app se abre; no lee tu pantalla.',
            ),
            const SizedBox(height: 8),
            _step(
              done: permissions.usageAccess,
              label: '1. Acceso a datos de uso',
              onTap: onUsageAccess,
            ),
            _step(
              done: permissions.overlay,
              label: '2. Mostrar sobre otras apps',
              onTap: onOverlay,
            ),
            if (permissions.mayNeedRestrictedSettings) ...<Widget>[
              const SizedBox(height: 8),
              const Text(
                '¿El interruptor sale gris o dice "ajuste restringido"? '
                'Abre la info de la app, toca ⋮ (arriba a la derecha) > '
                '"Permitir ajustes restringidos" y vuelve a intentarlo.',
                style: TextStyle(fontSize: 12.5),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: onAppDetails,
                  icon: const Icon(Icons.info_outline_rounded),
                  label: const Text('Abrir info de la app'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _step({
    required bool done,
    required String label,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: Icon(
        done ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
        color: done ? Colors.green : null,
      ),
      title: Text(label),
      trailing: done
          ? null
          : FilledButton.tonal(
              onPressed: onTap,
              child: const Text('Abrir ajustes'),
            ),
    );
  }
}
