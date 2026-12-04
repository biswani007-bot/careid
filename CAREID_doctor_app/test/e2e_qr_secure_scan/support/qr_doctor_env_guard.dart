/// Hard safety guards preventing Doctor QR E2E tests from ever targeting
/// production CareID hosts, Postgres port 5432, or mutating seeded accounts
/// (`+16505550003`, `+16505550004`).
class QrDoctorEnvGuard {
  static const Set<String> protectedSeededPhones = {
    '+16505550003',
    '+16505550004',
  };

  static final RegExp isolatedSyntheticPhonePattern = RegExp(
    r'^\+16505559\d{3}$',
  );

  static const List<String> forbiddenHostFragments = [
    '360api.vnvision.in',
    'qr.vnvision.in',
    '.vnvision.in',
    '.careid.in',
    'prod.',
  ];

  /// Ensures any API base URL used by Doctor E2E tests targets local
  /// integration (`127.0.0.1` / `localhost`) and never production or port 5432.
  static void assertSafeApiBaseUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      throw StateError('QrDoctorEnvGuard: Invalid API base URL "$rawUrl".');
    }

    final lower = trimmed.toLowerCase();
    for (final fragment in forbiddenHostFragments) {
      if (lower.contains(fragment)) {
        throw StateError(
          'QrDoctorEnvGuard: Blocked forbidden production URL "$rawUrl" ($fragment).',
        );
      }
    }
    if (uri.port == 5432 || lower.contains(':5432')) {
      throw StateError(
        'QrDoctorEnvGuard: Blocked forbidden database port 5432 in "$rawUrl".',
      );
    }

    final host = uri.host.toLowerCase();
    if (host != '127.0.0.1' && host != 'localhost') {
      throw StateError(
        'QrDoctorEnvGuard: Only localhost/127.0.0.1 API base URLs are permitted, got "$rawUrl".',
      );
    }
  }

  /// Ensures synthetic test accounts never touch protected seeded accounts
  /// (`+16505550003` / `+16505550004`) and stay within `+16505559xxx`.
  static void assertSyntheticPhone(String phone) {
    final normalized = phone.trim();
    if (protectedSeededPhones.contains(normalized)) {
      throw StateError(
        'QrDoctorEnvGuard: Protected seeded account "$normalized" must not be mutated or seeded in E2E tests.',
      );
    }
    if (!isolatedSyntheticPhonePattern.hasMatch(normalized)) {
      throw StateError(
        'QrDoctorEnvGuard: Phone "$normalized" is outside isolated synthetic range +16505559xxx.',
      );
    }
  }
}
