import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/core/widgets/patient_avatar_helper.dart';

void main() {
  group('PatientAvatarHelper.calculateAge', () {
    test('returns positive age when provided', () {
      expect(PatientAvatarHelper.calculateAge(28, null), 28);
    });

    test('calculates age from dateOfBirth accurately', () {
      final now = DateTime.now();
      final dobPassed = DateTime(now.year - 25, 1, 1).toIso8601String();
      expect(PatientAvatarHelper.calculateAge(null, dobPassed), 25);
    });

    test('returns 0 when both age and dob are missing', () {
      expect(PatientAvatarHelper.calculateAge(null, null), 0);
    });
  });
}
