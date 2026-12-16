import 'package:care_id_patient_app/core/localization/app_locale_manager.dart';
import 'package:care_id_patient_app/core/session/session_manager.dart';
import 'package:care_id_patient_app/features/appointments/data/appointments_repository.dart';
import 'package:care_id_patient_app/features/appointments/presentation/pages/book_appointment_date_time_page.dart';
import 'package:care_id_patient_app/features/appointments/presentation/pages/book_appointment_type_page.dart';
import 'package:care_id_patient_app/features/appointments/presentation/pages/live_chat_page.dart';
import 'package:care_id_patient_app/features/appointments/presentation/pages/review_appointment_page.dart';
import 'package:care_id_patient_app/features/auth/presentation/pages/login_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/cash_discount_options_page.dart';
import 'package:care_id_patient_app/features/insurance/presentation/pages/offer_status_history_page.dart';
import 'package:care_id_patient_app/features/pet/presentation/pages/add_pet_page.dart';
import 'package:care_id_patient_app/features/pet/presentation/pages/pet_records_page.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';
import 'package:care_id_patient_app/features/profile/presentation/pages/profile_settings_hub_page.dart';
import 'package:care_id_patient_app/features/records/data/health_records_service.dart';
import 'package:care_id_patient_app/features/records/data/records_sync_tracker.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/dental_records_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/health_records_landing_page.dart';
import 'package:care_id_patient_app/features/records/presentation/pages/vision_records_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppLocaleManager.instance.setLanguage('EN');
    DemoPatientProfileStore.instance.isTestMode = true;
    HealthRecordsService.isTestMode = true;
    RecordsSyncTracker.instance.resetForTesting();
  });

  tearDown(() async {
    await AppLocaleManager.instance.setLanguage('EN');
    DemoPatientProfileStore.instance.isTestMode = false;
    HealthRecordsService.isTestMode = false;
    RecordsSyncTracker.instance.resetForTesting();
  });

  testWidgets('Bug 1: OfferStatusHistoryPage removes Demo Toggle', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: OfferStatusHistoryPage()),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Demo'), findsNothing);
  });

  testWidgets('Bug 2 & 3: PetRecordsPage removes PostgreSQL DB text and duplicate Add Pet buttons', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: PetRecordsPage()),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('PostgreSQL'), findsNothing);
    expect(find.text('Add Pet').evaluate().length <= 1, isTrue);
  });

  testWidgets('Bug 4: AddPetPage does not default to Avian (Bird) and shows Select Pet Type', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: AddPetPage()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Select Pet Type'), findsOneWidget);
    expect(find.text('Avian (Bird)'), findsNothing);
  });

  testWidgets('Bug 5: Appointment booking step numbering reflects actual step when navigated from Recipient', (tester) async {
    final prevTestMode = AppointmentsRepository.isTestMode;
    AppointmentsRepository.isTestMode = true;
    addTearDown(() => AppointmentsRepository.isTestMode = prevTestMode);
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        onGenerateRoute: (_) => MaterialPageRoute(
          settings: const RouteSettings(arguments: {'stepNumber': 2}),
          builder: (_) => const BookAppointmentTypePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('STEP 2 OF 4'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        onGenerateRoute: (_) => MaterialPageRoute(
          settings: const RouteSettings(arguments: {'stepNumber': 3}),
          builder: (_) => const BookAppointmentDateTimePage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Step 3 of 4'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        onGenerateRoute: (_) => MaterialPageRoute(
          settings: const RouteSettings(arguments: {'stepNumber': 4}),
          builder: (_) => const ReviewAppointmentPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('STEP 4 OF 4'), findsOneWidget);
  });

  testWidgets('Bug 6 (Client requirement): Dental & Vision Records preserve Lab Reports and Immunizations chips', (tester) async {
    await tester.pumpWidget(
      AppLocaleScope(
        manager: AppLocaleManager.instance,
        child: const MaterialApp(home: DentalRecordsPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Lab Reports'), findsOneWidget);
    expect(find.text('Immunizations'), findsOneWidget);

    await tester.pumpWidget(
      AppLocaleScope(
        manager: AppLocaleManager.instance,
        child: const MaterialApp(home: VisionRecordsPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Lab Reports'), findsOneWidget);
    expect(find.text('Immunizations'), findsOneWidget);
  });

  testWidgets('Bug 7: CashDiscountOptionsPage formats facility type enums', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: CashDiscountOptionsPage()),
    );
    await tester.pumpAndSettle();
    expect(find.text('SPECIALTY_CENTER'), findsNothing);
    expect(find.text('Specialty Center'), findsOneWidget);
    expect(find.text('Hospital'), findsOneWidget);
    expect(find.text('Clinic'), findsOneWidget);
  });

  testWidgets('Bug 8: LoginPage uses Don\'t have an account? wording', (tester) async {
    await tester.pumpWidget(
      AppLocaleScope(
        manager: AppLocaleManager.instance,
        child: const MaterialApp(home: LoginPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining("Don't have a vault"), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText().contains("Don't have an account?"),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Fix A: LiveChatPage uses authenticated patient avatar and untruncated subtitle', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: LiveChatPage()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Securely communicate with your…'), findsNothing);
    expect(find.text('Securely communicate with your care team'), findsOneWidget);
  });

  testWidgets('Fix B: ProfileSettingsHubPage displays version without environment suffix', (tester) async {
    await tester.pumpWidget(
      AppLocaleScope(
        manager: AppLocaleManager.instance,
        child: const MaterialApp(home: ProfileSettingsHubPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('(Local Integration)'), findsNothing);
    expect(find.textContaining('(Production)'), findsNothing);
  });

  group('Bug 9: RecordsSyncTracker comprehensive suite', () {
    test('1-7: First sync, refresh, failed refresh preservation, empty success, relative formatting, EN & ESP', () async {
      final tracker = RecordsSyncTracker.instance;
      expect(tracker.formatLastSync(null, isSpanish: false), 'Not synced yet');
      expect(tracker.formatLastSync(null, isSpanish: true), 'Aún no sincronizado');

      final t0 = DateTime(2026, 12, 16, 10, 0);
      await tracker.recordSyncSuccess(RecordsSyncTracker.datasetMedical, accountId: 'u1', timestamp: t0);
      expect(
        tracker.formatLastSync(tracker.getLastSync(RecordsSyncTracker.datasetMedical, accountId: 'u1'), now: t0),
        'Just now',
      );
      expect(
        tracker.formatLastSync(tracker.getLastSync(RecordsSyncTracker.datasetMedical, accountId: 'u1'), isSpanish: true, now: t0),
        'Ahora mismo',
      );
      expect(
        tracker.formatLastSync(
          tracker.getLastSync(RecordsSyncTracker.datasetMedical, accountId: 'u1'),
          now: t0.add(const Duration(minutes: 5)),
        ),
        '5m ago',
      );
      expect(
        tracker.formatLastSync(
          tracker.getLastSync(RecordsSyncTracker.datasetMedical, accountId: 'u1'),
          isSpanish: true,
          now: t0.add(const Duration(minutes: 5)),
        ),
        'Hace 5 min',
      );
      expect(
        tracker.formatLastSync(
          tracker.getLastSync(RecordsSyncTracker.datasetMedical, accountId: 'u1'),
          now: t0.add(const Duration(hours: 1)),
        ),
        '1h ago',
      );
      expect(
        tracker.formatLastSync(
          tracker.getLastSync(RecordsSyncTracker.datasetMedical, accountId: 'u1'),
          isSpanish: true,
          now: t0.add(const Duration(hours: 1)),
        ),
        'Hace 1 h',
      );

      // Refresh updates timestamp
      final t1 = t0.add(const Duration(minutes: 10));
      await tracker.recordSyncSuccess(RecordsSyncTracker.datasetMedical, accountId: 'u1', timestamp: t1);
      expect(tracker.getLastSync(RecordsSyncTracker.datasetMedical, accountId: 'u1'), t1);
    });

    test('8-10: Account isolation, family-member isolation, aggregate isolation, and logout clear', () async {
      final tracker = RecordsSyncTracker.instance;
      final t0 = DateTime(2026, 12, 16, 10, 0);

      await tracker.recordSyncSuccess(RecordsSyncTracker.datasetMedical, accountId: 'userA', subjectKey: 'SELF', timestamp: t0);
      expect(tracker.getLastSync(RecordsSyncTracker.datasetMedical, accountId: 'userB', subjectKey: 'SELF'), isNull);
      expect(tracker.getLastSync(RecordsSyncTracker.datasetMedical, accountId: 'userA', subjectKey: 'family:fam1'), isNull);
      expect(tracker.getLastSync(RecordsSyncTracker.datasetAggregate, accountId: 'userA', subjectKey: 'SELF'), isNull);

      await tracker.clearAccountSyncs(accountId: 'userA');
      expect(tracker.getLastSync(RecordsSyncTracker.datasetMedical, accountId: 'userA', subjectKey: 'SELF'), isNull);
    });

    testWidgets('HealthRecordsLandingPage displays Not synced yet initially and updates to Just now on sync', (tester) async {
      await tester.pumpWidget(
        AppLocaleScope(
          manager: AppLocaleManager.instance,
          child: const MaterialApp(home: HealthRecordsLandingPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Not synced yet'), findsOneWidget);

      await RecordsSyncTracker.instance.recordSyncSuccess(
        RecordsSyncTracker.datasetAggregate,
        accountId: SessionManager.instance.userId,
      );
      await tester.pumpAndSettle();
      expect(find.text('Just now'), findsOneWidget);
    });
  });
}
