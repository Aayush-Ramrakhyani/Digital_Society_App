/*
 * main.dart
 *
 * App entry point. Initialises the Flutter binding, locks the device to
 * portrait mode, and bootstraps MaterialApp wrapped in ThemeScope for
 * live Light / Dark mode switching. SplashScreen is set as the initial route.
 */

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'theme.dart';
import 'splash_screen.dart';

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
  void dispose() {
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
