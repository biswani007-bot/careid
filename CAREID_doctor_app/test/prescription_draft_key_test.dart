import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/features/prescriptions/prescription_draft_key.dart';

void main() {
  test('unchanged draft retries keep a key distinct from issuance', () {
    final tracker = PrescriptionDraftKey();
    const issuanceKey = 'rx_issue';
    final payload = {'status': 'DRAFT', 'familyMemberId': 'family-a'};
    final first = tracker.forPayload(payload, issuanceKey, () => 'unused');
    expect(first, isNot(issuanceKey));
    expect(tracker.forPayload({...payload}, issuanceKey, () => 'unused'), first);
  });

  test('edited or switched-subject draft uses a new key', () {
    final tracker = PrescriptionDraftKey();
    final first = tracker.forPayload({'familyMemberId':'family-a'}, 'rx_issue', () => 'unused');
    final second = tracker.forPayload({'familyMemberId':'family-b'}, 'rx_issue', () => 'rx_next');
    expect(second, isNot(first));
    expect(tracker.forPayload({'familyMemberId':'family-b'}, 'rx_issue', () => 'unused'), second);
  });
}
