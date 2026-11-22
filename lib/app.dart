import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_theme.dart';
import 'presentation/controllers/activity_controller.dart';
import 'presentation/controllers/auth_controller.dart';
import 'presentation/screens/login_screen.dart';
import 'presentation/screens/main_shell.dart';
import 'presentation/screens/onboarding_screen.dart';

class ApliDeberApp extends StatelessWidget {
  const ApliDeberApp({super.key});

  @override
  Widget build(BuildContext context) {
    final bool activityLoading = context.select<ActivityController, bool>(
      (ActivityController controller) => controller.isLoading,
    );
    final bool authLoading = context.select<AuthController, bool>(
      (AuthController controller) => controller.isLoading,
    );
    final bool signedIn = context.select<AuthController, bool>(
      (AuthController controller) => controller.isSignedIn,
    );
    final bool configured = context.select<ActivityController, bool>(
      (ActivityController controller) => controller.isConfigured,
    );

    Widget home;
    if (activityLoading || authLoading) {
      home = const _LoadingScreen();
    } else if (!signedIn) {
      home = const LoginScreen();
    } else {
      home = configured ? const MainShell() : const OnboardingScreen();
    }

    return MaterialApp(
      title: 'ApliDeber',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      locale: const Locale('es'),
      supportedLocales: const <Locale>[Locale('es'), Locale('en')],
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}
