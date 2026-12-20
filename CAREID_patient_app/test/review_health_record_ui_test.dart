import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/review_health_record_page.dart';
import 'package:care_id_patient_app/features/records/presentation/widgets/formatted_clinical_text.dart';

void main() {
  group('formatVitalValue', () {
    test('avoids duplicate or conflicting unit suffixes', () {
      expect(formatVitalValue('120/78 mmHg', 'mmHg'), '120/78 mmHg');
      expect(formatVitalValue('72 bpm', 'BPM'), '72 bpm');
      expect(formatVitalValue('98.4 °F', '°C'), '98.4 °F');
      expect(formatVitalValue('16 breaths/min', '/min'), '16 breaths/min');
      expect(formatVitalValue('99% on room air', '%'), '99% on room air');
    });

    test('appends default unit when value has no unit', () {
      expect(formatVitalValue('120/78', 'mmHg'), '120/78 mmHg');
      expect(formatVitalValue('72', 'BPM'), '72 BPM');
      expect(formatVitalValue('37.0', '°C'), '37.0 °C');
      expect(formatVitalValue('16', '/min'), '16 /min');
      expect(formatVitalValue('99', '%'), '99 %');
    });
  });

  group('isRawTextFieldLabel', () {
    test('detects raw OCR text labels', () {
      expect(isRawTextFieldLabel('Raw Text'), isTrue);
      expect(isRawTextFieldLabel('raw_text'), isTrue);
      expect(isRawTextFieldLabel('Original Extracted Text'), isTrue);
      expect(isRawTextFieldLabel('OCR Text'), isTrue);
      expect(isRawTextFieldLabel('Member ID'), isFalse);
      expect(isRawTextFieldLabel('License Number'), isFalse);
    });
  });

  const longRawText = '''Patient Information
Name: Synthetic Patient A
DOB: 1990-05-12

Reason for Consultation
Routine follow-up for mild seasonal cough.

Clinical Observations & Vitals
BP 120/78 mmHg, HR 72 bpm, Temp 98.4 °F, RR 16 breaths/min, SpO2 99% on room air.

Assessment / Diagnosis
Mild upper respiratory irritation, resolving.

Summary Plan & Recommendations
1. Hydration and rest.
2. Return if fever develops.

Electronic Signature
Signed electronically by Dr. Synthetic Reviewer''';

  final syntheticDoc = <String, dynamic>{
    'title': 'Outpatient Consultation Summary',
    'documentType': 'Medical Report',
    'documentDate': '2026-12-20',
    'attendingDoctor': 'Dr. Synthetic Reviewer',
    'facilityName': 'CareID Test Clinic',
    'documentedDiagnosis': 'Mild upper respiratory irritation',
    'vitals': {
      'bloodPressure': '120/78 mmHg',
      'heartRate': '72 bpm',
      'temperature': '98.4 °F',
      'respiratoryRate': '16 breaths/min',
      'oxygenSaturation': '99% on room air',
    },
    'clinicalNotes':
        'General: Alert and comfortable.\nHEENT: Clear.\nRespiratory: Lungs clear to auscultation.\nCardiovascular: Regular rate and rhythm.\nAbdomen: Soft and non-tender.',
    'recommendations': [
      '1. Continue hydration and adequate rest.',
      '2. Follow up in 2 weeks if symptoms persist.',
    ],
    'additionalFields': [
      {'label': 'Date of Birth', 'value': '1990-05-12'},
      {'label': 'Age', 'value': '36'},
      {'label': 'Gender', 'value': 'Female'},
      {'label': 'Height', 'value': '168 cm'},
      {'label': 'Weight', 'value': '60 kg'},
      {'label': 'BMI', 'value': '21.3'},
      {'label': 'Member ID', 'value': 'MEM-SYN-100'},
      {'label': 'License Number', 'value': 'LIC-SYN-200'},
      {'label': 'NPI', 'value': '1234567890'},
      {'label': 'Raw Text', 'value': longRawText},
    ],
  };

  for (final width in [360.0, 393.0, 412.0]) {
    testWidgets('ReviewHealthRecordPage renders cleanly at ${width.toInt()}dp', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: ReviewHealthRecordPage(initialData: syntheticDoc),
        ),
      );
      await tester.pumpAndSettle();

      // Vitals have no duplicate/conflicting suffixes
      expect(find.text('120/78 mmHg'), findsOneWidget);
      expect(find.text('120/78 mmHg mmHg'), findsNothing);
      expect(find.text('72 bpm'), findsOneWidget);
      expect(find.text('72 bpm BPM'), findsNothing);
      expect(find.text('98.4 °F'), findsOneWidget);
      expect(find.text('98.4 °F °C'), findsNothing);
      expect(find.text('16 breaths/min'), findsOneWidget);
      expect(find.text('16 breaths/min /min'), findsNothing);
      expect(find.text('99% on room air'), findsOneWidget);
      expect(find.text('99% on room air %'), findsNothing);

      // Structured fields remain in Additional Extracted Details
      expect(find.text('Date Of Birth'), findsOneWidget);
      expect(find.text('Member ID'), findsOneWidget);
      expect(find.text('License Number'), findsOneWidget);
      expect(find.text('Raw Text'), findsNothing);

      // Full-width Original Extracted Text card with expand/collapse
      expect(find.text('ORIGINAL EXTRACTED TEXT'), findsOneWidget);
      expect(find.byKey(const Key('original_extracted_text_card')), findsOneWidget);
      expect(find.text('Show full extracted text'), findsOneWidget);
      expect(find.textContaining('Signed electronically by Dr. Synthetic Reviewer'), findsNothing);

      // Expand shows complete original text
      final toggleBtn = find.byKey(const Key('toggle_extracted_text_button'));
      await tester.ensureVisible(toggleBtn);
      await tester.tap(toggleBtn);
      await tester.pumpAndSettle();

      expect(find.text('Show less'), findsOneWidget);
      expect(find.textContaining('Signed electronically by Dr. Synthetic Reviewer'), findsOneWidget);

      // Collapse returns to preview
      await tester.ensureVisible(toggleBtn);
      await tester.tap(toggleBtn);
      await tester.pumpAndSettle();
      expect(find.text('Show full extracted text'), findsOneWidget);

      // Existing action buttons preserved
      expect(find.text('Edit extracted details'), findsOneWidget);
      expect(find.text('Choose Record Category & Save'), findsOneWidget);

      expect(tester.takeException(), isNull);
    });
  }
}
