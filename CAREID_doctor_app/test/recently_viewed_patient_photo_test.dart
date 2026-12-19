import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/core/widgets/patient_avatar_helper.dart';

void main() {
  testWidgets('PatientAvatarHelper renders authenticated Image.network with BoxFit.cover and ClipOval',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PatientAvatarHelper.buildAvatar(
            name: 'Biswaswagat Pradhan',
            photoUrl: '/api/v1/patients/me/photo/file/p1.jpg?v=1',
            authToken: 'doctor-jwt-123',
            radius: 30,
          ),
        ),
      ),
    );

    expect(find.byType(ClipOval), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image));
    final provider = image.image as NetworkImage;
    expect(provider.url, contains('/api/v1/patients/me/photo/file/p1.jpg?v=1'));
    expect(provider.headers?['Authorization'], 'Bearer doctor-jwt-123');
    expect(image.fit, BoxFit.cover);
    expect(image.key, isA<ValueKey<String>>());
  });

  testWidgets('PatientAvatarHelper falls back to initials when photoUrl is null, empty, or asset',
      (tester) async {
    for (final url in [null, '', 'null', 'assets/images/patient.png']) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PatientAvatarHelper.buildAvatar(
              name: 'Swapnil Gupta',
              photoUrl: url,
              authToken: 'doctor-jwt-123',
              radius: 30,
            ),
          ),
        ),
      );
      expect(find.byType(Image), findsNothing);
      expect(find.text('SG'), findsOneWidget);
    }
  });

  testWidgets('PatientAvatarHelper uses distinct keys per patient photo version (no mixing / cache refresh)',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              PatientAvatarHelper.buildAvatar(
                name: 'Patient A',
                photoUrl: '/api/v1/patients/me/photo/file/a.jpg?v=1',
                authToken: 'tok',
                radius: 30,
              ),
              PatientAvatarHelper.buildAvatar(
                name: 'Patient A Updated',
                photoUrl: '/api/v1/patients/me/photo/file/a.jpg?v=2',
                authToken: 'tok',
                radius: 30,
              ),
            ],
          ),
        ),
      ),
    );

    final images = tester.widgetList<Image>(find.byType(Image)).toList();
    expect(images.length, 2);
    expect(images[0].key, isNot(equals(images[1].key)));
  });
}
