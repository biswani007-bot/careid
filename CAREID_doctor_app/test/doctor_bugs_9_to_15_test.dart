import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/core/utils/app_version_helper.dart';
import 'package:careid_doctor/core/utils/notification_format_helper.dart';
import 'package:careid_doctor/core/widgets/patient_avatar_helper.dart';
import 'package:careid_doctor/features/profile_settings/doctor_settings_hub_screen.dart';
import 'package:careid_doctor/features/profile_settings/professional_credentials_screen.dart';
import 'package:careid_doctor/features/profile_settings/security_privacy_screen.dart';
import 'package:careid_doctor/features/profile_settings/support_app_info_screen.dart';
import 'package:careid_doctor/features/referrals/create_referral_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Bug #12 — Doctor Initials Extraction', () {
    test('strips Dr. prefix and MD suffix for Dr. Sarah Jenkins, MD', () {
      expect(PatientAvatarHelper.getInitials('Dr. Sarah Jenkins, MD'), 'SJ');
      expect(PatientAvatarHelper.getInitials('Dr. John Doe'), 'JD');
      expect(PatientAvatarHelper.getInitials('Prof. Maria Alvarez, PhD'), 'MA');
      expect(PatientAvatarHelper.getInitials('Sarah'), 'S');
    });
  });

  group('Bug #11 — Notification Date Grouping, Enum & Wording', () {
    test('classifies Today, Yesterday, and Earlier in local calendar dates', () {
      final nowLocal = DateTime(2026, 12, 17, 14, 0);
      expect(
        NotificationFormatHelper.classifyDateGroup(
          DateTime(2026, 12, 17, 8, 30).toUtc().toIso8601String(),
          now: nowLocal,
        ),
        NotificationDateGroup.today,
      );
      expect(
        NotificationFormatHelper.classifyDateGroup(
          DateTime(2026, 12, 16, 21, 0).toUtc().toIso8601String(),
          now: nowLocal,
        ),
        NotificationDateGroup.yesterday,
      );
      expect(
        NotificationFormatHelper.classifyDateGroup(
          DateTime(2026, 12, 14, 12, 0).toUtc().toIso8601String(),
          now: nowLocal,
        ),
        NotificationDateGroup.earlier,
      );
    });

    test('formats LEGAL_CONSENT in EN and ES', () {
      expect(
        NotificationFormatHelper.formatNotificationType('LEGAL_CONSENT'),
        'Legal Consent',
      );
      expect(
        NotificationFormatHelper.formatNotificationType(
          'LEGAL_CONSENT',
          languageCode: 'es',
        ),
        'Consentimiento legal',
      );
    });

    test('uses notifications wording instead of messages', () {
      expect(
        NotificationFormatHelper.formatUnreadSummary(1),
        'You have 1 unread notification.',
      );
      expect(
        NotificationFormatHelper.formatUnreadSummary(3),
        'You have 3 unread notifications.',
      );
      expect(
        NotificationFormatHelper.formatUnreadSummary(0),
        'You are all caught up.',
      );
    });
  });

  group('Bug #10 — Dynamic App Version', () {
    const channel = MethodChannel('com.careid.doctor/app_info');

    tearDown(() {
      AppVersionHelper.testOverride = null;
      AppVersionHelper.resetCache();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('reads version and buildNumber from platform channel', () async {
      AppVersionHelper.resetCache();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getAppVersion') {
          return {'version': '2.4.0', 'buildNumber': '19'};
        }
        return null;
      });

      final info = await AppVersionHelper.getAppVersion();
      expect(info?.version, '2.4.0');
      expect(info?.buildNumber, '19');
      expect(info?.displayVersion, '2.4.0 (Build 19)');
    });

    testWidgets('SupportAppInfoScreen displays dynamic version without 3.4.1', (
      tester,
    ) async {
      AppVersionHelper.testOverride = const AppVersionInfo(
        version: '1.0.0',
        buildNumber: '1',
      );
      await tester.pumpWidget(const MaterialApp(home: SupportAppInfoScreen()));
      await tester.pumpAndSettle();

      expect(find.text('1.0.0'), findsOneWidget);
      expect(find.textContaining('Build 1'), findsNothing);
      expect(find.textContaining('3.4.1'), findsNothing);
      expect(find.textContaining('CAREiD'), findsNothing);
    });
  });

  group('Bug #9, #14, #15 — Settings, Security, Credentials, Referral', () {
    testWidgets('DoctorSettingsHubScreen uses single specialty value', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: DoctorSettingsHubScreen(
            doctorName: 'Dr. Sarah Jenkins, MD',
            specialty: 'Cardiology',
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Cardiology'), findsAtLeastNWidgets(1));
      expect(find.textContaining('Specialty: Not specified'), findsNothing);
    });

    testWidgets('SecurityPrivacyScreen shows Android biometric label', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.android),
          home: const SecurityPrivacyScreen(),
        ),
      );
      await tester.pump();
      expect(find.text('Use Biometric Authentication'), findsOneWidget);
      expect(find.text('Use Face ID or Fingerprint'), findsNothing);
    });

    testWidgets('ProfessionalCredentialsScreen avoids US-only labels when non-US', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ProfessionalCredentialsScreen(),
        ),
      );
      await tester.pump();
      expect(find.text('DEA License'), findsNothing);
      expect(find.text('NPDB: Letters'), findsNothing);
      expect(find.text('Personal NPI'), findsNothing);
      expect(find.text('License Number'), findsOneWidget);
      expect(find.text('Regulatory Standing'), findsOneWidget);
      expect(find.text('Provider Identifier'), findsOneWidget);
    });

    testWidgets('CreateReferralScreen does not pre-select or hardcode Dr. Sarah Jenkins', (
      tester,
    ) async {
      await tester.pumpWidget(const MaterialApp(home: CreateReferralScreen()));
      await tester.pump();
      expect(
        find.byKey(const Key('create_referral_select_doctor_prompt')),
        findsOneWidget,
      );
      expect(find.textContaining('Tap to re-select'), findsNothing);
      expect(find.textContaining('CAREiD'), findsNothing);
    });
  });
}
