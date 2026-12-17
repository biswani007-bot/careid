import 'package:careid_doctor/core/utils/appointment_metrics.dart';
import 'package:careid_doctor/core/widgets/patient_avatar_helper.dart';
import 'package:careid_doctor/features/auth/verification_success_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('VerificationSuccessScreen never shows hardcoded Dr. Vance', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: VerificationSuccessScreen(),
      ),
    );
    await tester.pump();

    expect(find.textContaining('Dr. Vance'), findsNothing);
    expect(find.textContaining('Vance'), findsNothing);
  });

  test('PatientAvatarHelper.formatGender returns Not recorded for missing/unknown values', () {
    expect(PatientAvatarHelper.formatGender(null), 'Not recorded');
    expect(PatientAvatarHelper.formatGender(''), 'Not recorded');
    expect(PatientAvatarHelper.formatGender('UNKNOWN'), 'Not recorded');
    expect(PatientAvatarHelper.formatGender('FEMALE'), 'Female');
  });

  test('Upcoming appointment filter includes future dates beyond today', () {
    const today = '2026-12-17';
    expect(isOnOrAfterCalendarDate('2026-12-17T09:00:00Z', today), isTrue);
    expect(isOnOrAfterCalendarDate('2026-12-20T10:30:00Z', today), isTrue);
    expect(isOnOrAfterCalendarDate('2026-12-16T10:30:00Z', today), isFalse);
    expect(isUpcomingStatus('CONFIRMED'), isTrue);
    expect(isUpcomingStatus('COMPLETED'), isFalse);
    expect(isUpcomingStatus('CANCELLED'), isFalse);
  });
}
