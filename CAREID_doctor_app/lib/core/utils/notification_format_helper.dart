enum NotificationDateGroup { today, yesterday, earlier }

class NotificationFormatHelper {
  /// Classifies a timestamp string or DateTime into today / yesterday / earlier
  /// using the local calendar date.
  static NotificationDateGroup classifyDateGroup(
    String? rawIso, {
    DateTime? now,
  }) {
    final parsed = rawIso != null ? DateTime.tryParse(rawIso)?.toLocal() : null;
    if (parsed == null) return NotificationDateGroup.earlier;

    final ref = (now ?? DateTime.now()).toLocal();
    final todayDate = DateTime(ref.year, ref.month, ref.day);
    final yesterdayDate = todayDate.subtract(const Duration(days: 1));
    final itemDate = DateTime(parsed.year, parsed.month, parsed.day);

    if (itemDate == todayDate) return NotificationDateGroup.today;
    if (itemDate == yesterdayDate) return NotificationDateGroup.yesterday;
    return NotificationDateGroup.earlier;
  }

  /// Formats a raw notification type enum (e.g. LEGAL_CONSENT) into a
  /// human-readable label.
  static String formatNotificationType(
    String? rawType, {
    String languageCode = 'en',
  }) {
    if (rawType == null || rawType.trim().isEmpty) {
      return languageCode == 'es' ? 'Info' : 'Info';
    }
    final normalized = rawType.trim().toUpperCase();
    const enMap = <String, String>{
      'LEGAL_CONSENT': 'Legal Consent',
      'APPOINTMENT_REMINDER': 'Appointment Reminder',
      'APPOINTMENT_CONFIRMED': 'Appointment Confirmed',
      'APPOINTMENT_CANCELLED': 'Appointment Cancelled',
      'APPOINTMENT_RESCHEDULED': 'Appointment Rescheduled',
      'LAB_RESULT': 'Lab Result',
      'CRITICAL_ALERT': 'Critical Alert',
      'REFERRAL_RECEIVED': 'Referral Received',
      'REFERRAL_UPDATE': 'Referral Update',
      'PRESCRIPTION_UPDATE': 'Prescription Update',
      'SYSTEM_ALERT': 'System Alert',
    };
    const esMap = <String, String>{
      'LEGAL_CONSENT': 'Consentimiento legal',
      'APPOINTMENT_REMINDER': 'Recordatorio de cita',
      'APPOINTMENT_CONFIRMED': 'Cita confirmada',
      'APPOINTMENT_CANCELLED': 'Cita cancelada',
      'APPOINTMENT_RESCHEDULED': 'Cita reprogramada',
      'LAB_RESULT': 'Resultado de laboratorio',
      'CRITICAL_ALERT': 'Alerta crítica',
      'REFERRAL_RECEIVED': 'Referencia recibida',
      'REFERRAL_UPDATE': 'Actualización de referencia',
      'PRESCRIPTION_UPDATE': 'Actualización de receta',
      'SYSTEM_ALERT': 'Alerta del sistema',
    };
    final map = languageCode == 'es' ? esMap : enMap;
    if (map.containsKey(normalized)) return map[normalized]!;

    final words = normalized
        .split('_')
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
        .toList();
    return words.isEmpty ? 'Info' : words.join(' ');
  }

  static String formatUnreadSummary(int unreadCount) {
    if (unreadCount <= 0) return 'You are all caught up.';
    return 'You have $unreadCount unread ${unreadCount == 1 ? 'notification' : 'notifications'}.';
  }
}
