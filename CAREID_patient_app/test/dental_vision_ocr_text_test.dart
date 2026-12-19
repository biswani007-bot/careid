import 'dart:convert';

import 'package:care_id_patient_app/features/records/presentation/models/record_detail_data.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/dental_record_detail_page.dart';
import 'package:care_id_patient_app/features/records/presentation/utils/ocr_document_formatter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('OcrDocumentFormatter & Dental/Vision OCR Detail Rendering', () {
    testWidgets('renders Dental OCR confirmed payload cleanly without raw JSON', (tester) async {
      final dentalJson = jsonEncode({
        'schemaVersion': 'careid.ocr.v1',
        'source': 'PATIENT_OCR_CONFIRMED',
        'verifiedByClinician': false,
        'title': 'Clinical Dental Record',
        'documentType': 'Lab Report',
        'documentDate': '2026-12-17',
        'attendingDoctor': 'Dr. Maya Lin, DDS',
        'facilityName': 'Alliance Dental Care',
        'clinicalNotes':
            'Patient presented for routine 6-month comprehensive dental examination. Findings include active occlusal caries on tooth #3 and superficial occlusal pit staining on tooth #30.',
        'additionalFields': [
          {'label': 'procedureOrTooth', 'value': 'Tooth #3, Tooth #30'},
        ],
      });

      final record = RecordDetailData.fromBackendJson({
        'id': 'dca22d7d-1516-4f8c-a783-bad71c38b4da',
        'title': 'Clinical Dental Record',
        'category': 'DENTAL',
        'subCategory': 'Lab Report',
        'sourceType': 'Uploaded via OCR',
        'clinicalNotes': dentalJson,
        'ocrStatus': 'COMPLETED',
        'recipientType': 'SELF',
        'encounters': [
          {
            'facilityName': 'Alliance Dental Care',
            'encounterDate': '2026-12-17T12:00:00.000Z',
            'providerName': 'Dr. Maya Lin, DDS',
          },
        ],
      });

      expect(record.ocrText, isNotNull);
      expect(record.ocrText, isNot(contains('{')));
      expect(record.ocrText, isNot(contains('schemaVersion')));
      expect(record.ocrText, contains('Tooth #3, Tooth #30'));

      await tester.pumpWidget(
        MaterialApp(
          home: DentalRecordDetailPage(recordData: record),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('extracted_document_text_card')), findsOneWidget);
      expect(find.text('Extracted Document Information'), findsOneWidget);
      expect(find.text('Patient Information'), findsOneWidget);
      expect(find.text('Dental Examination'), findsOneWidget);
      expect(find.text('Tooth Numbers / Procedure: Tooth #3, Tooth #30'), findsOneWidget);
      expect(find.textContaining('active occlusal caries on tooth #3'), findsOneWidget);
      expect(find.text('OCR text is not available for this document.'), findsNothing);
    });

    testWidgets('renders Vision OCR confirmed payload with exact optical measurements', (tester) async {
      final visionJson = jsonEncode({
        'schemaVersion': 'careid.ocr.v1',
        'source': 'PATIENT_OCR_CONFIRMED',
        'verifiedByClinician': false,
        'title': 'Clinical Optometric Record',
        'documentType': 'Lab Report',
        'documentDate': '2026-12-18',
        'attendingDoctor': 'Dr. Samantha Reed, OD',
        'facilityName': 'Alliance Eye & Vision Care',
        'clinicalNotes':
            'OD (Right Eye): SPH -1.25 | CYL -0.50 | AXIS 095\nOS (Left Eye): SPH -1.50 | CYL -0.75 | AXIS 085\nADD: +1.25\nPD: 64 mm (Distance) / 61 mm (Near)\nPRISM: None\n\nPatient presents for an annual comprehensive eye and vision examination.',
      });

      final record = RecordDetailData.fromBackendJson({
        'id': 'c212e0c6-1ac8-4bf0-9d32-168f51214071',
        'title': 'Clinical Optometric Record',
        'category': 'VISION',
        'subCategory': 'Lab Report',
        'sourceType': 'Uploaded via OCR',
        'clinicalNotes': visionJson,
        'ocrStatus': 'COMPLETED',
        'recipientType': 'FAMILY_MEMBER',
        'familyMemberId': '0dc42660-9573-48d1-81dc-ffa4f29c47c7',
        'clinicalSubjectName': 'Dependent Subject',
        'encounters': [
          {
            'facilityName': 'Alliance Eye & Vision Care',
            'encounterDate': '2026-12-18T12:00:00.000Z',
            'providerName': 'Dr. Samantha Reed, OD',
          },
        ],
      });

      expect(record.recipientType, 'FAMILY_MEMBER');
      expect(record.familyMemberId, '0dc42660-9573-48d1-81dc-ffa4f29c47c7');
      expect(record.ocrText, contains('OD (Right Eye): SPH -1.25 | CYL -0.50 | AXIS 095'));
      expect(record.ocrText, contains('PD: 64 mm (Distance) / 61 mm (Near)'));

      await tester.pumpWidget(
        MaterialApp(
          home: DentalRecordDetailPage(recordData: record),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Extracted Document Information'), findsOneWidget);
      expect(find.text('Clinical Findings'), findsOneWidget);
      expect(find.text('OD (Right Eye): SPH -1.25 | CYL -0.50 | AXIS 095'), findsOneWidget);
      expect(find.text('OS (Left Eye): SPH -1.50 | CYL -0.75 | AXIS 085'), findsOneWidget);
      expect(find.text('PD: 64 mm (Distance) / 61 mm (Near)'), findsOneWidget);
      expect(find.text('OCR text is not available for this document.'), findsNothing);
    });

    test('converts structured JSON in ocrText into readable sections without altering values', () {
      final rawJson = jsonEncode({
        'title': 'Optical Prescription',
        'documentDate': '2026-12-18',
        'clinicOrOptometrist': 'Alliance Eye & Vision Care',
        'prescribingDoctor': 'Dr. Samantha Reed, OD',
        'rightEyeSphere': '-1.25',
        'rightEyeCylinder': '-0.50',
        'rightEyeAxis': '095',
        'leftEyeSphere': '-1.50',
        'leftEyeCylinder': '-0.75',
        'leftEyeAxis': '085',
        'addPower': '+1.25',
        'pupillaryDistance': '64 mm',
        'prism': 'None',
      });

      final formatted = OcrDocumentFormatter.formatForDisplay(
        rawOcrText: rawJson,
        category: 'Vision',
      );

      expect(formatted, isNotNull);
      expect(formatted, isNot(contains('{')));
      expect(formatted, isNot(contains('rightEyeSphere')));
      expect(formatted, contains('Right Eye (OD)'));
      expect(formatted, contains('Sphere (SPH): -1.25 | Cylinder (CYL): -0.50 | Axis: 095'));
      expect(formatted, contains('Left Eye (OS)'));
      expect(formatted, contains('Add Power: +1.25'));
      expect(formatted, contains('Pupillary Distance: 64 mm'));
    });

    testWidgets('shows empty state for manual vault notes, null, malformed JSON, and FAILED OCR', (tester) async {
      final manualRecord = RecordDetailData.fromBackendJson({
        'id': 'rec-manual',
        'title': 'Vision Upload',
        'category': 'VISION',
        'clinicalNotes': 'Uploaded securely via CareID Vault',
      });
      expect(manualRecord.ocrText, isNull);

      final failedRecord = RecordDetailData.fromBackendJson({
        'id': 'rec-failed',
        'title': 'Dental Upload',
        'category': 'DENTAL',
        'ocrStatus': 'FAILED',
        'clinicalNotes': jsonEncode({
          'source': 'PATIENT_OCR_CONFIRMED',
          'clinicalNotes': 'Should not show when FAILED',
        }),
      });
      expect(failedRecord.ocrText, isNull);

      expect(
        OcrDocumentFormatter.formatForDisplay(rawOcrText: '{"broken": '),
        isNull,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: DentalRecordDetailPage(recordData: failedRecord),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('OCR text is not available for this document.'), findsOneWidget);
    });

    testWidgets('renders long OCR documents without overflow at 360dp, 393dp, and 412dp', (tester) async {
      final longNotes = List.generate(
        30,
        (i) => 'Line ${i + 1}: Comprehensive clinical observation and measurement value ${i + 10} mm.',
      ).join('\n');

      final longRecord = RecordDetailData.fromBackendJson({
        'id': 'rec-long',
        'title': 'Long Clinical Dental Record',
        'category': 'DENTAL',
        'clinicalNotes': jsonEncode({
          'schemaVersion': 'careid.ocr.v1',
          'source': 'PATIENT_OCR_CONFIRMED',
          'title': 'Long Clinical Dental Record',
          'documentDate': '2026-12-17',
          'facilityName': 'Alliance Dental Care',
          'clinicalNotes': longNotes,
        }),
        'ocrStatus': 'COMPLETED',
      });

      for (final width in [360.0, 393.0, 412.0]) {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        await tester.pumpWidget(
          MaterialApp(
            home: DentalRecordDetailPage(recordData: longRecord),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull, reason: 'No overflow at ${width}dp');
        expect(find.byKey(const Key('extracted_document_text_card')), findsOneWidget);
      }
    });
  });
}
