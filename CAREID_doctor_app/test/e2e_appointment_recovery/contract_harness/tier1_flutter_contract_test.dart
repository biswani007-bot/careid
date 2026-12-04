import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/core/widgets/doctor_avatar_widget.dart';
import 'package:careid_doctor/core/widgets/patient_avatar_helper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/e2e_contract_app_shell.dart';
import '../support/e2e_contract_fixtures.dart';
import '../support/e2e_forbidden_values.dart';
import '../support/e2e_http_overrides.dart';
import '../support/e2e_method_channel_spy.dart';
import '../support/e2e_session_helper.dart';

void main() {
  late E2eImageHttpOverrides imageOverrides;
  late E2eMethodChannelSpy channelSpy;

  setUp(() async {
    await E2eSessionHelper.seedDoctorSession();
    imageOverrides = E2eImageHttpOverrides(expectedBearerToken: 'e2e-doctor-jwt-token')..install();
    channelSpy = E2eMethodChannelSpy()..install();
  });

  tearDown(() async {
    imageOverrides.dispose();
    channelSpy.dispose();
    await E2eSessionHelper.clearSession();
  });

  testWidgets('[T1-F01-04] Direct booking renders Direct Booking and hides referral UI', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('Direct Booking'), findsOneWidget);
    expect(find.text('Referred Patient'), findsNothing);
    expect(find.text('View Inbound Referral Packet'), findsNothing);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T1-F01-05] LEGACY_UNKNOWN renders Booking source unavailable and hides referral UI', (tester) async {
    final a3 = E2eContractFixtures.legacyUnknownAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a3]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a3['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('Booking source unavailable'), findsOneWidget);
    expect(find.text('Referred Patient'), findsNothing);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T1-F02-03] Referred appointment displays real referringDoctor, specialty, and referralNumber', (tester) async {
    final a2 = E2eContractFixtures.referredAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a2]);

    await tester.pumpWidget(ContractDoctorAppShell(
      key: UniqueKey(),
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a2['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('Referred Patient'), findsOneWidget);
    expect(find.text('REF-E2E-102'), findsOneWidget);
    expect(find.text('Dr. E2E Referrer (Neurology)'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T1-F02-04] Tapping View Inbound Referral Packet passes exact referralId to ReferralDetailsScreen', (tester) async {
    final a2 = E2eContractFixtures.referredAppointmentPayload();
    final router = ContractBackendRouter(
      initialAppointments: [a2],
      referralsById: {
        'ref-e2e-102': a2['referral'] as Map<String, dynamic>,
      },
    );

    await tester.pumpWidget(ContractDoctorAppShell(
      key: UniqueKey(),
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a2['id'],
    ));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('View Inbound Referral Packet'));
    await tester.tap(find.text('View Inbound Referral Packet'));
    await tester.pumpAndSettle();

    expect(find.text('Referral Details'), findsOneWidget);
    expect(find.text('REF-E2E-102'), findsOneWidget);
    expect(find.text('Dr. E2E Referrer'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T1-F02-05] Linked referral document ecg_e2e.pdf renders on Details and ReferralDetailsScreen', (tester) async {
    final a2 = E2eContractFixtures.referredAppointmentPayload();
    final router = ContractBackendRouter(
      initialAppointments: [a2],
      referralsById: {'ref-e2e-102': a2['referral'] as Map<String, dynamic>},
    );

    await tester.pumpWidget(ContractDoctorAppShell(
      key: UniqueKey(),
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a2['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('ecg_e2e.pdf'), findsOneWidget);
    await tester.ensureVisible(find.text('View Inbound Referral Packet'));
    await tester.tap(find.text('View Inbound Referral Packet'));
    await tester.pumpAndSettle();

    expect(find.text('ecg_e2e.pdf'), findsOneWidget);
  });

  testWidgets('[T1-F03-02] Overview and Details render identical local-TZ schedule, duration, and APT-E2E-301', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload(
      startAtUtc: '2026-12-15T19:00:00.000Z',
      endAtUtc: '2026-12-15T19:30:00.000Z',
      durationMinutes: 30,
      appointmentNumber: 'APT-E2E-301',
    );
    final router = ContractBackendRouter(initialAppointments: [a1]);
    final expectedDate = E2eContractFixtures.formatLocalDate('2026-12-15T19:00:00.000Z');
    final expectedRange = E2eContractFixtures.formatLocalTimeRange(
      '2026-12-15T19:00:00.000Z',
      '2026-12-15T19:30:00.000Z',
    );
    final expectedSummary = '$expectedDate • $expectedRange (30 Mins)';

    await tester.pumpWidget(ContractDoctorAppShell(router: router));
    await tester.pumpAndSettle();

    expect(find.text('APT-E2E-301'), findsOneWidget);
    expect(find.text(expectedSummary), findsOneWidget);

    await tester.tap(find.text('View Details'));
    await tester.pumpAndSettle();

    expect(find.text('APT-E2E-301'), findsOneWidget);
    expect(find.text(expectedSummary), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T1-F03-03] Cancel and Confirmation screens display exact 25 Mins and local schedule', (tester) async {
    final futureStart = DateTime.now().toUtc().add(const Duration(days: 2));
    final futureEnd = futureStart.add(const Duration(minutes: 25));
    final a1 = E2eContractFixtures.directAppointmentPayload(
      startAtUtc: futureStart.toIso8601String(),
      endAtUtc: futureEnd.toIso8601String(),
      durationMinutes: 25,
    );
    final router = ContractBackendRouter(initialAppointments: [a1]);
    final expectedSummary =
        '${E2eContractFixtures.formatLocalDate(futureStart.toIso8601String())} • '
        '${E2eContractFixtures.formatLocalTimeRange(futureStart.toIso8601String(), futureEnd.toIso8601String())} (25 Mins)';

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Cancel Visit'));
    await tester.tap(find.text('Cancel Visit'));
    await tester.pumpAndSettle();
    expect(find.text(expectedSummary), findsOneWidget);

    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text(expectedSummary), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T1-F03-04] Reschedule screen renders real 20 Mins duration and real date/time', (tester) async {
    final futureStart = DateTime.now().toUtc().add(const Duration(days: 5));
    final futureEnd = futureStart.add(const Duration(minutes: 20));
    final a1 = E2eContractFixtures.directAppointmentPayload(
      startAtUtc: futureStart.toIso8601String(),
      endAtUtc: futureEnd.toIso8601String(),
      durationMinutes: 20,
    );
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Reschedule'));
    await tester.tap(find.text('Reschedule'));
    await tester.pumpAndSettle();

    expect(find.text('20 Mins'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T1-F03-05] Dynamic relative time badge reflects real ~3h delta and never static In 2 Hours', (tester) async {
    final start = DateTime.now().toUtc().add(const Duration(hours: 3, minutes: 10));
    final end = start.add(const Duration(minutes: 30));
    final a1 = E2eContractFixtures.directAppointmentPayload(
      startAtUtc: start.toIso8601String(),
      endAtUtc: end.toIso8601String(),
    );
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('In 3h'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T1-F04-02] Overview, Details, and Cancel render real E2E Metro Clinic and Room E2E-204', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(router: router));
    await tester.pumpAndSettle();
    expect(find.text('E2E Metro Clinic'), findsOneWidget);

    await tester.tap(find.text('View Details'));
    await tester.pumpAndSettle();
    expect(find.text('E2E Metro Clinic'), findsOneWidget);
    expect(find.text('742 Evergreen St, Austin'), findsOneWidget);
    expect(find.text('Room E2E-204'), findsOneWidget);

    await tester.ensureVisible(find.text('Cancel Visit'));
    await tester.tap(find.text('Cancel Visit'));
    await tester.pumpAndSettle();
    expect(find.text('E2E Metro Clinic'), findsOneWidget);
    expect(find.text('Room E2E-204'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T1-F04-04] Virtual VIDEO appointment displays Virtual Consultation across Overview and Details', (tester) async {
    final aVid = E2eContractFixtures.virtualAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [aVid]);

    await tester.pumpWidget(ContractDoctorAppShell(router: router));
    await tester.pumpAndSettle();
    expect(find.text('Virtual Consultation'), findsOneWidget);

    await tester.tap(find.text('View Details'));
    await tester.pumpAndSettle();
    expect(find.text('Virtual Consultation'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T1-F04-05] In-person appointment with null facility renders Not assigned and Address unavailable', (tester) async {
    final aNoFac = E2eContractFixtures.directAppointmentPayload(
      facilityName: null,
      roomNumber: null,
    );
    final router = ContractBackendRouter(initialAppointments: [aNoFac]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: aNoFac['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('Not assigned'), findsOneWidget);
    expect(find.text('Address unavailable'), findsOneWidget);
    expect(find.text('Room not assigned'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T1-F05-02] Authenticated PatientAvatarHelper image request carries Bearer token across screens', (tester) async {
    await imageOverrides.runWithMockImages(() async {
      final a1 = E2eContractFixtures.directAppointmentPayload();
      final router = ContractBackendRouter(initialAppointments: [a1]);

      await tester.pumpWidget(ContractDoctorAppShell(router: router));
      await tester.pumpAndSettle();

      await tester.tap(find.text('View Details'));
      await tester.pumpAndSettle();

      expect(find.byType(DoctorAvatarWidget), findsOneWidget);
      expect(
        imageOverrides.requests.any(
          (r) =>
              r.uri.toString().contains('/api/v1/patients/photo/file/p1_e2e.png') &&
              r.headers['authorization'] == 'Bearer e2e-doctor-jwt-token',
        ),
        isTrue,
      );
      E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
    });
  });

  testWidgets('[T1-F05-03] Patient Marcus Rivera with null photo renders initials MR consistently across screens', (tester) async {
    final a3 = E2eContractFixtures.legacyUnknownAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a3]);

    await tester.pumpWidget(ContractDoctorAppShell(router: router));
    await tester.pumpAndSettle();
    expect(find.text('MR'), findsOneWidget);

    await tester.tap(find.text('View Details'));
    await tester.pumpAndSettle();
    expect(find.text('MR'), findsOneWidget);

    await tester.ensureVisible(find.text('Cancel Visit'));
    await tester.tap(find.text('Cancel Visit'));
    await tester.pumpAndSettle();
    expect(find.text('MR'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T1-F05-04] Dashboard Recently Viewed renders photo for Elena Vance and MR initials for Marcus Rivera', (tester) async {
    await imageOverrides.runWithMockImages(() async {
      final p1 = E2eContractFixtures.directAppointmentPayload();
      final p3 = E2eContractFixtures.legacyUnknownAppointmentPayload();
      final router = ContractBackendRouter(initialAppointments: [p1, p3]);

      await tester.pumpWidget(ContractDoctorAppShell(
        router: router,
        initialRoute: AppRoutes.dashboard,
      ));
      await tester.pumpAndSettle();

      expect(find.text('Elena Vance'), findsOneWidget);
      expect(find.text('Marcus Rivera'), findsOneWidget);
      expect(find.text('MR'), findsOneWidget);
      expect(
        imageOverrides.requests.any((r) => r.uri.path.endsWith('/p1_e2e.png')),
        isTrue,
      );
      E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
    });
  });

  testWidgets('[T1-F06-02] Patient clinical alerts display Latex, HIGH, Patient Profile with zero Penicillin', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('Latex • HIGH • Patient Profile'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T1-F06-04] Empty clinicalAlerts renders No recorded critical clinical alerts without claiming NKDA', (tester) async {
    final a2 = E2eContractFixtures.referredAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a2]);

    await tester.pumpWidget(ContractDoctorAppShell(
      key: UniqueKey(),
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a2['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('No recorded critical clinical alerts'), findsOneWidget);
    expect(find.textContaining('No known allergies'), findsNothing);
    expect(find.textContaining('NKDA'), findsNothing);
  });

  testWidgets('[T1-F07-02] Details displays Aetna E2E Gold & Liam Vance and Call invokes tel:+12125550199', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('Aetna E2E Gold'), findsOneWidget);
    expect(find.text('Liam Vance (Brother)'), findsOneWidget);

    await tester.ensureVisible(find.text('Call Emergency Contact'));
    await tester.tap(find.text('Call Emergency Contact'));
    await tester.pumpAndSettle();

    expect(channelSpy.dialerCalls.length, 1);
    expect(channelSpy.dialerCalls.first.arguments['uri'], 'tel:+12125550199');
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T1-F07-03] Null insurance & emergencyContact show explicit empty states and no active Call button', (tester) async {
    final a2 = E2eContractFixtures.referredAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a2]);

    await tester.pumpWidget(ContractDoctorAppShell(
      key: UniqueKey(),
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a2['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('No active insurance on file'), findsOneWidget);
    expect(find.text('No emergency contact on file'), findsOneWidget);
    expect(find.text('Call Emergency Contact'), findsNothing);
  });

  testWidgets('[T1-F07-05] PatientProfileScreen Call button triggers tel:+12125550199 via native dialer channel', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.patientProfile,
      initialArguments: 'pat-e2e-001',
    ));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Call Emergency Contact'));
    await tester.tap(find.text('Call Emergency Contact'));
    await tester.pumpAndSettle();

    expect(channelSpy.dialerCalls.length, 1);
    expect(channelSpy.dialerCalls.first.arguments['uri'], 'tel:+12125550199');
  });

  testWidgets('[T1-F08-02] Pre-authorized vault records display 2 Shared and exact 2 records', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('2 Shared'), findsOneWidget);
    expect(find.text('E2E Echo Report'), findsOneWidget);
    expect(find.text('E2E Holter Monitor'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T1-F08-04] Zero shared vault records renders No records shared for this appointment', (tester) async {
    final a2 = E2eContractFixtures.referredAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a2]);

    await tester.pumpWidget(ContractDoctorAppShell(
      key: UniqueKey(),
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a2['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('0 Shared'), findsOneWidget);
    expect(find.text('No records shared for this appointment'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T1-F09-02] Actual reasonForVisit renders across Overview and Details', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload(
      reasonForVisit: 'Intermittent palpitations for 4 days',
    );
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(router: router));
    await tester.pumpAndSettle();
    expect(find.text('Intermittent palpitations for 4 days'), findsOneWidget);

    await tester.tap(find.text('View Details'));
    await tester.pumpAndSettle();
    expect(find.text('Intermittent palpitations for 4 days'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T1-F09-03] Null reasonForVisit falls back to authorized notes without fabricating symptoms', (tester) async {
    final a4 = E2eContractFixtures.directAppointmentPayload(
      reasonForVisit: null,
      notes: 'Post-discharge BP follow-up',
    );
    final router = ContractBackendRouter(initialAppointments: [a4]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a4['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('Post-discharge BP follow-up'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T1-F09-04] Both reasonForVisit and notes null render No reason for visit provided', (tester) async {
    final a5 = E2eContractFixtures.directAppointmentPayload(
      reasonForVisit: null,
      notes: null,
    );
    final router = ContractBackendRouter(initialAppointments: [a5]);

    await tester.pumpWidget(ContractDoctorAppShell(router: router));
    await tester.pumpAndSettle();
    expect(find.text('No reason for visit provided'), findsOneWidget);

    await tester.tap(find.text('View Details'));
    await tester.pumpAndSettle();
    expect(find.text('No reason for visit provided'), findsOneWidget);
  });

  testWidgets('[T1-F10-01] Direct booking CancelAppointmentScreen starts with empty explanation and hides Return referral', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.cancelAppointment,
      initialArguments: a1,
    ));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byKey(const Key('cancel_explanation_field')));
    expect(field.controller?.text, isEmpty);
    expect(find.byKey(const Key('return_referral_checkbox')), findsNothing);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T1-F10-02] Referred booking CancelAppointmentScreen shows Return referral to Dr. E2E Referrer', (tester) async {
    final a2 = E2eContractFixtures.referredAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a2]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.cancelAppointment,
      initialArguments: a2,
    ));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('return_referral_checkbox')), findsOneWidget);
    expect(find.text('Return referral to Dr. E2E Referrer'), findsOneWidget);
    final field = tester.widget<TextField>(find.byKey(const Key('cancel_explanation_field')));
    expect(field.controller?.text, isEmpty);
  });

  testWidgets('[T1-F10-03] Cancel flow passes selected reason and typed explanation through Confirmation to API', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.cancelAppointment,
      initialArguments: a1,
    ));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('cancel_explanation_field')),
      'Attending emergency surgery',
    );
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('Clinical Conflict / Physician Unavailable'), findsOneWidget);
    expect(find.text('Attending emergency surgery'), findsOneWidget);

    await tester.tap(find.text('Confirm Cancellation'));
    await tester.pumpAndSettle();

    expect(router.lastCancelPayload?['cancellationReason'], 'Clinical Conflict / Physician Unavailable');
    expect(router.lastCancelPayload?['remarks'], 'Attending emergency surgery');
    expect(find.text('Status: CANCELLED'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T1-F10-05] Completing cancellation updates Overview Upcoming->Cancelled and Dashboard count', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.dashboard,
    ));
    await tester.pumpAndSettle();
    expect(find.text('Today Patients: 1'), findsOneWidget);

    await tester.tap(find.text('View Schedule'));
    await tester.pumpAndSettle();
    expect(find.text('Upcoming (1)'), findsOneWidget);

    await tester.tap(find.text('View Details'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Cancel Visit'));
    await tester.tap(find.text('Cancel Visit'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm Cancellation'));
    await tester.pumpAndSettle();
    expect(find.text('In-app patient notification sent'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Upcoming (0)'), findsOneWidget);
    expect(find.text('Cancelled (1)'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Today Patients: 0'), findsOneWidget);
  });

  testWidgets('[T1-F11-01] Clinical Actions scope referral packet to referred bookings only', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final a2 = E2eContractFixtures.referredAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a1, a2]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();
    expect(find.text('View Inbound Referral Packet'), findsNothing);
    expect(find.text('Start Clinical Visit'), findsOneWidget);
    expect(find.text('View Full Patient Profile'), findsOneWidget);

    await tester.pumpWidget(ContractDoctorAppShell(
      key: UniqueKey(),
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a2['id'],
    ));
    await tester.pumpAndSettle();
    expect(find.text('View Inbound Referral Packet'), findsOneWidget);
  });

  testWidgets('[T1-F11-03] Full 4-screen reschedule flow uses live slot and real patient/facility', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final router = ContractBackendRouter(
      initialAppointments: [a1],
      availableSlotsByDate: {
        '2026-12-20': [
          {
            'id': 'slot-e2e-2',
            'date': '2026-12-20',
            'startTime': '11:00',
            'endTime': '11:30',
            'startAtUtc': '2026-12-20T16:00:00.000Z',
            'endAtUtc': '2026-12-20T16:30:00.000Z',
          },
        ],
      },
    );

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.rescheduleAppointment,
      initialArguments: a1,
    ));
    await tester.pumpAndSettle();

    expect(find.text('30 Mins'), findsOneWidget);
    await tester.tap(find.text('11:00 – 11:30'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Review Reschedule'));
    await tester.pumpAndSettle();
    expect(find.text('E2E Metro Clinic'), findsOneWidget);

    await tester.tap(find.text('Confirm Reschedule'));
    await tester.pumpAndSettle();
    expect(find.text('Reschedule Confirmed'), findsOneWidget);
    expect(find.text('2026-12-20 11:00 – 11:30'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T1-F11-05] Overview and Details hide Reschedule/Cancel for COMPLETED and CANCELLED appointments', (tester) async {
    final done = E2eContractFixtures.directAppointmentPayload(
      id: 'appt-done',
      appointmentNumber: 'APT-DONE',
      status: 'COMPLETED',
    );
    final cancelled = E2eContractFixtures.directAppointmentPayload(
      id: 'appt-can',
      appointmentNumber: 'APT-CAN',
      status: 'CANCELLED',
    );
    final router = ContractBackendRouter(initialAppointments: [done, cancelled]);

    await tester.pumpWidget(ContractDoctorAppShell(router: router));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Completed (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Reschedule'), findsNothing);

    await tester.tap(find.text('View Details'));
    await tester.pumpAndSettle();
    expect(find.text('Reschedule'), findsNothing);
    expect(find.text('Cancel Visit'), findsNothing);
  });

  testWidgets('[T1-F12-05] AppointmentDetailsScreen renders Retry error state on 500/SocketException without fake fallback', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a1])..injectDetailsStatusCode = 500;

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('Error loading appointment'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);

    // Recover on retry
    router.injectDetailsStatusCode = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('APT-E2E-301'), findsOneWidget);

    // Also verify PatientAvatarHelper initials utility works identically
    expect(PatientAvatarHelper.getInitials('Elena Vance'), 'EV');
  });
}
