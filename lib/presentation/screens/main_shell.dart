import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/alarm_alert_service.dart';
import '../../services/notification_service.dart';
import '../controllers/activity_controller.dart';
import '../controllers/auth_controller.dart';
import '../widgets/cat_mascot_widget.dart';
import 'calendar_screen.dart';
import 'group_chat_screen.dart';
import 'home_screen.dart';
import 'more_screen.dart';
import 'study_screen.dart';
import 'tasks_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  int _currentIndex = 0;
  AlarmAlert? _activeAlert;

  static const List<Widget> _baseScreens = <Widget>[
    HomeScreen(),
    CalendarScreen(),
    TasksScreen(),
    StudyScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationService.instance.alertNotifier.addListener(_handleAlertResponse);
    _activeAlert = NotificationService.instance.alertNotifier.value;
  }

  @override
  void dispose() {
    NotificationService.instance.alertNotifier.removeListener(
      _handleAlertResponse,
    );
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _handleAlertResponse() {
    if (!mounted) return;
    setState(() {
      _activeAlert = NotificationService.instance.alertNotifier.value;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ActivityController controller = context.read<ActivityController>();
      unawaited(controller.refreshHomeWidget());
      unawaited(controller.refreshGroup());
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool showGroupChat = context.select<AuthController, bool>(
      (AuthController auth) =>
          auth.user?.groupMode == true &&
          (auth.user?.groupCode ?? '').isNotEmpty,
    );
    final int moreIndex = showGroupChat ? 5 : 4;
    final int selectedIndex = _currentIndex > moreIndex ? moreIndex : _currentIndex;
    final List<Widget> screens = <Widget>[
      ..._baseScreens,
      if (showGroupChat) const GroupChatScreen(),
      const MoreScreen(),
    ];
    final List<NavigationDestination> destinations = <NavigationDestination>[
      const NavigationDestination(
        icon: Icon(Icons.home_outlined),
        selectedIcon: Icon(Icons.home_rounded),
        label: 'Inicio',
      ),
      const NavigationDestination(
        icon: Icon(Icons.calendar_month_outlined),
        selectedIcon: Icon(Icons.calendar_month_rounded),
        label: 'Calendario',
      ),
      const NavigationDestination(
        icon: Icon(Icons.checklist_rounded),
        selectedIcon: Icon(Icons.fact_check_rounded),
        label: 'Tareas',
      ),
      const NavigationDestination(
        icon: Icon(Icons.auto_awesome_outlined),
        selectedIcon: Icon(Icons.auto_awesome_rounded),
        label: 'Estudio',
      ),
      if (showGroupChat)
        const NavigationDestination(
          icon: Icon(Icons.chat_bubble_outline_rounded),
          selectedIcon: Icon(Icons.chat_bubble_rounded),
          label: 'Chat',
        ),
      const NavigationDestination(
        icon: Icon(Icons.grid_view_outlined),
        selectedIcon: Icon(Icons.grid_view_rounded),
        label: 'Más',
      ),
    ];

    return Scaffold(
      body: Stack(
        children: <Widget>[
          IndexedStack(index: selectedIndex, children: screens),
          if (_activeAlert != null)
            Positioned(
              top: MediaQuery.paddingOf(context).top + kToolbarHeight + 84,
              left: 12,
              right: 12,
              child: Card(
                elevation: 8,
                child: ListTile(
                  leading: const Icon(Icons.alarm_rounded),
                  title: Text(
                    _activeAlert!.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    _activeAlert!.body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton.filledTonal(
                    tooltip: 'Detener alarma',
                    onPressed: NotificationService.instance.stopAlert,
                    icon: const Icon(Icons.stop_rounded),
                  ),
                  onTap: () {
                    if (!mounted) return;
                    NotificationService.instance.stopAlert();
                    setState(() => _currentIndex = 2);
                  },
                ),
              ),
            ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + kToolbarHeight + 4,
            right: 8,
            child: const CatMascotWidget(
              docked: true,
              margin: EdgeInsets.zero,
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (int index) {
          if (!mounted) return;
          setState(() => _currentIndex = index);
        },
        destinations: destinations,
      ),
    );
  }
}
