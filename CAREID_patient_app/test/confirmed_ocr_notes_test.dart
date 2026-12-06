import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/records/data/confirmed_ocr_notes.dart';
import 'package:care_id_patient_app/features/records/data/ocr_document_fields.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/review_health_record_page.dart';
import 'package:care_id_patient_app/features/records/presentation/widgets/structured_clinical_notes_view.dart';

void main() {
  group('confirmedOcrNotes & StructuredClinicalNotesView round-trip', () {
    test('preserves prescription with multiple medications as structured JSON', () {
      final input = <String, dynamic>{
        'title': 'Edited Dental Rx',
        'documentType': 'Prescription',
        'documentDate': '2026-12-05',
        'patientName': 'Alex Synth',
        'attendingDoctor': 'Dr. Richard Malouf',
        'facilityName': 'Magic Smiles Dental',
        'clinicalNotes': 'Take with food.',
        'medications': [
          {'name': 'Amoxicillin', 'dosage': '500mg', 'frequency': 'TID', 'duration': '7 days'},
          {'name': 'Ibuprofen', 'dosage': '400mg', 'frequency': 'PRN'},
        ],
        'additionalFields': [
          {'label': 'Rx Number', 'value': 'RX-99421'},
        ],
        'customClinicTag': 'Dental-Outpatient',
        'fileBytes': [1, 2, 3],
        'ocrJobId': 'job-123',
      };

      final encoded = confirmedOcrNotes(input);
      expect(encoded.contains('Document field:'), isFalse);

      final decoded = jsonDecode(encoded) as Map<String, dynamic>;
      expect(decoded['schemaVersion'], 'careid.ocr.v1');
      expect(decoded['source'], 'PATIENT_OCR_CONFIRMED');
      expect(decoded['verifiedByClinician'], isFalse);
      expect(decoded['title'], 'Edited Dental Rx');
      expect((decoded['medications'] as List).length, 2);
      expect(decoded['customClinicTag'], 'Dental-Outpatient');
      expect(decoded.containsKey('fileBytes'), isFalse);
      expect(decoded.containsKey('ocrJobId'), isFalse);
    });

    test('ocrAdditionalDocumentFields ignores nested wrapper keys like data and meta', () {
      final fields = ocrAdditionalDocumentFields({
        'title': 'Lab Report',
        'data': {'title': 'Should Not Leak'},
        'meta': {'timestamp': '2026-12-05'},
        'extractedFields': {'fastingStatus': '12 hours'},
      });

      expect(fields.any((f) => f['label']!.toLowerCase().contains('data')), isFalse);
      expect(fields.any((f) => f['label']!.toLowerCase().contains('meta')), isFalse);
      expect(fields, hasLength(1));
      expect(fields.first, {'label': 'fastingStatus', 'value': '12 hours'});
    });

    testWidgets('renders patient-confirmed OCR JSON cleanly and never raw JSON or Document field:', (tester) async {
      final encoded = confirmedOcrNotes({
        'title': 'Comprehensive Metabolic Panel',
        'documentType': 'Lab Report',
        'laboratoryInvestigations': [
          {'testName': 'Hemoglobin A1C', 'value': '5.7', 'unit': '%', 'referenceRange': '4.0 - 5.6'},
          {'testName': 'Fasting Glucose', 'value': '94', 'unit': 'mg/dL'},
        ],
        'clinicalNotes': 'Repeat in 6 months.',
        'additionalFields': [
          {'label': 'Lab Accession', 'value': 'ACC-4410'},
        ],
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StructuredClinicalNotesView(rawText: encoded),
            ),
          ),
        ),
      );

      expect(find.textContaining('Document field:'), findsNothing);
      expect(find.textContaining('schemaVersion'), findsNothing);
      expect(find.text('Patient-reviewed OCR extraction (unverified by clinician)'), findsOneWidget);
      expect(find.text('Lab results'), findsOneWidget);
      expect(find.textContaining('Hemoglobin A1C'), findsOneWidget);
      expect(find.textContaining('Fasting Glucose'), findsOneWidget);
      expect(find.text('Repeat in 6 months.'), findsOneWidget);
      expect(find.text('ACC-4410'), findsOneWidget);
    });

    testWidgets('renders legacy Document field: records human-readably without affecting plain text', (tester) async {
      const legacy = 'Document field: label: Rx Number; value: RX-100\n'
          'Documented medicine: name: Amoxicillin; dosage: 250mg\n'
          'Clinical notes: Take after meals.';

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StructuredClinicalNotesView(rawText: legacy),
            ),
          ),
        ),
      );

      expect(find.textContaining('Document field:'), findsNothing);
      expect(find.text('Prescription medicines'), findsOneWidget);
      expect(find.textContaining('Amoxicillin'), findsOneWidget);
      expect(find.text('RX-100'), findsOneWidget);
      expect(find.text('Take after meals.'), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: StructuredClinicalNotesView(rawText: 'Annual checkup normal.'),
          ),
        ),
      );
      expect(find.text('Annual checkup normal.'), findsOneWidget);
      expect(find.text('Patient-reviewed OCR extraction (unverified by clinician)'), findsNothing);
    });

    testWidgets('ReviewHealthRecordPage persists edited title and medication into route arguments', (tester) async {
      Map<String, dynamic>? forwardedArgs;

      await tester.pumpWidget(
        MaterialApp(
          onGenerateRoute: (settings) {
            if (settings.name == '/choose-record-category') {
              forwardedArgs = settings.arguments as Map<String, dynamic>?;
              return MaterialPageRoute(builder: (_) => const Scaffold(body: Text('Destination')));
            }
            return MaterialPageRoute(
              builder: (_) => ReviewHealthRecordPage(
                initialData: {
                  'title': 'Original Rx',
                  'documentType': 'Prescription',
                  'category': 'GENERAL_MEDICAL',
                  'clinicalNotes': 'Take daily',
                  'medications': [
                    {'name': 'Amoxicillin', 'dosage': '250mg'},
                  ],
                },
              ),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      final editBtn = find.text('Edit extracted details');
      await tester.ensureVisible(editBtn);
      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, 'Original Rx'), 'Edited Rx Title');
      await tester.enterText(find.widgetWithText(TextField, '250mg'), '500mg');
      await tester.tap(find.text('Apply edits'));
      await tester.pumpAndSettle();

      expect(find.text('Edited Rx Title'), findsOneWidget);

      final proceedBtn = find.text('Choose Record Category & Save');
      await tester.ensureVisible(proceedBtn);
      await tester.tap(proceedBtn);
      await tester.pumpAndSettle();

      expect(forwardedArgs, isNotNull);
      expect(forwardedArgs!['title'], 'Edited Rx Title');
      expect((forwardedArgs!['medications'] as List).first['dosage'], '500mg');
    });
  });
}
