import 'package:care_id_patient_app/features/records/presentation/models/record_detail_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RecordDetailData clinical subject isolation', () {
    test('fromBackendJson preserves recipientType and familyMemberId', () {
      final selfRec = RecordDetailData.fromBackendJson({
        'id': 'rec-self',
        'title': 'Adult Annual Physical',
        'category': 'GENERAL',
        'recipientType': 'SELF',
        'familyMemberId': null,
      });
      final familyRec = RecordDetailData.fromBackendJson({
        'id': 'rec-fam',
        'title': 'Pediatric Checkup',
        'category': 'GENERAL',
        'recipientType': 'FAMILY_MEMBER',
        'familyMemberId': 'fm-123',
      });

      expect(selfRec.recipientType, 'SELF');
      expect(selfRec.familyMemberId, isNull);
      expect(selfRec.matchesPrescriptionSubject(null), isTrue);

      expect(familyRec.recipientType, 'FAMILY_MEMBER');
      expect(familyRec.familyMemberId, 'fm-123');
      expect(familyRec.matchesPrescriptionSubject(null), isFalse);
      expect(familyRec.matchesPrescriptionSubject('fm-123'), isTrue);
    });

    test('fromOcrJobJson and fromReferralJson preserve subject ownership fields', () {
      final ocrFam = RecordDetailData.fromOcrJobJson({
        'id': 'ocr-1',
        'status': 'SUCCEEDED',
        'recipientType': 'FAMILY_MEMBER',
        'familyMemberId': 'fm-999',
        'classifiedCategory': 'MEDICAL',
        'createdAt': '2026-12-12T10:00:00.000Z',
      });
      final refFam = RecordDetailData.fromReferralJson({
        'id': 'ref-1',
        'recipientType': 'FAMILY_MEMBER',
        'familyMemberId': 'fm-999',
        'specialty': 'Cardiology',
      });

      expect(ocrFam, isNotNull);
      expect(ocrFam!.recipientType, 'FAMILY_MEMBER');
      expect(ocrFam.familyMemberId, 'fm-999');
      expect(ocrFam.matchesPrescriptionSubject(null), isFalse);

      expect(refFam.recipientType, 'FAMILY_MEMBER');
      expect(refFam.familyMemberId, 'fm-999');
      expect(refFam.matchesPrescriptionSubject(null), isFalse);
    });
  });
}
