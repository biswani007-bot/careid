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

  testWidgets('[T3-01] E2E-F1 x E2E-F10: Direct hides Return referral while Referred returns referral on cancel', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final a2 = E2eContractFixtures.referredAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a1, a2]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.cancelAppointment,
      initialArguments: a1,
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('return_referral_checkbox')), findsNothing);

    await tester.pumpWidget(ContractDoctorAppShell(
      key: UniqueKey(),
      router: router,
      initialRoute: AppRoutes.cancelAppointment,
      initialArguments: a2,
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('return_referral_checkbox')), findsOneWidget);
    await tester.tap(find.byKey(const Key('return_referral_checkbox')));
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm Cancellation'));
    await tester.pumpAndSettle();

    expect(router.lastCancelPayload?['returnReferral'], isTrue);
    expect(find.text('Returned to Dr. E2E Referrer'), findsOneWidget);
  });

  testWidgets('[T3-02] E2E-F2 x E2E-F10: Referred appointment with null referringDoctor hides Return referral on Cancel', (tester) async {
    final aNoDoc = E2eContractFixtures.referredAppointmentPayload(referringDoctorName: null);
    final router = ContractBackendRouter(initialAppointments: [aNoDoc]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: aNoDoc['id'],
    ));
    await tester.pumpAndSettle();
    expect(find.text('Referring clinician unavailable'), findsOneWidget);

    await tester.ensureVisible(find.text('Cancel Visit'));
    await tester.tap(find.text('Cancel Visit'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('return_referral_checkbox')), findsNothing);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T3-03] E2E-F3 x E2E-F4: Virtual 20m and In-Person 30m clinic visits stay isolated across screens', (tester) async {
    final aVid = E2eContractFixtures.virtualAppointmentPayload(durationMinutes: 20);
    final a1 = E2eContractFixtures.directAppointmentPayload(durationMinutes: 30);
    final router = ContractBackendRouter(initialAppointments: [aVid, a1]);

    await tester.pumpWidget(ContractDoctorAppShell(router: router));
    await tester.pumpAndSettle();
    expect(find.text('Virtual Consultation'), findsOneWidget);
    expect(find.text('E2E Metro Clinic'), findsOneWidget);

    await tester.tap(find.text('View Details').first);
    await tester.pumpAndSettle();
    expect(find.text('Virtual Consultation'), findsOneWidget);
    expect(find.textContaining('(20 Mins)'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('View Details').last);
    await tester.pumpAndSettle();
    expect(find.text('E2E Metro Clinic'), findsOneWidget);
    expect(find.text('Room E2E-204'), findsOneWidget);
    expect(find.textContaining('(30 Mins)'), findsOneWidget);
  });

  testWidgets('[T3-04] E2E-F5 x E2E-F6: Patient photo/initials and allergies stay isolated between P1 and P2', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final a2 = E2eContractFixtures.referredAppointmentPayload();
    a2['clinicalAlerts'] = [
      {'category': 'ALLERGY', 'severity': 'HIGH', 'label': 'Shellfish', 'source': 'Patient Profile'},
    ];
    final router = ContractBackendRouter(initialAppointments: [a1, a2]);

    await tester.pumpWidget(ContractDoctorAppShell(router: router));
    await tester.pumpAndSettle();

    await tester.tap(find.text('View Details').first);
    await tester.pumpAndSettle();
    expect(find.text('Elena Vance'), findsOneWidget);
    expect(find.textContaining('Latex'), findsOneWidget);
    expect(find.textContaining('Shellfish'), findsNothing);

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('View Details').last);
    await tester.pumpAndSettle();
    expect(find.text('Kiran Patel'), findsOneWidget);
    expect(find.text('KP'), findsOneWidget);
    expect(find.textContaining('Shellfish'), findsOneWidget);
    expect(find.textContaining('Latex'), findsNothing);
  });

  testWidgets('[T3-05] E2E-F5 x E2E-F7: P1 photo + Aetna + tel:+12125550199 vs P2 initials + empty states', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final a2 = E2eContractFixtures.referredAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a1, a2]);

    await tester.pumpWidget(ContractDoctorAppShell(router: router));
    await tester.pumpAndSettle();

    await tester.tap(find.text('View Details').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Aetna E2E Gold'), findsOneWidget);
    await tester.ensureVisible(find.text('Call Emergency Contact'));
    await tester.tap(find.text('Call Emergency Contact'));
    await tester.pumpAndSettle();
    expect(channelSpy.dialerCalls.last.arguments['uri'], 'tel:+12125550199');

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('View Details').last);
    await tester.pumpAndSettle();
    expect(find.text('KP'), findsOneWidget);
    expect(find.text('No active insurance on file'), findsOneWidget);
    expect(find.text('No emergency contact on file'), findsOneWidget);
  });

  testWidgets('[T3-07] E2E-F1 x E2E-F11: Clinical Actions hide Inbound Referral Packet on direct booking', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final a2 = E2eContractFixtures.referredAppointmentPayload();
    final router = ContractBackendRouter(
      initialAppointments: [a1, a2],
      referralsById: {'ref-e2e-102': a2['referral'] as Map<String, dynamic>},
    );

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();
    expect(find.text('View Inbound Referral Packet'), findsNothing);
    await tester.ensureVisible(find.text('View Full Patient Profile'));
    await tester.tap(find.text('View Full Patient Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Elena Vance'), findsOneWidget);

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
    expect(find.text('REF-E2E-102'), findsOneWidget);
  });

  testWidgets('[T3-08] E2E-F3 x E2E-F10: Cancelling one of multiple appointments updates Overview & Dashboard counts', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload(id: 'a1', appointmentNumber: 'APT-1');
    final a2 = E2eContractFixtures.directAppointmentPayload(id: 'a2', appointmentNumber: 'APT-2');
    final aDone = E2eContractFixtures.directAppointmentPayload(
      id: 'a3',
      appointmentNumber: 'APT-3',
      status: 'COMPLETED',
    );
    final router = ContractBackendRouter(initialAppointments: [a1, a2, aDone]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.dashboard,
    ));
    await tester.pumpAndSettle();
    expect(find.text('Today Patients: 3'), findsOneWidget);

    await tester.tap(find.text('View Schedule'));
    await tester.pumpAndSettle();
    expect(find.text('Upcoming (2)'), findsOneWidget);

    await tester.tap(find.text('View Details').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Cancel Visit'));
    await tester.tap(find.text('Cancel Visit'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm Cancellation'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(find.text('Upcoming (1)'), findsOneWidget);
    expect(find.text('Cancelled (1)'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Today Patients: 2'), findsOneWidget);
  });

  testWidgets('[T3-09] E2E-F6 x E2E-F8: Patient with Latex alert and 0 shared vault records renders both cleanly', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload(vaultRecords: []);
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('Latex'), findsOneWidget);
    expect(find.text('0 Shared'), findsOneWidget);
    expect(find.text('No records shared for this appointment'), findsOneWidget);
  });

  testWidgets('[T3-10] E2E-F9 x E2E-F10: Reason displayed, Cancel fails 500 first then succeeds preserving Clinic closed remarks', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload(reasonForVisit: 'Persistent cough');
    final router = ContractBackendRouter(initialAppointments: [a1])..injectCancelStatusCode = 500;

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();
    expect(find.text('Persistent cough'), findsOneWidget);

    await tester.ensureVisible(find.text('Cancel Visit'));
    await tester.tap(find.text('Cancel Visit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('cancel_explanation_field')), 'Clinic closed');
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Confirm Cancellation'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('cancel_error')), findsOneWidget);
    expect(find.text('Clinic closed'), findsOneWidget);

    router.injectCancelStatusCode = null;
    await tester.tap(find.text('Confirm Cancellation'));
    await tester.pumpAndSettle();
    expect(find.text('Status: CANCELLED'), findsOneWidget);
    expect(router.lastCancelPayload?['remarks'], 'Clinic closed');
  });

  testWidgets('[T3-11] E2E-F3 x E2E-F11: Rescheduling 40-min slot updates Overview & Details local time cleanly', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload(durationMinutes: 40);
    final router = ContractBackendRouter(
      initialAppointments: [a1],
      availableSlotsByDate: {
        '2026-12-20': [
          {
            'id': 'slot-40',
            'date': '2026-12-20',
            'startTime': '15:00',
            'endTime': '15:40',
            'startAtUtc': '2026-12-20T20:00:00.000Z',
            'endAtUtc': '2026-12-20T20:40:00.000Z',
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

    await tester.tap(find.text('15:00 – 15:40'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review Reschedule'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm Reschedule'));
    await tester.pumpAndSettle();

    expect(find.text('Reschedule Confirmed'), findsOneWidget);
    expect(find.text('40 Mins'), findsOneWidget);
    expect(find.text('2026-12-20 15:00 – 15:40'), findsOneWidget);
  });

  testWidgets('[T3-13] E2E-F4 x E2E-F11: Reschedule screens preserve E2E Metro Clinic vs Virtual Consultation', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final aVid = E2eContractFixtures.virtualAppointmentPayload();
    final slot = {
      'date': '2026-12-20',
      'startTime': '11:00',
      'endTime': '11:30',
    };
    final router = ContractBackendRouter(initialAppointments: [a1, aVid]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.reviewReschedule,
      initialArguments: {'appointment': a1, 'slot': slot},
    ));
    await tester.pumpAndSettle();
    expect(find.text('E2E Metro Clinic'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);

    await tester.pumpWidget(ContractDoctorAppShell(
      key: UniqueKey(),
      router: router,
      initialRoute: AppRoutes.reviewReschedule,
      initialArguments: {'appointment': aVid, 'slot': slot},
    ));
    await tester.pumpAndSettle();
    expect(find.text('Virtual Consultation'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });
}
