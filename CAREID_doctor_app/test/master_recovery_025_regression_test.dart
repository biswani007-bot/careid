import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/data/models/api_models.dart';
import 'package:careid_doctor/features/notifications_messages/doctor_notification_center_screen.dart';
import 'package:careid_doctor/features/profile_settings/professional_credentials_screen.dart';
import 'package:careid_doctor/features/qr_scan/camera_permission_screen.dart';

void main() {
  test('DoctorProfile.fromJson parses profilePhotoUrl and avoids hardcoded Dr. Vance', () {
    final profile = DoctorProfile.fromJson({
      'id': 'doc-1',
      'userId': 'user-1',
      'fullName': 'Dr. doctor test',
      'primarySpecialization': 'Oncology',
      'verificationStatus': 'VERIFIED',
      'profilePhotoUrl': '/api/v1/doctors/me/photo/file/doc-1.png',
    });
    expect(profile.fullName, 'Dr. doctor test');
    expect(profile.profilePhotoUrl, '/api/v1/doctors/me/photo/file/doc-1.png');

    final emptyName = DoctorProfile.fromJson({'id': 'doc-2', 'userId': 'user-2'});
    expect(emptyName.fullName, isNot('Dr. Vance'));
  });

  testWidgets('DoctorNotificationCenterScreen never renders hardcoded Robert J. Sterling or Jane Doe', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: DoctorNotificationCenterScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Robert J. Sterling'), findsNothing);
    expect(find.textContaining('Jane Doe'), findsNothing);
    expect(find.textContaining('Eleanor Pena'), findsNothing);
    expect(find.textContaining('Critical lab value detected'), findsNothing);
  });

  testWidgets('ProfessionalCredentialsScreen never renders hardcoded AM774219, ABIM, NPDB, or Oct 24, 2024', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: ProfessionalCredentialsScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('AM774219'), findsNothing);
    expect(find.textContaining('12 Credits YTD'), findsNothing);
    expect(find.textContaining('ABIM Certified'), findsNothing);
    expect(find.textContaining('No Flags Found'), findsNothing);
    expect(find.textContaining('1982736450'), findsNothing);
    expect(find.textContaining('XX-XXX8842'), findsNothing);
    expect(find.textContaining('Oct 24, 2024'), findsNothing);
    expect(find.text('Not provided'), findsWidgets);
  });

  testWidgets('CameraPermissionScreen renders Allow Camera button cleanly', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: CameraPermissionScreen(),
      ),
    );
    await tester.pump();

    expect(find.text('Allow Camera'), findsOneWidget);
    expect(find.text('Not Now'), findsOneWidget);
  });
}
