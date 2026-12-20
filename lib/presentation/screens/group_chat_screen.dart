import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';

import '../../core/utils/app_date_utils.dart';
import '../../data/models/app_user.dart';
import '../../data/models/cat_style.dart';
import '../../data/models/group_chat_message.dart';
import '../../data/models/group_member.dart';
import '../controllers/activity_controller.dart';
import '../controllers/auth_controller.dart';
import '../widgets/cat_mascot_widget.dart';
import '../widgets/empty_state.dart';
import 'group_screen.dart';

class GroupChatScreen extends StatefulWidget {
  const GroupChatScreen({super.key, this.focusCatOwnerId});

  final String? focusCatOwnerId;

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen>
    with WidgetsBindingObserver {
  final TextEditingController _messageController = TextEditingController();
  bool _sending = false;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _messageController.dispose();
    super.dispose();
  }

  bool get _active => mounted;

  bool _isBuildFrame() {
    final SchedulerPhase phase = WidgetsBinding.instance.schedulerPhase;
    return phase == SchedulerPhase.persistentCallbacks ||
        phase == SchedulerPhase.midFrameMicrotasks;
  }

  void _safeSetState(VoidCallback update) {
    if (!_active) return;
    if (_isBuildFrame()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_active) setState(update);
      });
      return;
    }
    setState(update);
  }

  void _showMessage(String message) {
    void present() {
      if (!_active) return;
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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !_active) return;
    final ActivityController controller = context.read<ActivityController>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_active) return;
      unawaited(controller.refreshGroup());
    });
  }

  bool _isGroupActive(AppUser? user) =>
      user != null && user.groupMode && (user.groupCode ?? '').isNotEmpty;

  String _memberKey(String value) => value.trim().toLowerCase();

  GroupMember? _focusedCat(List<GroupMember> members) {
    final String? id = widget.focusCatOwnerId;
    if (id == null || id.isEmpty) return null;
    for (final GroupMember member in members) {
      if (_memberKey(member.id) == _memberKey(id)) return member;
    }
    return null;
  }

  GroupMember? _catForReply(List<GroupMember> members, AppUser? user) {
    final GroupMember? focused = _focusedCat(members);
    if (focused != null) return focused;
    for (final GroupMember member in members) {
      if (_memberKey(member.id) != _memberKey(user?.id ?? '')) return member;
    }
    return members.isEmpty ? null : members.first;
  }

  String _catReply(GroupMember cat, String prompt) {
    final String lower = prompt.toLowerCase();
    final String name = cat.displayCatName;
    if (lower.contains('tarea') || lower.contains('estudio')) {
      return '¡Miau! $name revisa el plan contigo. Marca una tarea y yo '
          'cuido el resto del grupo. 🐾';
    }
    if (lower.contains('ánimo') || lower.contains('animo')) {
      return '¡Miauuu! Tú puedes. $name ya está ronroneando de alegría.';
    }
    if (lower.contains('hola') || lower.contains('hi')) {
      return '¡Miau! $name te saluda desde el chat del grupo.';
    }
    if (lower.contains('como estas') || lower.contains('cómo estás')) {
      return '¡Miau! $name está bien, con el pelaje listo para estudiar.';
    }
    return '¡Miau! $name escuchó: "$prompt". Ronroneo aprobado. 🐱';
  }

  GroupMember _catSpeaker(GroupMember cat) => cat.copyWith(
    name: '${cat.displayCatName} · gato de ${cat.displayName}',
  );

  Future<bool> _send(
    String rawText, {
    bool clearInput = false,
    bool isCat = false,
    GroupMember? speaker,
  }) async {
    final String text = rawText.trim();
    if (text.isEmpty || _sending || !_active) return false;
    final ActivityController controller = context.read<ActivityController>();
    if (clearInput) {
      _messageController.clear();
      FocusScope.of(context).unfocus();
    }
    _safeSetState(() => _sending = true);
    try {
      await controller.sendGroupMessage(
        text,
        isCat: isCat,
        speaker: speaker,
      );
      if (!_active) return false;
      final String? error = controller.groupSyncError;
      if (error != null) {
        _showMessage(error);
        return false;
      }
      return true;
    } finally {
      _safeSetState(() => _sending = false);
    }
  }

  Future<void> _talkToCat(
    String prompt,
    List<GroupMember> members,
    AppUser? user,
  ) async {
    final GroupMember? cat = _catForReply(members, user);
    if (cat == null) {
      _showMessage('Espera a que aparezca un gato en el grupo.');
      return;
    }
    final bool sent = await _send(prompt);
    if (!sent || !_active) return;
    await _send(
      _catReply(cat, prompt),
      isCat: true,
      speaker: _catSpeaker(cat),
    );
  }

  Future<void> _sync() async {
    if (_syncing || !_active) return;
    final ActivityController controller = context.read<ActivityController>();
    _safeSetState(() => _syncing = true);
    try {
      await controller.refreshGroup();
      if (!_active) return;
      final String? error = controller.groupSyncError;
      _showMessage(error ?? 'Chat del grupo actualizado.');
    } finally {
      _safeSetState(() => _syncing = false);
    }
  }

  Future<void> _openGroup() async {
    if (!_active) return;
    final NavigatorState navigator = Navigator.of(context);
    await navigator.push<void>(
      MaterialPageRoute<void>(builder: (_) => const GroupScreen()),
    );
  }

  Widget _buildMessage(
    GroupChatMessage message,
    AppUser? user,
    ThemeData theme,
    List<GroupMember> members,
  ) {
    final bool mine =
        user != null &&
        _memberKey(message.memberId) == _memberKey(user.id) &&
        !message.isCat;
    GroupMember? speaker;
    for (final GroupMember member in members) {
      if (_memberKey(member.id) == _memberKey(message.memberId)) {
        speaker = member;
        break;
      }
    }
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.76,
        ),
        decoration: BoxDecoration(
          color: message.isCat
              ? theme.colorScheme.tertiaryContainer.withValues(alpha: 0.65)
              : mine
              ? theme.colorScheme.primary.withValues(alpha: 0.16)
              : theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.6,
                ),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(mine ? 16 : 4),
            bottomRight: Radius.circular(mine ? 4 : 16),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (message.isCat) ...<Widget>[
              SizedBox(
                width: 30,
                height: 30,
                child: CustomPaint(
                  painter: CatMascotPainter(
                    style: message.catColor.isNotEmpty
                        ? CatColorStyleInfo.fromId(message.catColor)
                        : (speaker?.catStyle ?? CatColorStyle.black),
                    isDark: theme.brightness == Brightness.dark,
                    happy: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Column(
                crossAxisAlignment: mine
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    message.memberName,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: message.isCat
                          ? theme.colorScheme.onTertiaryContainer
                          : mine
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(message.text, style: const TextStyle(fontSize: 12.5)),
                  const SizedBox(height: 2),
                  Text(
                    AppDateUtils.formatTime(message.createdAt.toLocal()),
                    style: TextStyle(
                      fontSize: 9.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppUser? user = context.select<AuthController, AppUser?>(
      (AuthController auth) => auth.user,
    );
    final ActivityController activity = context.watch<ActivityController>();
    final List<GroupMember> members = activity.groupMemberProfiles;
    final List<GroupChatMessage> messages =
        List<GroupChatMessage>.from(activity.groupMessages)
          ..sort(
            (GroupChatMessage a, GroupChatMessage b) =>
                a.createdAt.compareTo(b.createdAt),
          );
    final bool groupActive = _isGroupActive(user);
    final GroupMember? focusedCat = _focusedCat(members);
    final String? error = activity.groupSyncError;
    final String sourceLabel = activity.isGroupSyncRemote
        ? 'Sincronizado con el servidor del grupo.'
        : 'Modo local: configura un servidor para verlo en otros teléfonos.';

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text('Chat grupal'),
            Text(
              groupActive ? 'Código ${user!.groupCode}' : 'Sin grupo activo',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.normal,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'Actualizar chat',
            onPressed: _syncing || !groupActive ? null : _sync,
            icon: _syncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync_rounded),
          ),
        ],
      ),
      body: !groupActive
          ? Padding(
              padding: const EdgeInsets.all(20),
              child: EmptyState(
                icon: Icons.chat_bubble_outline_rounded,
                title: 'Activa el Plan grupal',
                message:
                    'Crea o únete a un grupo para chatear y hablar con los '
                    'gatitos de sus miembros.',
                actionLabel: 'Ir a Plan grupal',
                onAction: _openGroup,
              ),
            )
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
                child: Column(
                  children: <Widget>[
                    if (error != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: <Widget>[
                            Icon(
                              Icons.cloud_off_rounded,
                              size: 16,
                              color: theme.colorScheme.onErrorContainer,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                error,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: theme.colorScheme.onErrorContainer,
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: _sync,
                              child: const Icon(Icons.refresh_rounded, size: 16),
                            ),
                          ],
                        ),
                      ),
                    if (focusedCat != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.tertiaryContainer.withValues(
                            alpha: 0.55,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Hablando con ${focusedCat.displayCatName}, '
                          'el gato de ${focusedCat.displayName}.',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onTertiaryContainer,
                          ),
                        ),
                      ),
                    Expanded(
                      child: messages.isEmpty
                          ? Center(
                              child: EmptyState(
                                icon: Icons.pets_rounded,
                                title: 'El chat está vacío',
                                message:
                                    'Escribe un mensaje o pulsa una frase rápida '
                                    'para hablar con los gatitos. $sourceLabel',
                                compact: true,
                              ),
                            )
                          : ListView.builder(
                              reverse: true,
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              itemCount: messages.length,
                              itemBuilder: (BuildContext context, int index) {
                                final GroupChatMessage message =
                                    messages[messages.length - 1 - index];
                                return _buildMessage(
                                  message,
                                  user,
                                  theme,
                                  members,
                                );
                              },
                            ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 34,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: <Widget>[
                          for (final String phrase in <String>[
                            '¡Miau!',
                            '¿Qué tal las tareas?',
                            '¡Ánimo!',
                            'Cuéntame algo',
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ActionChip(
                                label: Text(phrase),
                                avatar: const Icon(Icons.pets_rounded, size: 15),
                                onPressed: _sending
                                    ? null
                                    : () => _talkToCat(phrase, members, user),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: TextField(
                            controller: _messageController,
                            enabled: !_sending,
                            maxLength: 500,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _send(
                              _messageController.text,
                              clearInput: true,
                            ),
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
                          onPressed: _sending
                              ? null
                              : () => _send(
                                  _messageController.text,
                                  clearInput: true,
                                ),
                          icon: _sending
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.send_rounded),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
