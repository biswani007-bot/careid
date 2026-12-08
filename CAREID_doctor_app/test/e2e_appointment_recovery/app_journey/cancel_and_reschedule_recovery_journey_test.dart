import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/data/models/clinical_models.dart';
import 'package:careid_doctor/features/appointments/appointment_cancelled_screen.dart';
import 'package:careid_doctor/features/appointments/cancel_appointment_screen.dart';
import 'package:careid_doctor/features/appointments/cancellation_confirmation_screen.dart';
import 'package:careid_doctor/features/appointments/reschedule_appointment_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import '../support/e2e_app_journey_http_mock.dart';
import '../support/e2e_contract_fixtures.dart';
import '../support/e2e_forbidden_values.dart';
import '../support/e2e_http_overrides.dart';
import '../support/e2e_method_channel_spy.dart';
import '../support/e2e_session_helper.dart';

/// M5 Opaque-Box Doctor App Journey Suite (Cancel & Reschedule Flows).
///
/// NOTE FOR M5 ACTIVATION: Once M2 adds `ApiClient.testHttpClient`, bind
/// `ApiClient.testHttpClient = mockClient;` in `setUp()` and reset it to `null`
/// in `tearDown()` so live `AppointmentService` mutations execute against
/// `E2eAppJourneyMockRouter`.
void main() {
  late E2eImageHttpOverrides imageOverrides;
  late E2eMethodChannelSpy channelSpy;
  late E2eAppJourneyMockRouter mockRouter;
  late http.Client mockClient;

  const syntheticPatient = Patient(
    id: 'pat-e2e-app-002',
    name: 'Marcus Rivera',
    age: 34,
    gender: 'MALE',
    bloodGroup: 'B_POSITIVE',
    careId: 'CARE-E2E-882',
    scheduledTime: '03:00 PM',
    primaryComplaint: 'Follow-up cardiology review',
  );

  const syntheticAppointment = Appointment(
    id: 'appt-e2e-app-002',
    patient: syntheticPatient,
    time: '03:00 PM',
    date: '2026-12-20',
    type: 'IN_PERSON',
    status: 'SCHEDULED',
    notes: 'Follow-up cardiology review',
  );

  Appointment? extractAppointment(Object? args) {
    if (args is Appointment) return args;
    if (args is Map && args['appointment'] is Appointment) {
      return args['appointment'] as Appointment;
    }
    return null;
  }

  Widget buildCancelRescheduleApp({required String initialRoute, Object? initialArgs}) {
    return MaterialApp(
      key: UniqueKey(),
      initialRoute: initialRoute,
      onGenerateRoute: (settings) {
        final args = settings.arguments ?? (settings.name == initialRoute ? initialArgs : null);
        final resolvedSettings = settings.arguments != null
            ? settings
            : RouteSettings(name: settings.name, arguments: args);
        final appointmentArg = extractAppointment(args);
        switch (settings.name) {
          case AppRoutes.cancelAppointment:
            return MaterialPageRoute(
              settings: resolvedSettings,
              builder: (_) => CancelAppointmentScreen(
                appointmentArg: appointmentArg,
              ),
            );
          case AppRoutes.cancellationConfirmation:
            return MaterialPageRoute(
              settings: resolvedSettings,
              builder: (_) => CancellationConfirmationScreen(
                appointmentArg: appointmentArg,
              ),
            );
          case AppRoutes.appointmentCancelled:
            return MaterialPageRoute(
              settings: resolvedSettings,
              builder: (_) => AppointmentCancelledScreen(
                appointmentArg: appointmentArg,
              ),
            );
          case AppRoutes.rescheduleAppointment:
            return MaterialPageRoute(
              settings: resolvedSettings,
              builder: (_) => RescheduleAppointmentScreen(
                appointmentArg: appointmentArg,
              ),
            );
          default:
            return MaterialPageRoute(
              settings: resolvedSettings,
              builder: (_) => CancelAppointmentScreen(
                appointmentArg: appointmentArg,
              ),
            );
        }
      },
    );
  }

  setUp(() async {
    await E2eSessionHelper.seedDoctorSession();
    mockRouter = E2eAppJourneyMockRouter(
      initialAppointments: [
        E2eContractFixtures.directAppointmentPayload(
          id: 'appt-e2e-app-002',
          patientId: 'pat-e2e-app-002',
          patientFullName: 'Marcus Rivera',
          reasonForVisit: 'Follow-up cardiology review',
        ),
      ],
    );
    mockClient = mockRouter.createClient();
    // M5 PENDING(M2-hook): ApiClient.testHttpClient = mockClient;
    imageOverrides = E2eImageHttpOverrides(expectedBearerToken: 'e2e-doctor-jwt-token')..install();
    channelSpy = E2eMethodChannelSpy()..install();
  });

  tearDown(() async {
    mockClient.close();
    // M5 PENDING(M2-hook): ApiClient.testHttpClient = null;
    imageOverrides.dispose();
    channelSpy.dispose();
    await E2eSessionHelper.clearSession();
  });

  testWidgets('[M5-APP-06] CancelAppointmentScreen starts explanation empty, navigates to Confirmation, and hides R1 stubs', (tester) async {
    await tester.pumpWidget(
      buildCancelRescheduleApp(
        initialRoute: AppRoutes.cancelAppointment,
        initialArgs: syntheticAppointment,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Marcus Rivera'), findsWidgets);

    // Assert explanation TextField / EditableText controller starts completely empty (P0-13 #11)
    final textFields = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(textFields, isNotEmpty);
    for (final tf in textFields) {
      expect(
        tf.controller?.text ?? '',
        isEmpty,
        reason: 'CancelAppointmentScreen explanation TextField must start empty.',
      );
    }
    final editableFields = tester.widgetList<EditableText>(find.byType(EditableText)).toList();
    expect(editableFields, isNotEmpty);
    for (final et in editableFields) {
      expect(
        et.controller.text,
        isEmpty,
        reason: 'CancelAppointmentScreen EditableText controller must start empty.',
      );
    }

    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);

    // Multi-screen tap: CancelAppointmentScreen -> Continue to Cancel -> CancellationConfirmationScreen
    await tester.ensureVisible(find.text('Continue to Cancel'));
    await tester.tap(find.text('Continue to Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(CancellationConfirmationScreen), findsOneWidget);
    expect(find.textContaining('Marcus Rivera'), findsWidgets);
  });

  testWidgets('[M5-APP-07] CancellationConfirmationScreen & AppointmentCancelledScreen render zero R1 hardcoded claims', (tester) async {
    await tester.pumpWidget(
      buildCancelRescheduleApp(
        initialRoute: AppRoutes.cancellationConfirmation,
        initialArgs: {
          'appointment': syntheticAppointment,
          'reason': 'Patient Mutual Request',
          'remarks': 'Patient requested new date',
          'returnReferral': false,
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Marcus Rivera'), findsWidgets);
    expect(find.textContaining('Patient Mutual Request'), findsWidgets);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);

    await tester.pumpWidget(
      buildCancelRescheduleApp(
        initialRoute: AppRoutes.appointmentCancelled,
        initialArgs: {
          'appointment': syntheticAppointment,
          'reason': 'Patient Mutual Request',
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Marcus Rivera'), findsWidgets);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });

  testWidgets('[M5-APP-08] RescheduleAppointmentScreen renders real patient without R1 hardcoded stubs', (tester) async {
    await tester.pumpWidget(
      buildCancelRescheduleApp(
        initialRoute: AppRoutes.rescheduleAppointment,
        initialArgs: syntheticAppointment,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(RescheduleAppointmentScreen), findsOneWidget);
    expect(find.textContaining('Marcus Rivera'), findsWidgets);
    E2eForbiddenValues.expectZeroForbiddenStringsAndAssets(tester);
  });
}
