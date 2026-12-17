import 'package:careid_doctor/data/models/clinical_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Patient Verification Status Synchronization', () {
    test('maps VERIFIED, PENDING, REJECTED, and null accurately without hardcoding', () {
      final verified = resolvePatientVerificationBadge('VERIFIED');
      expect(verified.label, 'Verified');
      expect(verified.showVerifiedIcon, isTrue);

      final pending = resolvePatientVerificationBadge('PENDING');
      expect(pending.label, 'Pending Verification');
      expect(pending.showVerifiedIcon, isFalse);

      final rejected = resolvePatientVerificationBadge('REJECTED');
      expect(rejected.label, 'Verification Rejected');
      expect(rejected.showVerifiedIcon, isFalse);

      final unavailable = resolvePatientVerificationBadge(null);
      expect(unavailable.label, 'Verification Unavailable');
      expect(unavailable.showVerifiedIcon, isFalse);
    });
  });
}
