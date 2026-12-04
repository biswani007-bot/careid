import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:careid_doctor/core/services/record_view_history_service.dart';
import 'package:careid_doctor/core/widgets/patient_avatar_helper.dart';

void main() {
  group('CAREID-DOCTOR-REAL-DATA-FIX-020 Unit Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({'careid_doctor_profile_id': 'doc-1'});
    });

    test('RecordViewHistoryService stores, orders, excludes current, and isolates patients', () async {
      await RecordViewHistoryService.recordView(
        patientId: 'pat-a',
        recordId: 'rec-1',
        title: 'Blood Test',
        category: 'LAB_REPORT',
        date: '2026-12-01',
      );
      await RecordViewHistoryService.recordView(
        patientId: 'pat-a',
        recordId: 'rec-2',
        title: 'Chest X-Ray',
        category: 'IMAGING',
        date: '2026-12-01',
      );
      await RecordViewHistoryService.recordView(
        patientId: 'pat-b',
        recordId: 'rec-3',
        title: 'Other Patient Report',
        category: 'GENERAL_MEDICAL',
        date: '2026-12-01',
      );

      final prevForA = await RecordViewHistoryService.getPreviousReports(
        patientId: 'pat-a',
        excludeRecordId: 'rec-2',
      );
      expect(prevForA.length, 1);
      expect(prevForA.first.recordId, 'rec-1');
      expect(prevForA.first.title, 'Blood Test');

      final prevForB = await RecordViewHistoryService.getPreviousReports(
        patientId: 'pat-b',
      );
      expect(prevForB.length, 1);
      expect(prevForB.first.recordId, 'rec-3');
    });

    test('PatientAvatarHelper.calculateAge handles birthdays and missing DOB', () {
      final now = DateTime.now();
      final dobPassed = DateTime(now.year - 30, 1, 1).toIso8601String();
      expect(PatientAvatarHelper.calculateAge(null, dobPassed), 30);
      expect(PatientAvatarHelper.calculateAge(null, null), 0);
    });
  });
}
