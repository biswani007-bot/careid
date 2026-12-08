import 'package:careid_doctor/core/network/api_client.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/data/models/clinical_models.dart';
import 'package:careid_doctor/features/appointments/appointment_details_screen.dart';
import 'package:careid_doctor/features/appointments/appointments_overview_screen.dart';
import 'package:careid_doctor/features/appointments/cancel_appointment_screen.dart';
import 'package:careid_doctor/features/appointments/reschedule_appointment_screen.dart';
import 'package:careid_doctor/features/dashboard/doctor_dashboard_screen.dart';
import 'package:careid_doctor/features/patients/patient_profile_screen.dart';
import 'package:careid_doctor/features/patients/patient_summary_screen.dart';
import 'package:careid_doctor/features/referrals/referral_details_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import '../support/e2e_app_journey_http_mock.dart';
import '../support/e2e_contract_fixtures.dart';
import '../support/e2e_forbidden_values.dart';
import '../support/e2e_http_overrides.dart';
import '../support/e2e_method_channel_spy.dart';
import '../support/e2e_session_helper.dart';

/// M5 Opaque-Box Doctor App Journey Suite (Appointment Details & Patient/Referral Flows).
///
/// NOTE FOR M5 ACTIVATION: Once M2 adds `ApiClient.testHttpClient`, bind
/// `ApiClient.testHttpClient = mockClient;` in `setUp()` and reset it to `null`
/// in `tearDown()` so live `AppointmentService` / `ReferralService` HTTP calls
/// execute against `E2eAppJourneyMockRouter`.
void main() {
  late E2eImageHttpOverrides imageOverrides;
  late E2eMethodChannelSpy channelSpy;
  late E2eAppJourneyMockRouter mockRouter;
  late http.Client mockClient;

  const syntheticPatient = Patient(
    id: 'pat-e2e-app-001',
    name: 'Elena Vance',
    age: 41,
    gender: 'FEMALE',
    bloodGroup: 'A_POSITIVE',
    careId: 'CARE-E2E-771',
    allergies: ['Latex'],
    chronicConditions: ['Atrial Fibrillation'],
    avatarUrl: '/api/v1/patients/photo/file/p1_e2e.png',
    scheduledTime: '02:00 PM',
    primaryComplaint: 'Intermittent palpitations for 4 days',
  );

  const syntheticAppointment = Appointment(
    id: 'appt-e2e-app-001',
    patient: syntheticPatient,
    time: '02:00 PM',
    date: '2026-12-15',
    type: 'IN_PERSON',
    status: 'SCHEDULED',
    notes: 'Intermittent palpitations for 4 days',
  );

  Widget buildApp({required String initialRoute, Object? initialArgs}) {
    return MaterialApp(
      key: UniqueKey(),
      initialRoute: initialRoute,
      onGenerateRoute: (settings) {
        final args = settings.arguments ?? (settings.name == initialRoute ? initialArgs : null);
        switch (settings.name) {
          case AppRoutes.dashboard:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => const DoctorDashboardScreen(),
            );
          case AppRoutes.appointmentsOverview:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => const AppointmentsOverviewScreen(),
            );
          case AppRoutes.appointmentDetails:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => AppointmentDetailsScreen(
                appointmentArg: args is Appointment ? args : null,
              ),
            );
          case AppRoutes.cancelAppointment:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => CancelAppointmentScreen(
                appointmentArg: args is Appointment ? args : null,
              ),
            );
          case AppRoutes.rescheduleAppointment:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => RescheduleAppointmentScreen(
                appointmentArg: args is Appointment ? args : null,
              ),
            );
          case AppRoutes.referralDetails:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => ReferralDetailsScreen(referralArg: args),
            );
          case AppRoutes.patientSummary:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => PatientSummaryScreen(
                patientArg: args is Patient ? args : null,
              ),
            );
          case AppRoutes.patientProfile:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => PatientProfileScreen(
                patientArg: args is Patient ? args : null,
              ),
            );
          default:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => const AppointmentsOverviewScreen(),
            );
        }
      },
    );
  }

  setUp(() async {
    await E2eSessionHelper.seedDoctorSession();
    mockRouter = E2eAppJourneyMockRouter(
      initialAppointments: [
        E2eContractFixtures.directAppointmentPayload(id: 'appt-e2e-app-001'),
      ],
    );
    mockClient = mockRouter.createClient();
    ApiClient.testHttpClient = mockClient;
    imageOverrides = E2eImageHttpOverrides(expectedBearerToken: 'e2e-doctor-jwt-token')..install();
    channelSpy = E2eMethodChannelSpy()..install();
  });

  tearDown(() async {
    mockClient.close();
    ApiClient.testHttpClient = null;
    imageOverrides.dispose();
    channelSpy.dispose();
    await E2eSessionHelper.clearSession();
  });

  testWidgets('[M5-APP-01] DoctorDashboardScreen renders zero R1 forbidden fake names or assets', (tester) async {
    await tester.pumpWidget(buildApp(initialRoute: AppRoutes.dashboard));
    await tester.pumpAndSettle();

    expect(find.byType(DoctorDashboardScreen), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[M5-APP-02] AppointmentsOverviewScreen renders zero R1 hardcoded fallbacks', (tester) async {
    await tester.pumpWidget(buildApp(initialRoute: AppRoutes.appointmentsOverview));
    await tester.pumpAndSettle();

    expect(find.byType(AppointmentsOverviewScreen), findsOneWidget);
    expect(find.textContaining('Upcoming'), findsWidgets);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[M5-APP-03] AppointmentDetailsScreen renders real patient, navigates to Cancel & Reschedule, and hides R1 stubs', (tester) async {
    await tester.pumpWidget(
      buildApp(
        initialRoute: AppRoutes.appointmentDetails,
        initialArgs: syntheticAppointment,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Elena Vance'), findsWidgets);
    expect(find.textContaining('Latex'), findsWidgets);
    expect(find.text('Cancel Visit'), findsOneWidget);
    expect(find.text('Reschedule Appointment'), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);

    // Interactive multi-screen navigation: Details -> CancelAppointmentScreen
    await tester.ensureVisible(find.text('Cancel Visit'));
    await tester.tap(find.text('Cancel Visit'));
    await tester.pumpAndSettle();
    expect(find.byType(CancelAppointmentScreen), findsOneWidget);
    expect(find.textContaining('Elena Vance'), findsWidgets);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);

    // Navigate back to Details -> RescheduleAppointmentScreen
    await tester.tap(find.byIcon(Icons.arrow_back_ios_new_rounded));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Reschedule Appointment'));
    await tester.tap(find.text('Reschedule Appointment'));
    await tester.pumpAndSettle();
    expect(find.byType(RescheduleAppointmentScreen), findsOneWidget);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[M5-APP-04] ReferralDetailsScreen with null args never queries /referrals list and hides hardcoded assets', (tester) async {
    await tester.pumpWidget(
      buildApp(
        initialRoute: AppRoutes.referralDetails,
        initialArgs: null,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      mockRouter.recordedRequests.any((r) => r.url.path.endsWith('/referrals') && r.url.query.isNotEmpty),
      isFalse,
    );
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[M5-APP-05] PatientSummaryScreen & PatientProfileScreen render real patient without Eleanor Thompson fallback', (tester) async {
    await tester.pumpWidget(
      buildApp(
        initialRoute: AppRoutes.patientSummary,
        initialArgs: syntheticPatient,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Elena Vance'), findsWidgets);
    expect(find.textContaining('Latex'), findsWidgets);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);

    await tester.pumpWidget(
      buildApp(
        initialRoute: AppRoutes.patientProfile,
        initialArgs: syntheticPatient,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Elena Vance'), findsWidgets);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });
}
