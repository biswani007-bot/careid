import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/core/widgets/patient_avatar_helper.dart';
import 'package:careid_doctor/features/appointments/appointments_overview_screen.dart';

void main() {
  test('PatientAvatarHelper.resolvePhotoUrl resolves relative paths and rejects assets', () {
    expect(PatientAvatarHelper.resolvePhotoUrl(null), isNull);
    expect(PatientAvatarHelper.resolvePhotoUrl(''), isNull);
    expect(
      PatientAvatarHelper.resolvePhotoUrl('assets/images/patient_sterling.png'),
      isNull,
    );
    expect(
      PatientAvatarHelper.resolvePhotoUrl(
        '/api/v1/patients/me/photo/file/patient-123.png',
      ),
      'http://127.0.0.1:3001/api/v1/patients/me/photo/file/patient-123.png',
    );
    expect(
      PatientAvatarHelper.resolvePhotoUrl('https://cdn.example.com/a.png'),
      'https://cdn.example.com/a.png',
    );
  });

  testWidgets('AppointmentsOverviewScreen initializes with 0 counts and no hardcoded Robert J. Sterling', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AppointmentsOverviewScreen(),
      ),
    );
    await tester.pump();

    expect(find.textContaining('Robert J. Sterling'), findsNothing);
    expect(find.textContaining('Eleanor Pena'), findsNothing);
    expect(find.textContaining('Arthur Miller'), findsNothing);
    expect(find.text('12'), findsNothing);
  });
}
