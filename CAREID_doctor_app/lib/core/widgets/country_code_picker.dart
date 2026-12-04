import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class CountryDialCode {
  final String name;
  final String isoCode;
  final String dialCode;
  final int minLength;
  final int maxLength;

  const CountryDialCode({
    required this.name,
    required this.isoCode,
    required this.dialCode,
    this.minLength = 6,
    this.maxLength = 14,
  });

  String formatE164(String nationalDigits) {
    final clean = nationalDigits.replaceAll(RegExp(r'[^0-9]'), '');
    return '+$dialCode$clean';
  }

  String? validateNationalNumber(String? value) {
    final clean = (value ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (clean.isEmpty) {
      return 'Mobile number is required';
    }
    if (clean.length < minLength || clean.length > maxLength) {
      return 'Enter $minLength-$maxLength digits for $name (+$dialCode)';
    }
    return null;
  }
}

const List<CountryDialCode> kInternationalCountries = [
  CountryDialCode(name: 'Afghanistan', isoCode: 'AF', dialCode: '93', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Albania', isoCode: 'AL', dialCode: '355', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Algeria', isoCode: 'DZ', dialCode: '213', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Andorra', isoCode: 'AD', dialCode: '376', minLength: 6, maxLength: 9),
  CountryDialCode(name: 'Angola', isoCode: 'AO', dialCode: '244', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Argentina', isoCode: 'AR', dialCode: '54', minLength: 10, maxLength: 11),
  CountryDialCode(name: 'Armenia', isoCode: 'AM', dialCode: '374', minLength: 8, maxLength: 8),
  CountryDialCode(name: 'Australia', isoCode: 'AU', dialCode: '61', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Austria', isoCode: 'AT', dialCode: '43', minLength: 10, maxLength: 13),
  CountryDialCode(name: 'Azerbaijan', isoCode: 'AZ', dialCode: '994', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Bahrain', isoCode: 'BH', dialCode: '973', minLength: 8, maxLength: 8),
  CountryDialCode(name: 'Bangladesh', isoCode: 'BD', dialCode: '880', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'Belarus', isoCode: 'BY', dialCode: '375', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Belgium', isoCode: 'BE', dialCode: '32', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Bolivia', isoCode: 'BO', dialCode: '591', minLength: 8, maxLength: 8),
  CountryDialCode(name: 'Bosnia & Herzegovina', isoCode: 'BA', dialCode: '387', minLength: 8, maxLength: 9),
  CountryDialCode(name: 'Brazil', isoCode: 'BR', dialCode: '55', minLength: 10, maxLength: 11),
  CountryDialCode(name: 'Brunei', isoCode: 'BN', dialCode: '673', minLength: 7, maxLength: 7),
  CountryDialCode(name: 'Bulgaria', isoCode: 'BG', dialCode: '359', minLength: 8, maxLength: 9),
  CountryDialCode(name: 'Cambodia', isoCode: 'KH', dialCode: '855', minLength: 8, maxLength: 9),
  CountryDialCode(name: 'Cameroon', isoCode: 'CM', dialCode: '237', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Canada', isoCode: 'CA', dialCode: '1', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'Chile', isoCode: 'CL', dialCode: '56', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'China', isoCode: 'CN', dialCode: '86', minLength: 11, maxLength: 11),
  CountryDialCode(name: 'Colombia', isoCode: 'CO', dialCode: '57', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'Costa Rica', isoCode: 'CR', dialCode: '506', minLength: 8, maxLength: 8),
  CountryDialCode(name: 'Croatia', isoCode: 'HR', dialCode: '385', minLength: 8, maxLength: 9),
  CountryDialCode(name: 'Cuba', isoCode: 'CU', dialCode: '53', minLength: 8, maxLength: 8),
  CountryDialCode(name: 'Cyprus', isoCode: 'CY', dialCode: '357', minLength: 8, maxLength: 8),
  CountryDialCode(name: 'Czech Republic', isoCode: 'CZ', dialCode: '420', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Denmark', isoCode: 'DK', dialCode: '45', minLength: 8, maxLength: 8),
  CountryDialCode(name: 'Dominican Republic', isoCode: 'DO', dialCode: '1', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'Ecuador', isoCode: 'EC', dialCode: '593', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Egypt', isoCode: 'EG', dialCode: '20', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'Estonia', isoCode: 'EE', dialCode: '372', minLength: 7, maxLength: 8),
  CountryDialCode(name: 'Ethiopia', isoCode: 'ET', dialCode: '251', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Finland', isoCode: 'FI', dialCode: '358', minLength: 9, maxLength: 10),
  CountryDialCode(name: 'France', isoCode: 'FR', dialCode: '33', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Georgia', isoCode: 'GE', dialCode: '995', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Germany', isoCode: 'DE', dialCode: '49', minLength: 10, maxLength: 11),
  CountryDialCode(name: 'Ghana', isoCode: 'GH', dialCode: '233', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Greece', isoCode: 'GR', dialCode: '30', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'Guatemala', isoCode: 'GT', dialCode: '502', minLength: 8, maxLength: 8),
  CountryDialCode(name: 'Hong Kong', isoCode: 'HK', dialCode: '852', minLength: 8, maxLength: 8),
  CountryDialCode(name: 'Hungary', isoCode: 'HU', dialCode: '36', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Iceland', isoCode: 'IS', dialCode: '354', minLength: 7, maxLength: 7),
  CountryDialCode(name: 'India', isoCode: 'IN', dialCode: '91', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'Indonesia', isoCode: 'ID', dialCode: '62', minLength: 9, maxLength: 12),
  CountryDialCode(name: 'Iran', isoCode: 'IR', dialCode: '98', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'Iraq', isoCode: 'IQ', dialCode: '964', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'Ireland', isoCode: 'IE', dialCode: '353', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Israel', isoCode: 'IL', dialCode: '972', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Italy', isoCode: 'IT', dialCode: '39', minLength: 9, maxLength: 10),
  CountryDialCode(name: 'Jamaica', isoCode: 'JM', dialCode: '1', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'Japan', isoCode: 'JP', dialCode: '81', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'Jordan', isoCode: 'JO', dialCode: '962', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Kazakhstan', isoCode: 'KZ', dialCode: '7', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'Kenya', isoCode: 'KE', dialCode: '254', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Kuwait', isoCode: 'KW', dialCode: '965', minLength: 8, maxLength: 8),
  CountryDialCode(name: 'Latvia', isoCode: 'LV', dialCode: '371', minLength: 8, maxLength: 8),
  CountryDialCode(name: 'Lebanon', isoCode: 'LB', dialCode: '961', minLength: 7, maxLength: 8),
  CountryDialCode(name: 'Lithuania', isoCode: 'LT', dialCode: '370', minLength: 8, maxLength: 8),
  CountryDialCode(name: 'Luxembourg', isoCode: 'LU', dialCode: '352', minLength: 8, maxLength: 9),
  CountryDialCode(name: 'Malaysia', isoCode: 'MY', dialCode: '60', minLength: 9, maxLength: 10),
  CountryDialCode(name: 'Maldives', isoCode: 'MV', dialCode: '960', minLength: 7, maxLength: 7),
  CountryDialCode(name: 'Malta', isoCode: 'MT', dialCode: '356', minLength: 8, maxLength: 8),
  CountryDialCode(name: 'Mauritius', isoCode: 'MU', dialCode: '230', minLength: 8, maxLength: 8),
  CountryDialCode(name: 'Mexico', isoCode: 'MX', dialCode: '52', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'Morocco', isoCode: 'MA', dialCode: '212', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Myanmar', isoCode: 'MM', dialCode: '95', minLength: 8, maxLength: 10),
  CountryDialCode(name: 'Nepal', isoCode: 'NP', dialCode: '977', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'Netherlands', isoCode: 'NL', dialCode: '31', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'New Zealand', isoCode: 'NZ', dialCode: '64', minLength: 8, maxLength: 10),
  CountryDialCode(name: 'Nigeria', isoCode: 'NG', dialCode: '234', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'Norway', isoCode: 'NO', dialCode: '47', minLength: 8, maxLength: 8),
  CountryDialCode(name: 'Oman', isoCode: 'OM', dialCode: '968', minLength: 8, maxLength: 8),
  CountryDialCode(name: 'Pakistan', isoCode: 'PK', dialCode: '92', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'Panama', isoCode: 'PA', dialCode: '507', minLength: 8, maxLength: 8),
  CountryDialCode(name: 'Peru', isoCode: 'PE', dialCode: '51', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Philippines', isoCode: 'PH', dialCode: '63', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'Poland', isoCode: 'PL', dialCode: '48', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Portugal', isoCode: 'PT', dialCode: '351', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Qatar', isoCode: 'QA', dialCode: '974', minLength: 8, maxLength: 8),
  CountryDialCode(name: 'Romania', isoCode: 'RO', dialCode: '40', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Russia', isoCode: 'RU', dialCode: '7', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'Saudi Arabia', isoCode: 'SA', dialCode: '966', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Serbia', isoCode: 'RS', dialCode: '381', minLength: 8, maxLength: 9),
  CountryDialCode(name: 'Singapore', isoCode: 'SG', dialCode: '65', minLength: 8, maxLength: 8),
  CountryDialCode(name: 'Slovakia', isoCode: 'SK', dialCode: '421', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Slovenia', isoCode: 'SI', dialCode: '386', minLength: 8, maxLength: 8),
  CountryDialCode(name: 'South Africa', isoCode: 'ZA', dialCode: '27', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'South Korea', isoCode: 'KR', dialCode: '82', minLength: 9, maxLength: 10),
  CountryDialCode(name: 'Spain', isoCode: 'ES', dialCode: '34', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Sri Lanka', isoCode: 'LK', dialCode: '94', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Sweden', isoCode: 'SE', dialCode: '46', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Switzerland', isoCode: 'CH', dialCode: '41', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Taiwan', isoCode: 'TW', dialCode: '886', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Tanzania', isoCode: 'TZ', dialCode: '255', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Thailand', isoCode: 'TH', dialCode: '66', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Turkey', isoCode: 'TR', dialCode: '90', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'UAE', isoCode: 'AE', dialCode: '971', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Uganda', isoCode: 'UG', dialCode: '256', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Ukraine', isoCode: 'UA', dialCode: '380', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'United Kingdom', isoCode: 'GB', dialCode: '44', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'United States', isoCode: 'US', dialCode: '1', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'Uruguay', isoCode: 'UY', dialCode: '598', minLength: 8, maxLength: 8),
  CountryDialCode(name: 'Uzbekistan', isoCode: 'UZ', dialCode: '998', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Venezuela', isoCode: 'VE', dialCode: '58', minLength: 10, maxLength: 10),
  CountryDialCode(name: 'Vietnam', isoCode: 'VN', dialCode: '84', minLength: 9, maxLength: 10),
  CountryDialCode(name: 'Zambia', isoCode: 'ZM', dialCode: '260', minLength: 9, maxLength: 9),
  CountryDialCode(name: 'Zimbabwe', isoCode: 'ZW', dialCode: '263', minLength: 9, maxLength: 9),
];

CountryDialCode defaultCountryDialCode() =>
    kInternationalCountries.firstWhere((c) => c.isoCode == 'IN');

Future<CountryDialCode?> showCountryDialCodePicker(
  BuildContext context, {
  required CountryDialCode selected,
}) {
  return showModalBottomSheet<CountryDialCode>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) {
      String query = '';
      return StatefulBuilder(
        builder: (ctx, setModalState) {
          final q = query.trim().toLowerCase();
          final filtered = kInternationalCountries.where((c) {
            if (q.isEmpty) return true;
            return c.name.toLowerCase().contains(q) ||
                c.isoCode.toLowerCase().contains(q) ||
                c.dialCode.contains(q.replaceAll('+', ''));
          }).toList();

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.75,
            minChildSize: 0.5,
            maxChildSize: 0.9,
            builder: (_, scrollController) => Column(
              children: [
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    'Select Country',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    key: const Key('country_search_field'),
                    autofocus: true,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Search country, ISO, or code (+91)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (v) => setModalState(() => query = v),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView.builder(
                    controller: scrollController,
                    itemCount: filtered.length,
                    itemBuilder: (_, idx) {
                      final country = filtered[idx];
                      final isSelected = country.isoCode == selected.isoCode;
                      return ListTile(
                        dense: true,
                        title: Text(
                          country.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(country.isoCode),
                        trailing: Text(
                          '+${country.dialCode}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        selected: isSelected,
                        onTap: () => Navigator.pop(ctx, country),
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

class CountryCodeSelectorButton extends StatelessWidget {
  final CountryDialCode selected;
  final ValueChanged<CountryDialCode> onSelected;

  const CountryCodeSelectorButton({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: const Key('country_code_selector'),
      onTap: () async {
        final picked = await showCountryDialCodePicker(
          context,
          selected: selected,
        );
        if (picked != null) {
          onSelected(picked);
        }
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF7A7583)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${selected.isoCode} +${selected.dialCode}',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF1D1B20),
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.arrow_drop_down, size: 18, color: Color(0xFF494552)),
          ],
        ),
      ),
    );
  }
}
