import 'package:intl/intl.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../domain/models/appointment_models.dart';

class AppointmentTimeFormatter {
  AppointmentTimeFormatter._();

  static bool _initialized = false;

  /// Idempotently initializes the IANA timezone database.
  static void ensureInitialized() {
    if (_initialized) return;
    tzdata.initializeTimeZones();
    _initialized = true;
  }

  /// Resolves an IANA timezone string to a [tz.Location], falling back to [tz.UTC].
  /// Never hardcodes 'America/New_York' or any regional timezone.
  static tz.Location resolveLocation(String? ianaTimezone) {
    ensureInitialized();
    final trimmed = ianaTimezone?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return tz.UTC;
    }
    try {
      return tz.getLocation(trimmed);
    } catch (_) {
      return tz.UTC;
    }
  }

  static ({int year, int month, int day})? _extractDateParts(
    String? appointmentDateStr,
    DateTime? appointmentDate,
  ) {
    final raw = appointmentDateStr?.trim();
    if (raw != null && raw.isNotEmpty) {
      final ymd = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(raw);
      if (ymd != null) {
        final y = int.tryParse(ymd.group(1)!);
        final m = int.tryParse(ymd.group(2)!);
        final d = int.tryParse(ymd.group(3)!);
        if (y != null && m != null && d != null && m >= 1 && m <= 12 && d >= 1 && d <= 31) {
          return (year: y, month: m, day: d);
        }
      }
      final parsed = DateTime.tryParse(raw);
      if (parsed != null) {
        return (year: parsed.year, month: parsed.month, day: parsed.day);
      }
    }
    if (appointmentDate != null &&
        !(appointmentDate.isUtc && appointmentDate.millisecondsSinceEpoch == 0)) {
      return (
        year: appointmentDate.year,
        month: appointmentDate.month,
        day: appointmentDate.day,
      );
    }
    return null;
  }

  static ({int hour, int minute})? _extractTimeParts(String? rawTime) {
    final trimmed = rawTime?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;

    // 24-hour HH:mm or HH:mm:ss
    final m24 = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2})?$').firstMatch(trimmed);
    if (m24 != null) {
      final h = int.tryParse(m24.group(1)!);
      final m = int.tryParse(m24.group(2)!);
      if (h != null && m != null && h >= 0 && h <= 23 && m >= 0 && m <= 59) {
        return (hour: h, minute: m);
      }
    }

    // 12-hour hh:mm AM/PM
    final m12 =
        RegExp(r'^(\d{1,2}):(\d{2})\s*([AP]M)$', caseSensitive: false).firstMatch(trimmed);
    if (m12 != null) {
      var h = int.tryParse(m12.group(1)!) ?? -1;
      final m = int.tryParse(m12.group(2)!) ?? -1;
      final period = m12.group(3)!.toUpperCase();
      if (h >= 1 && h <= 12 && m >= 0 && m <= 59) {
        if (period == 'PM' && h < 12) h += 12;
        if (period == 'AM' && h == 12) h = 0;
        return (hour: h, minute: m);
      }
    }

    // ISO datetime fallback
    final iso = DateTime.tryParse(trimmed);
    if (iso != null) {
      return (hour: iso.hour, minute: iso.minute);
    }
    return null;
  }

  /// Parses the canonical UTC start instant from [startAtUtc] when present, or
  /// combines [appointmentDateStr]/[appointmentDate] + [startTime] inside [timezone]
  /// so the booked instant is preserved regardless of the device's local timezone.
  static DateTime? parseStartInstantUtc({
    DateTime? startAtUtc,
    String? appointmentDateStr,
    DateTime? appointmentDate,
    String? startTime,
    String? timezone,
  }) {
    if (startAtUtc != null) {
      return startAtUtc.toUtc();
    }
    final dateParts = _extractDateParts(appointmentDateStr, appointmentDate);
    if (dateParts == null) return null;

    final timeParts = _extractTimeParts(startTime) ?? (hour: 0, minute: 0);
    final loc = resolveLocation(timezone);
    final zoned = tz.TZDateTime(
      loc,
      dateParts.year,
      dateParts.month,
      dateParts.day,
      timeParts.hour,
      timeParts.minute,
    );
    return zoned.toUtc();
  }

  /// Parses the canonical UTC end instant from [endAtUtc], or combines date +
  /// [endTime] inside [timezone], or adds [durationMinutes] to [startUtc].
  static DateTime? parseEndInstantUtc({
    DateTime? endAtUtc,
    DateTime? startUtc,
    String? appointmentDateStr,
    DateTime? appointmentDate,
    String? endTime,
    String? timezone,
    int? durationMinutes,
  }) {
    if (endAtUtc != null) {
      return endAtUtc.toUtc();
    }
    final dateParts = _extractDateParts(appointmentDateStr, appointmentDate);
    final timeParts = _extractTimeParts(endTime);
    if (dateParts != null && timeParts != null) {
      final loc = resolveLocation(timezone);
      var zonedEnd = tz.TZDateTime(
        loc,
        dateParts.year,
        dateParts.month,
        dateParts.day,
        timeParts.hour,
        timeParts.minute,
      ).toUtc();
      if (startUtc != null && zonedEnd.isBefore(startUtc)) {
        zonedEnd = zonedEnd.add(const Duration(days: 1));
      }
      return zonedEnd;
    }
    if (startUtc != null && durationMinutes != null && durationMinutes > 0) {
      return startUtc.toUtc().add(Duration(minutes: durationMinutes));
    }
    return null;
  }

  static DateTime? appointmentStartUtc(PatientAppointment apt) {
    return parseStartInstantUtc(
      startAtUtc: apt.startAtUtc,
      appointmentDateStr: apt.appointmentDateStr,
      appointmentDate: apt.appointmentDate,
      startTime: (apt.startTimeStr != null && apt.startTimeStr!.trim().isNotEmpty)
          ? apt.startTimeStr
          : apt.timeSlot,
      timezone: apt.effectiveTimezone,
    );
  }

  static DateTime? appointmentEndUtc(PatientAppointment apt) {
    final startUtc = appointmentStartUtc(apt);
    return parseEndInstantUtc(
      endAtUtc: apt.endAtUtc,
      startUtc: startUtc,
      appointmentDateStr: apt.appointmentDateStr,
      appointmentDate: apt.appointmentDate,
      endTime: apt.endTimeStr,
      timezone: apt.effectiveTimezone,
      durationMinutes: apt.effectiveDurationMinutes,
    );
  }

  static tz.TZDateTime toZone(DateTime utcInstant, String? ianaTimezone) {
    final loc = resolveLocation(ianaTimezone);
    return tz.TZDateTime.from(utcInstant.toUtc(), loc);
  }

  static DateTime toDeviceLocal(DateTime utcInstant) {
    return utcInstant.toUtc().toLocal();
  }

  static bool _isDateOnlyLocal(DateTime dt) =>
      !dt.isUtc &&
      dt.hour == 0 &&
      dt.minute == 0 &&
      dt.second == 0 &&
      dt.millisecond == 0 &&
      dt.microsecond == 0;

  static DateTime _resolveForFormatting(DateTime dt, String? timezone) {
    // A non-UTC midnight DateTime(y, m, d) represents a calendar date without a
    // time-of-day instant; shifting it via .toUtc() would move it backward
    // across midnight on positive-offset devices.
    if (_isDateOnlyLocal(dt)) {
      return dt;
    }
    if (dt.isUtc || (timezone != null && timezone.trim().isNotEmpty)) {
      return toZone(dt, timezone);
    }
    return dt;
  }

  /// Formats a calendar date-only [DateTime] using its year/month/day fields
  /// directly without any timezone conversion.
  static String formatDateOnly(
    DateTime date, {
    String pattern = 'EEEE, MMMM d, y',
  }) {
    return DateFormat(pattern).format(DateTime(date.year, date.month, date.day));
  }

  /// Formats [utcOrDate] as e.g. `"Saturday, November 28, 2026"`.
  /// UTC instants (`isUtc == true`) are converted into [timezone]; date-only
  /// local `DateTime(y, m, d)` values (`isUtc == false` at `00:00:00`) are
  /// preserved as calendar dates without timezone shifting.
  static String formatFullDate(DateTime utcOrDate, {String? timezone}) {
    final target = _resolveForFormatting(utcOrDate, timezone);
    return DateFormat('EEEE, MMMM d, y').format(target);
  }

  /// Formats [utcOrDate] as e.g. `"Sat, Nov 28, 2026"`.
  /// UTC instants (`isUtc == true`) are converted into [timezone]; date-only
  /// local `DateTime(y, m, d)` values (`isUtc == false` at `00:00:00`) are
  /// preserved as calendar dates without timezone shifting.
  static String formatShortDate(DateTime utcOrDate, {String? timezone}) {
    final target = _resolveForFormatting(utcOrDate, timezone);
    return DateFormat('EEE, MMM d, y').format(target);
  }

  /// Formats [utcOrDate] as e.g. `"Sat, Nov 28"`.
  /// UTC instants (`isUtc == true`) are converted into [timezone]; date-only
  /// local `DateTime(y, m, d)` values (`isUtc == false` at `00:00:00`) are
  /// preserved as calendar dates without timezone shifting.
  static String formatCompactDate(DateTime utcOrDate, {String? timezone}) {
    final target = _resolveForFormatting(utcOrDate, timezone);
    return DateFormat('EEE, MMM d').format(target);
  }

  /// e.g. "09:00 AM"
  static String formatTime12h(DateTime utcInstant, {String? timezone}) {
    final zoned = toZone(utcInstant, timezone);
    return DateFormat('hh:mm a').format(zoned);
  }

  /// e.g. "09:00 AM – 09:30 AM"
  static String formatTimeRange(
    DateTime startUtc,
    DateTime? endUtc, {
    String? timezone,
    int? durationMinutes,
  }) {
    final startStr = formatTime12h(startUtc, timezone: timezone);
    final resolvedEnd = endUtc ??
        (durationMinutes != null && durationMinutes > 0
            ? startUtc.toUtc().add(Duration(minutes: durationMinutes))
            : null);
    if (resolvedEnd == null) return startStr;
    final endStr = formatTime12h(resolvedEnd, timezone: timezone);
    return '$startStr – $endStr';
  }

  /// Canonical timezone label, e.g. "America/New_York (EST)" or "UTC".
  static String formatTimezoneLabel(DateTime utcInstant, String? ianaTimezone) {
    final loc = resolveLocation(ianaTimezone);
    final zoned = tz.TZDateTime.from(utcInstant.toUtc(), loc);
    final abbr = zoned.timeZoneName;
    if (loc.name == 'UTC' || loc.name == 'Etc/UTC') return 'UTC';
    if (abbr == loc.name) return loc.name;
    return '${loc.name} ($abbr)';
  }

  /// Short timezone abbreviation, e.g. "EST", "IST", "UTC".
  static String formatTimezoneAbbr(DateTime utcInstant, String? ianaTimezone) {
    final zoned = toZone(utcInstant, ianaTimezone);
    return zoned.timeZoneName;
  }

  /// Returns device-local equivalent string if the device offset at [utcInstant]
  /// differs from [clinicTimezone]'s offset, or `null` when identical.
  static String? formatLocalEquivalentIfDifferent(
    DateTime utcInstant,
    String? clinicTimezone, {
    Duration? overrideLocalOffset,
    String? overrideLocalZoneName,
  }) {
    final clinicZoned = toZone(utcInstant, clinicTimezone);
    final localDt = toDeviceLocal(utcInstant);
    final localOffset = overrideLocalOffset ?? localDt.timeZoneOffset;
    if (clinicZoned.timeZoneOffset == localOffset) {
      return null;
    }
    final displayLocal = overrideLocalOffset != null
        ? utcInstant.toUtc().add(overrideLocalOffset)
        : localDt;
    final zoneLabel = overrideLocalZoneName ?? localDt.timeZoneName;
    return '${DateFormat('hh:mm a').format(displayLocal)} $zoneLabel (your time)';
  }

  /// Dynamic status/countdown badge relative to [nowUtc] (defaults to current UTC).
  static String formatCountdown(PatientAppointment apt, {DateTime? nowUtc}) {
    final upperRaw = apt.rawStatus?.trim().toUpperCase();
    if (apt.status == AppointmentStatus.cancelled) {
      return upperRaw == 'NO_SHOW' ? 'No Show' : 'Cancelled';
    }
    if (apt.status == AppointmentStatus.completed) {
      return 'Completed';
    }
    if (upperRaw == 'IN_PROGRESS') {
      return 'Checked In';
    }

    final startUtc = appointmentStartUtc(apt);
    if (startUtc == null) {
      return apt.effectiveStatusLabel;
    }
    final endUtc = appointmentEndUtc(apt);
    final now = (nowUtc ?? DateTime.now()).toUtc();

    if (endUtc != null && now.isAfter(endUtc)) {
      return 'Past';
    }
    if (!now.isBefore(startUtc) && (endUtc == null || !now.isAfter(endUtc))) {
      return 'In Progress';
    }

    final tzName = apt.effectiveTimezone;
    final startZone = toZone(startUtc, tzName);
    final nowZone = toZone(now, tzName);
    final startDay = DateTime.utc(startZone.year, startZone.month, startZone.day);
    final nowDay = DateTime.utc(nowZone.year, nowZone.month, nowZone.day);
    final dayDiff = startDay.difference(nowDay).inDays;

    if (dayDiff < 0) {
      return 'Past';
    }

    final diff = startUtc.difference(now);
    if (diff.inHours >= 0 && diff.inHours < 6) {
      if (diff.inHours >= 1) {
        return diff.inHours == 1 ? 'In 1 Hour' : 'In ${diff.inHours} Hours';
      }
      if (dayDiff == 0) {
        return 'Today';
      }
      return 'In < 1 Hour';
    }
    if (dayDiff == 0) {
      return 'Today';
    }
    if (dayDiff == 1) {
      return 'Tomorrow';
    }
    return 'In $dayDiff Days';
  }

  /// Policy-gated early check-in label.
  /// Returns `null` when [apt.facility?.earlyCheckInMinutes] is null or `<= 0`.
  static String? formatEarlyCheckIn(PatientAppointment apt) {
    final mins = apt.facility?.earlyCheckInMinutes;
    if (mins == null || mins <= 0) return null;
    final startUtc = appointmentStartUtc(apt);
    if (startUtc == null) return null;
    final earlyUtc = startUtc.subtract(Duration(minutes: mins));
    return 'Early Check-In ${formatTime12h(earlyUtc, timezone: apt.effectiveTimezone)}';
  }
}
