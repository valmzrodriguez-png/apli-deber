import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'presentation/controllers/activity_controller.dart';
import 'presentation/controllers/auth_controller.dart';
import 'presentation/controllers/cat_position_controller.dart';
import 'presentation/controllers/settings_controller.dart';
import 'presentation/controllers/study_controller.dart';
import 'services/notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es');

  final AuthController auth = AuthController();
  final SettingsController settings = SettingsController();
  final StudyController study = StudyController();
  final ActivityController controller = ActivityController();
  final CatPositionController catPosition = CatPositionController();

  await auth.initialize();
  await settings.initialize();
  await study.initialize();
  await controller.initialize();
  await catPosition.initialize();
  await controller.setSession(auth.user);
  await controller.setSettings(settings.settings);
  await NotificationService.instance.consumeLaunchResponse();

  auth.addListener(() {
    scheduleMicrotask(() async {
      try {
        await controller.setSession(auth.user);
        await settings.setSession(auth.user);
        await study.setSession(auth.user);
        await catPosition.setSession(auth.user);
      } catch (error, stackTrace) {
        debugPrint('No se pudo actualizar la sesión: $error');
        debugPrint('$stackTrace');
      }
    });
  });
  settings.addListener(() {
    scheduleMicrotask(() async {
      try {
        await controller.setSettings(settings.settings);
      } catch (error, stackTrace) {
        debugPrint('No se pudo aplicar la configuración: $error');
        debugPrint('$stackTrace');
      }
    });
  });

  runApp(
    MultiProvider(
      providers: <ChangeNotifierProvider<ChangeNotifier>>[
        ChangeNotifierProvider<ActivityController>.value(value: controller),
        ChangeNotifierProvider<AuthController>.value(value: auth),
        ChangeNotifierProvider<SettingsController>.value(value: settings),
        ChangeNotifierProvider<StudyController>.value(value: study),
        ChangeNotifierProvider<CatPositionController>.value(value: catPosition),
      ],
      child: const ApliDeberApp(),
    ),
  );
}
