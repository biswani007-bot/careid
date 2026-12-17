import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/core/utils/app_version_helper.dart';
import 'package:careid_doctor/data/models/api_models.dart';
import 'package:careid_doctor/features/profile_settings/doctor_profile_screen.dart';
import 'package:careid_doctor/features/profile_settings/doctor_settings_hub_screen.dart';
import 'package:careid_doctor/features/profile_settings/edit_doctor_profile_screen.dart';
import 'package:careid_doctor/features/profile_settings/support_app_info_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    AppVersionHelper.testOverride = null;
    AppVersionHelper.resetCache();
  });

  group('Task 1 — EditDoctorProfileScreen Prefill & Validation', () {
    final sampleProfile = DoctorProfile(
      id: 'doc-123',
      userId: 'usr-123',
      fullName: 'Dr. Sarah Jenkins, MD',
      primarySpecialization: 'Cardiology',
      yearsOfExperience: 12,
      languagesSpoken: const ['English', 'Spanish'],
      professionalSummary: 'Preventive cardiology specialist.',
      verificationStatus: 'VERIFIED',
    );

    testWidgets('prefills existing saved professional values', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: EditDoctorProfileScreen(
            profile: sampleProfile,
            initialConsultationFee: '150',
            initialCurrency: 'USD',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Cardiology'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(find.text('150'), findsOneWidget);
      expect(find.text('English, Spanish'), findsOneWidget);
      expect(find.text('Preventive cardiology specialist.'), findsOneWidget);
    });

    testWidgets('validates negative yearsOfExperience and empty specialty', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: EditDoctorProfileScreen(profile: sampleProfile),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('edit_profile_specialty_field')),
        '',
      );
      await tester.enterText(
        find.byKey(const Key('edit_profile_experience_field')),
        '-5',
      );
      await tester.ensureVisible(
        find.byKey(const Key('edit_profile_save_button')),
      );
      await tester.tap(find.byKey(const Key('edit_profile_save_button')));
      await tester.pump();

      expect(find.text('Please enter a valid specialty'), findsOneWidget);
      expect(
        find.text('Enter a whole number between 0 and 80'),
        findsOneWidget,
      );
    });
  });

  group('Task 3 & 4 — DoctorProfileScreen Version & Removed Bottom Actions', () {
    testWidgets('hides build number and removes unwanted bottom action buttons', (
      tester,
    ) async {
      AppVersionHelper.testOverride = const AppVersionInfo(
        version: '1.0.0',
        buildNumber: '1',
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: DoctorProfileScreen(
            doctorName: 'Dr. Sarah Jenkins, MD',
            specialty: 'Cardiology',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('CareID Doctor App v1.0.0'), findsOneWidget);
      expect(find.textContaining('Build 1'), findsNothing);
      expect(find.text('Book an Appointment'), findsNothing);
      expect(find.text('Chat'), findsNothing);
      expect(find.text('View Shared Records (5)'), findsNothing);
      expect(find.text('Directory'), findsNothing);
      expect(find.text('Metropolitan General Hospital'), findsNothing);
    });

    testWidgets('SupportAppInfoScreen displays version without build number', (
      tester,
    ) async {
      AppVersionHelper.testOverride = const AppVersionInfo(
        version: '1.0.0',
        buildNumber: '1',
      );
      await tester.pumpWidget(const MaterialApp(home: SupportAppInfoScreen()));
      await tester.pumpAndSettle();

      expect(find.text('1.0.0'), findsOneWidget);
      expect(find.textContaining('Build 1'), findsNothing);
    });
  });

  group('Task 5 — DoctorSettingsHubScreen No Fabricated Status or Rating', () {
    testWidgets('does not display hardcoded 24, 4.9, or fabricated bio', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: DoctorSettingsHubScreen(
            doctorName: 'Dr. Sarah Jenkins, MD',
            specialty: 'Cardiology',
          ),
        ),
      );
      await tester.pump();

      expect(find.text('24'), findsNothing);
      expect(find.text('4.9'), findsNothing);
      expect(find.text('Avg Rating'), findsNothing);
      expect(find.text('Accepting Consultations'), findsNothing);
      expect(find.text('Unavailable'), findsOneWidget);
      expect(
        find.textContaining('Board-certified cardiologist specializing'),
        findsNothing,
      );
    });
  });
}
