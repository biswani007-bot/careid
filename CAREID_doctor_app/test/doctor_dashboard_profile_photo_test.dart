import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:careid_doctor/core/widgets/doctor_avatar_widget.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'careid_doctor_access_token': 'doc-token-123',
      'careid_doctor_name': 'Victor Van Doom',
    });
    DoctorAvatarWidget.invalidateCache();
  });

  testWidgets('DoctorAvatarWidget renders authenticated photo synced from profile',
      (tester) async {
    DoctorAvatarWidget.syncFromProfile(
      photoUrl: '/api/v1/doctors/photo/file/doc-1.png',
      doctorName: 'Victor Van Doom',
      authToken: 'doc-token-123',
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: DoctorAvatarWidget(size: 36)),
      ),
    );
    await tester.pump();

    expect(find.byType(ClipOval), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image));
    final provider = image.image as NetworkImage;
    expect(provider.url, contains('/api/v1/doctors/photo/file/doc-1.png'));
    expect(provider.headers?['Authorization'], 'Bearer doc-token-123');
    expect(image.fit, BoxFit.cover);
    expect(image.key, isA<ValueKey<String>>());
  });

  testWidgets('DoctorAvatarWidget updates key when profile photo changes',
      (tester) async {
    DoctorAvatarWidget.syncFromProfile(
      photoUrl: '/api/v1/doctors/photo/file/doc-v1.png',
      doctorName: 'Victor Van Doom',
      authToken: 'doc-token-123',
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: DoctorAvatarWidget(size: 36)),
      ),
    );
    await tester.pump();
    final key1 = tester.widget<Image>(find.byType(Image)).key;

    DoctorAvatarWidget.syncFromProfile(
      photoUrl: '/api/v1/doctors/photo/file/doc-v2.png',
      doctorName: 'Victor Van Doom',
      authToken: 'doc-token-123',
    );
    await tester.pump();
    await tester.pump();
    final key2 = tester.widget<Image>(find.byType(Image)).key;

    expect(key1, isNot(equals(key2)));
  });

  testWidgets('DoctorAvatarWidget falls back to initials when photoUrl is null',
      (tester) async {
    DoctorAvatarWidget.syncFromProfile(
      photoUrl: null,
      doctorName: 'Victor Van Doom',
      authToken: 'doc-token-123',
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: DoctorAvatarWidget(size: 36)),
      ),
    );
    await tester.pump();

    expect(find.byType(Image), findsNothing);
    expect(find.text('VD'), findsOneWidget);
  });
}
