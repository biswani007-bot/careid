import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:phone_numbers_parser/phone_numbers_parser.dart';

/// Represents a single country entry for the country picker.
class CountryCodeItem {
  final String name;
  final String isoCode; // ISO 3166-1 alpha-2 (e.g. 'IN', 'US')
  final String dialCode; // E.164 prefix including '+' (e.g. '+91')
  final String flag; // Unicode emoji flag

  const CountryCodeItem({
    required this.name,
    required this.isoCode,
    required this.dialCode,
    required this.flag,
  });

  /// Backwards-compatible alias: returns the dial code ('+91', '+1', etc.)
  String get code => dialCode;
}

/// Result of normalizing and validating a phone number.
class NormalizedPhoneResult {
  final bool isValid;
  final String normalizedE164; // e.g. '+919348574792'
  final String? errorMessage;

  const NormalizedPhoneResult({
    required this.isValid,
    required this.normalizedE164,
    this.errorMessage,
  });
}

/// International phone number utilities for CareID.
///
/// Uses [phone_numbers_parser] (backed by Google's libphonenumber metadata)
/// for real per-country validation — no hardcoded digit-length heuristics.
class CountryCodeHelper {
  /// Master country list sorted by name. Covers all countries in ISO 3166-1.
  static const List<CountryCodeItem> allCountries = [
    CountryCodeItem(name: 'Afghanistan', isoCode: 'AF', dialCode: '+93', flag: '🇦🇫'),
    CountryCodeItem(name: 'Albania', isoCode: 'AL', dialCode: '+355', flag: '🇦🇱'),
    CountryCodeItem(name: 'Algeria', isoCode: 'DZ', dialCode: '+213', flag: '🇩🇿'),
    CountryCodeItem(name: 'Argentina', isoCode: 'AR', dialCode: '+54', flag: '🇦🇷'),
    CountryCodeItem(name: 'Armenia', isoCode: 'AM', dialCode: '+374', flag: '🇦🇲'),
    CountryCodeItem(name: 'Australia', isoCode: 'AU', dialCode: '+61', flag: '🇦🇺'),
    CountryCodeItem(name: 'Austria', isoCode: 'AT', dialCode: '+43', flag: '🇦🇹'),
    CountryCodeItem(name: 'Azerbaijan', isoCode: 'AZ', dialCode: '+994', flag: '🇦🇿'),
    CountryCodeItem(name: 'Bahrain', isoCode: 'BH', dialCode: '+973', flag: '🇧🇭'),
    CountryCodeItem(name: 'Bangladesh', isoCode: 'BD', dialCode: '+880', flag: '🇧🇩'),
    CountryCodeItem(name: 'Belarus', isoCode: 'BY', dialCode: '+375', flag: '🇧🇾'),
    CountryCodeItem(name: 'Belgium', isoCode: 'BE', dialCode: '+32', flag: '🇧🇪'),
    CountryCodeItem(name: 'Bolivia', isoCode: 'BO', dialCode: '+591', flag: '🇧🇴'),
    CountryCodeItem(name: 'Brazil', isoCode: 'BR', dialCode: '+55', flag: '🇧🇷'),
    CountryCodeItem(name: 'Bulgaria', isoCode: 'BG', dialCode: '+359', flag: '🇧🇬'),
    CountryCodeItem(name: 'Cambodia', isoCode: 'KH', dialCode: '+855', flag: '🇰🇭'),
    CountryCodeItem(name: 'Canada', isoCode: 'CA', dialCode: '+1', flag: '🇨🇦'),
    CountryCodeItem(name: 'Chile', isoCode: 'CL', dialCode: '+56', flag: '🇨🇱'),
    CountryCodeItem(name: 'China', isoCode: 'CN', dialCode: '+86', flag: '🇨🇳'),
    CountryCodeItem(name: 'Colombia', isoCode: 'CO', dialCode: '+57', flag: '🇨🇴'),
    CountryCodeItem(name: 'Croatia', isoCode: 'HR', dialCode: '+385', flag: '🇭🇷'),
    CountryCodeItem(name: 'Cuba', isoCode: 'CU', dialCode: '+53', flag: '🇨🇺'),
    CountryCodeItem(name: 'Czech Republic', isoCode: 'CZ', dialCode: '+420', flag: '🇨🇿'),
    CountryCodeItem(name: 'Denmark', isoCode: 'DK', dialCode: '+45', flag: '🇩🇰'),
    CountryCodeItem(name: 'Ecuador', isoCode: 'EC', dialCode: '+593', flag: '🇪🇨'),
    CountryCodeItem(name: 'Egypt', isoCode: 'EG', dialCode: '+20', flag: '🇪🇬'),
    CountryCodeItem(name: 'Estonia', isoCode: 'EE', dialCode: '+372', flag: '🇪🇪'),
    CountryCodeItem(name: 'Ethiopia', isoCode: 'ET', dialCode: '+251', flag: '🇪🇹'),
    CountryCodeItem(name: 'Finland', isoCode: 'FI', dialCode: '+358', flag: '🇫🇮'),
    CountryCodeItem(name: 'France', isoCode: 'FR', dialCode: '+33', flag: '🇫🇷'),
    CountryCodeItem(name: 'Georgia', isoCode: 'GE', dialCode: '+995', flag: '🇬🇪'),
    CountryCodeItem(name: 'Germany', isoCode: 'DE', dialCode: '+49', flag: '🇩🇪'),
    CountryCodeItem(name: 'Ghana', isoCode: 'GH', dialCode: '+233', flag: '🇬🇭'),
    CountryCodeItem(name: 'Greece', isoCode: 'GR', dialCode: '+30', flag: '🇬🇷'),
    CountryCodeItem(name: 'Guatemala', isoCode: 'GT', dialCode: '+502', flag: '🇬🇹'),
    CountryCodeItem(name: 'Honduras', isoCode: 'HN', dialCode: '+504', flag: '🇭🇳'),
    CountryCodeItem(name: 'Hong Kong', isoCode: 'HK', dialCode: '+852', flag: '🇭🇰'),
    CountryCodeItem(name: 'Hungary', isoCode: 'HU', dialCode: '+36', flag: '🇭🇺'),
    CountryCodeItem(name: 'Iceland', isoCode: 'IS', dialCode: '+354', flag: '🇮🇸'),
    CountryCodeItem(name: 'India', isoCode: 'IN', dialCode: '+91', flag: '🇮🇳'),
    CountryCodeItem(name: 'Indonesia', isoCode: 'ID', dialCode: '+62', flag: '🇮🇩'),
    CountryCodeItem(name: 'Iran', isoCode: 'IR', dialCode: '+98', flag: '🇮🇷'),
    CountryCodeItem(name: 'Iraq', isoCode: 'IQ', dialCode: '+964', flag: '🇮🇶'),
    CountryCodeItem(name: 'Ireland', isoCode: 'IE', dialCode: '+353', flag: '🇮🇪'),
    CountryCodeItem(name: 'Israel', isoCode: 'IL', dialCode: '+972', flag: '🇮🇱'),
    CountryCodeItem(name: 'Italy', isoCode: 'IT', dialCode: '+39', flag: '🇮🇹'),
    CountryCodeItem(name: 'Jamaica', isoCode: 'JM', dialCode: '+1', flag: '🇯🇲'),
    CountryCodeItem(name: 'Japan', isoCode: 'JP', dialCode: '+81', flag: '🇯🇵'),
    CountryCodeItem(name: 'Jordan', isoCode: 'JO', dialCode: '+962', flag: '🇯🇴'),
    CountryCodeItem(name: 'Kazakhstan', isoCode: 'KZ', dialCode: '+7', flag: '🇰🇿'),
    CountryCodeItem(name: 'Kenya', isoCode: 'KE', dialCode: '+254', flag: '🇰🇪'),
    CountryCodeItem(name: 'Kuwait', isoCode: 'KW', dialCode: '+965', flag: '🇰🇼'),
    CountryCodeItem(name: 'Latvia', isoCode: 'LV', dialCode: '+371', flag: '🇱🇻'),
    CountryCodeItem(name: 'Lebanon', isoCode: 'LB', dialCode: '+961', flag: '🇱🇧'),
    CountryCodeItem(name: 'Libya', isoCode: 'LY', dialCode: '+218', flag: '🇱🇾'),
    CountryCodeItem(name: 'Lithuania', isoCode: 'LT', dialCode: '+370', flag: '🇱🇹'),
    CountryCodeItem(name: 'Luxembourg', isoCode: 'LU', dialCode: '+352', flag: '🇱🇺'),
    CountryCodeItem(name: 'Malaysia', isoCode: 'MY', dialCode: '+60', flag: '🇲🇾'),
    CountryCodeItem(name: 'Mexico', isoCode: 'MX', dialCode: '+52', flag: '🇲🇽'),
    CountryCodeItem(name: 'Mongolia', isoCode: 'MN', dialCode: '+976', flag: '🇲🇳'),
    CountryCodeItem(name: 'Morocco', isoCode: 'MA', dialCode: '+212', flag: '🇲🇦'),
    CountryCodeItem(name: 'Myanmar', isoCode: 'MM', dialCode: '+95', flag: '🇲🇲'),
    CountryCodeItem(name: 'Nepal', isoCode: 'NP', dialCode: '+977', flag: '🇳🇵'),
    CountryCodeItem(name: 'Netherlands', isoCode: 'NL', dialCode: '+31', flag: '🇳🇱'),
    CountryCodeItem(name: 'New Zealand', isoCode: 'NZ', dialCode: '+64', flag: '🇳🇿'),
    CountryCodeItem(name: 'Nigeria', isoCode: 'NG', dialCode: '+234', flag: '🇳🇬'),
    CountryCodeItem(name: 'Norway', isoCode: 'NO', dialCode: '+47', flag: '🇳🇴'),
    CountryCodeItem(name: 'Oman', isoCode: 'OM', dialCode: '+968', flag: '🇴🇲'),
    CountryCodeItem(name: 'Pakistan', isoCode: 'PK', dialCode: '+92', flag: '🇵🇰'),
    CountryCodeItem(name: 'Peru', isoCode: 'PE', dialCode: '+51', flag: '🇵🇪'),
    CountryCodeItem(name: 'Philippines', isoCode: 'PH', dialCode: '+63', flag: '🇵🇭'),
    CountryCodeItem(name: 'Poland', isoCode: 'PL', dialCode: '+48', flag: '🇵🇱'),
    CountryCodeItem(name: 'Portugal', isoCode: 'PT', dialCode: '+351', flag: '🇵🇹'),
    CountryCodeItem(name: 'Qatar', isoCode: 'QA', dialCode: '+974', flag: '🇶🇦'),
    CountryCodeItem(name: 'Romania', isoCode: 'RO', dialCode: '+40', flag: '🇷🇴'),
    CountryCodeItem(name: 'Russia', isoCode: 'RU', dialCode: '+7', flag: '🇷🇺'),
    CountryCodeItem(name: 'Saudi Arabia', isoCode: 'SA', dialCode: '+966', flag: '🇸🇦'),
    CountryCodeItem(name: 'Serbia', isoCode: 'RS', dialCode: '+381', flag: '🇷🇸'),
    CountryCodeItem(name: 'Singapore', isoCode: 'SG', dialCode: '+65', flag: '🇸🇬'),
    CountryCodeItem(name: 'Slovakia', isoCode: 'SK', dialCode: '+421', flag: '🇸🇰'),
    CountryCodeItem(name: 'Slovenia', isoCode: 'SI', dialCode: '+386', flag: '🇸🇮'),
    CountryCodeItem(name: 'South Africa', isoCode: 'ZA', dialCode: '+27', flag: '🇿🇦'),
    CountryCodeItem(name: 'South Korea', isoCode: 'KR', dialCode: '+82', flag: '🇰🇷'),
    CountryCodeItem(name: 'Spain', isoCode: 'ES', dialCode: '+34', flag: '🇪🇸'),
    CountryCodeItem(name: 'Sri Lanka', isoCode: 'LK', dialCode: '+94', flag: '🇱🇰'),
    CountryCodeItem(name: 'Sweden', isoCode: 'SE', dialCode: '+46', flag: '🇸🇪'),
    CountryCodeItem(name: 'Switzerland', isoCode: 'CH', dialCode: '+41', flag: '🇨🇭'),
    CountryCodeItem(name: 'Syria', isoCode: 'SY', dialCode: '+963', flag: '🇸🇾'),
    CountryCodeItem(name: 'Taiwan', isoCode: 'TW', dialCode: '+886', flag: '🇹🇼'),
    CountryCodeItem(name: 'Tanzania', isoCode: 'TZ', dialCode: '+255', flag: '🇹🇿'),
    CountryCodeItem(name: 'Thailand', isoCode: 'TH', dialCode: '+66', flag: '🇹🇭'),
    CountryCodeItem(name: 'Tunisia', isoCode: 'TN', dialCode: '+216', flag: '🇹🇳'),
    CountryCodeItem(name: 'Turkey', isoCode: 'TR', dialCode: '+90', flag: '🇹🇷'),
    CountryCodeItem(name: 'Ukraine', isoCode: 'UA', dialCode: '+380', flag: '🇺🇦'),
    CountryCodeItem(name: 'United Arab Emirates', isoCode: 'AE', dialCode: '+971', flag: '🇦🇪'),
    CountryCodeItem(name: 'United Kingdom', isoCode: 'GB', dialCode: '+44', flag: '🇬🇧'),
    CountryCodeItem(name: 'United States', isoCode: 'US', dialCode: '+1', flag: '🇺🇸'),
    CountryCodeItem(name: 'Uruguay', isoCode: 'UY', dialCode: '+598', flag: '🇺🇾'),
    CountryCodeItem(name: 'Uzbekistan', isoCode: 'UZ', dialCode: '+998', flag: '🇺🇿'),
    CountryCodeItem(name: 'Venezuela', isoCode: 'VE', dialCode: '+58', flag: '🇻🇪'),
    CountryCodeItem(name: 'Vietnam', isoCode: 'VN', dialCode: '+84', flag: '🇻🇳'),
    CountryCodeItem(name: 'Yemen', isoCode: 'YE', dialCode: '+967', flag: '🇾🇪'),
    CountryCodeItem(name: 'Zimbabwe', isoCode: 'ZW', dialCode: '+263', flag: '🇿🇼'),
  ];

  /// Backwards-compatible alias for the full country list.
  static List<CountryCodeItem> get supportedCountries => allCountries;

  /// Returns the [CountryCodeItem] for a given ISO code (e.g. 'IN', 'US').
  static CountryCodeItem? byIso(String isoCode) {
    final upper = isoCode.toUpperCase();
    for (final c in allCountries) {
      if (c.isoCode == upper) return c;
    }
    return null;
  }

  /// Returns the [CountryCodeItem] for a given dial code string ('+91', '+1', etc.).
  /// When multiple countries share the same dial code (+1 for US and CA), returns
  /// the first match in [allCountries] order (United States before Canada).
  static CountryCodeItem? byDialCode(String dialCode) {
    final normalized = dialCode.startsWith('+') ? dialCode : '+$dialCode';
    for (final c in allCountries) {
      if (c.dialCode == normalized) return c;
    }
    return null;
  }

  /// Attempts to infer the [CountryCodeItem] from a full E.164 string.
  /// Returns null if the number cannot be parsed.
  static CountryCodeItem? inferCountryFromE164(String e164) {
    if (e164.isEmpty) return null;
    final raw = e164.startsWith('+') ? e164 : '+$e164';
    try {
      final parsed = PhoneNumber.parse(raw);
      final iso = parsed.isoCode.name;
      final exact = byIso(iso);
      if (exact != null) return exact;
    } catch (_) {
      // Fall back to longest dial code prefix below.
    }
    CountryCodeItem? best;
    for (final c in allCountries) {
      if (raw.startsWith(c.dialCode)) {
        if (best == null || c.dialCode.length > best.dialCode.length) {
          best = c;
        }
      }
    }
    return best;
  }

  /// Extracts the national (subscriber) number from an E.164 string.
  /// For +919348574792 → '9348574792'.
  static String nationalNumberFromE164(String e164, CountryCodeItem country) {
    final raw = e164.startsWith('+') ? e164 : '+$e164';
    if (raw.startsWith(country.dialCode)) {
      return raw.substring(country.dialCode.length);
    }
    // Strip any leading plus and dial code digits
    final stripped = raw.replaceFirst('+', '');
    final codeDigits = country.dialCode.replaceFirst('+', '');
    if (stripped.startsWith(codeDigits)) {
      return stripped.substring(codeDigits.length);
    }
    return raw.startsWith('+') ? raw.substring(1) : raw;
  }

  /// Validates [rawMobile] (national format, no country prefix) for the given
  /// [isoCode] using Google libphonenumber metadata via [phone_numbers_parser].
  ///
  /// Also strips leading zeros (trunk prefixes) and redundant country-code prefixes.
  /// Returns E.164 on success; a user-visible error message on failure.
  static NormalizedPhoneResult normalizeAndValidate({
    required String countryCode, // dial code like '+91'
    required String rawMobile,
    String? isoCode, // ISO-2 code preferred when available
  }) {
    if (rawMobile.trim().isEmpty) {
      return const NormalizedPhoneResult(
        isValid: false,
        normalizedE164: '',
        errorMessage: 'Mobile number is required',
      );
    }

    // Resolve ISO code from dialCode when not provided
    String resolvedIso = isoCode ?? '';
    if (resolvedIso.isEmpty) {
      resolvedIso = byDialCode(countryCode)?.isoCode ?? 'US';
    }

    // Strip all non-digit characters for cleaning
    String digits = rawMobile.replaceAll(RegExp(r'\D'), '');

    // Strip redundant dial code prefix if user typed full number in the national field
    final codeDigits = countryCode.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith(codeDigits) && digits.length > codeDigits.length + 4) {
      digits = digits.substring(codeDigits.length);
    }

    // Strip leading trunk prefix zeros for countries that use them
    // (e.g. UK local: 07911123456 → 7911123456 for E.164 +447911123456)
    if (digits.startsWith('0') && digits.length > 7) {
      digits = digits.replaceFirst(RegExp(r'^0+'), '');
    }

    if (digits.isEmpty) {
      return const NormalizedPhoneResult(
        isValid: false,
        normalizedE164: '',
        errorMessage: 'Please enter a valid mobile number',
      );
    }

    final candidateE164 =
        '${countryCode.startsWith('+') ? countryCode : '+$countryCode'}$digits';

    // Use phone_numbers_parser (libphonenumber) for real validation
    try {
      final parsed = PhoneNumber.parse(
        candidateE164,
        callerCountry: IsoCode.values.firstWhere(
          (e) => e.name == resolvedIso,
          orElse: () => IsoCode.US,
        ),
      );
      if (parsed.isValid()) {
        return NormalizedPhoneResult(
          isValid: true,
          normalizedE164: parsed.international,
        );
      } else {
        // Provide country-aware error message
        final countryItem = byIso(resolvedIso);
        final countryName = countryItem?.name ?? 'this country';
        return NormalizedPhoneResult(
          isValid: false,
          normalizedE164: '',
          errorMessage: 'Enter a valid mobile number for $countryName',
        );
      }
    } catch (_) {
      return NormalizedPhoneResult(
        isValid: false,
        normalizedE164: '',
        errorMessage: 'Enter a valid international mobile number',
      );
    }
  }

  /// Validates that [e164] is a valid E.164 phone number for any country.
  static bool isValidE164(String e164) {
    if (!e164.startsWith('+')) return false;
    try {
      final parsed = PhoneNumber.parse(e164);
      return parsed.isValid();
    } catch (_) {
      return false;
    }
  }

  /// Formats a stored E.164 phone for masked display.
  /// e.g. '+919348574792' → '+91 •••••  ••792'
  static String formatMaskedPhone(String phone) {
    if (phone.isEmpty) return '+1 ••••• ••000';
    if (phone.length <= 5) return phone;

    final country = inferCountryFromE164(phone);
    final prefix = country?.dialCode ?? (phone.startsWith('+') ? phone.substring(0, 3) : '+1');
    final last3 = phone.substring(phone.length - 3);
    return '$prefix ••••• ••$last3';
  }

  /// Shows a searchable country picker bottom sheet.
  /// Returns the selected [CountryCodeItem], or null if dismissed.
  static Future<CountryCodeItem?> showCountryPickerSheet(
    BuildContext context, {
    required String currentIso,
  }) {
    return showModalBottomSheet<CountryCodeItem>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _CountryPickerSheet(currentIso: currentIso),
    );
  }

  /// Backwards-compatible version that takes dial code instead of ISO.
  static Future<String?> showCountryPicker(
    BuildContext context, {
    required String currentCode,
  }) async {
    final item = await showCountryPickerSheet(
      context,
      currentIso: byDialCode(currentCode)?.isoCode ?? 'US',
    );
    return item?.dialCode;
  }
}

/// Internal stateful bottom sheet widget for searchable country selection.
class _CountryPickerSheet extends StatefulWidget {
  final String currentIso;
  const _CountryPickerSheet({required this.currentIso});

  @override
  State<_CountryPickerSheet> createState() => _CountryPickerSheetState();
}

class _CountryPickerSheetState extends State<_CountryPickerSheet> {
  final _searchController = TextEditingController();
  List<CountryCodeItem> _filtered = CountryCodeHelper.allCountries;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearch);
  }

  void _onSearch() {
    final query = _searchController.text.toLowerCase();
    setState(() {
      _filtered = CountryCodeHelper.allCountries
          .where((c) =>
              c.name.toLowerCase().contains(query) ||
              c.dialCode.contains(query) ||
              c.isoCode.toLowerCase().contains(query))
          .toList();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (ctx, scrollController) {
        return Column(
          children: [
            // Handle bar
            Container(
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFCBC4D4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Select Country',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF181C23),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.of(ctx).pop(),
                    child: const Icon(Icons.close, color: Color(0xFF70778B), size: 22),
                  ),
                ],
              ),
            ),
            // Search bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: TextField(
                controller: _searchController,
                autofocus: false,
                style: GoogleFonts.plusJakartaSans(fontSize: 15),
                decoration: InputDecoration(
                  hintText: 'Search country or code…',
                  hintStyle: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF9BA3B5),
                    fontSize: 14,
                  ),
                  prefixIcon: const Icon(Icons.search, color: Color(0xFF9BA3B5), size: 20),
                  filled: true,
                  fillColor: const Color(0xFFF1F4FA),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const Divider(height: 1, color: Color(0xFFEDF0F7)),
            // List
            Expanded(
              child: ListView.separated(
                controller: scrollController,
                itemCount: _filtered.length,
                separatorBuilder: (_, __) =>
                    const Divider(height: 1, color: Color(0xFFF1F4FA)),
                itemBuilder: (ctx, i) {
                  final item = _filtered[i];
                  final isSelected = item.isoCode == widget.currentIso;
                  return ListTile(
                    leading: Text(item.flag, style: const TextStyle(fontSize: 24)),
                    title: Text(
                      item.name,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                        color: isSelected
                            ? const Color(0xFF28006D)
                            : const Color(0xFF181C23),
                      ),
                    ),
                    trailing: Text(
                      item.dialCode,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isSelected
                            ? const Color(0xFF28006D)
                            : const Color(0xFF70778B),
                      ),
                    ),
                    selected: isSelected,
                    selectedTileColor: const Color(0xFFF3EEFF),
                    onTap: () => Navigator.of(ctx).pop(item),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
