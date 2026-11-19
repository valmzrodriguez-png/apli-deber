import 'package:flutter/material.dart';

import '../../services/notification_service.dart';

Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Eliminar',
  bool destructive = true,
}) async {
  final ColorScheme scheme = Theme.of(context).colorScheme;
  final bool? result = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) {
      return AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError,
                  )
                : null,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

Future<bool> showSchedulePermissionDialog(
  BuildContext context, {
  required SchedulePermissionStatus status,
  required Future<void> Function() onOpenSettings,
}) async {
  if (!context.mounted) return false;
  final String message = switch (status) {
    SchedulePermissionStatus.notifications =>
      'ApliDeber necesita permiso para mostrar notificaciones. '
          'Actívalas en los ajustes del sistema para recibir los avisos.',
    SchedulePermissionStatus.exactAlarms =>
      'Para que la alarma suene a la hora exacta con la pantalla bloqueada, '
          'activa "Alarmas y recordatorios" (alarmas exactas) en los ajustes '
          'del sistema.',
    SchedulePermissionStatus.both =>
      'Activa las notificaciones y las alarmas exactas en los ajustes del '
          'sistema. Sin ambos permisos el aviso podría no mostrarse a la hora.',
    SchedulePermissionStatus.ok => 'Los permisos ya están activados.',
  };
  final bool? result = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) {
      return AlertDialog(
        title: const Text('Activa los permisos de alarmas'),
        content: Text(message),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Ahora no'),
          ),
          FilledButton(
            onPressed: () async {
              await onOpenSettings();
              if (!dialogContext.mounted) return;
              Navigator.of(dialogContext).pop(true);
            },
            child: const Text('Abrir ajustes'),
          ),
        ],
      );
    },
  );
  return result ?? false;
}
