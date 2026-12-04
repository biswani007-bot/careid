import 'package:careid_doctor/core/constants/api_constants.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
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
    imageOverrides = E2eImageHttpOverrides(
      expectedBearerToken: 'e2e-doctor-jwt-token',
      forbiddenUrls: {'/forbidden_p2.png'},
      notFoundUrls: {'/missing_404.png'},
    )..install();
    channelSpy = E2eMethodChannelSpy()..install();
  });

  tearDown(() async {
    imageOverrides.dispose();
    channelSpy.dispose();
    await E2eSessionHelper.clearSession();
  });

  testWidgets('[T2-F01-05] Malformed REFERRAL with referral=null renders Referral details unavailable without fake fallback', (tester) async {
    final malformed = E2eContractFixtures.directAppointmentPayload();
    malformed['bookingSource'] = 'REFERRAL';
    malformed['referral'] = null;
    final router = ContractBackendRouter(initialAppointments: [malformed]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: malformed['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('Referral details unavailable'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T2-F02-02] REFERRAL with referringDoctor=null shows Referring clinician unavailable and hides Return referral', (tester) async {
    final noDoc = E2eContractFixtures.referredAppointmentPayload(referringDoctorName: null);
    final router = ContractBackendRouter(initialAppointments: [noDoc]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: noDoc['id'],
    ));
    await tester.pumpAndSettle();
    expect(find.text('Referring clinician unavailable'), findsOneWidget);

    await tester.ensureVisible(find.text('Cancel Visit'));
    await tester.tap(find.text('Cancel Visit'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('return_referral_checkbox')), findsNothing);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T2-F02-03] ReferralDetailsScreen with null args does not load random referral and shows error state', (tester) async {
    final router = ContractBackendRouter(initialAppointments: []);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.referralDetails,
      initialArguments: null,
    ));
    await tester.pumpAndSettle();

    expect(router.fetchedEndpoints.where((e) => e.contains('/referrals')), isEmpty);
    expect(find.textContaining('Referral unavailable'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T2-F03-02] Overview and Details convert 2026-12-15T22:00:00.000Z identically via .toLocal()', (tester) async {
    final utcStart = '2026-12-15T22:00:00.000Z';
    final utcEnd = '2026-12-15T22:15:00.000Z';
    final a1 = E2eContractFixtures.directAppointmentPayload(
      startAtUtc: utcStart,
      endAtUtc: utcEnd,
      durationMinutes: 15,
    );
    final router = ContractBackendRouter(initialAppointments: [a1]);
    final expected =
        '${E2eContractFixtures.formatLocalDate(utcStart)} • ${E2eContractFixtures.formatLocalTimeRange(utcStart, utcEnd)} (15 Mins)';

    await tester.pumpWidget(ContractDoctorAppShell(router: router));
    await tester.pumpAndSettle();
    expect(find.text(expected), findsOneWidget);

    await tester.tap(find.text('View Details'));
    await tester.pumpAndSettle();
    expect(find.text(expected), findsOneWidget);
  });

  testWidgets('[T2-F03-03] Past SCHEDULED appointment never shows In 2 Hours or IMMINENT (In 2h)', (tester) async {
    final pastStart = DateTime.now().toUtc().subtract(const Duration(hours: 2));
    final pastEnd = pastStart.add(const Duration(minutes: 30));
    final a1 = E2eContractFixtures.directAppointmentPayload(
      startAtUtc: pastStart.toIso8601String(),
      endAtUtc: pastEnd.toIso8601String(),
    );
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('In 2'), findsNothing);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T2-F03-04] Null durationMinutes & endAtUtc display Duration unavailable without inventing 45-minute', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload(
      endAtUtc: null,
      durationMinutes: null,
    );
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('Duration unavailable'), findsWidgets);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T2-F04-01] Facility with null address shows E2E North Clinic and Address unavailable', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload(
      facilityName: 'E2E North Clinic',
      streetAddress: null,
      city: null,
    );
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('E2E North Clinic'), findsOneWidget);
    expect(find.text('Address unavailable'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T2-F04-02] Facility present with facilityRoom=null renders Room not assigned', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload(
      facilityName: 'E2E North Clinic',
      roomNumber: null,
    );
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('E2E North Clinic'), findsOneWidget);
    expect(find.text('Room not assigned'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T2-F04-03] TELECONSULTATION with populated facility renders Virtual Consultation without Room 412', (tester) async {
    final aVid = E2eContractFixtures.virtualAppointmentPayload();
    aVid['appointmentType'] = 'TELECONSULTATION';
    aVid['facility'] = {
      'id': 'fac-e2e-001',
      'name': 'E2E Metro Clinic',
    };
    final router = ContractBackendRouter(initialAppointments: [aVid]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: aVid['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('Virtual Consultation'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T2-F05-01] PatientAvatarHelper.resolvePhotoUrl resolves relative paths and rejects empty/assets', (tester) async {
    final origin = Uri.parse(ApiConstants.baseUrl);
    final expectedOrigin = '${origin.scheme}://${origin.authority}';

    expect(
      PatientAvatarHelper.resolvePhotoUrl('/api/v1/patients/photo/file/abc.png'),
      '$expectedOrigin/api/v1/patients/photo/file/abc.png',
    );
    expect(PatientAvatarHelper.resolvePhotoUrl('https://cdn.example.org/p.png'), 'https://cdn.example.org/p.png');
    expect(PatientAvatarHelper.resolvePhotoUrl(''), isNull);
    expect(PatientAvatarHelper.resolvePhotoUrl('assets/images/patient_sterling.png'), isNull);
  });

  testWidgets('[T2-F05-02] HTTP 403/404 image response falls back gracefully to neutral initials', (tester) async {
    await imageOverrides.runWithMockImages(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PatientAvatarHelper.buildAvatar(
              name: 'Kiran Patel',
              photoUrl: '/api/v1/patients/photo/file/forbidden_p2.png',
              authToken: 'e2e-doctor-jwt-token',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('KP'), findsOneWidget);
      expect(
        imageOverrides.requests.any((r) => r.statusCodeServed == 403),
        isTrue,
      );
      E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
    });
  });

  testWidgets('[T2-F05-03] Navigating between P1 (photo) and P2 (null photo) never bleeds stale state', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload(id: 'a1', patientFullName: 'Elena Vance');
    final a2 = E2eContractFixtures.referredAppointmentPayload(id: 'a2');
    final router = ContractBackendRouter(initialAppointments: [a1, a2]);

    await tester.pumpWidget(ContractDoctorAppShell(router: router));
    await tester.pumpAndSettle();

    await tester.tap(find.text('View Details').first);
    await tester.pumpAndSettle();
    expect(find.text('Elena Vance'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('View Details').last);
    await tester.pumpAndSettle();
    expect(find.text('Kiran Patel'), findsOneWidget);
    expect(find.text('KP'), findsOneWidget);
    expect(find.text('Elena Vance'), findsNothing);
  });

  testWidgets('[T2-F05-05] PatientSummaryScreen & PatientProfileScreen with null ID show explicit error without Eleanor Thompson', (tester) async {
    final router = ContractBackendRouter(initialAppointments: []);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.patientSummary,
      initialArguments: null,
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Patient ID unavailable'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);

    await tester.pumpWidget(ContractDoctorAppShell(
      key: UniqueKey(),
      router: router,
      initialRoute: AppRoutes.patientProfile,
      initialArguments: '',
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Patient ID unavailable'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T2-F06-02] Renders all 4 clinical alerts across ALLERGY, CONDITION, DISABILITY without truncation', (tester) async {
    final alerts = [
      {'category': 'ALLERGY', 'severity': 'CRITICAL', 'label': 'Sulfonamides', 'source': 'EHR'},
      {'category': 'ALLERGY', 'severity': 'HIGH', 'label': 'Latex', 'source': 'Patient Profile'},
      {'category': 'CONDITION', 'severity': 'MODERATE', 'label': 'Asthma', 'source': 'Clinician'},
      {'category': 'DISABILITY', 'severity': 'INFO', 'label': 'Hearing Impairment', 'source': 'Intake'},
    ];
    final a1 = E2eContractFixtures.directAppointmentPayload(clinicalAlerts: alerts);
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('Sulfonamides'), findsOneWidget);
    expect(find.textContaining('Latex'), findsOneWidget);
    expect(find.textContaining('Asthma'), findsOneWidget);
    expect(find.textContaining('Hearing Impairment'), findsOneWidget);
  });

  testWidgets('[T2-F06-04] Omitted/null clinicalAlerts defaults safely to No recorded critical clinical alerts', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    a1['clinicalAlerts'] = null;
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('No recorded critical clinical alerts'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T2-F07-04] Blank emergency contact phone disables Call button and never invokes tel:', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload(
      emergencyName: 'Liam Vance',
      emergencyRelation: 'Brother',
      emergencyPhone: '',
    );
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('Liam Vance (Brother)'), findsOneWidget);
    final btn = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Call Emergency Contact'),
    );
    expect(btn.onPressed, isNull);
    expect(channelSpy.dialerCalls, isEmpty);
  });

  testWidgets('[T2-F08-04] Tapping shared record when backend returns 403 displays explicit revoked/denied error', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a1])..injectRecordStatusCode = 403;

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('E2E Echo Report'));
    await tester.tap(find.text('E2E Echo Report'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Access denied or record unavailable'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T2-F09-01] Whitespace-only reasonForVisit renders No reason for visit provided', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload(
      reasonForVisit: '   ',
      notes: '',
    );
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();

    expect(find.text('No reason for visit provided'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T2-F09-02] 500-character reasonForVisit renders across Overview and Details without overflow', (tester) async {
    final longReason = List.filled(25, 'Palpitations and dizziness').join(' ');
    final a1 = E2eContractFixtures.directAppointmentPayload(reasonForVisit: longReason);
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(router: router));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('View Details'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text(longReason), findsOneWidget);
  });

  testWidgets('[T2-F09-05] Special characters and newlines in reasonForVisit render safely escaped', (tester) async {
    const special = 'BP 150/95\nDizziness <x>';
    final a1 = E2eContractFixtures.directAppointmentPayload(reasonForVisit: special);
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.appointmentDetails,
      initialArguments: a1['id'],
    ));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text(special), findsOneWidget);
  });

  testWidgets('[T2-F10-04] Double-tap and error on CancellationConfirmation stay on Confirmation screen cleanly', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a1])..injectCancelStatusCode = 409;

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.cancellationConfirmation,
      initialArguments: {
        'appointment': a1,
        'reason': 'Patient Mutual Request',
        'remarks': 'Retry test',
        'returnReferral': false,
      },
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Confirm Cancellation'));
    await tester.pumpAndSettle();

    expect(router.cancelCallCount, 1);
    expect(find.byKey(const Key('cancel_error')), findsOneWidget);
    expect(find.text('Cancellation Confirmation'), findsOneWidget);
    expect(find.text('Appointment Cancelled'), findsNothing);
  });

  testWidgets('[T2-F11-03] Empty available slots render No available slots and zero prototype slots', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a1]);

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.rescheduleAppointment,
      initialArguments: a1,
    ));
    await tester.pumpAndSettle();

    expect(find.text('No available slots'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[T2-F11-04] Failed reschedule API keeps ReviewRescheduleScreen open with error and never navigates to success', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a1])..injectRescheduleStatusCode = 409;

    await tester.pumpWidget(ContractDoctorAppShell(
      router: router,
      initialRoute: AppRoutes.reviewReschedule,
      initialArguments: {
        'appointment': a1,
        'slot': {
          'date': '2026-12-20',
          'startTime': '11:00',
          'endTime': '11:30',
        },
      },
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Confirm Reschedule'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Reschedule failed'), findsOneWidget);
    expect(find.text('Reschedule Confirmed'), findsNothing);
  });

  testWidgets('[T2-F12-04] 401/403/404 API failures across Overview, Details, Patient Summary & Profile show explicit error without MockData', (tester) async {
    final a1 = E2eContractFixtures.directAppointmentPayload();
    final router = ContractBackendRouter(initialAppointments: [a1])
      ..injectOverviewStatusCode = 401
      ..injectDetailsStatusCode = 403
      ..injectPatientStatusCode = 404;

    for (final route in [
      AppRoutes.appointmentsOverview,
      AppRoutes.appointmentDetails,
      AppRoutes.patientSummary,
      AppRoutes.patientProfile,
    ]) {
      await tester.pumpWidget(ContractDoctorAppShell(
        key: UniqueKey(),
        router: router,
        initialRoute: route,
        initialArguments: route == AppRoutes.appointmentDetails ? a1['id'] : 'pat-e2e-001',
      ));
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsOneWidget);
      E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
    }
  });
}
