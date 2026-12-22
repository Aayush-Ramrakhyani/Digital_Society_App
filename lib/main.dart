/*
 * main.dart
 *
 * App entry point. Initialises the Flutter binding, locks the device to
 * portrait mode, restores theme preference, wires global 401 session-expiry
 * redirection, and launches SplashScreen.
 */

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api_service.dart';
import 'login_page.dart';
import 'splash_screen.dart';
import 'theme.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const DigitalSocietyApp());
}

class DigitalSocietyApp extends StatefulWidget {
  const DigitalSocietyApp({super.key});

  @override
  State<DigitalSocietyApp> createState() => _DigitalSocietyAppState();
}

class _DigitalSocietyAppState extends State<DigitalSocietyApp> {
  final _themeController = ThemeController(ThemeMode.light);

  @override
  void initState() {
    super.initState();
    _themeController.loadSaved();
    ApiService.onSessionExpired = _handleSessionExpired;
  }

  void _handleSessionExpired() {
    final nav = appNavigatorKey.currentState;
    if (nav == null) return;
    nav.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (_) => false,
    );
    final ctx = appNavigatorKey.currentContext;
    if (ctx != null) {
      ScaffoldMessenger.of(ctx).showSnackBar(
        const SnackBar(
          content: Text('Session expired. Please sign in again.'),
        ),
      );
    }
  }

  @override
  void dispose() {
    if (ApiService.onSessionExpired == _handleSessionExpired) {
      ApiService.onSessionExpired = null;
    }
    _themeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ThemeScope(
      controller: _themeController,
      child: ValueListenableBuilder<ThemeMode>(
        valueListenable: _themeController,
        builder: (_, mode, __) => MaterialApp(
          navigatorKey: appNavigatorKey,
          title: 'Griha',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: mode,
          themeAnimationDuration: const Duration(milliseconds: 350),
          themeAnimationCurve: Curves.easeInOutCubic,
          home: const SplashScreen(),
        ),
      ),
    );
  }
}
