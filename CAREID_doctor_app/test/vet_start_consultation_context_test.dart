import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/data/models/api_models.dart';

void main() {
  group('StartVisitResult.fromJson veterinary PET context regression', () {
    test('accepts PET start-visit payload with empty encounterId before first encounter', () {
      final result = StartVisitResult.fromJson({
        'appointmentId': 'apt-vet-1',
        'encounterId': '',
        'doctorId': 'vet-prof-1',
        'bookingAccountId': 'guardian-pp-1',
        'clinicalSubjectType': 'PET',
        'clinicalSubjectId': 'pet-luna-1',
        'petId': 'pet-luna-1',
        'familyMemberId': null,
        'status': 'IN_PROGRESS',
      });

      expect(result.appointmentId, 'apt-vet-1');
      expect(result.clinicalSubjectType, 'PET');
      expect(result.clinicalSubjectId, 'pet-luna-1');
      expect(result.status, 'IN_PROGRESS');
      expect(result.encounterId, isEmpty);
    });

    test('rejects PET payload when clinicalSubjectId does not match petId', () {
      expect(
        () => StartVisitResult.fromJson({
          'appointmentId': 'apt-vet-1',
          'encounterId': '',
          'doctorId': 'vet-prof-1',
          'bookingAccountId': 'guardian-pp-1',
          'clinicalSubjectType': 'PET',
          'clinicalSubjectId': 'guardian-pp-1',
          'petId': 'pet-luna-1',
          'familyMemberId': null,
          'status': 'IN_PROGRESS',
        }),
        throwsA(isA<FormatException>()),
      );
    });

    test('preserves strict SELF and FAMILY_MEMBER validation', () {
      final self = StartVisitResult.fromJson({
        'appointmentId': 'apt-h-1',
        'encounterId': 'enc-1',
        'doctorId': 'doc-1',
        'bookingAccountId': 'pp-1',
        'clinicalSubjectType': 'SELF',
        'clinicalSubjectId': 'pp-1',
        'familyMemberId': null,
        'status': 'IN_PROGRESS',
      });
      expect(self.clinicalSubjectType, 'SELF');

      expect(
        () => StartVisitResult.fromJson({
          'appointmentId': 'apt-h-1',
          'encounterId': '',
          'doctorId': 'doc-1',
          'bookingAccountId': 'pp-1',
          'clinicalSubjectType': 'SELF',
          'clinicalSubjectId': 'pp-1',
          'familyMemberId': null,
          'status': 'IN_PROGRESS',
        }),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
