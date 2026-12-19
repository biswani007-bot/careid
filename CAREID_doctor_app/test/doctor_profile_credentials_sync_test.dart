import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/core/widgets/doctor_avatar_widget.dart';
import 'package:careid_doctor/data/models/api_models.dart';
import 'package:careid_doctor/data/services/careid_api_services.dart';
import 'package:careid_doctor/features/appointments/appointments_overview_screen.dart';
import 'package:careid_doctor/features/dashboard/doctor_dashboard_screen.dart';
import 'package:careid_doctor/features/profile_settings/doctor_profile_screen.dart';
import 'package:careid_doctor/features/profile_settings/professional_credentials_screen.dart';

void main() {
  group('DoctorProfile primaryFacilityName & certifications mapping', () {
    test('maps assignmentType PRIMARY and facilityName/name accurately', () {
      final profile = DoctorProfile.fromJson({
        'id': 'doc-1',
        'userId': 'user-1',
        'fullName': 'Dr. Victor Van Doom',
        'primarySpecialization': 'Orthopedics',
        'medicalCouncil': 'State Board',
        'registrationNumber': 'MD - 2586',
        'licenseNumber': 'MD - 2586',
        'providerIdentifier': 'DOC-360-629522',
        'verificationStatus': 'VERIFIED',
        'facilities': [
          {
            'id': 'df-1',
            'facilityId': 'fac-1',
            'facilityName': 'Metro General Hospital',
            'assignmentType': 'PRIMARY',
            'isActive': true,
          },
        ],
        'certifications': [
          {'id': 'c-1', 'title': 'Board Certified Orthopedic Surgeon'},
        ],
      });

      expect(profile.primaryFacilityName, 'Metro General Hospital');
      expect(profile.primaryFacilityAssignmentType, 'PRIMARY');
      expect(profile.hasActiveFacilityAffiliation, isTrue);
      expect(profile.certifications.length, 1);
    });

    test('returns null primaryFacilityName when facilities list is empty', () {
      final profile = DoctorProfile.fromJson({
        'id': 'doc-1',
        'userId': 'user-1',
        'fullName': 'Dr. Victor Van Doom',
        'primarySpecialization': 'Orthopedics',
        'verificationStatus': 'VERIFIED',
        'facilities': [],
      });

      expect(profile.primaryFacilityName, isNull);
      expect(profile.hasActiveFacilityAffiliation, isFalse);
    });
  });

  group('Image format validation & avatar cache invalidation', () {
    test('accepts JPG, JPEG and PNG magic bytes and rejects unsupported formats', () {
      final jpegBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);
      final pngBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
      final badBytes = Uint8List.fromList([0x47, 0x49, 0x46, 0x38, 0x39, 0x61]); // GIF

      final jpgFmt = DoctorService.detectAllowedImageFormat(jpegBytes, 'photo.jpg');
      expect(jpgFmt.mimeType, 'image/jpeg');

      final jpegFmt = DoctorService.detectAllowedImageFormat(jpegBytes, 'photo.jpeg');
      expect(jpegFmt.mimeType, 'image/jpeg');
      expect(jpegFmt.ext, 'jpeg');

      final pngFmt = DoctorService.detectAllowedImageFormat(pngBytes, 'photo.png');
      expect(pngFmt.mimeType, 'image/png');
      expect(pngFmt.ext, 'png');

      expect(
        () => DoctorService.detectAllowedImageFormat(badBytes, 'photo.gif'),
        throwsA(predicate((e) => e.toString().contains('Only JPG, JPEG and PNG image files are supported.'))),
      );
    });

    test('DoctorAvatarWidget.invalidateCache increments cacheVersion', () {
      final before = DoctorAvatarWidget.cacheVersion.value;
      DoctorAvatarWidget.invalidateCache(newPhotoUrl: '/api/v1/doctors/photo/file/doc-1.jpg');
      expect(DoctorAvatarWidget.cacheVersion.value, before + 1);
    });
  });

  group('Credentials bottom sheet cleanup', () {
    testWidgets('shows only Medical License, Government ID, Affiliation Letter and no Request Update', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ProfessionalCredentialsScreen(
            deaLicense: 'MD - 2586',
            educationCredits: 'State Board',
          ),
        ),
      );
      await tester.pump();

      final uploadBtn = find.byKey(const Key('upload_document_btn'));
      await tester.ensureVisible(uploadBtn);
      await tester.pumpAndSettle();
      await tester.tap(uploadBtn);
      await tester.pumpAndSettle();

      expect(find.text('Update Clinical Credentials'), findsOneWidget);
      expect(find.text('Request License / Council Update'), findsNothing);

      // Open the document type dropdown
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();

      expect(find.text('Medical License'), findsWidgets);
      expect(find.text('Government ID'), findsWidgets);
      expect(find.text('Affiliation Letter'), findsWidgets);
      expect(find.text('Degree Certificate'), findsNothing);
      expect(find.text('Board Certificate'), findsNothing);
    });
  });

  group('Dashboard dynamic greeting & pull-to-refresh', () {
    test('resolveGreeting covers all 4 local time periods', () {
      expect(DoctorDashboardScreen.resolveGreeting(DateTime(2026, 12, 18, 5, 0)), 'Good Morning');
      expect(DoctorDashboardScreen.resolveGreeting(DateTime(2026, 12, 18, 11, 59)), 'Good Morning');
      expect(DoctorDashboardScreen.resolveGreeting(DateTime(2026, 12, 18, 12, 0)), 'Good Afternoon');
      expect(DoctorDashboardScreen.resolveGreeting(DateTime(2026, 12, 18, 16, 59)), 'Good Afternoon');
      expect(DoctorDashboardScreen.resolveGreeting(DateTime(2026, 12, 18, 17, 0)), 'Good Evening');
      expect(DoctorDashboardScreen.resolveGreeting(DateTime(2026, 12, 18, 20, 59)), 'Good Evening');
      expect(DoctorDashboardScreen.resolveGreeting(DateTime(2026, 12, 18, 21, 0)), 'Good Night');
      expect(DoctorDashboardScreen.resolveGreeting(DateTime(2026, 12, 18, 4, 59)), 'Good Night');
    });

    testWidgets('DoctorDashboardScreen renders injected clock greeting and RefreshIndicator', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: DoctorDashboardScreen(
            clock: () => DateTime(2026, 12, 18, 18, 30),
          ),
        ),
      );
      await tester.pump();
      expect(find.textContaining('Good Evening, Dr.'), findsOneWidget);
      expect(find.byType(RefreshIndicator), findsOneWidget);
    });
  });

  group('Schedule default today date, Upcoming Dates placement & pull-to-refresh', () {
    testWidgets('defaults to Today, places Upcoming Dates below Sync with Hospital EHR, and has RefreshIndicator', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: AppointmentsOverviewScreen()));
      await tester.pump();

      expect(find.textContaining('Today • '), findsOneWidget);
      expect(find.text('All Upcoming Dates'), findsNothing);
      expect(find.byType(RefreshIndicator), findsOneWidget);

      final syncFinder = find.text('Sync with Hospital EHR');
      final upcomingBtnFinder = find.byKey(const Key('schedule_upcoming_dates_btn'));
      expect(syncFinder, findsOneWidget);
      expect(upcomingBtnFinder, findsOneWidget);

      final syncDy = tester.getTopLeft(syncFinder).dy;
      final upcomingDy = tester.getTopLeft(upcomingBtnFinder).dy;
      expect(upcomingDy, greaterThan(syncDy));

      await tester.ensureVisible(upcomingBtnFinder);
      await tester.pump();
      await tester.tap(upcomingBtnFinder);
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('All Upcoming Dates'), findsOneWidget);
      expect(find.text("Back to Today's Appointments"), findsOneWidget);
    });
  });

  group('Responsive UI & Credentials widgets', () {
    for (final width in [360.0, 393.0, 412.0]) {
      testWidgets('ProfessionalCredentialsScreen renders cleanly at ${width}dp without specialty in Certifications', (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          const MaterialApp(
            home: ProfessionalCredentialsScreen(
              deaLicense: 'MD - 2586',
              educationCredits: 'State Board',
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Professional Credentials'), findsOneWidget);
        expect(find.text('MD - 2586'), findsOneWidget);
        expect(find.text('State Board'), findsOneWidget);
        expect(find.text('None recorded'), findsOneWidget);
        expect(find.byKey(const Key('upload_document_btn')), findsOneWidget);
      });

      testWidgets('DoctorProfileScreen renders at ${width}dp without hardcoded State Medical Board', (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          const MaterialApp(
            home: DoctorProfileScreen(
              doctorName: 'Dr. Victor Van Doom',
              specialty: 'Orthopedics',
              licenseNumber: 'MD - 2586',
              hospitalName: 'Metro General Hospital',
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Dr. Victor Van Doom'), findsOneWidget);
        expect(find.text('Metro General Hospital'), findsWidgets);
        expect(find.text('State Medical Board'), findsNothing);
      });
    }
  });
}
