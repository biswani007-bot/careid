import 'package:careid_doctor/core/routes/app_routes.dart';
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

  testWidgets('[T4-01] Direct self-booked workflow: Details -> Profile -> Emergency Call -> Vault open -> Revoked 403', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload(
      reasonForVisit: 'Shortness of breath on exertion',
      insuranceProvider: 'Aetna E2E',
    );
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.dashboard,
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('View Schedule'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View Details'));
    await tester.pumpAndSettle();

    expect(find.text('Direct Booking'), findsOneWidget);
    expect(find.text('View Inbound Referral Packet'), findsNothing);
    expect(find.text('E2E Metro Clinic'), findsOneWidget);
    expect(find.text('Room E2E-204'), findsOneWidget);
    expect(find.text('Shortness of breath on exertion'), findsOneWidget);
    expect(find.text('2 Shared'), findsOneWidget);
    expect(find.textContaining('Latex'), findsOneWidget);
    expect(find.textContaining('Aetna E2E'), findsOneWidget);

    await tester.ensureVisible(find.text('Call Emergency Contact'));
    await tester.tap(find.text('Call Emergency Contact'));
    await tester.pumpAndSettle();
    expect(channelSpy.dialerCalls.last.arguments['uri'], 'tel:+12125550199');

    await tester.ensureVisible(find.text('E2E Echo Report'));
    await tester.tap(find.text('E2E Echo Report'));
    await tester.pumpAndSettle();
    expect(find.text('Authorized Record'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Simulate consent withdrawal
    router.injectRecordStatusCode = 403;
    await tester.ensureVisible(find.text('E2E Echo Report'));
    await tester.tap(find.text('E2E Echo Report'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Access denied or record unavailable'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T4-02] Specialist referral workflow: Packet inspection -> Cancel with Return referral -> Dashboard sync', (tester) async {
    final a2 = E2eContractFixtures.referredAppointmentPayload(durationMinutes: 40);
    final router = ContractBackendRouter(
      initialAppointments: [a2],
      referralsById: {'ref-e2e-102': a2['referral'] as Map<String, dynamic>},
    );

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.dashboard,
    ));
    await tester.pumpAndSettle();
    expect(find.text('Today Patients: 1'), findsOneWidget);

    await tester.tap(find.text('View Schedule'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View Details'));
    await tester.pumpAndSettle();

    expect(find.text('Referred Patient'), findsOneWidget);
    expect(find.text('Dr. E2E Referrer (Neurology)'), findsOneWidget);
    expect(find.text('KP'), findsOneWidget);
    expect(find.text('No recorded critical clinical alerts'), findsOneWidget);
    expect(find.text('No active insurance on file'), findsOneWidget);
    expect(find.text('No records shared for this appointment'), findsOneWidget);

    await tester.ensureVisible(find.text('View Inbound Referral Packet'));
    await tester.tap(find.text('View Inbound Referral Packet'));
    await tester.pumpAndSettle();
    expect(find.text('ecg_e2e.pdf'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Cancel Visit'));
    await tester.tap(find.text('Cancel Visit'));
    await tester.pumpAndSettle();
    final explanationField = tester.widget<TextField>(
      find.byKey(const Key('cancel_explanation_field')),
    );
    expect(explanationField.controller?.text, isEmpty);

    await tester.enterText(
      find.byKey(const Key('cancel_explanation_field')),
      'Attending emergency ICU consult',
    );
    await tester.tap(find.byKey(const Key('return_referral_checkbox')));
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Confirm Cancellation'));
    await tester.pumpAndSettle();
    expect(find.text('Returned to Dr. E2E Referrer'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Upcoming (0)'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Today Patients: 0'), findsOneWidget);
  });

  testWidgets('[T4-03] Teleconsultation reschedule workflow across all 4 reschedule screens', (tester) async {
    final aVid = E2eContractFixtures.virtualAppointmentPayload(durationMinutes: 25);
    final router = ContractBackendRouter(
      initialAppointments: [aVid],
      availableSlotsByDate: {
        '2026-12-20': [
          {
            'id': 'slot-vid-1',
            'date': '2026-12-20',
            'startTime': '14:00',
            'endTime': '14:25',
            'startAtUtc': '2026-12-20T19:00:00.000Z',
            'endAtUtc': '2026-12-20T19:25:00.000Z',
          },
        ],
      },
    );

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: aVid['id'],
    ));
    await tester.pumpAndSettle();
    expect(find.text('Virtual Consultation'), findsOneWidget);

    await tester.ensureVisible(find.text('Reschedule'));
    await tester.tap(find.text('Reschedule'));
    await tester.pumpAndSettle();
    expect(find.text('25 Mins'), findsOneWidget);

    await tester.tap(find.text('14:00 – 14:25'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review Reschedule'));
    await tester.pumpAndSettle();
    expect(find.text('Virtual Consultation'), findsOneWidget);

    await tester.tap(find.text('Confirm Reschedule'));
    await tester.pumpAndSettle();
    expect(find.text('Reschedule Confirmed'), findsOneWidget);
    expect(find.text('Virtual Consultation'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T4-05] Legacy appointment & missing referringDoctor resilience without fake fallbacks', (tester) async {
    final aLeg = E2eContractFixtures.legacyUnknownAppointmentPayload();
    final aNoDoc = E2eContractFixtures.referredAppointmentPayload(
      id: 'appt-nodoc',
      referringDoctorName: null,
    );
    final router = ContractBackendRouter(initialAppointments: [aLeg, aNoDoc]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: aLeg['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('Booking source unavailable'), findsOneWidget);
    expect(find.text('Not assigned'), findsOneWidget);
    expect(find.text('Address unavailable'), findsOneWidget);
    expect(find.text('No recorded critical clinical alerts'), findsOneWidget);
    expect(find.text('No active insurance on file'), findsOneWidget);
    expect(find.text('No emergency contact on file'), findsOneWidget);
    expect(find.text('No records shared for this appointment'), findsOneWidget);
    expect(find.text('No reason for visit provided'), findsOneWidget);
    expect(find.text('MR'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);

    await tester.pumpWidget(ContractDoctorAppShell(
      key: UniqueKey(),
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: aNoDoc['id'],
    ));
    await tester.pumpAndSettle();
    expect(find.text('Referring clinician unavailable'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T4-06] Outage & error resilience across Dashboard, Overview, Details, Cancel, Reschedule, Patient, Referral', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a1])
      ..injectOverviewStatusCode = 500
      ..injectDetailsSocketError = true
      ..injectCancelSocketError = true
      ..injectRescheduleStatusCode = 500
      ..injectPatientStatusCode = 503;

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.dashboard,
    ));
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);

    await tester.pumpWidget(ContractDoctorAppShell(
      key: UniqueKey(),
      router: router,
      initialRoute: AppRoutes.appointmentsOverview,
    ));
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);

    await tester.pumpWidget(ContractDoctorAppShell(
      key: UniqueKey(),
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);

    await tester.pumpWidget(ContractDoctorAppShell(
      key: UniqueKey(),
      router: router,
      initialRoute: AppRoutes.cancellationConfirmation,
      initialArguments: {
        'appointment': a1,
        'reason': 'Patient Mutual Request',
        'remarks': 'Outage test',
      },
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm Cancellation'));
    await tester.pumpAndSettle();
    expect(find.text('Appointment Cancelled'), findsNothing);
    expect(find.byKey(const Key('cancel_error')), findsOneWidget);

    await tester.pumpWidget(ContractDoctorAppShell(
      key: UniqueKey(),
      router: router,
      initialRoute: AppRoutes.reviewReschedule,
      initialArguments: {
        'appointment': a1,
        'slot': {'date': '2026-12-20', 'startTime': '11:00', 'endTime': '11:30'},
      },
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm Reschedule'));
    await tester.pumpAndSettle();
    expect(find.text('Reschedule Confirmed'), findsNothing);
    expect(find.textContaining('Reschedule failed'), findsOneWidget);

    for (final route in [AppRoutes.patientSummary, AppRoutes.patientProfile]) {
      await tester.pumpWidget(ContractDoctorAppShell(
        key: UniqueKey(),
        router: router,
        initialRoute: route,
        initialArguments: 'pat-e2e-001',
      ));
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsOneWidget);
      E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
    }

    await tester.pumpWidget(ContractDoctorAppShell(
      key: UniqueKey(),
      router: router,
      initialRoute: AppRoutes.referralDetails,
      initialArguments: 'non-existent-ref',
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Referral unavailable'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });
}
