import 'package:flutter/material.dart';
import '../constants/api_constants.dart';
import '../services/session_service.dart';

class PatientAvatarHelper {
  /// Returns a clean, consistent initials string (e.g. "BW", "JD", "SJ", "P")
  static String getInitials(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';

    const leadingTitles = {'dr', 'mr', 'ms', 'mrs', 'miss', 'prof', 'rev'};
    const trailingCreds = {
      'md',
      'do',
      'dvm',
      'phd',
      'mbbs',
      'dds',
      'dmd',
      'od',
      'np',
      'pa',
      'rn',
      'facp',
      'facs',
      'mph',
      'ms',
      'jr',
      'sr',
      'ii',
      'iii',
    };

    final rawParts = trimmed
        .split(RegExp(r'[\s,]+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (rawParts.isEmpty) return '?';

    final cleaned = List<String>.from(rawParts);
    while (cleaned.length > 1) {
      final norm = cleaned.first.replaceAll('.', '').toLowerCase();
      if (leadingTitles.contains(norm)) {
        cleaned.removeAt(0);
      } else {
        break;
      }
    }
    while (cleaned.length > 1) {
      final norm = cleaned.last.replaceAll('.', '').toLowerCase();
      if (trailingCreds.contains(norm)) {
        cleaned.removeLast();
      } else {
        break;
      }
    }

    final parts = cleaned.isNotEmpty ? cleaned : rawParts;
    if (parts.length == 1) {
      return parts[0].isNotEmpty ? parts[0].substring(0, 1).toUpperCase() : '?';
    }
    final first = parts[0].isNotEmpty ? parts[0].substring(0, 1).toUpperCase() : '';
    final last = parts.last.isNotEmpty ? parts.last.substring(0, 1).toUpperCase() : '';
    return '$first$last';
  }

  /// Formats raw clinical enum strings to human-readable strings
  static String formatGender(String? rawGender) {
    if (rawGender == null || rawGender.trim().isEmpty || rawGender.trim().toUpperCase() == 'UNKNOWN') {
      return 'Not recorded';
    }
    final g = rawGender.toUpperCase();
    if (g == 'MALE') return 'Male';
    if (g == 'FEMALE') return 'Female';
    if (g == 'OTHER') return 'Other';
    // Fallback title-case
    return rawGender[0].toUpperCase() + rawGender.substring(1).toLowerCase();
  }

  /// Formats raw blood group enum (e.g. AB_POSITIVE -> AB+, O_NEGATIVE -> O-)
  static String formatBloodGroup(String? rawBlood) {
    if (rawBlood == null || rawBlood.isEmpty) return 'Unknown';
    final b = rawBlood.toUpperCase().trim();
    if (b.contains('AB_POS') || b == 'AB+' || b == 'AB_POSITIVE') return 'AB+';
    if (b.contains('AB_NEG') || b == 'AB-' || b == 'AB_NEGATIVE') return 'AB-';
    if (b.contains('A_POS') || b == 'A+' || b == 'A_POSITIVE') return 'A+';
    if (b.contains('A_NEG') || b == 'A-' || b == 'A_NEGATIVE') return 'A-';
    if (b.contains('B_POS') || b == 'B+' || b == 'B_POSITIVE') return 'B+';
    if (b.contains('B_NEG') || b == 'B-' || b == 'B_NEGATIVE') return 'B-';
    if (b.contains('O_POS') || b == 'O+' || b == 'O_POSITIVE') return 'O+';
    if (b.contains('O_NEG') || b == 'O-' || b == 'O_NEGATIVE') return 'O-';
    // Strip trailing Positive/Negative text if already present
    return b.replaceAll('_', ' ');
  }

  /// Formats age display gracefully
  static String formatAge(dynamic age, {String? dateOfBirth}) {
    if (age != null) {
      final a = int.tryParse(age.toString());
      if (a != null && a > 0) return '$a yrs';
    }
    if (dateOfBirth != null && dateOfBirth.isNotEmpty) {
      final dob = DateTime.tryParse(dateOfBirth);
      if (dob != null) {
        final now = DateTime.now();
        int calculated = now.year - dob.year;
        if (now.month < dob.month || (now.month == dob.month && now.day < dob.day)) {
          calculated--;
        }
        if (calculated >= 0) return '$calculated yrs';
      }
    }
    return '--';
  }

  /// Resolves a backend photo path or URL into a full HTTP URL using the
  /// active [ApiConstants.baseUrl] origin.
  /// Returns null for empty values or hardcoded asset paths.
  static String? resolvePhotoUrl(String? rawUrl) {
    if (rawUrl == null) return null;
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty ||
        trimmed.startsWith('assets/') ||
        trimmed.toLowerCase() == 'null') {
      return null;
    }
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    final baseUri = Uri.tryParse(ApiConstants.baseUrl);
    final origin = (baseUri != null && baseUri.hasScheme && baseUri.host.isNotEmpty)
        ? '${baseUri.scheme}://${baseUri.host}${baseUri.hasPort ? ':${baseUri.port}' : ''}'
        : 'http://127.0.0.1:3001';
    if (trimmed.startsWith('/')) {
      return '$origin$trimmed';
    }
    return '${ApiConstants.baseUrl}/$trimmed';
  }

  /// Builds a neutral CircleAvatar with initials or authenticated real network image.
  /// NEVER falls back to hardcoded stock assets!
  static Widget buildAvatar({
    required String name,
    String? photoUrl,
    String? authToken,
    double radius = 24,
    Color backgroundColor = const Color(0xFFE8DDFF),
    Color textColor = const Color(0xFF5B14B8),
    double? fontSize,
  }) {
    final initials = getInitials(name);
    final fs = fontSize ?? (radius * 0.75);

    Widget initialsWidget() => CircleAvatar(
          radius: radius,
          backgroundColor: backgroundColor,
          child: Text(
            initials,
            style: TextStyle(
              fontSize: fs,
              fontWeight: FontWeight.w700,
              color: textColor,
            ),
          ),
        );

    final fullUrl = resolvePhotoUrl(photoUrl);
    if (fullUrl == null) {
      return initialsWidget();
    }

    Widget buildNetworkImage(String? token) {
      final headers = (token != null && token.isNotEmpty)
          ? <String, String>{'Authorization': 'Bearer $token'}
          : null;
      return ClipOval(
        child: Image.network(
          fullUrl,
          key: ValueKey('$fullUrl|${token ?? ''}'),
          headers: headers,
          width: radius * 2,
          height: radius * 2,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => initialsWidget(),
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return initialsWidget();
          },
        ),
      );
    }

    final effectiveToken = authToken ?? SessionService().cachedAccessToken;
    if (effectiveToken != null) {
      return buildNetworkImage(effectiveToken);
    }

    return FutureBuilder<String?>(
      future: SessionService().getAccessToken(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return initialsWidget();
        }
        return buildNetworkImage(snapshot.data);
      },
    );
  }

  /// Calculates age in years from either a positive numeric age or a dateOfBirth string.
  /// Returns 0 if both are missing or invalid.
  static int calculateAge(dynamic ageValue, dynamic dobValue) {
    final parsedAge = int.tryParse(ageValue?.toString() ?? '');
    if (parsedAge != null && parsedAge > 0) {
      return parsedAge;
    }
    final dobStr = dobValue?.toString();
    if (dobStr != null && dobStr.isNotEmpty) {
      final dob = DateTime.tryParse(dobStr);
      if (dob != null) {
        final now = DateTime.now();
        int age = now.year - dob.year;
        if (now.month < dob.month || (now.month == dob.month && now.day < dob.day)) {
          age--;
        }
        return age >= 0 ? age : 0;
      }
    }
    return 0;
  }
}
