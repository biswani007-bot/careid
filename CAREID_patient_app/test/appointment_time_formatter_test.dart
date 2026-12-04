import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

import 'package:care_id_patient_app/features/appointments/domain/models/appointment_models.dart';
import 'package:care_id_patient_app/features/appointments/utils/appointment_time_formatter.dart';

void main() {
  group('AppointmentTimeFormatter', () {
    test('ensureInitialized is idempotent and resolveLocation falls back to UTC, never America/New_York', () {
      AppointmentTimeFormatter.ensureInitialized();
      AppointmentTimeFormatter.ensureInitialized();

      expect(AppointmentTimeFormatter.resolveLocation(null), equals(tz.UTC));
      expect(AppointmentTimeFormatter.resolveLocation(''), equals(tz.UTC));
      expect(AppointmentTimeFormatter.resolveLocation('   '), equals(tz.UTC));
      expect(
        AppointmentTimeFormatter.resolveLocation('Invalid/Nonexistent_Zone'),
        equals(tz.UTC),
      );
      expect(
        AppointmentTimeFormatter.resolveLocation('America/New_York').name,
        equals('America/New_York'),
      );
      expect(
        AppointmentTimeFormatter.resolveLocation('Asia/Kolkata').name,
        equals('Asia/Kolkata'),
      );
    });

    test('parseStartInstantUtc preserves booked instant across timezones', () {
      // 2026-11-28 09:00 in America/New_York (EST = UTC-5) -> 14:00:00Z
      final utcFromNy = AppointmentTimeFormatter.parseStartInstantUtc(
        appointmentDateStr: '2026-11-28',
        startTime: '09:00',
        timezone: 'America/New_York',
      );
      expect(utcFromNy, isNotNull);
      expect(utcFromNy!.isUtc, isTrue);
      expect(utcFromNy, equals(DateTime.utc(2026, 11, 28, 14, 0)));

      // Same instant in Asia/Kolkata (IST = UTC+5:30) -> 07:30 PM
      expect(
        AppointmentTimeFormatter.formatTime12h(utcFromNy, timezone: 'Asia/Kolkata'),
        equals('07:30 PM'),
      );
      expect(
        AppointmentTimeFormatter.formatTime12h(utcFromNy, timezone: 'America/New_York'),
        equals('09:00 AM'),
      );

      // Explicit startAtUtc takes precedence
      final explicit = AppointmentTimeFormatter.parseStartInstantUtc(
        startAtUtc: DateTime.utc(2026, 12, 1, 16, 30),
        appointmentDateStr: '2026-11-28',
        startTime: '09:00',
        timezone: 'America/New_York',
      );
      expect(explicit, equals(DateTime.utc(2026, 12, 1, 16, 30)));
    });

    test('DST transitions preserve exact UTC instant and zone abbreviations', () {
      // Summer (EDT = UTC-4): 2026-07-15 09:00 America/New_York -> 13:00Z
      final summerUtc = AppointmentTimeFormatter.parseStartInstantUtc(
        appointmentDateStr: '2026-07-15',
        startTime: '09:00 AM',
        timezone: 'America/New_York',
      );
      expect(summerUtc, equals(DateTime.utc(2026, 7, 15, 13, 0)));
      expect(
        AppointmentTimeFormatter.formatTimezoneAbbr(summerUtc!, 'America/New_York'),
        equals('EDT'),
      );

      // Winter (EST = UTC-5): 2026-11-28 09:00 America/New_York -> 14:00Z
      final winterUtc = AppointmentTimeFormatter.parseStartInstantUtc(
        appointmentDateStr: '2026-11-28',
        startTime: '09:00 AM',
        timezone: 'America/New_York',
      );
      expect(winterUtc, equals(DateTime.utc(2026, 11, 28, 14, 0)));
      expect(
        AppointmentTimeFormatter.formatTimezoneAbbr(winterUtc!, 'America/New_York'),
        equals('EST'),
      );
    });

    test('formatFullDate, formatShortDate, formatCompactDate, and formatTimeRange match calendar date', () {
      final nov28Utc = AppointmentTimeFormatter.parseStartInstantUtc(
        appointmentDateStr: '2026-11-28',
        startTime: '09:00',
        timezone: 'America/Chicago',
      )!;
      final endUtc = AppointmentTimeFormatter.parseEndInstantUtc(
        startUtc: nov28Utc,
        appointmentDateStr: '2026-11-28',
        endTime: '09:30',
        timezone: 'America/Chicago',
      );

      expect(
        AppointmentTimeFormatter.formatFullDate(nov28Utc, timezone: 'America/Chicago'),
        equals('Saturday, November 28, 2026'),
      );
      expect(
        AppointmentTimeFormatter.formatShortDate(nov28Utc, timezone: 'America/Chicago'),
        equals('Sat, Nov 28, 2026'),
      );
      expect(
        AppointmentTimeFormatter.formatCompactDate(nov28Utc, timezone: 'America/Chicago'),
        equals('Sat, Nov 28'),
      );
      expect(
        AppointmentTimeFormatter.formatTimeRange(
          nov28Utc,
          endUtc,
          timezone: 'America/Chicago',
        ),
        equals('09:00 AM – 09:30 AM'),
      );

      final dec15Local = DateTime(2026, 12, 15);
      expect(
        AppointmentTimeFormatter.formatFullDate(dec15Local),
        equals('Tuesday, December 15, 2026'),
      );
      // Date-only local DateTime(y,m,d) must never shift backward across midnight
      // even when a negative-offset timezone is passed on positive-offset hosts.
      expect(
        AppointmentTimeFormatter.formatFullDate(
          DateTime(2026, 11, 28),
          timezone: 'America/New_York',
        ),
        equals('Saturday, November 28, 2026'),
      );
      expect(
        AppointmentTimeFormatter.formatShortDate(
          DateTime(2026, 11, 28),
          timezone: 'America/New_York',
        ),
        equals('Sat, Nov 28, 2026'),
      );
      expect(
        AppointmentTimeFormatter.formatCompactDate(
          DateTime(2026, 11, 28),
          timezone: 'America/New_York',
        ),
        equals('Sat, Nov 28'),
      );
      expect(
        AppointmentTimeFormatter.formatDateOnly(DateTime(2026, 11, 28)),
        equals('Saturday, November 28, 2026'),
      );
    });

    test('formatTimezoneLabel returns UTC for UTC, Etc/UTC, and null/invalid fallback', () {
      final instant = DateTime.utc(2026, 11, 28, 12, 0);
      expect(AppointmentTimeFormatter.formatTimezoneLabel(instant, 'UTC'), equals('UTC'));
      expect(AppointmentTimeFormatter.formatTimezoneLabel(instant, 'Etc/UTC'), equals('UTC'));
      expect(AppointmentTimeFormatter.formatTimezoneLabel(instant, null), equals('UTC'));
      expect(AppointmentTimeFormatter.formatTimezoneLabel(instant, ''), equals('UTC'));
      expect(
        AppointmentTimeFormatter.formatTimezoneLabel(instant, 'America/New_York'),
        equals('America/New_York (EST)'),
      );
    });

    test('formatLocalEquivalentIfDifferent returns null when offsets match and formatted string when different', () {
      final utcInstant = DateTime.utc(2026, 11, 28, 14, 0);
      // Same offset (-05:00)
      expect(
        AppointmentTimeFormatter.formatLocalEquivalentIfDifferent(
          utcInstant,
          'America/New_York',
          overrideLocalOffset: const Duration(hours: -5),
          overrideLocalZoneName: 'EST',
        ),
        isNull,
      );
      // Different offset (+05:30 IST)
      expect(
        AppointmentTimeFormatter.formatLocalEquivalentIfDifferent(
          utcInstant,
          'America/New_York',
          overrideLocalOffset: const Duration(hours: 5, minutes: 30),
          overrideLocalZoneName: 'IST',
        ),
        equals('07:30 PM IST (your time)'),
      );
    });

    test('formatCountdown returns dynamic relative labels with injectable nowUtc', () {
      PatientAppointment buildApt({
        String dateStr = '2026-11-28',
        String startTime = '15:00',
        String endTime = '15:30',
        String tzName = 'UTC',
        AppointmentStatus status = AppointmentStatus.upcoming,
        String? rawStatus = 'CONFIRMED',
      }) {
        return PatientAppointment(
          id: 'apt-1',
          doctor: const Doctor(
            id: 'doc-1',
            name: 'Dr. Test',
            specialty: 'Veterinary Medicine',
            category: 'Veterinary',
            clinic: 'Clinic',
            address: '',
            avatarAsset: '',
            bio: '',
          ),
          consultationType: const ConsultationOption(
            id: 'svc-1',
            title: 'Wellness',
            description: '',
            duration: '30 min',
            price: r'$50.00',
            iconSvg: '',
          ),
          appointmentDate: DateTime(2026, 11, 28),
          appointmentDateStr: dateStr,
          startTimeStr: startTime,
          endTimeStr: endTime,
          timeSlot: '03:00 PM',
          durationMinutes: 30,
          status: status,
          rawStatus: rawStatus,
          reasonForVisit: 'Checkup',
          qrPassRef: 'APT-1',
          timezone: tzName,
        );
      }

      final upcoming = buildApt();
      expect(
        AppointmentTimeFormatter.formatCountdown(
          upcoming,
          nowUtc: DateTime.utc(2026, 11, 28, 7, 0),
        ),
        equals('Today'),
      );
      expect(
        AppointmentTimeFormatter.formatCountdown(
          upcoming,
          nowUtc: DateTime.utc(2026, 11, 28, 12, 0),
        ),
        equals('In 3 Hours'),
      );
      expect(
        AppointmentTimeFormatter.formatCountdown(
          upcoming,
          nowUtc: DateTime.utc(2026, 11, 27, 10, 0),
        ),
        equals('Tomorrow'),
      );
      expect(
        AppointmentTimeFormatter.formatCountdown(
          upcoming,
          nowUtc: DateTime.utc(2026, 11, 25, 10, 0),
        ),
        equals('In 3 Days'),
      );
      expect(
        AppointmentTimeFormatter.formatCountdown(
          upcoming,
          nowUtc: DateTime.utc(2026, 11, 28, 15, 10),
        ),
        equals('In Progress'),
      );
      expect(
        AppointmentTimeFormatter.formatCountdown(
          upcoming,
          nowUtc: DateTime.utc(2026, 11, 28, 16, 0),
        ),
        equals('Past'),
      );

      expect(
        AppointmentTimeFormatter.formatCountdown(
          buildApt(status: AppointmentStatus.cancelled, rawStatus: 'CANCELLED'),
        ),
        equals('Cancelled'),
      );
      expect(
        AppointmentTimeFormatter.formatCountdown(
          buildApt(status: AppointmentStatus.cancelled, rawStatus: 'NO_SHOW'),
        ),
        equals('No Show'),
      );
      expect(
        AppointmentTimeFormatter.formatCountdown(
          buildApt(status: AppointmentStatus.completed, rawStatus: 'COMPLETED'),
        ),
        equals('Completed'),
      );
      expect(
        AppointmentTimeFormatter.formatCountdown(
          buildApt(status: AppointmentStatus.upcoming, rawStatus: 'IN_PROGRESS'),
        ),
        equals('Checked In'),
      );

      // Across-midnight near-term (< 6h) must show hour countdown, never 'Tomorrow'.
      final earlyMorningApt = buildApt(
        dateStr: '2026-11-29',
        startTime: '00:30',
        endTime: '01:00',
        tzName: 'UTC',
      );
      expect(
        AppointmentTimeFormatter.formatCountdown(
          earlyMorningApt,
          nowUtc: DateTime.utc(2026, 11, 28, 23, 30),
        ),
        equals('In 1 Hour'),
      );
      expect(
        AppointmentTimeFormatter.formatCountdown(
          earlyMorningApt,
          nowUtc: DateTime.utc(2026, 11, 28, 21, 0),
        ),
        equals('In 3 Hours'),
      );
      expect(
        AppointmentTimeFormatter.formatCountdown(
          earlyMorningApt,
          nowUtc: DateTime.utc(2026, 11, 28, 23, 50),
        ),
        equals('In < 1 Hour'),
      );
      // Same-day 59m before start preserves 'Today'.
      expect(
        AppointmentTimeFormatter.formatCountdown(
          upcoming,
          nowUtc: DateTime.utc(2026, 11, 28, 14, 1),
        ),
        equals('Today'),
      );
    });

    test('formatEarlyCheckIn returns null unless facility.earlyCheckInMinutes > 0', () {
      PatientAppointment aptWithEarlyCheckIn(int? mins) {
        return PatientAppointment(
          id: 'apt-eci',
          doctor: const Doctor(
            id: 'doc-1',
            name: 'Dr. Thorne',
            specialty: 'Veterinary Medicine',
            category: 'Veterinary',
            clinic: 'Paws Clinic',
            address: '',
            avatarAsset: '',
            bio: '',
          ),
          consultationType: const ConsultationOption(
            id: 'svc-1',
            title: 'Wellness',
            description: '',
            duration: '30 min',
            price: r'$50.00',
            iconSvg: '',
          ),
          appointmentDate: DateTime(2026, 11, 28),
          appointmentDateStr: '2026-11-28',
          startTimeStr: '09:00',
          timeSlot: '09:00 AM',
          status: AppointmentStatus.upcoming,
          reasonForVisit: 'Checkup',
          qrPassRef: 'APT-1',
          timezone: 'America/New_York',
          facility: mins == null
              ? null
              : FacilityInfo(
                  id: 'fac-1',
                  name: 'Paws Clinic',
                  timezone: 'America/New_York',
                  earlyCheckInMinutes: mins,
                ),
        );
      }

      expect(AppointmentTimeFormatter.formatEarlyCheckIn(aptWithEarlyCheckIn(null)), isNull);
      expect(AppointmentTimeFormatter.formatEarlyCheckIn(aptWithEarlyCheckIn(0)), isNull);
      expect(AppointmentTimeFormatter.formatEarlyCheckIn(aptWithEarlyCheckIn(-5)), isNull);
      expect(
        AppointmentTimeFormatter.formatEarlyCheckIn(aptWithEarlyCheckIn(15)),
        equals('Early Check-In 08:45 AM'),
      );
    });
  });
}
