import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/app_date_utils.dart';
import '../../core/utils/frame_safe_notifier.dart';
import '../../data/models/academic_task.dart';
import '../../data/models/app_settings.dart';
import '../../data/models/app_user.dart';
import '../../data/models/cat_style.dart';
import '../../data/models/group_cat_comment.dart';
import '../../data/models/group_chat_message.dart';
import '../../data/models/group_member.dart';
import '../../data/models/group_snapshot.dart';
import '../../data/models/subject.dart';
import '../../services/alarm_alert_service.dart';
import '../../services/group_sync_service.dart';
import '../../services/home_widget_service.dart';
import '../../services/notification_service.dart';
import '../../services/storage_service.dart';
import '../../services/system_alarm_service.dart';

class ActivityController extends ChangeNotifier with FrameSafeNotifier {
  ActivityController({
    NotificationService? notificationService,
    HomeWidgetService? homeWidgetService,
    GroupSyncService? groupSyncService,
    SystemAlarmService? systemAlarmService,
  }) : _notifications = notificationService ?? NotificationService.instance,
       _homeWidget = homeWidgetService ?? HomeWidgetService(),
       _groupSync = groupSyncService ?? GroupSyncService(),
       _systemAlarms = systemAlarmService ?? SystemAlarmService.instance;

  final NotificationService _notifications;
  final HomeWidgetService _homeWidget;
  final GroupSyncService _groupSync;
  final SystemAlarmService _systemAlarms;
  final Uuid _uuid = const Uuid();

  StorageService? _storage;
  bool _isLoading = true;
  bool _isConfigured = false;
  List<Subject> _subjects = <Subject>[];
  List<AcademicTask> _tasks = <AcademicTask>[];
  List<GroupMember> _groupMemberProfiles = <GroupMember>[];
  List<GroupChatMessage> _groupMessages = <GroupChatMessage>[];
  List<GroupCatComment> _myCatComments = <GroupCatComment>[];
  DateTime _selectedDate = AppDateUtils.dateOnly(DateTime.now());
  AppSettings _settings = const AppSettings();
  AppUser? _currentUser;
  Timer? _groupPollTimer;
  StreamSubscription<int>? _groupEventsSubscription;
  bool _refreshingGroup = false;
  bool _refreshQueued = false;
  bool _disposed = false;
  int _groupSessionGeneration = 0;
  int _groupRevision = 0;
  int _groupMemberTtlSeconds = 180;
  bool _hasGroupSnapshot = false;
  String? _groupSyncError;
  GroupSyncFailure? _lastGroupSyncFailure;
  DateTime? _lastGroupSyncAt;
  final Set<String> _pendingGroupTaskIds = <String>{};
  final Set<String> _pendingGroupDeleteIds = <String>{};

  bool get isLoading => _isLoading;

  bool get isConfigured => _isConfigured;

  AppSettings get settings => _settings;

  AppUser? get currentUser => _currentUser;

  List<Subject> get subjects => List<Subject>.unmodifiable(_subjects);

  List<AcademicTask> get tasks => List<AcademicTask>.unmodifiable(_tasks);

  List<AcademicTask> get visibleTasks =>
      List<AcademicTask>.unmodifiable(_visibleTasks);

  List<AcademicTask> get groupTasks =>
      _visibleTasks.where((AcademicTask task) => task.isGroup).toList();

  List<AcademicTask> get individualTasks =>
      _visibleTasks.where((AcademicTask task) => !task.isGroup).toList();

  List<GroupMember> get groupMemberProfiles =>
      List<GroupMember>.unmodifiable(_groupMemberProfiles);

  List<GroupChatMessage> get groupMessages =>
      List<GroupChatMessage>.unmodifiable(_groupMessages);

  List<GroupCatComment> get myCatComments =>
      List<GroupCatComment>.unmodifiable(_myCatComments);

  String get myCatName =>
      _settings.catName.trim().isEmpty ? 'Gatito' : _settings.catName.trim();

  CatColorStyle get myCatStyle => _settings.catColorStyle;

  List<String> get groupMembers {
    final Set<String> members = <String>{
      for (final GroupMember member in _groupMemberProfiles)
        if (member.displayName.trim().isNotEmpty) member.displayName.trim(),
    };
    for (final AcademicTask task in groupTasks) {
      if (task.ownerName.trim().isNotEmpty) {
        members.add(task.ownerName.trim());
      }
    }
    return members.toList()..sort();
  }

  bool get isGroupSyncRemote => _groupSync.isRemote;

  String get groupSyncBaseUrl => _groupSync.baseUrl;

  String get groupSyncApiKey => _groupSync.apiKey;

  bool get groupSyncHasApiKey => _groupSync.hasApiKey;

  bool get groupSyncUsesEnvironment => _groupSync.usesEnvironmentBaseUrl;

  String? get groupSyncError => _groupSyncError;

  GroupSyncFailure? get groupSyncFailure =>
      _groupSyncError == null ? null : _lastGroupSyncFailure;

  bool get hasGroupSnapshot => _hasGroupSnapshot;

  DateTime? get lastGroupSyncAt => _lastGroupSyncAt;

  int get groupRevision => _groupRevision;

  bool get hasPendingGroupChanges =>
      _pendingGroupTaskIds.isNotEmpty || _pendingGroupDeleteIds.isNotEmpty;

  DateTime get selectedDate => _selectedDate;

  bool _isTaskVisible(AcademicTask task) {
    final AppUser? user = _currentUser;
    if (user == null) return true;
    if (task.isGroup) {
      if (!user.groupMode) return false;
      final String? code = user.groupCode;
      if (code == null || code.isEmpty) return false;
      return task.groupId == code;
    }
    return task.ownerId.isEmpty || task.ownerId == user.id;
  }

  List<AcademicTask> get _visibleTasks => _tasks.where(_isTaskVisible).toList();

  List<AcademicTask> get pendingTasks =>
      _visibleTasks.where((AcademicTask task) => !task.isCompleted).toList();

  List<AcademicTask> get completedTasks =>
      _visibleTasks.where((AcademicTask task) => task.isCompleted).toList();

  int get completedCount =>
      _visibleTasks.where((AcademicTask task) => task.isCompleted).length;

  double get overallProgress {
    final List<AcademicTask> visible = _visibleTasks;
    return visible.isEmpty ? 0 : completedCount / visible.length;
  }

  Future<void> initialize() async {
    try {
      _storage = await StorageService.create();
      await _groupSync.initialize();
      _subjects = _storage!.loadSubjects()
        ..sort(
          (Subject a, Subject b) =>
              a.earliestStartMinutes.compareTo(b.earliestStartMinutes),
        );
      _tasks = _storage!.loadTasks()..sort(_sortByDueDate);
      _settings = _storage!.loadSettings();
      _applySettings();
      _isConfigured =
          _storage!.loadOnboardingCompleted() || _subjects.isNotEmpty;
      await _notifications.initialize();
      if (_isConfigured) {
        await _rescheduleReminders();
        await refreshHomeWidget();
      }
    } catch (error, stackTrace) {
      debugPrint('Error inicializando ApliDeber: $error');
      debugPrint('$stackTrace');
    } finally {
      _isLoading = false;
      _notifySafe();
    }
  }

  Future<void> setSession(AppUser? user) async {
    final bool accountChanged = _currentUser?.id != user?.id;
    final bool groupChanged =
        _currentUser?.groupCode != user?.groupCode ||
        _currentUser?.groupMode != user?.groupMode;
    _currentUser = user;
    StorageService.setActiveAccount(user?.id);
    _homeWidget.userName = user?.displayName;

    if (accountChanged || groupChanged) {
      _groupSessionGeneration++;
      _groupRevision = 0;
      _groupMemberTtlSeconds = 180;
      _hasGroupSnapshot = false;
      _groupSyncError = null;
      _lastGroupSyncFailure = null;
      _lastGroupSyncAt = null;
      _pendingGroupDeleteIds.clear();

      _groupMessages = <GroupChatMessage>[];
      _myCatComments = <GroupCatComment>[];
    }

    if (accountChanged) {
      if (user == null) {
        _subjects = <Subject>[];
        _tasks = <AcademicTask>[];
        _groupMemberProfiles = <GroupMember>[];
        _groupMessages = <GroupChatMessage>[];
        _myCatComments = <GroupCatComment>[];
        _settings = const AppSettings();
        _isConfigured = false;
        _applySettings();
      } else {
        await _reloadAccountData();
      }
    }
    _notifySafe();
    if (_isConfigured && accountChanged) {
      await _rescheduleReminders();
    }
    await refreshHomeWidget();
    _syncPolling(groupChanged);
    await refreshGroup();
  }

  Future<void> _reloadAccountData() async {
    final StorageService? storage = _storage;
    if (storage == null) return;
    _subjects = storage.loadSubjects()
      ..sort(
        (Subject a, Subject b) =>
            a.earliestStartMinutes.compareTo(b.earliestStartMinutes),
      );
    _tasks = storage.loadTasks()..sort(_sortByDueDate);
    _settings = storage.loadSettings();
    _applySettings();
    _isConfigured = storage.loadOnboardingCompleted() || _subjects.isNotEmpty;
  }

  Duration get _groupPollInterval {
    final int raw = _groupMemberTtlSeconds ~/ 6;
    final int seconds = raw < 15 ? 15 : (raw > 30 ? 30 : raw);
    return Duration(seconds: seconds);
  }

  String _memberKey(String value) => value.trim().toLowerCase();

  GroupMember _currentGroupMember(AppUser user) => GroupMember(
    id: user.id.trim(),
    name: user.displayName,
    email: user.email.trim(),
    updatedAt: DateTime.now().toUtc(),
    lastSeen: DateTime.now().toUtc(),
    catName: myCatName,
    catStyleId: _settings.catColorStyle.id,
    catComments: _myCatComments,
  );

  void _syncPolling(bool force) {
    final AppUser? user = _currentUser;
    final String? code = user?.groupCode;
    if (user == null || !user.groupMode || code == null || code.isEmpty) {
      _groupPollTimer?.cancel();
      _groupPollTimer = null;
      _groupEventsSubscription?.cancel();
      _groupEventsSubscription = null;
      return;
    }
    if (_groupPollTimer == null || force) {
      _groupPollTimer?.cancel();
      _groupPollTimer = Timer.periodic(_groupPollInterval, (_) {
        refreshGroup();
      });
    }
    if (_groupEventsSubscription == null || force) {
      _groupEventsSubscription?.cancel();
      _groupEventsSubscription = null;
      if (_groupSync.isRemote) {
        _groupEventsSubscription = _groupSync
            .groupRevisions(code)
            .listen(
              (int revision) {
                if (_disposed) return;
                if (revision == _groupRevision && !hasPendingGroupChanges)
                  return;
                refreshGroup();
              },
              onError: (Object error) {
                debugPrint('Evento de grupo interrumpido: $error');
                if (error is GroupSyncException &&
                    (error.reason == GroupSyncFailure.groupMissing ||
                        error.reason == GroupSyncFailure.unauthorized)) {
                  unawaited(refreshGroup());
                }
              },
            );
      }
    }
  }

  Future<void> refreshGroup() async {
    if (_disposed) return;
    if (_refreshingGroup) {
      _refreshQueued = true;
      return;
    }
    final AppUser? user = _currentUser;
    final String? code = user?.groupCode;
    if (user == null || !user.groupMode || code == null || code.isEmpty) {
      final bool changed =
          _groupMemberProfiles.isNotEmpty ||
          _groupMessages.isNotEmpty ||
          _myCatComments.isNotEmpty ||
          _groupSyncError != null ||
          _hasGroupSnapshot;
      _groupMemberProfiles = <GroupMember>[];
      _groupRevision = 0;
      _groupMemberTtlSeconds = 180;
      _hasGroupSnapshot = false;
      _groupSyncError = null;
      _lastGroupSyncFailure = null;
      _lastGroupSyncAt = null;
      _pendingGroupTaskIds.clear();
      _pendingGroupDeleteIds.clear();
      _groupMessages = <GroupChatMessage>[];
      _myCatComments = <GroupCatComment>[];
      _syncPolling(false);
      if (changed) _notifySafe();
      return;
    }

    final int generation = _groupSessionGeneration;
    _refreshingGroup = true;
    final String previousError = _groupSyncError ?? '';
    final int previousTaskSignature = _groupTaskSignature(_tasks, code);
    final String previousMemberSignature = _memberSignature(
      _groupMemberProfiles,
    );
    try {
      final GroupMember me = _currentGroupMember(user);
      if (_groupSync.isRemote) {
        await _retryPendingGroupChanges(code);
      }
      if (_disposed || generation != _groupSessionGeneration) return;
      final GroupSnapshot snapshot = await _groupSync.syncGroup(code, me);
      List<GroupChatMessage>? chatMessages;
      if (_groupSync.isRemote) {
        try {
          chatMessages = await _groupSync.fetchChat(code);
        } catch (error) {
          debugPrint('No se pudo leer el chat del grupo: $error');
        }
      }
      if (_disposed || generation != _groupSessionGeneration) return;
      await _applyGroupSnapshot(
        code: code,
        snapshot: snapshot,
        user: user,
        generation: generation,
        previousError: previousError,
        previousTaskSignature: previousTaskSignature,
        previousMemberSignature: previousMemberSignature,
        chatMessages: chatMessages,
      );
    } catch (error, stackTrace) {
      if (_disposed || generation != _groupSessionGeneration) return;
      _lastGroupSyncAt = DateTime.now();
      _groupSyncError = _friendlyGroupError(error);
      _lastGroupSyncFailure = error is GroupSyncException
          ? error.reason
          : GroupSyncFailure.network;
      debugPrint('No se pudo sincronizar el grupo: $error');
      debugPrint('$stackTrace');
      if (previousError != _groupSyncError) _notifySafe();
    } finally {
      _refreshingGroup = false;
      if (_refreshQueued && !_disposed) {
        _refreshQueued = false;
        unawaited(refreshGroup());
      }
    }
  }

  AcademicTask _localizeGroupTask(AcademicTask task, AppUser user) {
    if (!task.isGroup) return task;
    final String myId = user.id.trim();
    final List<String> completed = <String>[];
    final Set<String> seen = <String>{};
    for (final String id in task.completedBy) {
      final String normalized = id.trim();
      if (normalized.isEmpty) continue;
      final String key = normalized.toLowerCase();
      if (seen.add(key)) completed.add(normalized);
    }
    bool mine = seen.contains(myId.toLowerCase());
    if (completed.isEmpty &&
        task.isCompleted &&
        myId.isNotEmpty &&
        task.ownerId.trim().toLowerCase() == myId.toLowerCase()) {
      completed.add(user.id.trim());
      mine = true;
    }
    return mine
        ? task.copyWith(completedBy: completed, isCompleted: true)
        : task.copyWith(
            completedBy: completed,
            isCompleted: false,
            completedAt: null,
            clearCompletedAt: true,
          );
  }

  Future<void> _applyGroupSnapshot({
    required String code,
    required GroupSnapshot snapshot,
    required AppUser user,
    required int generation,
    required String previousError,
    required int previousTaskSignature,
    required String previousMemberSignature,
    List<GroupChatMessage>? chatMessages,
  }) async {
    if (_disposed || generation != _groupSessionGeneration) return;

    final int ttl = snapshot.memberTtlSeconds > 0
        ? snapshot.memberTtlSeconds
        : 180;
    final bool ttlChanged = ttl != _groupMemberTtlSeconds;
    _groupMemberTtlSeconds = ttl;
    _groupRevision = snapshot.revision;
    _hasGroupSnapshot = true;
    _lastGroupSyncAt = DateTime.now();
    final String previousMessageSignature = _messageSignature(_groupMessages);
    _groupMessages =
        List<GroupChatMessage>.from(chatMessages ?? snapshot.messages)..sort(
          (GroupChatMessage a, GroupChatMessage b) =>
              a.createdAt.compareTo(b.createdAt),
        );

    final GroupMember me = _currentGroupMember(user);
    final String meKey = _memberKey(me.id);
    GroupMember? serverMe;
    final Map<String, GroupMember> memberMap = <String, GroupMember>{};
    for (final GroupMember member in snapshot.members) {
      final String key = _memberKey(member.id);
      if (key.isEmpty) continue;
      if (key == meKey) {
        serverMe = member;
        continue;
      }
      memberMap.putIfAbsent(key, () => member);
    }
    if (serverMe != null) {
      _myCatComments = List<GroupCatComment>.from(serverMe.catComments);
    }
    memberMap[meKey] = serverMe == null
        ? me.copyWith(catComments: _myCatComments)
        : serverMe.copyWith(
            id: me.id,
            name: me.name,
            email: me.email.isEmpty ? serverMe.email : me.email,
            catComments: _myCatComments,
          );
    _groupMemberProfiles = memberMap.values.toList()
      ..sort(
        (GroupMember a, GroupMember b) =>
            a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
      );

    final Map<String, AcademicTask> taskMap = <String, AcademicTask>{};
    for (final AcademicTask task in _tasks) {
      if (!task.isGroup || task.groupId != code) {
        taskMap[task.id] = task;
      }
    }
    for (final AcademicTask task in snapshot.tasks) {
      taskMap[task.id] = _localizeGroupTask(task, user);
    }
    for (final AcademicTask task in _tasks) {
      if (task.isGroup &&
          task.groupId == code &&
          _pendingGroupTaskIds.contains(task.id)) {
        taskMap[task.id] = task;
      }
    }
    _tasks = taskMap.values.toList()..sort(_sortByDueDate);

    if (_pendingGroupTaskIds.isEmpty && _pendingGroupDeleteIds.isEmpty) {
      _groupSyncError = null;
      _lastGroupSyncFailure = null;
    } else {
      _groupSyncError ??=
          'Hay cambios grupales pendientes. Se reintentarán automáticamente.';
      _lastGroupSyncFailure ??= GroupSyncFailure.network;
    }

    final bool tasksChanged =
        previousTaskSignature != _groupTaskSignature(_tasks, code);
    final bool membersChanged =
        previousMemberSignature != _memberSignature(_groupMemberProfiles);
    final bool messagesChanged =
        previousMessageSignature != _messageSignature(_groupMessages);
    final bool errorChanged = previousError != (_groupSyncError ?? '');

    if (tasksChanged) {
      await _persistTasks();
      if (_disposed || generation != _groupSessionGeneration) return;
      await _rescheduleReminders();
      await refreshHomeWidget();
    }
    if (ttlChanged &&
        _currentUser?.groupMode == true &&
        _currentUser?.groupCode == code) {
      _syncPolling(true);
    }
    if (tasksChanged || membersChanged || messagesChanged || errorChanged) {
      _notifySafe();
    }
  }

  Future<GroupSnapshot> _createGroupSnapshot() async {
    final AppUser? user = _currentUser;
    if (user == null) {
      throw const GroupSyncException('Inicia sesión antes de crear un grupo.');
    }
    if (!_groupSync.isRemote) {
      throw const GroupSyncException(
        'Configura un servidor para crear un código único en línea.',
      );
    }
    final GroupSnapshot snapshot = await _groupSync.createGroup(
      _currentGroupMember(user),
    );
    final String code = _groupSync.normalizeGroupCode(snapshot.code);
    if (code.length < 4 || code.length > 12) {
      throw const GroupSyncException(
        'El servidor devolvió un código de grupo inválido.',
      );
    }
    return snapshot;
  }

  Future<String> createGroupCode() async {
    final GroupSnapshot snapshot = await _createGroupSnapshot();
    return snapshot.code;
  }

  Future<String> prepareGroupCreate() async {
    final AppUser? user = _currentUser;
    if (user == null) {
      throw const GroupSyncException('Inicia sesión antes de crear un grupo.');
    }
    final GroupSnapshot snapshot = await _createGroupSnapshot();
    final String code = snapshot.code;
    await _applyGroupSnapshot(
      code: code,
      snapshot: snapshot,
      user: user,
      generation: _groupSessionGeneration,
      previousError: _groupSyncError ?? '',
      previousTaskSignature: _groupTaskSignature(_tasks, code),
      previousMemberSignature: _memberSignature(_groupMemberProfiles),
    );
    return code;
  }

  Future<void> prepareGroupJoin(String groupCode) async {
    final String code = _groupSync.normalizeGroupCode(groupCode);
    if (code.length < 4 || code.length > 12) {
      throw const GroupSyncException(
        'El código debe tener entre 4 y 12 letras o números.',
      );
    }
    final AppUser? user = _currentUser;
    if (user == null) {
      throw const GroupSyncException(
        'Inicia sesión antes de unirte a un grupo.',
      );
    }
    if (!_groupSync.isRemote) return;
    final GroupSnapshot snapshot = await _groupSync.syncGroup(
      code,
      _currentGroupMember(user),
    );
    await _applyGroupSnapshot(
      code: code,
      snapshot: snapshot,
      user: user,
      generation: _groupSessionGeneration,
      previousError: _groupSyncError ?? '',
      previousTaskSignature: _groupTaskSignature(_tasks, code),
      previousMemberSignature: _memberSignature(_groupMemberProfiles),
    );
  }

  Future<void> testGroupServer({required String baseUrl, String apiKey = ''}) =>
      _groupSync.testConnection(baseUrl: baseUrl, apiKey: apiKey);

  Future<void> configureGroupSync({
    required String baseUrl,
    String apiKey = '',
  }) async {
    final bool wasRemote = _groupSync.isRemote;
    final String previousBaseUrl = _groupSync.baseUrl;
    final String? code = _currentUser?.groupCode;
    await _groupSync.configure(baseUrl: baseUrl, apiKey: apiKey);
    final bool urlChanged = previousBaseUrl != _groupSync.baseUrl;
    _groupSessionGeneration++;
    _groupRevision = 0;
    _groupMemberTtlSeconds = 180;
    _hasGroupSnapshot = false;
    _groupSyncError = null;
    _lastGroupSyncFailure = null;
    _lastGroupSyncAt = null;

    _pendingGroupDeleteIds.clear();
    _pendingGroupTaskIds.clear();
    _groupMessages = <GroupChatMessage>[];
    _myCatComments = <GroupCatComment>[];
    if (code != null && code.isNotEmpty) {
      if (_groupSync.isRemote && urlChanged) {
        for (final AcademicTask task in _tasks) {
          if (task.isGroup && task.groupId == code) {
            _pendingGroupTaskIds.add(task.id);
          }
        }
      } else if (!_groupSync.isRemote && wasRemote) {
        for (final AcademicTask task in _tasks) {
          if (task.isGroup && task.groupId == code) {
            await _groupSync.upsertTask(code, task);
          }
        }
      }
    }
    _syncPolling(true);
    _notifySafe();
    await refreshGroup();
  }

  Future<void> leaveCurrentGroup() async {
    final AppUser? user = _currentUser;
    final String? code = user?.groupCode;
    _groupSessionGeneration++;
    _groupMemberTtlSeconds = 180;
    _hasGroupSnapshot = false;
    _groupPollTimer?.cancel();
    _groupPollTimer = null;
    _groupEventsSubscription?.cancel();
    _groupEventsSubscription = null;
    if (user != null && code != null && code.isNotEmpty) {
      try {
        await _groupSync.leaveGroup(code, user.id);
      } catch (error) {
        debugPrint('No se pudo avisar la salida del grupo: $error');
      }
    }
    _groupMemberProfiles = <GroupMember>[];
    _groupMessages = <GroupChatMessage>[];
    _myCatComments = <GroupCatComment>[];
    _groupRevision = 0;
    _groupSyncError = null;
    _lastGroupSyncFailure = null;
    _lastGroupSyncAt = null;
    _pendingGroupTaskIds.clear();
    _pendingGroupDeleteIds.clear();
    _notifySafe();
  }

  Future<void> sendGroupMessage(
    String text, {
    bool isCat = false,
    GroupMember? speaker,
  }) async {
    final AppUser? user = _currentUser;
    final String? code = user?.groupCode;
    if (user == null || code == null || code.isEmpty) return;
    final String clean = text.trim();
    if (clean.isEmpty) return;
    try {
      final GroupMember sender = speaker ?? _currentGroupMember(user);
      final GroupChatMessage message = await _groupSync.sendMessage(
        code,
        sender,
        clean,
        id: newId(),
        isCat: isCat,
      );
      if (_disposed) return;
      if (!_groupMessages.any(
        (GroupChatMessage item) => item.id == message.id,
      )) {
        _groupMessages = <GroupChatMessage>[..._groupMessages, message]
          ..sort(
            (GroupChatMessage a, GroupChatMessage b) =>
                a.createdAt.compareTo(b.createdAt),
          );
      }
      _groupSyncError = null;
      _notifySafe();
    } catch (error, stackTrace) {
      if (_disposed) return;
      _groupSyncError = _friendlyGroupError(error);
      _lastGroupSyncFailure = error is GroupSyncException
          ? error.reason
          : GroupSyncFailure.network;
      debugPrint('No se pudo enviar el mensaje del grupo: $error');
      debugPrint('$stackTrace');
      _notifySafe();
    }
  }

  /// Fija o desfija un mensaje del chat. Devuelve un error legible o null.
  Future<String?> setGroupMessagePinned(String messageId, bool pinned) =>
      _changeGroupMessage(
        messageId,
        apply: (List<GroupChatMessage> messages) => messages
            .map(
              (GroupChatMessage item) =>
                  item.id == messageId ? item.copyWith(pinned: pinned) : item,
            )
            .toList(),
        remote: (String code, String actorId) =>
            _groupSync.setMessagePinned(code, actorId, messageId, pinned),
      );

  /// Elimina un mensaje del chat para todo el grupo.
  Future<String?> deleteGroupMessage(String messageId) => _changeGroupMessage(
    messageId,
    apply: (List<GroupChatMessage> messages) => messages
        .where((GroupChatMessage item) => item.id != messageId)
        .toList(),
    remote: (String code, String actorId) =>
        _groupSync.deleteMessage(code, actorId, messageId),
  );

  Future<String?> _changeGroupMessage(
    String messageId, {
    required List<GroupChatMessage> Function(List<GroupChatMessage>) apply,
    required Future<void> Function(String code, String actorId) remote,
  }) async {
    final AppUser? user = _currentUser;
    final String? code = user?.groupCode;
    if (user == null || code == null || code.isEmpty) {
      return 'No hay un grupo activo.';
    }
    final List<GroupChatMessage> previous = _groupMessages;
    _groupMessages = apply(_groupMessages);
    _notifySafe();
    try {
      await remote(code, _currentGroupMember(user).id);
      return null;
    } catch (error) {
      if (_disposed) return null;
      _groupMessages = previous;
      _notifySafe();
      debugPrint('No se pudo cambiar el mensaje $messageId: $error');
      return _friendlyGroupError(error);
    }
  }

  /// Programa un recordatorio a partir de un mensaje del chat reutilizando el
  /// módulo de alarmas (alarma interna o app de Reloj según la configuración).
  Future<SystemAlarmResult> scheduleMessageReminder(
    GroupChatMessage message,
    DateTime when,
  ) {
    final String text = message.text.trim();
    final String label = text.length > 60 ? '${text.substring(0, 60)}…' : text;
    return _systemAlarms.scheduleTaskAlarm(
      id: newNotificationId(),
      time: when,
      label: '💬 ${message.memberName}: $label',
      target: alarmTarget,
      skipClockUi: _settings.clockSkipUi,
      tone: _settings.alarmSound,
      customPath: _settings.customAlarmPath,
      vibration: _settings.vibrationEnabled,
    );
  }

  Future<void> updateMyCat({
    required String name,
    required CatColorStyle style,
  }) async {
    final AppUser? user = _currentUser;
    final String? code = user?.groupCode;
    if (user == null || code == null || code.isEmpty) return;
    final String clean = name.trim().isEmpty ? 'Gatito' : name.trim();
    _settings = _settings
        .copyWith(catName: clean, catColorStyle: style)
        .sanitized();
    await _storage?.saveSettings(_settings);
    _notifySafe();
    try {
      final GroupMember stored = await _groupSync.updateMemberCat(
        code,
        _currentGroupMember(user),
      );
      if (_disposed) return;
      _myCatComments = stored.catComments.isNotEmpty
          ? List<GroupCatComment>.from(stored.catComments)
          : List<GroupCatComment>.from(_myCatComments);
      _upsertMemberProfile(stored.copyWith(catComments: _myCatComments));
      _groupSyncError = null;
      _lastGroupSyncFailure = null;
      _notifySafe();
    } catch (error, stackTrace) {
      if (_disposed) return;
      _groupSyncError = _friendlyGroupError(error);
      _lastGroupSyncFailure = error is GroupSyncException
          ? error.reason
          : GroupSyncFailure.network;
      debugPrint('No se pudo actualizar el gato del grupo: $error');
      debugPrint('$stackTrace');
      _notifySafe();
    }
  }

  Future<void> addCatComment(String ownerMemberId, String text) async {
    final AppUser? user = _currentUser;
    final String? code = user?.groupCode;
    if (user == null || code == null || code.isEmpty) return;
    final String clean = text.trim();
    if (clean.isEmpty) return;
    if (_memberKey(ownerMemberId) != _memberKey(user.id)) {
      _groupSyncError = 'Solo puedes cambiar el comentario de tu propio gato.';
      _lastGroupSyncFailure = GroupSyncFailure.validation;
      _notifySafe();
      return;
    }
    try {
      final GroupCatComment comment = await _groupSync.addCatComment(
        code,
        _currentGroupMember(user),
        ownerMemberId,
        clean,
        id: newId(),
      );
      if (_disposed) return;
      final int ownerIndex = _groupMemberProfiles.indexWhere(
        (GroupMember member) =>
            _memberKey(member.id) == _memberKey(ownerMemberId),
      );
      final GroupMember? owner = ownerIndex >= 0
          ? _groupMemberProfiles[ownerIndex]
          : null;
      if (owner != null) {
        final List<GroupCatComment> comments = _appendComment(
          owner.catComments,
          comment,
        );
        _groupMemberProfiles[ownerIndex] = owner.copyWith(
          catComments: comments,
        );
        if (_memberKey(owner.id) == _memberKey(user.id)) {
          _myCatComments = comments;
        }
      }
      _groupSyncError = null;
      _lastGroupSyncFailure = null;
      _notifySafe();
    } catch (error, stackTrace) {
      if (_disposed) return;
      _groupSyncError = _friendlyGroupError(error);
      _lastGroupSyncFailure = error is GroupSyncException
          ? error.reason
          : GroupSyncFailure.network;
      debugPrint('No se pudo publicar el comentario del gato: $error');
      debugPrint('$stackTrace');
      _notifySafe();
    }
  }

  List<GroupCatComment> _appendComment(
    List<GroupCatComment> current,
    GroupCatComment comment,
  ) {
    if (current.any(
      (GroupCatComment item) => item.id.trim() == comment.id.trim(),
    )) {
      return List<GroupCatComment>.from(current);
    }
    return <GroupCatComment>[...current, comment]..sort(
      (GroupCatComment a, GroupCatComment b) =>
          a.createdAt.compareTo(b.createdAt),
    );
  }

  void _upsertMemberProfile(GroupMember member) {
    final String key = _memberKey(member.id);
    final int index = _groupMemberProfiles.indexWhere(
      (GroupMember item) => _memberKey(item.id) == key,
    );
    if (index >= 0) {
      _groupMemberProfiles[index] = member;
    } else {
      _groupMemberProfiles.add(member);
    }
    _groupMemberProfiles.sort(
      (GroupMember a, GroupMember b) =>
          a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
    );
  }

  Future<void> _retryPendingGroupChanges(String code) async {
    final AppUser? user = _currentUser;
    for (final String taskId in List<String>.from(_pendingGroupTaskIds)) {
      AcademicTask? task;
      for (final AcademicTask item in _tasks) {
        if (item.id == taskId && item.isGroup && item.groupId == code) {
          task = item;
          break;
        }
      }
      if (task == null) {
        _pendingGroupTaskIds.remove(taskId);
        continue;
      }
      try {
        final AcademicTask synced = await _groupSync.upsertTask(code, task);
        _replaceTask(user == null ? synced : _localizeGroupTask(synced, user));
        _pendingGroupTaskIds.remove(taskId);
      } catch (error) {
        _groupSyncError = _friendlyGroupError(error);
      }
    }

    for (final String taskId in List<String>.from(_pendingGroupDeleteIds)) {
      try {
        await _groupSync.deleteTask(code, taskId);
        _pendingGroupDeleteIds.remove(taskId);
        _pendingGroupTaskIds.remove(taskId);
      } catch (error) {
        _groupSyncError = _friendlyGroupError(error);
      }
    }
  }

  Future<void> _syncGroupTask(AcademicTask task) async {
    final AppUser? user = _currentUser;
    final String? code = task.groupId ?? user?.groupCode;
    if (!task.isGroup || code == null || code.isEmpty) return;
    if (user == null || !user.groupMode) return;
    try {
      final AcademicTask synced = await _groupSync.upsertTask(code, task);
      _replaceTask(_localizeGroupTask(synced, user));
      _pendingGroupTaskIds.remove(task.id);
      if (_pendingGroupTaskIds.isEmpty && _pendingGroupDeleteIds.isEmpty) {
        _groupSyncError = null;
      }
    } catch (error, stackTrace) {
      _pendingGroupTaskIds.add(task.id);
      _groupSyncError = _friendlyGroupError(error);
      debugPrint('No se pudo guardar la tarea grupal: $error');
      debugPrint('$stackTrace');
    }
  }

  Future<void> _deleteGroupTask(String code, String taskId) async {
    try {
      await _groupSync.deleteTask(code, taskId);
      _pendingGroupDeleteIds.remove(taskId);
      _pendingGroupTaskIds.remove(taskId);
      if (_pendingGroupTaskIds.isEmpty && _pendingGroupDeleteIds.isEmpty) {
        _groupSyncError = null;
      }
    } catch (error, stackTrace) {
      _pendingGroupDeleteIds.add(taskId);
      _pendingGroupTaskIds.remove(taskId);
      _groupSyncError = _friendlyGroupError(error);
      debugPrint('No se pudo eliminar la tarea grupal remota: $error');
      debugPrint('$stackTrace');
    }
  }

  void _replaceTask(AcademicTask task) {
    final Map<String, AcademicTask> taskMap = <String, AcademicTask>{
      for (final AcademicTask item in _tasks) item.id: item,
      task.id: task,
    };
    _tasks = taskMap.values.toList()..sort(_sortByDueDate);
  }

  int _groupTaskSignature(List<AcademicTask> tasks, String code) {
    final List<String> parts =
        tasks
            .where((AcademicTask task) => task.isGroup && task.groupId == code)
            .map(
              (AcademicTask task) => <String>[
                task.id,
                task.title,
                task.description,
                task.subjectId,
                task.dueAt.toIso8601String(),
                task.isCompleted.toString(),
                task.completedAt?.toIso8601String() ?? '',
                task.reminderMinutesBefore.toString(),
                task.notificationId.toString(),
                task.ownerId,
                task.ownerName,
                task.groupId ?? '',
                task.isImportant.toString(),
                task.alarmEnabled.toString(),
                task.completedBy.join(','),
              ].join('|'),
            )
            .toList()
          ..sort();
    return Object.hashAll(parts);
  }

  String _memberSignature(List<GroupMember> members) {
    final List<String> parts =
        members
            .map(
              (GroupMember member) =>
                  '${member.id}|${member.displayName}|${member.email}|'
                  '${member.displayCatName}|${member.catStyleId}|'
                  '${member.catComments.map((GroupCatComment c) => c.id).join(',')}',
            )
            .toList()
          ..sort();
    return parts.join(';');
  }

  String _messageSignature(List<GroupChatMessage> messages) {
    final List<String> parts =
        messages
            .map(
              (GroupChatMessage message) =>
                  '${message.id}|${message.memberId}|${message.text}|'
                  '${message.isCat}|${message.pinned}|'
                  '${message.createdAt.toIso8601String()}',
            )
            .toList()
          ..sort();
    return parts.join(';');
  }

  String _friendlyGroupError(Object error) {
    if (error is GroupSyncException) return error.message;
    return 'No se pudo sincronizar el grupo. Revisa la conexión e inténtalo de nuevo.';
  }

  Future<void> setSettings(AppSettings settings) async {
    _settings = settings;
    _applySettings();
    _notifySafe();
    await _storage?.saveSettings(settings);
    if (_isConfigured) {
      await _rescheduleReminders();
    }
    await refreshHomeWidget();
  }

  void _applySettings() {
    _homeWidget.settings = _settings;
    _notifications.playSound = _settings.soundEnabled;
    _notifications.vibrationEnabled = _settings.vibrationEnabled;
    _notifications.alarmsEnabled = _settings.alarmsEnabled;
    _notifications.alarmSound = _settings.alarmSound;
    _notifications.customAlarmPath = _settings.customAlarmPath;
    _notifications.catStyle = _settings.catColorStyle;
  }

  Future<void> completeOnboarding(List<Subject> subjects) async {
    _subjects = List<Subject>.from(subjects)
      ..sort(
        (Subject a, Subject b) =>
            a.earliestStartMinutes.compareTo(b.earliestStartMinutes),
      );
    _isConfigured = true;
    await _persistSubjects();
    await _storage?.saveOnboardingCompleted(true);
    await _notifications.requestPermissions();
    _notifySafe();
    await refreshHomeWidget();
  }

  Subject? subjectById(String id) {
    for (final Subject subject in _subjects) {
      if (subject.id == id) return subject;
    }
    return null;
  }

  List<Subject> subjectsForDate(DateTime date) {
    final List<Subject> result =
        _subjects
            .where((Subject subject) => subject.weekdays.contains(date.weekday))
            .toList()
          ..sort(
            (Subject a, Subject b) =>
                a.earliestStartMinutes.compareTo(b.earliestStartMinutes),
          );
    return result;
  }

  List<AcademicTask> tasksForDate(DateTime date) {
    final List<AcademicTask> result =
        _visibleTasks
            .where(
              (AcademicTask task) => AppDateUtils.isSameDay(task.dueAt, date),
            )
            .toList()
          ..sort(_sortByDueDate);
    return result;
  }

  List<AcademicTask> tasksForSubject(String subjectId) {
    final List<AcademicTask> result =
        _visibleTasks
            .where((AcademicTask task) => task.subjectId == subjectId)
            .toList()
          ..sort(_sortByDueDate);
    return result;
  }

  double progressForDate(DateTime date) {
    final List<AcademicTask> dayTasks = tasksForDate(date);
    if (dayTasks.isEmpty) return 0;
    return dayTasks.where((AcademicTask task) => task.isCompleted).length /
        dayTasks.length;
  }

  double weekProgress([DateTime? reference]) {
    final DateTime ref = reference ?? DateTime.now();
    final DateTime start = AppDateUtils.startOfWeek(ref);
    final DateTime end = start.add(const Duration(days: 7));
    final List<AcademicTask> weekTasks = _visibleTasks
        .where(
          (AcademicTask task) =>
              !task.dueAt.isBefore(start) && task.dueAt.isBefore(end),
        )
        .toList();
    if (weekTasks.isEmpty) return 0;
    return weekTasks.where((AcademicTask task) => task.isCompleted).length /
        weekTasks.length;
  }

  List<AcademicTask> upcomingTasks({int limit = 5}) {
    final DateTime now = DateTime.now();
    final List<AcademicTask> result =
        _visibleTasks
            .where(
              (AcademicTask task) =>
                  !task.isCompleted && task.dueAt.isAfter(now),
            )
            .toList()
          ..sort(_sortByDueDate);
    return result.take(limit).toList();
  }

  void selectDate(DateTime date) {
    _selectedDate = AppDateUtils.dateOnly(date);
    _notifySafe();
  }

  Future<void> addSubject(Subject subject) async {
    _subjects = <Subject>[..._subjects, subject]
      ..sort(
        (Subject a, Subject b) =>
            a.earliestStartMinutes.compareTo(b.earliestStartMinutes),
      );
    await _persistSubjects();
    _notifySafe();
    await refreshHomeWidget();
  }

  Future<void> addSubjects(List<Subject> subjects) async {
    if (subjects.isEmpty) return;
    _subjects = <Subject>[..._subjects, ...subjects]
      ..sort(
        (Subject a, Subject b) =>
            a.earliestStartMinutes.compareTo(b.earliestStartMinutes),
      );
    await _persistSubjects();
    _notifySafe();
    await refreshHomeWidget();
  }

  Future<void> updateSubject(Subject subject) async {
    _subjects =
        _subjects
            .map((Subject item) => item.id == subject.id ? subject : item)
            .toList()
          ..sort(
            (Subject a, Subject b) =>
                a.earliestStartMinutes.compareTo(b.earliestStartMinutes),
          );
    await _persistSubjects();
    _notifySafe();
    await refreshHomeWidget();
  }

  Future<void> deleteSubject(String subjectId) async {
    _subjects = _subjects
        .where((Subject subject) => subject.id != subjectId)
        .toList();
    final List<AcademicTask> removedTasks = _tasks
        .where((AcademicTask task) => task.subjectId == subjectId)
        .toList();
    _tasks = _tasks
        .where((AcademicTask task) => task.subjectId != subjectId)
        .toList();
    for (final AcademicTask task in removedTasks) {
      await _cancelTaskReminders(task.notificationId);
    }
    await _persistSubjects();
    await _persistTasks();
    _notifySafe();
    await refreshHomeWidget();
  }

  AcademicTask _stampTask(AcademicTask task) {
    final AppUser? user = _currentUser;
    if (user == null) return task;
    final bool ownsTask = task.ownerId.isEmpty || task.ownerId == user.id;
    return task.copyWith(
      ownerId: task.ownerId.isEmpty ? user.id : task.ownerId,
      ownerName: ownsTask || task.ownerName == 'Yo'
          ? user.displayName
          : task.ownerName,
      groupId: task.isGroup ? (task.groupId ?? user.groupCode) : task.groupId,
    );
  }

  Future<void> addTask(AcademicTask task) async {
    final AcademicTask stamped = _stampTask(task);
    _tasks = <AcademicTask>[..._tasks, stamped]..sort(_sortByDueDate);
    await _persistTasks();
    if (stamped.isGroup) {
      await _syncGroupTask(stamped);
      await _persistTasks();
    }
    await _notifications.requestPermissions();
    if (!stamped.isCompleted) {
      await _scheduleReminder(stamped);
    }
    _notifySafe();
    await refreshHomeWidget();
  }

  Future<void> updateTask(AcademicTask task) async {
    final AcademicTask stamped = _stampTask(task);
    AcademicTask? previous;
    for (final AcademicTask item in _tasks) {
      if (item.id == stamped.id) {
        previous = item;
        break;
      }
    }
    _tasks =
        _tasks
            .map((AcademicTask item) => item.id == stamped.id ? stamped : item)
            .toList()
          ..sort(_sortByDueDate);
    if (previous != null) {
      await _cancelTaskReminders(previous.notificationId);
    }
    if (previous != null &&
        previous.isGroup &&
        (!stamped.isGroup || previous.groupId != stamped.groupId)) {
      final String? previousCode = previous.groupId ?? _currentUser?.groupCode;
      if (previousCode != null && previousCode.isNotEmpty) {
        await _deleteGroupTask(previousCode, previous.id);
      }
    }
    await _persistTasks();
    if (stamped.isGroup) {
      await _syncGroupTask(stamped);
      await _persistTasks();
    }
    if (!stamped.isCompleted) {
      await _scheduleReminder(stamped);
    }
    _notifySafe();
    await refreshHomeWidget();
  }

  Future<void> toggleTask(String taskId) async {
    AcademicTask? changed;
    final List<AcademicTask> next = <AcademicTask>[];
    for (final AcademicTask task in _tasks) {
      if (task.id == taskId) {
        final bool completing = !task.isCompleted;
        if (task.isGroup) {
          final String myId = _currentUser?.id.trim() ?? '';
          final Set<String> completed = <String>{};
          for (final String id in task.completedBy) {
            final String clean = id.trim();
            if (clean.isNotEmpty) completed.add(clean);
          }
          if (completing) {
            if (myId.isNotEmpty) completed.add(myId);
          } else {
            completed.removeWhere(
              (String id) => id.toLowerCase() == myId.toLowerCase(),
            );
          }
          changed = task.copyWith(
            isCompleted: completing,
            completedAt: completing ? DateTime.now() : null,
            clearCompletedAt: !completing,
            completedBy: completed.toList(),
          );
        } else {
          changed = task.copyWith(
            isCompleted: completing,
            completedAt: completing ? DateTime.now() : null,
            clearCompletedAt: !completing,
          );
        }
        next.add(changed);
      } else {
        next.add(task);
      }
    }
    if (changed == null) return;
    _tasks = next..sort(_sortByDueDate);
    if (changed.isCompleted) {
      await _cancelTaskReminders(changed.notificationId);
    } else {
      await _scheduleReminder(changed);
    }
    await _persistTasks();
    if (changed.isGroup) {
      await _syncGroupTask(changed);
      await _persistTasks();
    }
    _notifySafe();
    await refreshHomeWidget();
  }

  Future<void> deleteTask(String taskId) async {
    AcademicTask? removed;
    final List<AcademicTask> next = <AcademicTask>[];
    for (final AcademicTask task in _tasks) {
      if (task.id == taskId) {
        removed = task;
      } else {
        next.add(task);
      }
    }
    if (removed == null) return;
    _tasks = next;
    await _cancelTaskReminders(removed.notificationId);
    if (removed.isGroup) {
      final String? code = removed.groupId ?? _currentUser?.groupCode;
      if (code != null && code.isNotEmpty) {
        await _deleteGroupTask(code, removed.id);
      }
    }
    await _persistTasks();
    _notifySafe();
    await refreshHomeWidget();
  }

  Future<void> reloadFromStorage() async {
    final StorageService? storage = _storage;
    if (storage == null) return;
    _subjects = storage.loadSubjects()
      ..sort(
        (Subject a, Subject b) =>
            a.earliestStartMinutes.compareTo(b.earliestStartMinutes),
      );
    _tasks = storage.loadTasks()..sort(_sortByDueDate);
    _notifySafe();
    await refreshHomeWidget();
    await refreshGroup();
  }

  String newId() => _uuid.v4();

  int newNotificationId() =>
      DateTime.now().microsecondsSinceEpoch.remainder(2147483647);

  AlarmTarget get alarmTarget => AlarmTarget.fromId(_settings.alarmTarget);

  /// Crea la alarma de la tarea (nombre de la tarea como etiqueta) según la
  /// preferencia del usuario: alarma interna o app de Reloj.
  Future<SystemAlarmResult> scheduleAlarmFor(
    AcademicTask task, {
    bool interactive = true,
  }) {
    return _systemAlarms.scheduleTaskAlarm(
      id: task.notificationId,
      time: task.dueAt,
      label: task.title,
      target: alarmTarget,
      skipClockUi: _settings.clockSkipUi,
      tone: _settings.alarmSound,
      customPath: _settings.customAlarmPath,
      vibration: _settings.vibrationEnabled,
      interactive: interactive,
    );
  }

  Future<AlarmPermissionState> checkAlarmPermissions() =>
      _systemAlarms.checkPermissions();

  Future<void> requestAlarmPermission(AlarmPermission permission) =>
      _systemAlarms.requestPermission(permission);

  Future<void> refreshHomeWidget() async {
    final DateTime today = DateTime.now();
    await _homeWidget.update(
      tasks: tasksForDate(today),
      subjects: _subjects,
      date: today,
    );
  }

  Future<void> _scheduleReminder(AcademicTask task) async {
    if (task.alarmEnabled) {
      // Re-sincroniza la alarma interna (al editar, reabrir o iniciar la app).
      // Nunca abre el Reloj aquí: eso solo ocurre al guardar desde la pantalla.
      if (alarmTarget == AlarmTarget.app &&
          task.dueAt.isAfter(DateTime.now())) {
        await scheduleAlarmFor(task, interactive: false);
      }
      return;
    }
    final Subject? subject = subjectById(task.subjectId);
    DateTime when = task.reminderDate;
    final DateTime now = DateTime.now();
    if (!when.isAfter(now)) {
      when = task.dueAt;
    }
    if (!when.isAfter(now)) return;
    final String body = _settings.buildReminderMessage(
      taskTitle: task.title,
      subjectName: subject?.name ?? 'Materia',
    );
    final bool alreadyCat = body.toLowerCase().contains('miau');
    final String catBody = alreadyCat ? body : '¡Miauuu humano! $body';
    const String title = 'El gato te recuerda 🐱';
    final String reminderBody =
        '$catBody · vence a las ${AppDateUtils.formatTime(task.dueAt)}';
    await _notifications.scheduleTaskReminder(
      id: task.notificationId,
      title: title,
      body: reminderBody,
      dateTime: when,
      payload: _alertPayload(task, title, reminderBody),
    );
  }

  String _alertPayload(AcademicTask task, String title, String body) =>
      AlarmAlert(
        taskId: task.id,
        sound: true,
        vibration: true,
        alarm: task.alarmEnabled,
        title: title,
        body: body,
      ).toPayload();

  int _followUpReminderId(int id) => id + 200000;

  Future<void> _cancelTaskReminders(int id) async {
    await _notifications.cancel(id);
    await _systemAlarms.cancelAlarm(id);
    await _notifications.cancel(_followUpReminderId(id));
  }

  Future<void> _rescheduleReminders() async {
    await _notifications.cancelAll();
    for (final AcademicTask task in _tasks) {
      if (!task.isCompleted) {
        await _scheduleReminder(task);
      }
    }
  }

  Future<void> _persistSubjects() async {
    await _storage?.saveSubjects(_subjects);
  }

  Future<void> _persistTasks() async {
    await _storage?.saveTasks(_tasks);
  }

  static int _sortByDueDate(AcademicTask a, AcademicTask b) =>
      a.dueAt.compareTo(b.dueAt);

  void _notifySafe() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _groupPollTimer?.cancel();
    _groupPollTimer = null;
    _groupEventsSubscription?.cancel();
    _groupEventsSubscription = null;
    _groupSync.dispose();
    super.dispose();
  }
}
