import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:care_id_patient_app/features/records/presentation/widgets/structured_clinical_notes_view.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: child,
      ),
    ),
  );
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('StructuredClinicalNotesView', () {
    testWidgets('renders prescription JSON with medicines array', (tester) async {
      final payload = jsonEncode({
        'medicines': [
          {
            'name': 'Amoxicillin',
            'dosage': '500mg',
            'frequency': 'TID',
            'duration': '5 days',
          },
          {
            'drugName': 'Paracetamol',
            'dosage': '650mg',
            'frequency': 'PRN',
          },
        ],
        'recommendations': ['Take after meals'],
      });

      await tester.pumpWidget(_wrap(StructuredClinicalNotesView(rawText: payload)));
      await tester.pumpAndSettle();

      expect(find.text('Prescription medicines'), findsOneWidget);
      expect(find.text('Amoxicillin (500mg • TID • 5 days)'), findsOneWidget);
      expect(find.text('Paracetamol (650mg • PRN)'), findsOneWidget);
      expect(find.text('Recommendations'), findsOneWidget);
      expect(find.text('Take after meals'), findsOneWidget);
    });

    testWidgets('renders lab report JSON with results array', (tester) async {
      final payload = jsonEncode({
        'results': [
          {
            'testName': 'Hemoglobin',
            'value': '13.8',
            'unit': 'g/dL',
            'referenceRange': '13.0-17.0',
          },
          {
            'parameter': 'WBC Count',
            'result': '7200',
            'unit': '/uL',
          },
        ],
      });

      await tester.pumpWidget(_wrap(StructuredClinicalNotesView(rawText: payload)));
      await tester.pumpAndSettle();

      expect(find.text('Lab results'), findsOneWidget);
      expect(find.text('Hemoglobin: 13.8 g/dL (Ref: 13.0-17.0)'), findsOneWidget);
      expect(find.text('WBC Count: 7200 /uL'), findsOneWidget);
    });

    testWidgets('renders dental record JSON with dental fields', (tester) async {
      final payload = jsonEncode({
        'clinicalNotes': 'Composite restoration completed without complications.',
        'toothNumber': '36',
        'dentalProcedure': 'Class I Composite Filling',
        'oral_hygiene': 'Good',
        'advisedInvestigations': ['Periapical X-ray at 6 months'],
      });

      await tester.pumpWidget(_wrap(StructuredClinicalNotesView(rawText: payload)));
      await tester.pumpAndSettle();

      expect(find.text('Clinical notes'), findsOneWidget);
      expect(
        find.text('Composite restoration completed without complications.'),
        findsOneWidget,
      );
      expect(find.text('Recommendations'), findsOneWidget);
      expect(find.text('Periapical X-ray at 6 months'), findsOneWidget);
      expect(find.text('Additional details'), findsOneWidget);
      expect(find.text('Tooth Number'), findsOneWidget);
      expect(find.text('36'), findsOneWidget);
      expect(find.text('Dental Procedure'), findsOneWidget);
      expect(find.text('Class I Composite Filling'), findsOneWidget);
      expect(find.text('Oral hygiene'), findsOneWidget);
      expect(find.text('Good'), findsOneWidget);
    });

    testWidgets('renders additional dynamic fields from extractedFields and additionalFields', (tester) async {
      final payload = jsonEncode({
        'extractedFields': {
          'attendingDoctor': 'Dr. Meera Rao',
          'clinic_name': 'CareID Dental & Health',
        },
        'additionalFields': {
          'followUpWindow': '2 weeks',
          'insurancePreAuth': true,
        },
      });

      await tester.pumpWidget(_wrap(StructuredClinicalNotesView(rawText: payload)));
      await tester.pumpAndSettle();

      expect(find.text('Additional details'), findsOneWidget);
      expect(find.text('Attending Doctor'), findsOneWidget);
      expect(find.text('Dr. Meera Rao'), findsOneWidget);
      expect(find.text('Clinic name'), findsOneWidget);
      expect(find.text('CareID Dental & Health'), findsOneWidget);
      expect(find.text('Additional Fields'), findsOneWidget);
      expect(
        find.text('Follow Up Window: 2 weeks • Insurance Pre Auth: true'),
        findsOneWidget,
      );
    });

    testWidgets('falls back gracefully on malformed JSON without throwing', (tester) async {
      const malformed = '{"medicines": [{"name": "Ibuprofen"';

      await tester.pumpWidget(_wrap(const StructuredClinicalNotesView(rawText: malformed)));
      await tester.pumpAndSettle();

      expect(find.text(malformed), findsOneWidget);
      expect(find.text('Prescription medicines'), findsNothing);
      expect(find.text('Additional details'), findsNothing);
    });

    testWidgets('renders ordinary plain text trimmed', (tester) async {
      const plain = '  Patient reports mild headache for 2 days.  ';

      await tester.pumpWidget(_wrap(const StructuredClinicalNotesView(rawText: plain)));
      await tester.pumpAndSettle();

      expect(find.text('Patient reports mild headache for 2 days.'), findsOneWidget);
      expect(find.text('Clinical notes'), findsNothing);
      expect(find.text('Prescription medicines'), findsNothing);
      expect(find.text('Lab results'), findsNothing);
    });
  });
}
