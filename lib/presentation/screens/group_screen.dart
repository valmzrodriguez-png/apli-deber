import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/utils/app_date_utils.dart';
import '../../core/utils/dialogs.dart';
import '../../core/utils/group_code.dart';
import '../../data/models/academic_task.dart';
import '../../data/models/app_user.dart';
import '../../data/models/cat_style.dart';
import '../../data/models/group_cat_comment.dart';
import '../../data/models/group_chat_message.dart';
import '../../data/models/group_member.dart';
import '../../services/group_sync_service.dart';
import '../controllers/activity_controller.dart';
import '../controllers/auth_controller.dart';
import '../widgets/cat_mascot_widget.dart';
import '../widgets/empty_state.dart';
import '../widgets/section_header.dart';
import '../widgets/task_tile.dart';
import 'add_edit_task_screen.dart';
import 'group_chat_screen.dart';

class GroupScreen extends StatefulWidget {
  const GroupScreen({super.key});

  @override
  State<GroupScreen> createState() => _GroupScreenState();
}

class _GroupScreenState extends State<GroupScreen> {
  final TextEditingController _codeController = TextEditingController();
  final TextEditingController _chatController = TextEditingController();
  bool _syncing = false;
  bool _busy = false;
  bool _sendingChat = false;

  @override
  void dispose() {
    _codeController.dispose();
    _chatController.dispose();
    super.dispose();
  }

  bool get _isActive => mounted;

  bool _isBuildFrame() {
    final SchedulerPhase phase = WidgetsBinding.instance.schedulerPhase;
    return phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks;
  }

  void _safeSetState(VoidCallback update) {
    if (!_isActive) return;
    if (_isBuildFrame()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_isActive) return;
        setState(update);
      });
      return;
    }
    setState(update);
  }

  void _showMessage(String message) {
    void present() {
      if (!_isActive) return;
      final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }

    if (_isBuildFrame()) {
      WidgetsBinding.instance.addPostFrameCallback((_) => present());
      return;
    }
    present();
  }

  List<GroupMember> _activeMembers(
    List<GroupMember> profiles,
    List<AcademicTask> tasks,
    List<String> fallbackNames,
    AppUser? user,
  ) {
    final Map<String, GroupMember> byId = <String, GroupMember>{};
    for (final GroupMember member in profiles) {
      final String id = member.id.trim().toLowerCase();
      if (id.isNotEmpty) byId[id] = member;
    }
    final Set<String> names = byId.values
        .map((GroupMember member) => member.displayName.toLowerCase())
        .toSet();
    for (final AcademicTask task in tasks) {
      final String name = task.ownerName.trim();
      if (name.isEmpty || names.contains(name.toLowerCase())) continue;
      final String ownerId = task.ownerId.trim();
      final String key = ownerId.isEmpty
          ? 'name:${name.toLowerCase()}'
          : ownerId.toLowerCase();
      if (byId.containsKey(key)) continue;
      names.add(name.toLowerCase());
      byId[key] = GroupMember(
        id: ownerId.isEmpty ? key : task.ownerId.trim(),
        name: name,
        email: '',
        updatedAt: task.createdAt,
      );
    }
    if (byId.isEmpty) {
      for (final String name in fallbackNames) {
        final String trimmed = name.trim();
        if (trimmed.isEmpty) continue;
        byId['name:${trimmed.toLowerCase()}'] = GroupMember(
          id: 'name:${trimmed.toLowerCase()}',
          name: trimmed,
          email: '',
          updatedAt: DateTime.now(),
        );
      }
    }
    final List<GroupMember> result = byId.values.toList()
      ..sort((GroupMember a, GroupMember b) {
        final bool aMe = _isMe(a, user);
        final bool bMe = _isMe(b, user);
        if (aMe != bMe) return aMe ? -1 : 1;
        return a.displayName
            .toLowerCase()
            .compareTo(b.displayName.toLowerCase());
      });
    return result;
  }

  bool _isMe(GroupMember member, AppUser? user) {
    if (user == null) return false;
    return member.id.trim().toLowerCase() == user.id.trim().toLowerCase();
  }

  String _groupProgress(AcademicTask task, List<GroupMember> members) {
    if (!task.isGroup) return '';
    final Set<String> memberIds = members
        .map((GroupMember member) => member.id.trim().toLowerCase())
        .where((String id) => id.isNotEmpty)
        .toSet();
    final Set<String> done = task.completedBy
        .map((String id) => id.trim().toLowerCase())
        .where(
          (String id) =>
              id.isNotEmpty && (memberIds.isEmpty || memberIds.contains(id)),
        )
        .toSet();
    return 'Avance grupal: ${done.length} de ${members.length} miembros';
  }

  Future<void> _openChat({String? catOwnerId}) async {
    if (!_isActive) return;
    final NavigatorState navigator = Navigator.of(context);
    await navigator.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => GroupChatScreen(focusCatOwnerId: catOwnerId),
      ),
    );
  }

  Future<void> _sendChat() async {
    final String text = _chatController.text.trim();
    if (text.isEmpty || _sendingChat || !_isActive) return;
    final ActivityController controller = context.read<ActivityController>();
    FocusScope.of(context).unfocus();
    _chatController.clear();
    _safeSetState(() => _sendingChat = true);
    try {
      await controller.sendGroupMessage(text);
      if (!_isActive) return;
      final String? error = controller.groupSyncError;
      if (error != null) _showMessage(error);
    } finally {
      _safeSetState(() => _sendingChat = false);
    }
  }

  Future<void> _editMyCat() async {
    final ActivityController activity = context.read<ActivityController>();
    final TextEditingController nameController = TextEditingController(
      text: activity.myCatName,
    );
    CatColorStyle selected = activity.myCatStyle;
    final bool? saved = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            return AlertDialog(
              title: const Text('Mi gato del grupo'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  TextField(
                    controller: nameController,
                    autocorrect: false,
                    maxLength: 24,
                    decoration: const InputDecoration(
                      labelText: 'Nombre del gato',
                      prefixIcon: Icon(Icons.pets_rounded),
                    ),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<CatColorStyle>(
                    initialValue: selected,
                    decoration: const InputDecoration(
                      labelText: 'Apariencia',
                      prefixIcon: Icon(Icons.palette_rounded),
                    ),
                    items: CatColorStyle.values
                        .map(
                          (CatColorStyle style) => DropdownMenuItem<
                            CatColorStyle
                          >(
                            value: style,
                            child: Text(style.label),
                          ),
                        )
                        .toList(),
                    onChanged: (CatColorStyle? value) {
                      if (value != null) setState(() => selected = value);
                    },
                  ),
                ],
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('Guardar'),
                ),
              ],
            );
          },
        );
      },
    );
    final String newName = nameController.text;
    nameController.dispose();
    if (saved != true || !_isActive) return;
    _safeSetState(() => _busy = true);
    try {
      await activity.updateMyCat(name: newName, style: selected);
      if (!_isActive) return;
      _showMessage('Tu gato quedó actualizado para el grupo.');
    } catch (error) {
      if (!_isActive) return;
      _showMessage('No se pudo actualizar el gato. Inténtalo de nuevo.');
    } finally {
      _safeSetState(() => _busy = false);
    }
  }

  Future<void> _addCatComment(GroupMember member) async {
    final ActivityController activity = context.read<ActivityController>();
    final String? myId = context.read<AuthController>().user?.id;
    if (myId == null || myId.trim().toLowerCase() != member.id.trim().toLowerCase()) {
      _showMessage('Solo puedes cambiar el comentario de tu propio gato.');
      return;
    }
    final bool stale =
        member.id.startsWith('name:') ||
        DateTime.now().toUtc().difference(member.lastSeen.toUtc()) >
            const Duration(minutes: 4);
    if (stale) {
      _showMessage('Ese miembro ya no está activo. Actualiza el grupo.');
      return;
    }
    final TextEditingController commentController = TextEditingController();
    final bool? saved = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Comentario de tu gato'),
          content: TextField(
            controller: commentController,
            maxLength: 300,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Comentario',
              hintText: '¡Buen trabajo!',
              prefixIcon: Icon(Icons.comment_rounded),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Publicar'),
            ),
          ],
        );
      },
    );
    final String text = commentController.text;
    commentController.dispose();
    if (saved != true || text.trim().isEmpty || !_isActive) return;
    await activity.addCatComment(member.id, text);
    if (!_isActive) return;
    _showMessage('Comentario publicado para el grupo.');
  }

  Widget _buildCatCard(
    GroupMember member,
    bool isMe,
    ThemeData theme,
  ) {
    final CatColorStyle style = member.catStyle;
    final List<GroupCatComment> comments = member.catComments.toList()
      ..sort(
        (GroupCatComment a, GroupCatComment b) =>
            b.createdAt.compareTo(a.createdAt),
      );
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.45,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 58,
            height: 58,
            child: CustomPaint(
              painter: CatMascotPainter(
                style: style,
                isDark: theme.brightness == Brightness.dark,
                happy: true,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '${member.displayCatName} · ${style.label}',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isMe
                      ? '${member.displayName} (tú)'
                      : 'Gato de ${member.displayName}',
                  style: TextStyle(
                    fontSize: 11,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (comments.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 8),
                  ...comments.take(3).map(
                    (GroupCatComment comment) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '${comment.memberName}: ${comment.text}',
                        style: TextStyle(
                          fontSize: 11,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ],
                Wrap(
                  spacing: 2,
                  children: <Widget>[
                    if (isMe)
                      TextButton.icon(
                        onPressed: _busy ? null : _editMyCat,
                        icon: const Icon(Icons.edit_rounded, size: 15),
                        label: const Text('Editar gato'),
                      ),
                    if (isMe)
                      TextButton.icon(
                        onPressed: _busy ? null : () => _addCatComment(member),
                        icon: const Icon(Icons.comment_rounded, size: 15),
                        label: const Text('Comentar'),
                      ),
                    TextButton.icon(
                      onPressed: () => _openChat(catOwnerId: member.id),
                      icon: const Icon(Icons.chat_bubble_outline_rounded, size: 15),
                      label: const Text('Hablar'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatSection(
    ActivityController controller,
    AppUser? user,
    ThemeData theme, {
    required bool remoteSync,
  }) {
    final List<GroupChatMessage> messages = controller.groupMessages;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: SectionHeader(
                title: 'Chat del grupo',
                subtitle: messages.isEmpty
                    ? 'Escribe el primer mensaje'
                    : '${messages.length} ${messages.length == 1 ? 'mensaje' : 'mensajes'}',
              ),
            ),
            TextButton.icon(
              onPressed: () => _openChat(),
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: const Text('Abrir chat'),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (messages.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    remoteSync
                        ? 'El chat aparecerá aquí y se sincroniza con el servidor.'
                        : 'El chat aparecerá aquí y se guarda en este dispositivo.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              else
                ...messages.map((GroupChatMessage message) {
                  final bool mine =
                      user != null &&
                      message.memberId.trim().toLowerCase() ==
                          user.id.trim().toLowerCase();
                  return Align(
                    alignment: mine
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.72,
                      ),
                      decoration: BoxDecoration(
                        color: mine
                            ? theme.colorScheme.primary.withValues(alpha: 0.16)
                            : theme.colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: mine
                            ? CrossAxisAlignment.end
                            : CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            message.isCat
                                ? '🐱 ${message.memberName}'
                                : message.memberName,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: mine
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            message.text,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            AppDateUtils.formatTime(
                              message.createdAt.toLocal(),
                            ),
                            style: TextStyle(
                              fontSize: 9.5,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              const SizedBox(height: 6),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _chatController,
                      enabled: !_sendingChat,
                      maxLength: 500,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendChat(),
                      decoration: const InputDecoration(
                        labelText: 'Mensaje para el grupo',
                        hintText: 'Escribe algo...',
                        isDense: true,
                        prefixIcon: Icon(Icons.chat_bubble_outline_rounded),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Enviar mensaje',
                    onPressed: _sendingChat ? null : _sendChat,
                    icon: _sendingChat
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AuthController auth = context.watch<AuthController>();
    final ActivityController controller = context.watch<ActivityController>();
    final AppUser? user = auth.user;
    final List<AcademicTask> groupTasks = controller.groupTasks;
    final List<GroupMember> members = _activeMembers(
      controller.groupMemberProfiles,
      groupTasks,
      controller.groupMembers,
      user,
    );
    final bool remoteSync = controller.isGroupSyncRemote;
    final String? syncError = controller.groupSyncError;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Plan grupal'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Sincronizar tareas del grupo',
            onPressed: _syncing || _busy ? null : _sync,
            icon: _syncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: (user?.groupMode ?? false)
          ? FloatingActionButton.extended(
              heroTag: 'group-create-task',
              onPressed: () =>
                  showTaskEditor(context, initialScope: TaskScope.group),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Tarea grupal'),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                colors: <Color>[Color(0xFF5B4BDB), Color(0xFF8E7CFF)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: const Color(0xFF5B4BDB).withValues(alpha: 0.25),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Row(
                  children: <Widget>[
                    Icon(Icons.groups_rounded, color: Colors.white, size: 28),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Plan familiar, de pareja o equipo',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Comparte tareas y ve los avances de las personas conectadas a tu grupo. Cada tarea puede ser individual o grupal.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                if (user != null)
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: user.groupMode,
                    onChanged: (bool value) async {
                      if (_busy) return;
                      if (!value) {
                        await _leaveGroup();
                        return;
                      }
                      if (auth.user?.groupCode == null ||
                          auth.user!.groupCode!.isEmpty) {
                        await _createGroup();
                        return;
                      }
                      await auth.setGroupMode(true);
                    },
                    activeTrackColor: Colors.white,
                    title: const Text(
                      'Modo grupal',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      user.groupMode
                          ? 'Las tareas grupales están visibles.'
                          : 'Actívalo para ver y completar tareas compartidas.',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 11.5,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          if (!remoteSync) ...<Widget>[
            _GroupLocalBanner(onConfigure: _configureServer),
            const SizedBox(height: 14),
          ],
          if (remoteSync && syncError != null) ...<Widget>[
            _GroupErrorBanner(
              title: switch (controller.groupSyncFailure) {
                GroupSyncFailure.groupMissing => 'El código no existe',
                GroupSyncFailure.unauthorized => 'Acceso al servidor',
                GroupSyncFailure.memberMissing => 'Miembro no disponible',
                _ => 'Sin conexión con el grupo',
              },
              message: syncError,
              onRetry: _sync,
              onConfigure: _configureServer,
            ),
            const SizedBox(height: 14),
          ],
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(
                      Icons.vpn_key_rounded,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Código del grupo',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: SelectableText(
                        user?.groupCode ?? 'Sin código todavía',
                        style: TextStyle(
                          fontSize: 22,
                          letterSpacing: 3,
                          fontWeight: FontWeight.w800,
                          color: user?.groupCode == null
                              ? theme.colorScheme.onSurfaceVariant
                              : theme.colorScheme.primary,
                        ),
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: 'Copiar código',
                      onPressed: (user?.groupCode ?? '').isEmpty
                          ? null
                          : () => _copyCode(user!.groupCode!),
                      icon: const Icon(Icons.copy_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  remoteSync
                      ? 'Sincronización en tiempo real activa. Los cambios llegan al instante a todos los teléfonos del grupo y se verifican cada 4 segundos.'
                      : 'Modo local: el código solo funciona dentro de este teléfono. Configura un servidor para sincronizar entre dispositivos.',
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.35,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (remoteSync) ...<Widget>[
                  const SizedBox(height: 6),
                  Row(
                    children: <Widget>[
                      Icon(
                        Icons.cloud_done_rounded,
                        size: 15,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${controller.groupSyncBaseUrl}'
                          '${controller.groupSyncUsesEnvironment
                              ? ' (compilada)'
                              : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _configureServer,
                        child: const Text('Cambiar'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _codeController,
                        enabled: !_busy,
                        textCapitalization: TextCapitalization.characters,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _joinGroup(),
                        decoration: const InputDecoration(
                          labelText: 'Unirme con un código',
                          isDense: true,
                          prefixIcon: Icon(Icons.login_rounded),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                      onPressed: _busy ? null : _joinGroup,
                      child: const Text('Unirme'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _busy || !remoteSync ? null : _createGroup,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(
                      remoteSync
                          ? 'Crear código de grupo'
                          : 'Crear código de grupo (requiere servidor)',
                    ),
                  ),
                ),
                if (user?.groupMode ?? false) ...<Widget>[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: _busy ? null : _leaveGroup,
                    icon: const Icon(Icons.logout_rounded, size: 17),
                    label: const Text('Salir del grupo'),
                  ),
                ],
              ],
            ),
          ),
          if (members.isNotEmpty) ...<Widget>[
            const SizedBox(height: 20),
            SectionHeader(
              title: 'Miembros activos',
              subtitle:
                  '${members.length} ${members.length == 1 ? 'persona participando' : 'personas participando'}',
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                ...members.map((GroupMember member) {
                  final bool isMe = _isMe(member, user);
                  final Widget chip = Chip(
                    avatar: CircleAvatar(
                      radius: 11,
                      backgroundColor: theme.colorScheme.primary.withValues(
                        alpha: 0.16,
                      ),
                      child: Text(
                        member.initials,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                    label: Text(
                      isMe ? '${member.displayName} (tú)' : member.displayName,
                    ),
                  );
                  final String lastSeen = member.lastSeen
                      .toLocal()
                      .toIso8601String()
                      .substring(0, 16)
                      .replaceAll('T', ' ');
                  final String tooltip = <String>[
                    if (isMe) 'Tú · activo en este dispositivo',
                    if (member.email.isNotEmpty) member.email,
                    'Última conexión: $lastSeen',
                  ].join('\n');
                  return Tooltip(message: tooltip, child: chip);
                }),
              ],
            ),
          ],
          const SizedBox(height: 22),
          const SectionHeader(
            title: 'Gatos del grupo',
            subtitle: 'Cada miembro tiene su mascota y sus comentarios.',
          ),
          if (members.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                'Los gatos aparecerán cuando haya miembros en el grupo.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            ...members.map(
              (GroupMember member) => _buildCatCard(
                member,
                _isMe(member, user),
                theme,
              ),
            ),
          const SizedBox(height: 22),
          SectionHeader(
            title: 'Tareas del grupo',
            subtitle: groupTasks.isEmpty
                ? 'Aún no hay tareas compartidas'
                : '${groupTasks.length} ${groupTasks.length == 1 ? 'tarea compartida' : 'tareas compartidas'}',
          ),
          if (groupTasks.isEmpty)
            EmptyState(
              icon: Icons.groups_rounded,
              title: 'Comparte la primera tarea',
              message: user?.groupMode ?? false
                  ? 'Crea una tarea de tipo Grupal para que todos los miembros la vean y puedan completarla.'
                  : 'Activa el modo grupal y únete a un grupo para empezar a compartir tareas.',
              actionLabel: user?.groupMode ?? false
                  ? 'Crear tarea grupal'
                  : null,
              onAction: user?.groupMode ?? false
                  ? () => showTaskEditor(context, initialScope: TaskScope.group)
                  : null,
            )
          else
            ...groupTasks.map(
              (AcademicTask task) => TaskTile(
                task: task,
                subject: controller.subjectById(task.subjectId),
                onToggle: () => controller.toggleTask(task.id),
                onEdit: () => showTaskEditor(context, task: task),
                onDelete: () => _deleteTask(task),
                groupProgressLabel: _groupProgress(task, members),
              ),
            ),
          const SizedBox(height: 22),
          if (user?.groupMode ?? false)
            _buildChatSection(controller, user, theme, remoteSync: remoteSync),
        ],
      ),
    );
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!_isActive) return;
    _showMessage('Código copiado. Compártelo con tu grupo.');
  }

  Future<void> _joinGroup() async {
    if (_busy || !_isActive) return;
    final AuthController auth = context.read<AuthController>();
    final ActivityController controller = context.read<ActivityController>();
    final String code = auth.normalizeGroupCode(_codeController.text);
    if (!GroupCode.isValid(code)) {
      _showMessage('El código debe tener entre 4 y 12 letras o números.');
      return;
    }

    final String? previousCode = auth.user?.groupCode;
    _safeSetState(() => _busy = true);
    try {
      await controller.prepareGroupJoin(code);
      if (previousCode != null &&
          previousCode.isNotEmpty &&
          previousCode != code) {
        await controller.leaveCurrentGroup();
      }
      await auth.joinGroup(code);
      if (!_isActive) return;
      _codeController.clear();
      _showMessage(
        controller.isGroupSyncRemote
            ? 'Te uniste al grupo. Las tareas y miembros se sincronizan en tiempo real.'
            : 'Te uniste al grupo local. Configura un servidor para compartirlo entre teléfonos.',
      );
    } catch (error) {
      if (!_isActive) return;
      _showMessage(
        error is GroupSyncException
            ? error.message
            : 'No se pudo unir al grupo. Inténtalo de nuevo.',
      );
    } finally {
      _safeSetState(() => _busy = false);
    }
  }

  Future<void> _createGroup() async {
    if (_busy || !_isActive) return;
    final AuthController auth = context.read<AuthController>();
    final ActivityController controller = context.read<ActivityController>();
    if (!controller.isGroupSyncRemote) {
      _showMessage('Configura un servidor para crear un código en línea.');
      return;
    }

    final String? previousCode = auth.user?.groupCode;
    _safeSetState(() => _busy = true);
    try {
      final String code = await controller.createGroupCode();
      if (previousCode != null &&
          previousCode.isNotEmpty &&
          previousCode != code) {
        await controller.leaveCurrentGroup();
      }
      await auth.joinGroup(code);
      if (!_isActive) return;
      _codeController.clear();
      _showMessage(
        'Grupo creado. Tu código nuevo es $code. Compártelo para que se unan desde otros teléfonos.',
      );
    } catch (error) {
      if (!_isActive) return;
      _showMessage(
        error is GroupSyncException
            ? error.message
            : 'No se pudo crear el grupo. Inténtalo de nuevo.',
      );
    } finally {
      _safeSetState(() => _busy = false);
    }
  }

  Future<void> _sync() async {
    if (!_isActive) return;
    final ActivityController controller = context.read<ActivityController>();
    _safeSetState(() => _syncing = true);
    try {
      await controller.refreshGroup();
      if (!_isActive) return;
      final String? error = controller.groupSyncError;
      _showMessage(
        error ??
            (controller.isGroupSyncRemote
                ? 'Grupo sincronizado con el servidor.'
                : 'Grupo actualizado en este dispositivo.'),
      );
    } finally {
      _safeSetState(() => _syncing = false);
    }
  }

  Future<void> _leaveGroup() async {
    if (_busy || !_isActive) return;
    final AuthController auth = context.read<AuthController>();
    final ActivityController controller = context.read<ActivityController>();
    _safeSetState(() => _busy = true);
    try {
      await controller.leaveCurrentGroup();
      await auth.leaveGroup();
      if (!_isActive) return;
      _codeController.clear();
      _showMessage('Saliste del grupo.');
    } finally {
      _safeSetState(() => _busy = false);
    }
  }

  Future<void> _configureServer() async {
    if (!_isActive) return;
    final ActivityController controller = context.read<ActivityController>();
    final TextEditingController urlController = TextEditingController(
      text: controller.groupSyncBaseUrl,
    );
    final TextEditingController keyController = TextEditingController(
      text: controller.groupSyncApiKey,
    );
    final bool? save = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Servidor del grupo'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Text(
                  'Todos los teléfonos deben usar la misma URL. '
                  'Puedes usar un backend propio con HTTPS o la IP de tu '
                  'computadora en la misma red.',
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: urlController,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'URL del servidor',
                    hintText: GroupSyncService.defaultBaseUrl,
                    prefixIcon: Icon(Icons.dns_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: keyController,
                  obscureText: true,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'API key del grupo',
                    helperText: 'Debe coincidir con el secret del Worker.',
                    prefixIcon: Icon(Icons.key_rounded),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'El valor de ApliDeber es grupo2026. '
                  'Si borras la URL, se usa APLIDEBER_API_URL o el servidor '
                  'de grupos de ApliDeber.',
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(dialogContext).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton.icon(
              onPressed: () async {
                try {
                  await controller.testGroupServer(
                    baseUrl: urlController.text,
                    apiKey: keyController.text,
                  );
                  if (!dialogContext.mounted) return;
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(
                      content: Text('El servidor respondió correctamente.'),
                    ),
                  );
                } catch (error) {
                  if (!dialogContext.mounted) return;
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    SnackBar(
                      content: Text(
                        error is GroupSyncException
                            ? error.message
                            : 'No se pudo conectar con el servidor.',
                      ),
                    ),
                  );
                }
              },
              icon: const Icon(Icons.wifi_find_rounded, size: 16),
              label: const Text('Probar'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Guardar'),
            ),
          ],
        );
      },
    );

    if (save != true) {
      urlController.dispose();
      keyController.dispose();
      return;
    }
    _safeSetState(() => _busy = true);
    try {
      await controller.configureGroupSync(
        baseUrl: urlController.text,
        apiKey: keyController.text,
      );
      if (!_isActive) return;
      _showMessage(
        controller.isGroupSyncRemote
            ? 'Servidor configurado. La sincronización en tiempo real está activa.'
            : 'La app volvió al modo local.',
      );
    } catch (error) {
      if (!_isActive) return;
      _showMessage(
        error is GroupSyncException
            ? error.message
            : 'No se pudo configurar el servidor.',
      );
    } finally {
      urlController.dispose();
      keyController.dispose();
      _safeSetState(() => _busy = false);
    }
  }

  Future<void> _deleteTask(AcademicTask task) async {
    if (!mounted || !context.mounted) return;
    final bool confirmed = await showConfirmDialog(
      context,
      title: 'Eliminar tarea grupal',
      message: '¿Deseas eliminar "${task.title}" del grupo?',
    );
    if (!confirmed || !mounted || !context.mounted) return;
    await context.read<ActivityController>().deleteTask(task.id);
  }
}

class _GroupLocalBanner extends StatelessWidget {
  const _GroupLocalBanner({required this.onConfigure});

  final VoidCallback onConfigure;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: theme.colorScheme.tertiary.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.wifi_off_rounded,
                size: 20,
                color: theme.colorScheme.onTertiaryContainer,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Solo modo local',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onTertiaryContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            'Dos teléfonos no pueden compartir tareas hasta que ambos usen '
            'el mismo servidor de grupos.',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.35,
              color: theme.colorScheme.onTertiaryContainer,
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: onConfigure,
            icon: const Icon(Icons.dns_rounded, size: 17),
            label: const Text('Configurar servidor'),
          ),
        ],
      ),
    );
  }
}

class _GroupErrorBanner extends StatelessWidget {
  const _GroupErrorBanner({
    required this.title,
    required this.message,
    required this.onRetry,
    required this.onConfigure,
  });

  final String title;
  final String message;
  final VoidCallback onRetry;
  final VoidCallback onConfigure;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: theme.colorScheme.error.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.cloud_off_rounded,
                size: 20,
                color: theme.colorScheme.onErrorContainer,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.onErrorContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            message,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.35,
              color: theme.colorScheme.onErrorContainer,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            children: <Widget>[
              TextButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 17),
                label: const Text('Reintentar'),
              ),
              TextButton.icon(
                onPressed: onConfigure,
                icon: const Icon(Icons.dns_rounded, size: 17),
                label: const Text('Servidor'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
