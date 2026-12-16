import 'package:care_id_patient_app/core/localization/app_locale_manager.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/features/appointments/data/appointments_repository.dart';
import 'package:care_id_patient_app/features/appointments/presentation/pages/doctors_page.dart';
import 'package:care_id_patient_app/features/emergency/presentation/pages/emergency_center_page.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';
import 'package:care_id_patient_app/features/profile/presentation/pages/medical_information_summary_page.dart';
import 'package:care_id_patient_app/features/profile/presentation/pages/profile_settings_hub_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/health_records_landing_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/record_details_hub_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppLocaleManager.instance.setLanguage('EN');
    DemoPatientProfileStore.instance.isTestMode = true;
    AppointmentsRepository.isTestMode = true;
  });

  tearDown(() async {
    await AppLocaleManager.instance.setLanguage('EN');
    DemoPatientProfileStore.instance.isTestMode = false;
    AppointmentsRepository.isTestMode = false;
  });

  testWidgets('Bug 11 & Doctor Chat: Spanish toggle translates Doctor Chat and key screens, restoring English on toggle back', (tester) async {
    String? pushedRoute;
    await tester.pumpWidget(
      AppLocaleScope(
        manager: AppLocaleManager.instance,
        child: MaterialApp(
          home: const DoctorsPage(),
          onGenerateRoute: (settings) {
            pushedRoute = settings.name;
            return MaterialPageRoute(
              builder: (_) => Scaffold(appBar: AppBar(), body: Text('Route: ${settings.name}')),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Doctor Chat'), findsOneWidget);
    await tester.tap(find.text('Doctor Chat'));
    await tester.pumpAndSettle();
    expect(pushedRoute, AppRoutes.liveChat);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await AppLocaleManager.instance.setLanguage('ESP');
    await tester.pumpAndSettle();
    expect(find.text('Chat con el médico'), findsOneWidget);

    await AppLocaleManager.instance.setLanguage('EN');
    await tester.pumpAndSettle();
    expect(find.text('Doctor Chat'), findsOneWidget);
  });

  testWidgets('Bug 12: Emergency snackbar clears when navigating away from EmergencyCenterPage', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 915));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const EmergencyCenterPage(),
                  ),
                );
              },
              child: const Text('Open Emergency'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Emergency'));
    await tester.pumpAndSettle();

    final sosBtn = find.byKey(const Key('emergency_sos_button'));
    await tester.ensureVisible(sosBtn);
    await tester.tap(sosBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(SnackBar), findsOneWidget);

    Navigator.of(tester.element(find.byType(EmergencyCenterPage))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('Bug 13: Medical Information removes hardcoded Today 10:45 AM and renders empty measurements cleanly', (tester) async {
    await tester.pumpWidget(
      AppLocaleScope(
        manager: AppLocaleManager.instance,
        child: const MaterialApp(
          home: MedicalInformationSummaryPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Last updated: Today, 10:45 AM'), findsNothing);
    expect(find.text('BODY MEASUREMENTS'), findsOneWidget);
    expect(find.text('Height'), findsOneWidget);
    expect(find.text('Weight'), findsOneWidget);
    expect(find.text('Not recorded'), findsNWidgets(2));
  });

  testWidgets('Bug 14: Profile Hub removes hardcoded v3.4.2 (Production)', (tester) async {
    await tester.pumpWidget(
      AppLocaleScope(
        manager: AppLocaleManager.instance,
        child: const MaterialApp(
          home: ProfileSettingsHubPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Version unavailable'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('v3.4.2 (Production)'), findsNothing);
    expect(find.textContaining('Local Integration'), findsNothing);
    expect(find.text('Version unavailable'), findsOneWidget);
  });

  testWidgets('Bug 15: Records screens remove hardcoded 12m ago, Family Vault Active, and HIPAA Compliant', (tester) async {
    await tester.pumpWidget(
      AppLocaleScope(
        manager: AppLocaleManager.instance,
        child: const MaterialApp(
          home: HealthRecordsLandingPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('12m ago'), findsNothing);
    expect(find.text('Not synced yet'), findsOneWidget);
    expect(find.textContaining('HIPAA Compliant'), findsNothing);

    await tester.pumpWidget(
      AppLocaleScope(
        manager: AppLocaleManager.instance,
        child: const MaterialApp(
          home: RecordDetailsHubPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Family Vault Active'), findsNothing);
    expect(find.text('HIPAA Compliant'), findsNothing);
    expect(find.text('CareID Health Vault'), findsWidgets);
    expect(find.text('Encrypted Access'), findsWidgets);
  });
}
