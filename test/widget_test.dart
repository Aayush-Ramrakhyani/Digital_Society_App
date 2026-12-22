import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:digital_society/login_page.dart';
import 'package:digital_society/main.dart';
import 'package:digital_society/theme.dart';
import 'package:digital_society/widgets/griha_widgets.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('DigitalSocietyApp renders SplashScreen and cancels timer cleanly',
      (WidgetTester tester) async {
    await tester.pumpWidget(const DigitalSocietyApp());
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Your Home, Your Community'), findsOneWidget);

    // Dispose early to confirm splash navigation timer is cancelled cleanly.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('ThemeToggleButton switches between light and dark theme',
      (WidgetTester tester) async {
    final controller = ThemeController(ThemeMode.light);

    await tester.pumpWidget(
      ThemeScope(
        controller: controller,
        child: ValueListenableBuilder<ThemeMode>(
          valueListenable: controller,
          builder: (_, mode, __) => MaterialApp(
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            themeMode: mode,
            home: Builder(
              builder: (context) => Scaffold(
                appBar: AppBar(actions: const [ThemeToggleButton()]),
                body: Text(
                  Theme.of(context).brightness == Brightness.dark
                      ? 'DARK'
                      : 'LIGHT',
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('LIGHT'), findsOneWidget);

    await tester.tap(find.byType(ThemeToggleButton));
    await tester.pumpAndSettle();

    expect(find.text('DARK'), findsOneWidget);
    controller.dispose();
  });

  testWidgets('FlipCard3D flips from front to back on tap',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: Center(
            child: FlipCard3D(
              front: Text('FRONT_PASS'),
              back: Text('BACK_QR'),
            ),
          ),
        ),
      ),
    );

    expect(find.text('FRONT_PASS'), findsOneWidget);
    expect(find.text('BACK_QR'), findsNothing);

    await tester.tap(find.text('FRONT_PASS'));
    await tester.pumpAndSettle();

    expect(find.text('BACK_QR'), findsOneWidget);
    expect(find.text('FRONT_PASS'), findsNothing);
  });

  testWidgets('LoginPage flips to Access Guide when help button is tapped',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ThemeScope(
        controller: ThemeController(ThemeMode.light),
        child: MaterialApp(
          theme: AppTheme.light,
          home: const LoginPage(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 800));

    expect(find.text('Sign In'), findsWidgets);
    await tester.ensureVisible(find.text('Need help signing in?'));
    await tester.tap(find.text('Need help signing in?'));
    // Advance frames past the 560ms FlipCard3D animation (avoids pumpAndSettle on _drift).
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.text('Access Guide'), findsOneWidget);
    expect(find.text('Back to Sign In'), findsOneWidget);
  });

  testWidgets('GrihaSearchHeader clears query and triggers callback',
      (WidgetTester tester) async {
    final ctrl = TextEditingController();
    String latest = '';

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: GrihaSearchHeader(
            controller: ctrl,
            hintText: 'Search...',
            onChanged: (v) => latest = v,
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), 'water');
    await tester.pump();
    expect(latest, 'water');
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump();
    expect(ctrl.text, isEmpty);
    expect(latest, isEmpty);

    ctrl.dispose();
  });

  testWidgets('Radial3DGauge renders center metric and label',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: Center(
            child: Radial3DGauge(
              progress: 0.75,
              centerValue: '75%',
              centerLabel: 'Cleared',
              color: AppTheme.success,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('75%'), findsOneWidget);
    expect(find.text('Cleared'), findsOneWidget);
  });

  testWidgets('GrihaErrorState displays message and triggers retry callback',
      (WidgetTester tester) async {
    bool retried = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: GrihaErrorState(
            message: 'Backend unavailable',
            onRetry: () => retried = true,
          ),
        ),
      ),
    );

    expect(find.text('Backend unavailable'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(retried, isTrue);
  });
}
