import '../../data/models/api_models.dart';

/// Formats a [DateTime] using the device's local calendar date as `YYYY-MM-DD`.
String formatLocalCalendarDate(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

/// Extracts the `YYYY-MM-DD` calendar date prefix from an appointment date string.
String extractCalendarDate(String rawDate) {
  final trimmed = rawDate.trim();
  if (trimmed.length >= 10) {
    return trimmed.substring(0, 10);
  }
  return trimmed;
}

/// Eligible daily appointments exclude CANCELLED and NO_SHOW.
bool isEligibleDailyStatus(String status) {
  final upper = status.trim().toUpperCase();
  return upper != 'CANCELLED' && upper != 'NO_SHOW';
}

/// Upcoming appointments exclude COMPLETED, CANCELLED, and NO_SHOW.
bool isUpcomingStatus(String status) {
  final upper = status.trim().toUpperCase();
  return upper != 'COMPLETED' && upper != 'CANCELLED' && upper != 'NO_SHOW';
}

bool isCompletedStatus(String status) {
  return status.trim().toUpperCase() == 'COMPLETED';
}

bool isCancelledStatus(String status) {
  return status.trim().toUpperCase() == 'CANCELLED';
}

/// Returns true if [rawDate] is on or after [todayStr] (`YYYY-MM-DD`).
bool isOnOrAfterCalendarDate(String rawDate, String todayStr) {
  final datePart = extractCalendarDate(rawDate);
  if (datePart.length != 10) return false;
  return datePart.compareTo(todayStr) >= 0;
}

/// Counts eligible daily appointments (all non-cancelled, non-no-show) for [dateStr].
int countEligibleAppointmentsForDate(
  Iterable<AppointmentModel> appointments,
  String dateStr,
) {
  return appointments
      .where(
        (apt) =>
            extractCalendarDate(apt.appointmentDate) == dateStr &&
            isEligibleDailyStatus(apt.status),
      )
      .length;
}

/// Counts unique clinical patients with eligible appointments on [dateStr].
int countUniquePatientsForDate(
  Iterable<AppointmentModel> appointments,
  String dateStr,
) {
  final seenSubjects = <String>{};
  for (final apt in appointments) {
    if (extractCalendarDate(apt.appointmentDate) != dateStr) continue;
    if (!isEligibleDailyStatus(apt.status)) continue;

    final subjectKey =
        apt.effectiveSubjectId ??
        apt.familyMemberId ??
        apt.patientProfileId ??
        apt.id;
    seenSubjects.add(subjectKey);
  }
  return seenSubjects.length;
}

/// Formats the dynamic caseload subtitle without fabricated triage counts.
String formatCaseloadSummary(int eligibleScheduledCount) {
  final noun = eligibleScheduledCount == 1 ? 'visit' : 'visits';
  return '$eligibleScheduledCount scheduled $noun • Triage status unavailable';
}
