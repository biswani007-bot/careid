import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/data/models/clinical_models.dart';
import 'package:careid_doctor/data/services/careid_api_services.dart';
import 'package:careid_doctor/features/patients/patient_profile_screen.dart';

void main() {
  group('PatientProfileScreen.classifyRecordCategory', () {
    test('classifies Medical variants accurately without dropping valid types', () {
      expect(
        PatientProfileScreen.classifyRecordCategory({
          'category': 'GENERAL_MEDICAL',
          'subCategory': 'CLINICAL_REPORT',
          'sourceType': 'Uploaded by Patient',
        }),
        'medical',
      );
      expect(
        PatientProfileScreen.classifyRecordCategory({
          'category': 'LAB_REPORT',
          'attachments': [
            {'category': 'LAB_RESULT'},
          ],
        }),
        'medical',
      );
      expect(
        PatientProfileScreen.classifyRecordCategory({
          'category': 'CLINICAL_REPORT',
        }),
        'medical',
      );
      expect(
        PatientProfileScreen.classifyRecordCategory({
          'category': 'IMAGING_RECORD',
        }),
        'medical',
      );
      expect(
        PatientProfileScreen.classifyRecordCategory({
          'sourceType': 'DOCTOR_CONSULTATION',
        }),
        'medical',
      );
      expect(
        PatientProfileScreen.classifyRecordCategory({
          'encounters': [
            {'encounterType': 'SURGICAL_HISTORY'},
          ],
        }),
        'medical',
      );
    });

    test('classifies Dental records and attachments without shifting them to Medical', () {
      expect(
        PatientProfileScreen.classifyRecordCategory({
          'category': 'DENTAL',
          'subCategory': 'DENTAL_LAB_REPORT',
        }),
        'dental',
      );
      expect(
        PatientProfileScreen.classifyRecordCategory({
          'category': 'DENTAL',
          'subCategory': 'PRESCRIPTION',
        }),
        'dental',
      );
      expect(
        PatientProfileScreen.classifyRecordCategory({
          'attachments': [
            {'category': 'DENTAL_XRAY'},
          ],
        }),
        'dental',
      );
      expect(
        PatientProfileScreen.classifyRecordCategory({
          'encounters': [
            {'encounterType': 'DENTAL_PRESCRIPTION'},
          ],
        }),
        'dental',
      );
    });

    test('classifies Vision records and attachments accurately', () {
      expect(
        PatientProfileScreen.classifyRecordCategory({
          'category': 'VISION',
          'subCategory': 'VISION_LAB_REPORT',
        }),
        'vision',
      );
      expect(
        PatientProfileScreen.classifyRecordCategory({
          'attachments': [
            {'category': 'OPTICAL_PRESCRIPTION'},
          ],
        }),
        'vision',
      );
      expect(
        PatientProfileScreen.classifyRecordCategory({
          'attachments': [
            {'category': 'EYE_TEST_REPORT'},
          ],
        }),
        'vision',
      );
    });

    test('excludes Insurance and Pet records from Medical/Vision/Dental', () {
      expect(
        PatientProfileScreen.classifyRecordCategory({'category': 'INSURANCE'}),
        'other',
      );
      expect(
        PatientProfileScreen.classifyRecordCategory({'category': 'PET'}),
        'other',
      );
    });
  });

  group('DoctorService.parsePaginatedRecordsResponse', () {
    test('extracts items and hasNextPage from paginated response meta', () {
      final page1 = DoctorService.parsePaginatedRecordsResponse({
        'data': [
          {'id': 'r1', 'category': 'GENERAL_MEDICAL'},
          {'id': 'r2', 'category': 'DENTAL'},
        ],
        'meta': {
          'totalItems': 30,
          'page': 1,
          'limit': 20,
          'totalPages': 2,
          'hasNextPage': true,
        },
      });
      expect((page1['items'] as List).length, 2);
      expect(page1['hasNextPage'], isTrue);

      final page2 = DoctorService.parsePaginatedRecordsResponse({
        'data': [
          {'id': 'r3', 'category': 'VISION'},
        ],
        'meta': {
          'totalItems': 30,
          'page': 2,
          'limit': 20,
          'totalPages': 2,
          'hasNextPage': false,
        },
      });
      expect((page2['items'] as List).length, 1);
      expect(page2['hasNextPage'], isFalse);
    });
  });

  for (final widthDp in [360.0, 393.0, 412.0]) {
    testWidgets(
      'Records tab renders empty state cleanly without overflow at ${widthDp.toInt()}dp',
      (tester) async {
        tester.view.physicalSize = Size(widthDp * 2, 1800);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final patient = Patient(
          id: 'p-figma-records-test',
          name: 'Test Patient',
          age: 34,
          gender: 'Female',
          bloodGroup: 'O_POSITIVE',
          careId: 'CID-1001',
          queueStatus: 'waiting',
          scheduledTime: '10:00 AM',
          primaryComplaint: 'Routine Checkup',
        );

        await tester.pumpWidget(
          MaterialApp(home: PatientProfileScreen(patientArg: patient)),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Records'));
        await tester.pumpAndSettle();

        expect(
          find.text('No medical records recorded for this patient.'),
          findsOneWidget,
        );
        final rect = tester.getRect(
          find.text('No medical records recorded for this patient.'),
        );
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(widthDp));
      },
    );
  }
}
