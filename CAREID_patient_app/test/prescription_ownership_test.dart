import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/family/presentation/pages/member_record_request.dart';
import 'package:care_id_patient_app/features/records/presentation/models/record_detail_data.dart';

void main() {
  test('unknown prescription status never displays an active or official issued record', () {
    for (final status in [null, '', 'unexpected']) {
      final record = RecordDetailData.fromPrescriptionJson({'id': 'synthetic', 'status': status});
      expect(record.providerLicense, 'Status: UNKNOWN');
      expect(record.providerSubSpecialty, 'Status unconfirmed');
      expect(record.attachments, isEmpty);
    }
    for (final status in ['ACTIVE', 'DRAFT', 'DISCONTINUED', 'UPLOADED', 'VERIFIED', 'ARCHIVED']) {
      final record = RecordDetailData.fromPrescriptionJson({'id': 'synthetic', 'status': status});
      expect(record.providerLicense, 'Status: $status');
    }
  });
  test('unissued draft has no official prescription attachment or pickup state', () {
    final draft = RecordDetailData.fromPrescriptionJson({
      'id': 'synthetic-draft', 'status': 'DRAFT', 'diagnosis': 'Synthetic diagnosis',
      'recipientType': 'SELF', 'ownershipStatus': 'SELF_VERIFIED',
    });
    expect(draft.recordType, 'Draft prescription — not issued');
    expect(draft.primaryDiagnosis, 'Synthetic diagnosis');
    expect(draft.providerSubSpecialty, 'Not issued');
    expect(draft.attachments, isEmpty);
  });
  test('prescription model keeps exact SELF, Family A and Family B scope', () {
    for (final member in <String?>[null, 'family-a', 'family-b']) {
      final record = RecordDetailData.fromPrescriptionJson({
        'id': 'synthetic-rx', 'patientProfileId': 'guardian',
        'familyMemberId': member, 'recipientType': member == null ? 'SELF' : 'FAMILY_MEMBER',
        'clinicalSubjectName': member ?? 'Self', 'ownershipStatus': member == null ? 'SELF_VERIFIED' : 'SCOPED',
      }, patientName: 'Guardian');
      expect(record.patientId, 'guardian');
      expect(record.familyMemberId, member);
      expect(record.clinicalSubjectName, member ?? 'Self');
      for (final target in <String?>[null, 'family-a', 'family-b']) {
        expect(record.matchesPrescriptionSubject(target), target == member);
      }
    }
  });

  test('ambiguous legacy records are preserved and flagged, never family records', () {
    final record = RecordDetailData.fromPrescriptionJson({
      'id': 'historical-rx', 'recipientType': 'SELF', 'familyMemberId': null,
      'ownershipStatus': 'UNSCOPED_LEGACY', 'isLegacyMedicalReport': true,
    });
    expect(record.isAmbiguousOwnership, true);
    expect(record.isLegacyMedicalReport, true);
    expect(record.matchesPrescriptionSubject(null), true);
    expect(record.matchesPrescriptionSubject('family-a'), false);
    expect(record.patientName, 'Ownership unverified');
  });

  test('out-of-order family responses cannot replace the newest result', () async {
    final guard = MemberRecordRequest();
    final a = Completer<String>();
    final b = Completer<String>();
    String? visible;
    Future<void> fetch(Future<String> response) async {
      final request = guard.begin();
      final value = await response;
      if (guard.isCurrent(request)) visible = value;
    }
    final first = fetch(a.future);
    final second = fetch(b.future);
    b.complete('family-b');
    await second;
    a.complete('family-a');
    await first;
    expect(visible, 'family-b');
  });
}
