import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/features/records/data/health_records_service.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/medical_records_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/upload_medical_record_page.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    HealthRecordsService.isTestMode = true;
    HealthRecordsService.instance.clearCache();
  });

  tearDown(() {
    HealthRecordsService.isTestMode = false;
  });

  testWidgets(
    '1-5 & 9-10. MedicalRecordsPage Add Record opens Upload Health Record directly without Add Medical Record modal, preserves SELF & Medical Record default, and back returns to MedicalRecordsPage',
    (tester) async {
      tester.view.physicalSize = const Size(600, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      int uploadRoutePushes = 0;
      Map<String, dynamic>? capturedArgs;

      await tester.pumpWidget(
        MaterialApp(
          home: const MedicalRecordsPage(),
          onGenerateRoute: (settings) {
            if (settings.name == AppRoutes.uploadMedicalRecord) {
              uploadRoutePushes++;
              capturedArgs = settings.arguments as Map<String, dynamic>?;
              return MaterialPageRoute(
                settings: settings,
                builder: (_) => const UploadMedicalRecordPage(),
              );
            }
            return null;
          },
        ),
      );
      await tester.pumpAndSettle();

      final fab = find.byKey(const Key('medical_records_fab'));
      expect(fab, findsOneWidget);

      await tester.tap(fab);
      await tester.pumpAndSettle();

      // Bottom sheet must NOT appear
      expect(find.text('Add Medical Record'), findsNothing);
      expect(find.text('Import Lab Report PDF'), findsNothing);
      expect(find.text('Scan / Upload Health Record'), findsNothing);

      // Upload Health Record opens directly with single push
      expect(uploadRoutePushes, equals(1));
      expect(find.byType(UploadMedicalRecordPage), findsOneWidget);
      expect(find.text('Upload Health Record'), findsOneWidget);

      // Medical Record selected by default & SELF ownership preserved
      expect(capturedArgs?['category'], equals('GENERAL_MEDICAL'));
      expect(capturedArgs?['recipientType'], equals('SELF'));
      expect(capturedArgs?.containsKey('familyMemberId'), isFalse);
      expect(capturedArgs?.containsKey('petId'), isFalse);

      // Subcategories Lab Report, Prescription, Immunization available
      expect(find.text('Lab Report'), findsWidgets);
      expect(find.text('Prescription'), findsWidgets);
      expect(find.text('Immunization'), findsWidgets);

      // Back navigation returns to MedicalRecordsPage
      Navigator.of(tester.element(find.byType(UploadMedicalRecordPage))).pop();
      await tester.pumpAndSettle();
      expect(find.byType(MedicalRecordsPage), findsOneWidget);
      expect(find.byType(UploadMedicalRecordPage), findsNothing);
    },
  );

  testWidgets(
    'Responsive layout of MedicalRecordsPage Add Record FAB at 360dp, 393dp, and 412dp',
    (tester) async {
      for (final width in [360.0, 393.0, 412.0]) {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('med_rec_$width'),
            home: const MedicalRecordsPage(),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final fab = find.byKey(const Key('medical_records_fab'));
        expect(fab, findsOneWidget);
        final rect = tester.getRect(fab);
        expect(rect.right, lessThanOrEqualTo(width));
      }
      tester.view.resetPhysicalSize();
    },
  );
}
