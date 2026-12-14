import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/core/utils/appointment_metrics.dart';
import 'package:careid_doctor/data/models/api_models.dart';

AppointmentModel _apt({
  required String id,
  required String date,
  required String status,
  String? patientProfileId,
  String? familyMemberId,
  String? clinicalSubjectId,
}) {
  return AppointmentModel(
    id: id,
    appointmentDate: date,
    startTime: '10:00',
    endTime: '10:30',
    type: 'CONSULTATION',
    status: status,
    patientProfileId: patientProfileId,
    familyMemberId: familyMemberId,
    clinicalSubjectId: clinicalSubjectId,
  );
}

void main() {
  group('appointment_metrics', () {
    test('formatLocalCalendarDate formats local YYYY-MM-DD cleanly at midnight', () {
      final localLateNight = DateTime(2026, 12, 11, 0, 5);
      final localEndOfDay = DateTime(2026, 12, 11, 23, 59);
      expect(formatLocalCalendarDate(localLateNight), '2026-12-11');
      expect(formatLocalCalendarDate(localEndOfDay), '2026-12-11');
      expect(formatLocalCalendarDate(DateTime(2026, 12, 12, 0, 0)), '2026-12-12');
    });

    test('counts unique patients and eligible appointments for today (>20 future appointments)', () {
      const todayStr = '2026-12-11';
      final list = <AppointmentModel>[
        // 25 future appointments in 2027
        for (int i = 0; i < 25; i++)
          _apt(
            id: 'future-$i',
            date: '2027-01-${(i + 1).toString().padLeft(2, '0')}T00:00:00.000Z',
            status: 'SCHEDULED',
            patientProfileId: 'p-future-$i',
          ),
        // Same patient with 2 appointments today -> 1 unique patient, 2 visits
        _apt(
          id: 'today-1',
          date: '2026-12-11T00:00:00.000Z',
          status: 'SCHEDULED',
          patientProfileId: 'p-1',
        ),
        _apt(
          id: 'today-2',
          date: '2026-12-11T00:00:00.000Z',
          status: 'IN_PROGRESS',
          patientProfileId: 'p-1',
        ),
        // Cancelled & No-Show today -> excluded from both
        _apt(
          id: 'today-cancel',
          date: '2026-12-11T00:00:00.000Z',
          status: 'CANCELLED',
          patientProfileId: 'p-2',
        ),
        _apt(
          id: 'today-noshow',
          date: '2026-12-11T00:00:00.000Z',
          status: 'NO_SHOW',
          patientProfileId: 'p-3',
        ),
      ];

      expect(countEligibleAppointmentsForDate(list, todayStr), 2);
      expect(countUniquePatientsForDate(list, todayStr), 1);
      expect(
        formatCaseloadSummary(countEligibleAppointmentsForDate(list, todayStr)),
        '2 scheduled visits • Triage status unavailable',
      );
      expect(
        formatCaseloadSummary(1),
        '1 scheduled visit • Triage status unavailable',
      );
    });

    test('Upcoming excludes past dates and terminal statuses', () {
      const todayStr = '2026-12-11';
      final items = [
        _apt(id: 'past-sched', date: '2026-12-10T00:00:00.000Z', status: 'SCHEDULED'),
        _apt(id: 'today-sched', date: '2026-12-11T00:00:00.000Z', status: 'SCHEDULED'),
        _apt(id: 'today-comp', date: '2026-12-11T00:00:00.000Z', status: 'COMPLETED'),
        _apt(id: 'future-sched', date: '2026-12-15T00:00:00.000Z', status: 'IN_PROGRESS'),
        _apt(id: 'future-cancel', date: '2026-12-16T00:00:00.000Z', status: 'CANCELLED'),
        _apt(id: 'future-noshow', date: '2026-12-17T00:00:00.000Z', status: 'NO_SHOW'),
      ];

      final upcoming = items
          .where((i) =>
              isOnOrAfterCalendarDate(i.appointmentDate, todayStr) &&
              isUpcomingStatus(i.status))
          .map((i) => i.id)
          .toList();

      expect(upcoming, ['today-sched', 'future-sched']);
      expect(items.where((i) => isCompletedStatus(i.status)).length, 1);
      expect(items.where((i) => isCancelledStatus(i.status)).length, 1);
    });
  });
}
