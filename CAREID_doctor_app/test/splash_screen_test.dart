import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/features/auth/splash_screen.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  final testSizes = <String, Size>{
    '360x800': const Size(360, 800),
    '393x852': const Size(393, 852),
    '412x915': const Size(412, 915),
    '360x640 compact': const Size(360, 640),
  };

  for (final entry in testSizes.entries) {
    testWidgets('SplashScreen renders logo, portrait & slider with no overflow at ${entry.key}', (tester) async {
      tester.view.physicalSize = entry.value;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: const SplashScreen(),
          routes: {
            AppRoutes.start: (_) => const Scaffold(body: Text('START_SCREEN')),
            AppRoutes.dashboard: (_) => const Scaffold(body: Text('DASHBOARD_SCREEN')),
          },
        ),
      );
      await tester.pump(const Duration(milliseconds: 950));

      expect(find.byKey(const Key('splash_careid_logo')), findsOneWidget);
      expect(find.byKey(const Key('splash_doctor_portrait')), findsOneWidget);
      expect(find.text('Swipe to start'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('SplashScreen navigates to start screen on tap when logged out', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: const SplashScreen(),
        routes: {
          AppRoutes.start: (_) => const Scaffold(body: Text('START_SCREEN')),
          AppRoutes.dashboard: (_) => const Scaffold(body: Text('DASHBOARD_SCREEN')),
        },
      ),
    );
    await tester.pump(const Duration(milliseconds: 950));
    await tester.tap(find.text('Swipe to start'));
    await tester.pumpAndSettle();

    expect(find.text('START_SCREEN'), findsOneWidget);
  });
}
