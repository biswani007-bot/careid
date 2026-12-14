import 'package:flutter_test/flutter_test.dart';
import '../lib/features/medical_records/clinical_notes_parser.dart';

void main() {
  group('ClinicalNotesParser', () {
    test('parses careid.ocr.v1 JSON with medications and additionalFields', () {
      const rawJson = '''
{"schemaVersion":"careid.ocr.v1","source":"PATIENT_OCR_CONFIRMED","verifiedByClinician":false,"title":"METRO HEALTH MEDICAL CLINIC Prescription","documentType":"Prescription","documentDate":"2026-12-08","patientName":"PhaseThreeA Synthetic54928981","attendingDoctor":"Dr. Sarah Jenkins, MD, FACP","facilityName":"METRO HEALTH MEDICAL CLINIC","medications":[{"name":"Amoxicillin","strength":"500mg","dosageForm":"capsules","dose":"1 capsule","route":"by mouth","quantity":"30 (thirty)","refills":"0 (zero)","frequency":"three times daily (every 8 hours)","duration":"10 days","instructions":"Take 1 capsule by mouth three times daily.","isUncertain":false}],"additionalFields":[{"label":"Patient DOB","value":"10/14/1988"},{"label":"DEA No","value":"BJ5492812"}]}
''';
      final parsed = ClinicalNotesParser.parse(rawJson);
      expect(parsed.documentTitle, 'METRO HEALTH MEDICAL CLINIC Prescription');
      expect(parsed.documentType, 'Prescription');
      expect(parsed.documentDate, '2026-12-08');
      expect(parsed.facility, 'METRO HEALTH MEDICAL CLINIC');
      expect(parsed.prescribingDoctor, 'Dr. Sarah Jenkins, MD, FACP');
      expect(parsed.patientName, 'PhaseThreeA Synthetic54928981');
      expect(parsed.patientDob, '10/14/1988');
      expect(parsed.medications.length, 1);
      expect(parsed.medications.first.name, 'Amoxicillin');
      expect(parsed.medications.first.strength, '500mg');
      expect(parsed.medications.first.route, 'by mouth');
      expect(
        parsed.otherFields.any(
          (f) => f.label == 'DEA No' && f.value == 'BJ5492812',
        ),
        isTrue,
      );
      expect(
        parsed.otherFields.any((f) => f.label.toLowerCase().contains('schema')),
        isFalse,
      );
    });

    test('parses medication_1 JSON line and strips OCR-VERIFIED markers', () {
      const raw = '''
Extracted Fields:
DOB: 10/14/1988
medication_1: {"name":"Amoxicillin","strength":"500mg","dose":"1 capsule","route":"oral","frequency":"TID","duration":"7 days","isUncertain":true}
Findings: Mild pharyngeal erythema
[OCR-VERIFIED:faa11d78-e768-40a4-9f15-3c7e0e3fbbcf]
''';
      final parsed = ClinicalNotesParser.parse(raw);
      expect(parsed.patientDob, '10/14/1988');
      expect(parsed.medications.length, 1);
      expect(parsed.medications.first.name, 'Amoxicillin');
      expect(parsed.medications.first.isUncertain, isTrue);
      expect(parsed.findings, 'Mild pharyngeal erythema');
      expect(parsed.narrativeText, isEmpty);
    });

    test('handles malformed JSON safely without throwing', () {
      const broken = '{"title": "Broken", "medications": [';
      final parsed = ClinicalNotesParser.parse(
        broken,
        fallbackTitle: 'Fallback',
      );
      expect(parsed.documentTitle, 'Fallback');
    });
  });
}
