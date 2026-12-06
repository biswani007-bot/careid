import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/records/data/ocr_document_fields.dart';

void main() {
  test('merges extra document fields without exposing or inferring ownership', () {
    final result = ocrAdditionalDocumentFields({
      'additionalFields': [{'label': 'Accession', 'value': 'Synthetic A'}],
      'extractedFields': {'Accession': 'Synthetic A', 'Collection time': '09:00'},
      'rightEyeAxis': '90', 'familyMemberId': 'synthetic-member',
    });
    expect(result, containsAll([
      {'label': 'Accession', 'value': 'Synthetic A'},
      {'label': 'Collection time', 'value': '09:00'},
      {'label': 'rightEyeAxis', 'value': '90'},
    ]));
    expect(result.any((row) => row['label'] == 'familyMemberId'), isFalse);
    expect(result.length, 3);
  });
}
