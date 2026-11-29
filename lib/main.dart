import 'dart:async';

import 'package:flutter/material.dart';

import 'core/theme.dart';
import 'data/network_layer.dart';
import 'data/local_settings.dart';
import 'data/token_store.dart';
import 'domain/errors.dart';
import 'presentation/auth/sign_in_screen.dart';
import 'presentation/auth/splash_and_welcome.dart';
import 'presentation/incidents/incident_alarm.dart';
import 'presentation/onboarding/onboarding_screen.dart';
import 'presentation/session.dart';
import 'presentation/shell/main_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The login token lives only while someone is signed in: the app always opens at the sign-in screen,
  // so a token left over from an earlier run is removed.
  await TokenStore.delete();
  await NetworkLayer.instance.loadServerUrl();
  AeroSentryApp.mode = switch (await LocalSettings.appearance()) { 'light' => ThemeMode.light, 'dark' => ThemeMode.dark, _ => ThemeMode.system };
  runApp(const AeroSentryApp());
}

class AeroSentryApp extends StatefulWidget {
  const AeroSentryApp({super.key});

  static ThemeMode mode = ThemeMode.system;
  static _AeroSentryAppState? _current;

  // Settings > Appearance: 'system', 'light' or 'dark'. Saved on the phone and applied at once.
  static Future<void> setAppearance(String value) async {
    mode = switch (value) { 'light' => ThemeMode.light, 'dark' => ThemeMode.dark, _ => ThemeMode.system };
    await LocalSettings.setAppearance(value);
    _current?.redraw();
  }

  @override
  State<AeroSentryApp> createState() => _AeroSentryAppState();
}

class _AeroSentryAppState extends State<AeroSentryApp> {
  @override
  void initState() {
    super.initState();
    AeroSentryApp._current = this;
  }

  @override
  void dispose() {
    if (AeroSentryApp._current == this) AeroSentryApp._current = null;
    super.dispose();
  }

  void redraw() => setState(() {});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'AeroSentry',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: AeroSentryApp.mode,
        navigatorKey: IncidentAlarm.navigator,
        builder: (context, child) => AlarmOverlay(child: child!),
        home: const RootGate(),
      );
}

// Decides which part of the app to show:
//   not signed in             -> sign-in
//   admin without a property  -> onboarding
//   everyone else             -> the main app (tabs)
// Any screen that changes who is signed in, or which property is selected, calls RootGate.refresh().
class RootGate extends StatefulWidget {
  const RootGate({super.key});

  static _RootGateState? _current;

  // Redraw the root screen. (Screens that were pushed on top are not inside the root's widget tree,
  // so they reach it through this static.)
  static void refresh() => _current?.rebuild();

  @override
  State<RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<RootGate> {
  bool _splash = true;
  StreamSubscription<void>? _expired;

  @override
  void initState() {
    super.initState();
    RootGate._current = this;
    Future<void>.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _splash = false);
    });
    // The server refused our token (expired, or the account was suspended): back to the sign-in screen.
    _expired = NetworkLayer.instance.sessionExpired.listen((_) async {
      if (Session.user == null) return;
      await Session.signOut(notice: sessionEndedMessage);
      if (mounted) {
        Navigator.of(context).popUntil((r) => r.isFirst);
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    if (RootGate._current == this) RootGate._current = null;
    _expired?.cancel();
    super.dispose();
  }

  void rebuild() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (_splash) return const SplashScreen();
    final user = Session.user;
    if (user == null) return const SignInScreen();
    final welcome = Session.welcome;
    if (welcome != null) {
      return WelcomeScreen(kind: welcome, name: user.name, onContinue: () {
        Session.welcome = null;
        rebuild();
      });
    }
    if (Session.property == null) return user.isAdmin ? const OnboardingScreen() : const GuardWaitingScreen();
    // A different property starts the main screens fresh.
    return MainShell(key: ValueKey(Session.property!.id));
  }
}
