import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/features/qr_scan/scan_history_screen.dart';

void main() {
  Widget createTestWidget() {
    return MaterialApp(
      routes: {
        AppRoutes.scanHistory: (context) => const ScanHistoryScreen(),
        AppRoutes.patientProfile: (context) =>
            const Scaffold(body: Text('Patient Profile Screen')),
        AppRoutes.cameraPermission: (context) =>
            const Scaffold(body: Text('Camera Permission Screen')),
        AppRoutes.notificationCenter: (context) =>
            const Scaffold(body: Text('Notification Center Screen')),
        AppRoutes.dashboard: (context) =>
            const Scaffold(body: Text('Dashboard Screen')),
        AppRoutes.patientDirectory: (context) =>
            const Scaffold(body: Text('Patient Directory Screen')),
        AppRoutes.appointmentsOverview: (context) =>
            const Scaffold(body: Text('Appointments Overview Screen')),
        AppRoutes.doctorProfile: (context) =>
            const Scaffold(body: Text('Doctor Profile Screen')),
      },
      home: const ScanHistoryScreen(),
    );
  }

  testWidgets('ScanHistoryScreen renders core UI and empty state without demo fixtures', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();

    // Top App Bar
    expect(find.text('Scan History'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
    expect(find.byIcon(Icons.notifications_none_rounded), findsOneWidget);

    // Search & Filter Section
    expect(find.text('Search patients or dates...'), findsOneWidget);
    expect(find.text('All History'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('This Week'), findsOneWidget);
    expect(find.text('Status'), findsOneWidget);

    // Recent Scans Section Heading & Empty State (no hardcoded demo patients)
    expect(find.text('Recent Scans'), findsOneWidget);
    expect(find.text('No scans yet.'), findsOneWidget);
    expect(find.text('Elena Rodriguez'), findsNothing);
    expect(find.text('Marcus Chen'), findsNothing);
    expect(find.text('Sarah Jenkins'), findsNothing);

    // Summary Stats Bento Cards
    expect(find.text('SCANNED'), findsOneWidget);
    expect(find.text('SUCCESS'), findsOneWidget);
    expect(find.text('ISSUES'), findsOneWidget);

    // Floating Action Button
    expect(find.byIcon(Icons.add_a_photo_rounded), findsOneWidget);

    // Bottom Navigation items
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Patients'), findsOneWidget);
    expect(find.text('Schedule'), findsOneWidget);
    expect(find.text('Profile'), findsOneWidget);
  });

  testWidgets('Filter chips and search input interact cleanly in empty state', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Patient');
    await tester.pumpAndSettle();
    expect(find.text('No scans yet.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    expect(find.text('No scans yet.'), findsOneWidget);

    for (final chipLabel in ['Today', 'This Week', 'Status', 'All History']) {
      await tester.ensureVisible(find.text(chipLabel));
      await tester.tap(find.text(chipLabel));
      await tester.pumpAndSettle();
      expect(find.text('No scans yet.'), findsOneWidget);
    }
  });

  testWidgets('FAB navigates to CameraPermissionScreen', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.add_a_photo_rounded));
    await tester.pumpAndSettle();

    expect(find.text('Camera Permission Screen'), findsOneWidget);
  });
}
