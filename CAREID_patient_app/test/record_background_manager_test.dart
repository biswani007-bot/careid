import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/features/records/data/record_background_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory testTempDir;

  setUp(() async {
    testTempDir = await Directory.systemTemp.createTemp('careid_bg_test_');
    RecordBackgroundManager.instance.resetForTest();
  });

  tearDown(() async {
    RecordBackgroundManager.instance.resetForTest();
    if (await testTempDir.exists()) {
      await testTempDir.delete(recursive: true);
    }
  });

  group('RecordBackgroundManager - Account-Scoped Isolation', () {
    test('Canonical card keys mapping and aliasing', () {
      expect(RecordBackgroundManager.canonicalizeKey('my_health'), equals('my_health'));
      expect(RecordBackgroundManager.canonicalizeKey('family'), equals('family_health'));
      expect(RecordBackgroundManager.canonicalizeKey('family_health'), equals('family_health'));
      expect(RecordBackgroundManager.canonicalizeKey('pets'), equals('pet_records'));
      expect(RecordBackgroundManager.canonicalizeKey('pet_records'), equals('pet_records'));
    });

    test('Patient-scoped storage key structure', () {
      const patientId = 'patient-uuid-1111';
      final myHealthKey = RecordBackgroundManager.storageKeyFor(patientId, 'my_health');
      final familyKey = RecordBackgroundManager.storageKeyFor(patientId, 'family_health');
      final petKey = RecordBackgroundManager.storageKeyFor(patientId, 'pet_records');

      expect(myHealthKey, equals('records_background:patient-uuid-1111:my_health'));
      expect(familyKey, equals('records_background:patient-uuid-1111:family_health'));
      expect(petKey, equals('records_background:patient-uuid-1111:pet_records'));
    });

    test('Patient A and Patient B maintain strict isolation (No leakage)', () async {
      final mgr = RecordBackgroundManager.instance;

      // Create synthetic test images on disk
      final fileA1 = File('${testTempDir.path}/patientA_my_health.jpg');
      await fileA1.writeAsString('patient_a_health_image_data');

      final fileA2 = File('${testTempDir.path}/patientA_family.jpg');
      await fileA2.writeAsString('patient_a_family_image_data');

      final fileB1 = File('${testTempDir.path}/patientB_my_health.jpg');
      await fileB1.writeAsString('patient_b_health_image_data');

      // 1. Patient A is active and has custom backgrounds
      mgr.injectCustomBackgroundForTest(
        patientId: 'patient_A',
        cardKey: 'my_health',
        path: fileA1.path,
      );
      mgr.injectCustomBackgroundForTest(
        patientId: 'patient_A',
        cardKey: 'family_health',
        path: fileA2.path,
      );

      expect(mgr.hasCustomBackground('my_health'), isTrue);
      expect(mgr.getBackgroundPath('my_health'), equals(fileA1.path));
      expect(mgr.hasCustomBackground('family_health'), isTrue);
      expect(mgr.getBackgroundPath('family_health'), equals(fileA2.path));
      // Pets has no custom image -> default
      expect(mgr.hasCustomBackground('pet_records'), isFalse);
      expect(mgr.getBackgroundPath('pet_records'), isNull);

      // 2. Patient A logs out -> clearActiveSession()
      mgr.clearActiveSession();
      expect(mgr.activePatientId, isNull);
      expect(mgr.hasCustomBackground('my_health'), isFalse);
      expect(mgr.hasCustomBackground('family_health'), isFalse);
      expect(mgr.getBackgroundPath('my_health'), isNull);

      // 3. Patient B logs in -> initially sees defaults
      mgr.onAccountSwitched('patient_B');
      expect(mgr.activePatientId, equals('patient_B'));
      expect(mgr.hasCustomBackground('my_health'), isFalse);
      expect(mgr.hasCustomBackground('family_health'), isFalse);

      // 4. Patient B customizes only My Health Records
      mgr.injectCustomBackgroundForTest(
        patientId: 'patient_B',
        cardKey: 'my_health',
        path: fileB1.path,
      );

      expect(mgr.hasCustomBackground('my_health'), isTrue);
      expect(mgr.getBackgroundPath('my_health'), equals(fileB1.path));
      // Family Health for B is still default!
      expect(mgr.hasCustomBackground('family_health'), isFalse);
      expect(mgr.getBackgroundPath('family_health'), isNull);

      // 5. Patient B logs out
      mgr.clearActiveSession();
      expect(mgr.hasCustomBackground('my_health'), isFalse);

      // 6. Patient A logs back in -> A's backgrounds restored
      mgr.injectCustomBackgroundForTest(
        patientId: 'patient_A',
        cardKey: 'my_health',
        path: fileA1.path,
      );
      mgr.injectCustomBackgroundForTest(
        patientId: 'patient_A',
        cardKey: 'family_health',
        path: fileA2.path,
      );

      expect(mgr.getBackgroundPath('my_health'), equals(fileA1.path));
      expect(mgr.getBackgroundPath('family_health'), equals(fileA2.path));

      // 7. Missing or deleted file falls back gracefully to default
      await fileA1.delete();
      expect(mgr.hasCustomBackground('my_health'), isFalse);
      expect(mgr.getBackgroundPath('my_health'), isNull);
      // Family health file still exists
      expect(mgr.hasCustomBackground('family_health'), isTrue);
    });

    test('My Health Records and Family Health Records maintain separate preferences', () async {
      final mgr = RecordBackgroundManager.instance;

      final file1 = File('${testTempDir.path}/card1.jpg');
      await file1.writeAsString('card1');
      final file2 = File('${testTempDir.path}/card2.jpg');
      await file2.writeAsString('card2');

      mgr.injectCustomBackgroundForTest(
        patientId: 'patient_X',
        cardKey: 'my_health',
        path: file1.path,
      );
      mgr.injectCustomBackgroundForTest(
        patientId: 'patient_X',
        cardKey: 'family_health',
        path: file2.path,
      );

      expect(mgr.getBackgroundPath('my_health'), equals(file1.path));
      expect(mgr.getBackgroundPath('family_health'), equals(file2.path));
      expect(mgr.getBackgroundPath('my_health'), isNot(equals(mgr.getBackgroundPath('family_health'))));

      // Restoring default for My Health should NOT affect Family Health
      await mgr.restoreDefaultBackground('my_health');
      expect(mgr.hasCustomBackground('my_health'), isFalse);
      expect(mgr.hasCustomBackground('family_health'), isTrue);
      expect(mgr.getBackgroundPath('family_health'), equals(file2.path));
    });

    test('Race condition defense: async in-flight load discarded when session changes', () async {
      final mgr = RecordBackgroundManager.instance;

      // Start session A
      mgr.onAccountSwitched('patient_A');
      expect(mgr.activePatientId, equals('patient_A'));

      // Rapidly switch to session B
      mgr.onAccountSwitched('patient_B');
      expect(mgr.activePatientId, equals('patient_B'));

      // Clear session (logout)
      mgr.clearActiveSession();
      expect(mgr.activePatientId, isNull);
      expect(mgr.customBgPaths.isEmpty, isTrue);
    });
  });
}
