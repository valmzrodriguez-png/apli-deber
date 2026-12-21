import 'package:flutter/material.dart';

import '../../services/system_alarm_service.dart';

/// Muestra el estado de cada permiso que necesita la alarma interna, con un
/// botón para activarlo. Se actualiza solo al volver de los ajustes de Android.
///
/// Devuelve `true` si el usuario pulsa "Continuar".
Future<bool> showAlarmPermissionsDialog(
  BuildContext context, {
  required Future<AlarmPermissionState> Function() check,
  required Future<void> Function(AlarmPermission permission) request,
  AlarmPermissionState? initial,
  String continueLabel = 'Continuar',
}) async {
  if (!context.mounted) return false;
  final bool? result = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) => _AlarmPermissionsDialog(
      check: check,
      request: request,
      initial: initial,
      continueLabel: continueLabel,
    ),
  );
  return result ?? false;
}

class _AlarmPermissionsDialog extends StatefulWidget {
  const _AlarmPermissionsDialog({
    required this.check,
    required this.request,
    required this.initial,
    required this.continueLabel,
  });

  final Future<AlarmPermissionState> Function() check;
  final Future<void> Function(AlarmPermission permission) request;
  final AlarmPermissionState? initial;
  final String continueLabel;

  @override
  State<_AlarmPermissionsDialog> createState() =>
      _AlarmPermissionsDialogState();
}

class _AlarmPermissionsDialogState extends State<_AlarmPermissionsDialog>
    with WidgetsBindingObserver {
  AlarmPermissionState? _state;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _state = widget.initial;
    if (_state == null) _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final AlarmPermissionState next = await widget.check();
    if (mounted) setState(() => _state = next);
  }

  Future<void> _request(AlarmPermission permission) async {
    await widget.request(permission);
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AlarmPermissionState? state = _state;
    return AlertDialog(
      icon: const Icon(Icons.alarm_on_rounded),
      title: const Text('Permisos para la alarma'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Para que la alarma suene con la pantalla bloqueada y la app '
              'cerrada, activa estos permisos:',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            if (state == null)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              for (final AlarmPermission permission in AlarmPermission.values)
                _PermissionRow(
                  permission: permission,
                  granted: state.isGranted(permission),
                  onActivate: () => _request(permission),
                ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Ahora no'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(widget.continueLabel),
        ),
      ],
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.permission,
    required this.granted,
    required this.onActivate,
  });

  final AlarmPermission permission;
  final bool granted;
  final VoidCallback onActivate;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            granted ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            color: granted ? Colors.green : theme.colorScheme.error,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  permission.title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  permission.description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (!granted)
            TextButton(onPressed: onActivate, child: const Text('Activar')),
        ],
      ),
    );
  }
}
