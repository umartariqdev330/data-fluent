import 'package:flutter/material.dart';

import 'models/user.dart';
import 'screens/app_shell.dart';
import 'screens/auth/login_screen.dart';
import 'screens/onboarding_screen.dart';
import 'services/api_client.dart';
import 'services/auth_service.dart';
import 'state/preferences.dart';
import 'theme/app_theme.dart';
import 'widgets/app_logo.dart';

final navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Preferences.instance.load();
  // An expired or revoked session sends the user back to the login screen.
  ApiClient.instance.onUnauthorized = () => navigatorKey.currentState?.pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const LoginScreen()),
    (_) => false,
  );
  runApp(const DataFluentApp());
}

class DataFluentApp extends StatelessWidget {
  const DataFluentApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: Preferences.instance.themeMode,
      builder: (context, mode, _) => MaterialApp(
        title: appName,
        debugShowCheckedModeBanner: false,
        navigatorKey: navigatorKey,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: mode,
        home: Preferences.instance.onboardingDone ? const AuthGate() : const OnboardingScreen(),
      ),
    );
  }
}

/// Restores a saved session on startup and routes to the app or the login screen.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<User?>(
      future: AuthService().restoreSession(),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final user = snapshot.data;
        return user == null ? const LoginScreen() : AppShell(user: user);
      },
    );
  }
}
