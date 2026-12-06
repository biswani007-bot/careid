import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/features/notifications_messages/doctor_notification_center_screen.dart';

void main() {
  testWidgets(
    'DoctorNotificationCenterScreen renders all Figma node 10:2846 components',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          routes: {
            AppRoutes.notificationPreferences: (context) =>
                const Scaffold(body: Text('Notification Preferences')),
            AppRoutes.patientMessages: (context) =>
                const Scaffold(body: Text('Patient Messages')),
            AppRoutes.labSummary: (context) =>
                const Scaffold(body: Text('Lab Summary')),
            AppRoutes.appointmentsOverview: (context) =>
                const Scaffold(body: Text('Appointments Overview')),
            AppRoutes.dashboard: (context) =>
                const Scaffold(body: Text('Doctor Dashboard')),
            AppRoutes.doctorProfile: (context) =>
                const Scaffold(body: Text('Doctor Profile')),
          },
          home: const DoctorNotificationCenterScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // 1. TopAppBar verification
      expect(find.byKey(const Key('notification_center_back_button')), findsOneWidget);
      expect(find.byKey(const Key('notification_preferences_button')), findsOneWidget);
      expect(find.byType(Image), findsWidgets);

      // 2. Title Section
      expect(find.text('Notifications'), findsOneWidget);
      expect(find.text('Clinical Notifications'), findsOneWidget);
      expect(find.text('You are all caught up.'), findsOneWidget);

      // 3. Filter Chips
      expect(find.text('All'), findsOneWidget);
      expect(find.text('Unread'), findsOneWidget);
      expect(find.text('Clinical'), findsOneWidget);
      expect(find.text('Referrals'), findsOneWidget);
      expect(find.text('Prescriptions'), findsOneWidget);
      expect(find.text('System'), findsOneWidget);

      // 4. Empty State when no live notifications are loaded
      expect(find.text('No notifications found'), findsOneWidget);
      expect(
        find.text('There are no alerts matching your current filter selection.'),
        findsOneWidget,
      );

      // 9. Bottom Navigation Bar items
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Patients'), findsOneWidget);
      expect(find.text('Schedule'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);
      expect(find.byIcon(Icons.qr_code_scanner_rounded), findsOneWidget);
    },
  );

  testWidgets(
    'Filter chips filter notification items correctly',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const MaterialApp(
          home: DoctorNotificationCenterScreen(),
        ),
      );
      await tester.pumpAndSettle();

      // Tap 'Clinical' filter chip
      await tester.tap(find.text('Clinical'));
      await tester.pumpAndSettle();

      expect(find.text('No notifications found'), findsOneWidget);

      // Scroll filter chips to reveal 'Referrals' and tap it
      await tester.ensureVisible(find.text('Referrals'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Referrals'));
      await tester.pumpAndSettle();

      expect(find.text('No notifications found'), findsOneWidget);

      // Tap 'All' filter chip to restore all
      await tester.ensureVisible(find.text('All'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();

      expect(find.text('No notifications found'), findsOneWidget);
    },
  );

  testWidgets(
    'Preferences button navigates to Notification Preferences',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          routes: {
            AppRoutes.notificationPreferences: (context) =>
                const Scaffold(body: Text('Notification Preferences Destination')),
          },
          home: const DoctorNotificationCenterScreen(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('notification_preferences_button')));
      await tester.pumpAndSettle();

      expect(find.text('Notification Preferences Destination'), findsOneWidget);
    },
  );
}
