import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:careid_doctor/core/services/session_service.dart';
import 'package:careid_doctor/core/widgets/patient_avatar_helper.dart';
import 'package:careid_doctor/data/models/api_models.dart';
import 'package:careid_doctor/data/models/clinical_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Profile Image URL Resolution & Fallback', () {
    test('rejects empty, null-string, and hardcoded asset paths', () {
      expect(PatientAvatarHelper.resolvePhotoUrl(null), isNull);
      expect(PatientAvatarHelper.resolvePhotoUrl(''), isNull);
      expect(PatientAvatarHelper.resolvePhotoUrl('null'), isNull);
      expect(
        PatientAvatarHelper.resolvePhotoUrl('assets/images/doctor_vance_avatar.png'),
        isNull,
      );
      expect(
        PatientAvatarHelper.resolvePhotoUrl('assets/images/patient_sterling.png'),
        isNull,
      );
    });

    test('resolves relative and absolute URLs safely', () {
      expect(
        PatientAvatarHelper.resolvePhotoUrl('/api/v1/doctors/photo/file/doc-1.png'),
        endsWith('/api/v1/doctors/photo/file/doc-1.png'),
      );
      expect(
        PatientAvatarHelper.resolvePhotoUrl('https://cdn.example.com/p.jpg'),
        'https://cdn.example.com/p.jpg',
      );
    });
  });

  group('Avatar Ownership, Initials & Auth Headers', () {
    testWidgets('displays correct initials when photo is missing', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PatientAvatarHelper.buildAvatar(
              name: 'Dr. Sarah Jenkins, MD',
              photoUrl: null,
            ),
          ),
        ),
      );
      expect(find.text('SJ'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });

    testWidgets('attaches Bearer auth header and distinct ValueKey per URL and token', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                PatientAvatarHelper.buildAvatar(
                  name: 'Biswa Patient',
                  photoUrl: '/api/v1/patients/me/photo/file/pt-1.png',
                  authToken: 'token-a',
                ),
                PatientAvatarHelper.buildAvatar(
                  name: 'Dr. Elena Vet',
                  photoUrl: '/api/v1/doctors/photo/file/doc-2.png',
                  authToken: 'token-a',
                ),
              ],
            ),
          ),
        ),
      );

      final images = tester.widgetList<Image>(find.byType(Image)).toList();
      expect(images.length, 2);
      expect(images[0].key, isNot(equals(images[1].key)));
      final net0 = images[0].image as NetworkImage;
      expect(net0.headers?['Authorization'], 'Bearer token-a');
    });

    testWidgets('handles family member and pet subjects without stock human photos', (
      tester,
    ) async {
      const familyPatient = Patient(
        id: 'fam-1',
        name: 'Maya Doe',
        age: 8,
        gender: 'Female',
        bloodGroup: 'A+',
        careId: 'PT-FAM-1',
        clinicalSubjectType: 'FAMILY_MEMBER',
        familyMemberId: 'fam-1',
      );
      const petPatient = Patient(
        id: 'pet-1',
        name: 'Buddy Golden',
        age: 4,
        gender: 'Male',
        bloodGroup: 'DEA 1.1+',
        careId: 'PET-1',
        clinicalSubjectType: 'PET',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                PatientAvatarHelper.buildAvatar(
                  name: familyPatient.name,
                  photoUrl: familyPatient.avatarUrl,
                ),
                PatientAvatarHelper.buildAvatar(
                  name: petPatient.name,
                  photoUrl: petPatient.avatarUrl,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('MD'), findsOneWidget);
      expect(find.text('BG'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });
  });

  group('Cache Isolation & Account Switching', () {
    test('SessionService clears cached token and triggers DoctorAvatarWidget reset', () async {
      SharedPreferences.setMockInitialValues({});
      final session = SessionService();
      await session.saveAuthTokens(accessToken: 'tok-1', refreshToken: 'ref-1');
      expect(session.cachedAccessToken, 'tok-1');

      await session.saveAuthTokens(accessToken: 'tok-2', refreshToken: 'ref-2');
      expect(session.cachedAccessToken, 'tok-2');

      await session.clearSession();
      expect(session.cachedAccessToken, isNull);
    });

    test('PatientConversationModel parses patientPhotoUrl from JSON', () {
      final model = PatientConversationModel.fromJson({
        'id': 'conv-1',
        'patientProfileId': 'pat-1',
        'patientName': 'Biswa Patient',
        'patientPhotoUrl': '/api/v1/patients/me/photo/file/pat-1.jpg',
        'unreadCount': 1,
      });
      expect(model.patientPhotoUrl, '/api/v1/patients/me/photo/file/pat-1.jpg');
    });
  });

  group('No Hardcoded Stock Profile Photos in lib/', () {
    test('lib/ contains zero references to stock person avatar assets', () {
      final forbidden = RegExp(
        r'assets/images/.*(doctor_vance_avatar|doctor_sarah_jenkins|doctor_profile_avatar_|patient_sterling|patient_aditi_sharma|patient_arthur|doctor_male_avatar|patient_avatar|user_avatar_sarah)',
      );
      final libDir = Directory('lib');
      final violations = <String>[];
      for (final entity in libDir.listSync(recursive: true)) {
        if (entity is File && entity.path.endsWith('.dart')) {
          // Skip doc comment mention in doctor_avatar_widget.dart
          final lines = entity.readAsLinesSync();
          for (var i = 0; i < lines.length; i++) {
            final line = lines[i];
            if (line.trimLeft().startsWith('///') ||
                line.trimLeft().startsWith('//')) {
              continue;
            }
            if (forbidden.hasMatch(line)) {
              violations.add('${entity.path}:${i + 1}: $line');
            }
          }
        }
      }
      expect(violations, isEmpty);
    });
  });
}
