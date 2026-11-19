import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/alarm_alert_service.dart';
import '../../services/notification_service.dart';
import '../controllers/activity_controller.dart';
import '../widgets/cat_mascot_widget.dart';
import 'calendar_screen.dart';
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

  static const List<Widget> _screens = <Widget>[
    HomeScreen(),
    CalendarScreen(),
    TasksScreen(),
    StudyScreen(),
    MoreScreen(),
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
    if (state == AppLifecycleState.resumed) {
      final ActivityController controller = context.read<ActivityController>();
      controller.refreshHomeWidget();
      controller.refreshGroup();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: <Widget>[
          IndexedStack(index: _currentIndex, children: _screens),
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
        selectedIndex: _currentIndex,
        onDestinationSelected: (int index) {
          setState(() => _currentIndex = index);
        },
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Inicio',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month_rounded),
            label: 'Calendario',
          ),
          NavigationDestination(
            icon: Icon(Icons.checklist_rounded),
            selectedIcon: Icon(Icons.fact_check_rounded),
            label: 'Tareas',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome_rounded),
            label: 'Estudio',
          ),
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view_rounded),
            label: 'Más',
          ),
        ],
      ),
    );
  }
}
