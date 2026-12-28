import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/features/medical_records/ocr_content_formatter.dart';

void main() {
  group('OcrContentFormatter full parity (Medical, Vision & Dental)', () {
    test('parses Medical medication JSON (including drugName), lab JSON, document info, vitals, notes, and drops redundant counts', () {
      final parsed = OcrContentFormatter.parseFields([
        {'fieldName': 'documentType', 'fieldValue': 'CLINICAL_CONSULTATION'},
        {'fieldName': 'clinicName', 'fieldValue': 'Metro General Hospital'},
        {'fieldName': 'attendingDoctor', 'fieldValue': 'Dr. Victor Van Doom'},
        {'fieldName': 'documentedDiagnosis', 'fieldValue': 'Essential Hypertension'},
        {'fieldName': 'bloodPressure', 'fieldValue': '138/86 mmHg'},
        {'fieldName': 'heartRate', 'fieldValue': '74 bpm'},
        {
          'fieldName': 'medications',
          'fieldValue': jsonEncode([
            {'drugName': 'Lisinopril', 'strength': '20 mg', 'route': 'Oral', 'frequency': 'Once daily'},
            {'name': 'Amlodipine', 'strength': '5 mg', 'dose': '5 mg', 'route': 'Oral', 'frequency': 'Daily'},
          ]),
        },
        {'fieldName': 'medicationsCount', 'fieldValue': '2'},
        {
          'fieldName': 'laboratoryInvestigations',
          'fieldValue': jsonEncode([
            {'test': 'Creatinine', 'value': '0.92', 'unit': 'mg/dL'},
            {'test': 'eGFR', 'value': '>90', 'unit': 'mL/min'},
          ]),
        },
        {'fieldName': 'summaryText', 'fieldValue': 'Patient tolerating therapy well.'},
        {'fieldName': 'personalNotes', 'fieldValue': 'No dizziness reported.'},
        {'fieldName': 'advisedInvestigations', 'fieldValue': 'Repeat BMP in 4 weeks.'},
        {
          'fieldName': 'additionalFields',
          'fieldValue': [
            {'label': 'customHospitalCode', 'value': 'MGH-2026'},
          ],
        },
        // Internal technical keys MUST be filtered out
        {'fieldName': 'schemaVersion', 'fieldValue': 'careid.ocr.v2'},
        {'fieldName': 'source', 'fieldValue': 'PATIENT_OCR_CONFIRMED'},
        {'fieldName': 'verifiedByClinician', 'fieldValue': 'false'},
        {'fieldName': 'ocrJobId', 'fieldValue': 'job-123'},
        {'fieldName': 'confidence', 'fieldValue': '0.95'},
      ]);

      expect(parsed.documentInfo.map((e) => e.value), containsAll(['Clinical Consultation', 'Metro General Hospital', 'Dr. Victor Van Doom']));
      expect(parsed.diagnosisAndAssessment.single.value, 'Essential Hypertension');
      expect(parsed.vitalSigns.length, 2);
      expect(parsed.medications.map((m) => m.name), ['Lisinopril', 'Amlodipine']);
      expect(parsed.labResults.map((l) => l.test), ['Creatinine', 'eGFR']);
      expect(parsed.clinicalNotes, containsAll(['Patient tolerating therapy well.', 'No dizziness reported.']));
      expect(parsed.treatmentAndFollowUp.single.value, 'Repeat BMP in 4 weeks.');
      expect(parsed.otherFields.any((e) => e.label == 'Custom Hospital Code' && e.value == 'MGH-2026'), isTrue);
      expect(parsed.otherFields.any((e) => e.label.toLowerCase().contains('schema')), isFalse);
      expect(parsed.otherFields.any((e) => e.label.toLowerCase().contains('verified')), isFalse);
      expect(parsed.otherFields.any((e) => e.label.toLowerCase().contains('ocrjob')), isFalse);
      expect(parsed.otherFields.any((e) => e.label.toLowerCase().contains('medications listed')), isFalse);
    });

    test('parses Vision flat Patient App keys and nested OD/OS JSON', () {
      final parsed = OcrContentFormatter.parseFields([
        {'fieldName': 'clinicOrOptometrist', 'fieldValue': 'ClearView Eye Clinic'},
        {'fieldName': 'rightEyeSphere', 'fieldValue': '-1.25'},
        {'fieldName': 'rightEyeCylinder', 'fieldValue': '-0.50'},
        {'fieldName': 'rightEyeAxis', 'fieldValue': '90'},
        {'fieldName': 'leftEyeSphere', 'fieldValue': '-0.75'},
        {'fieldName': 'leftEyeCylinder', 'fieldValue': '-0.25'},
        {'fieldName': 'leftEyeAxis', 'fieldValue': '85'},
        {'fieldName': 'addPower', 'fieldValue': '+1.50'},
        {'fieldName': 'pupillaryDistance', 'fieldValue': '62 mm'},
        {'fieldName': 'visualAcuity', 'fieldValue': '20/20'},
        {'fieldName': 'eyePressure', 'fieldValue': '15 mmHg'},
      ]);

      expect(parsed.documentInfo.single.label, 'Clinic / Optometrist');
      expect(parsed.rightEyeOd.length, 3);
      expect(parsed.leftEyeOs.length, 3);
      expect(parsed.refractionDetails.length, 2);
      expect(parsed.visualAcuity.single.value, '20/20');
      expect(parsed.eyePressure.single.value, '15 mmHg');
    });

    test('parses Dental dentistName, procedureOrTooth, toothNumbers, and chart arrays', () {
      final parsed = OcrContentFormatter.parseFields([
        {'fieldName': 'dentistName', 'fieldValue': 'Dr. Patel'},
        {'fieldName': 'procedureOrTooth', 'fieldValue': 'Tooth 16 — Composite Restoration'},
        {'fieldName': 'toothNumbers', 'fieldValue': '16, 36'},
        {
          'fieldName': 'dentalChart',
          'fieldValue': jsonEncode([
            {'toothNumber': '16', 'condition': 'Caries', 'treatment': 'Composite filling'},
          ]),
        },
      ]);

      expect(parsed.documentInfo.single.label, 'Attending Dentist');
      expect(parsed.toothFindings.length, 3);
      expect(parsed.toothFindings.last.toothLabel, 'Tooth 16');
    });

    test('parseFromSources extracts confirmed JSON from clinicalNotes and rawOcrText when extractedFields is empty', () {
      final parsedFromNotes = OcrContentFormatter.parseFromSources(
        rawClinicalNotes: jsonEncode({
          'source': 'PATIENT_OCR_CONFIRMED',
          'schemaVersion': 'careid.ocr.v1',
          'documentedDiagnosis': 'Acute Bronchitis',
          'clinicName': 'City Care Clinic',
          'laboratoryInvestigations': [
            {'test': 'CRP', 'value': '12', 'unit': 'mg/L'},
          ],
          'advisedInvestigations': ['Chest X-ray if persistent'],
        }),
      );

      expect(parsedFromNotes.diagnosisAndAssessment.single.value, 'Acute Bronchitis');
      expect(parsedFromNotes.documentInfo.single.value, 'City Care Clinic');
      expect(parsedFromNotes.labResults.single.test, 'CRP');
      expect(parsedFromNotes.treatmentAndFollowUp.single.value, 'Chest X-ray if persistent');
      expect(parsedFromNotes.otherFields, isEmpty);

      final parsedFromRaw = OcrContentFormatter.parseFromSources(
        rawOcrText: jsonEncode({
          'rightEyeSphere': '-2.00',
          'leftEyeSphere': '-1.75',
        }),
      );
      expect(parsedFromRaw.rightEyeOd.single.value, '-2.00');
      expect(parsedFromRaw.leftEyeOs.single.value, '-1.75');
    });

    test('never leaks malformed JSON syntax in normal structured view', () {
      final parsed = OcrContentFormatter.parseFields([
        {'fieldName': 'brokenPayload', 'fieldValue': '{"toothNumber":"16'},
      ]);
      expect(parsed.otherFields.single.value, contains('Original OCR Text'));
      expect(parsed.otherFields.single.value.contains('{"'), isFalse);
    });

    for (final width in [360.0, 393.0, 412.0]) {
      testWidgets('renders Medical, Vision & Dental cleanly without overflow at ${width.toInt()}dp', (tester) async {
        final content = OcrContentFormatter.parseFromSources(
          rawClinicalNotes: jsonEncode({
            'source': 'PATIENT_OCR_CONFIRMED',
            'clinicOrOptometrist': 'CareID Multi-Specialty',
            'rightEyeSphere': '-1.25',
            'leftEyeSphere': '-0.75',
            'dentalChart': [
              {'toothNumber': '16', 'condition': 'Caries', 'treatment': 'Composite'},
            ],
            'medications': [
              {'drugName': 'Amoxicillin', 'strength': '500 mg', 'frequency': 'TID'},
            ],
            'laboratoryInvestigations': [
              {'test': 'Total Cholesterol', 'value': '218', 'unit': 'mg/dL'},
            ],
          }),
        );

        await tester.binding.setSurfaceSize(Size(width, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: StructuredOcrContentView(content: content),
              ),
            ),
          ),
        );

        expect(find.text('Right Eye (OD)'), findsOneWidget);
        expect(find.text('Left Eye (OS)'), findsOneWidget);
        expect(find.text('Dental Chart / Tooth-wise Findings'), findsOneWidget);
        expect(find.text('Medications'), findsOneWidget);
        expect(find.text('Laboratory & Diagnostic Results'), findsOneWidget);
        expect(find.textContaining('{"'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
