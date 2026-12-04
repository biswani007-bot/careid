import 'package:flutter_test/flutter_test.dart';
import 'package:care_id_patient_app/core/utils/country_code_helper.dart';

void main() {
  group('CountryCodeHelper - Multi-Country Phone Validation', () {
    test('India (+91) - valid and invalid numbers', () {
      final valid = CountryCodeHelper.normalizeAndValidate(
        countryCode: '+91',
        rawMobile: '9348574792',
        isoCode: 'IN',
      );
      expect(valid.isValid, isTrue);
      expect(valid.normalizedE164, equals('+919348574792'));

      final invalid = CountryCodeHelper.normalizeAndValidate(
        countryCode: '+91',
        rawMobile: '12345',
        isoCode: 'IN',
      );
      expect(invalid.isValid, isFalse);
      expect(invalid.errorMessage, contains('India'));
    });

    test('China (+86) - valid and invalid numbers', () {
      final valid = CountryCodeHelper.normalizeAndValidate(
        countryCode: '+86',
        rawMobile: '13800138000',
        isoCode: 'CN',
      );
      expect(valid.isValid, isTrue);
      expect(valid.normalizedE164, equals('+8613800138000'));

      final invalid = CountryCodeHelper.normalizeAndValidate(
        countryCode: '+86',
        rawMobile: '123456',
        isoCode: 'CN',
      );
      expect(invalid.isValid, isFalse);
      expect(invalid.errorMessage, contains('China'));
    });

    test('Nepal (+977) - valid and invalid numbers', () {
      final valid = CountryCodeHelper.normalizeAndValidate(
        countryCode: '+977',
        rawMobile: '9841234567',
        isoCode: 'NP',
      );
      expect(valid.isValid, isTrue);
      expect(valid.normalizedE164, equals('+9779841234567'));

      final invalid = CountryCodeHelper.normalizeAndValidate(
        countryCode: '+977',
        rawMobile: '98412',
        isoCode: 'NP',
      );
      expect(invalid.isValid, isFalse);
      expect(invalid.errorMessage, contains('Nepal'));
    });

    test('United States (+1) - valid and invalid numbers', () {
      final valid = CountryCodeHelper.normalizeAndValidate(
        countryCode: '+1',
        rawMobile: '6505550004',
        isoCode: 'US',
      );
      expect(valid.isValid, isTrue);
      expect(valid.normalizedE164, equals('+16505550004'));

      final invalid = CountryCodeHelper.normalizeAndValidate(
        countryCode: '+1',
        rawMobile: '123456',
        isoCode: 'US',
      );
      expect(invalid.isValid, isFalse);
      expect(invalid.errorMessage, contains('United States'));
    });

    test('Canada (+1) - valid and invalid numbers', () {
      final valid = CountryCodeHelper.normalizeAndValidate(
        countryCode: '+1',
        rawMobile: '4165550198',
        isoCode: 'CA',
      );
      expect(valid.isValid, isTrue);
      expect(valid.normalizedE164, equals('+14165550198'));

      final invalid = CountryCodeHelper.normalizeAndValidate(
        countryCode: '+1',
        rawMobile: '41655',
        isoCode: 'CA',
      );
      expect(invalid.isValid, isFalse);
      expect(invalid.errorMessage, contains('Canada'));
    });

    test('United Kingdom (+44) - valid with trunk prefix 0 and invalid numbers', () {
      // UK national mobile often entered as 07911 123456
      final validTrunk = CountryCodeHelper.normalizeAndValidate(
        countryCode: '+44',
        rawMobile: '07911123456',
        isoCode: 'GB',
      );
      expect(validTrunk.isValid, isTrue);
      expect(validTrunk.normalizedE164, equals('+447911123456'));

      final invalid = CountryCodeHelper.normalizeAndValidate(
        countryCode: '+44',
        rawMobile: '0123',
        isoCode: 'GB',
      );
      expect(invalid.isValid, isFalse);
      expect(invalid.errorMessage, contains('United Kingdom'));
    });

    test('Australia (+61) - valid with trunk prefix 0 and invalid numbers', () {
      // Australian mobile: 0412 345 678 -> +61412345678
      final valid = CountryCodeHelper.normalizeAndValidate(
        countryCode: '+61',
        rawMobile: '0412345678',
        isoCode: 'AU',
      );
      expect(valid.isValid, isTrue);
      expect(valid.normalizedE164, equals('+61412345678'));

      final invalid = CountryCodeHelper.normalizeAndValidate(
        countryCode: '+61',
        rawMobile: '0412',
        isoCode: 'AU',
      );
      expect(invalid.isValid, isFalse);
      expect(invalid.errorMessage, contains('Australia'));
    });

    test('E.164 inference and national number splitting', () {
      final india = CountryCodeHelper.inferCountryFromE164('+919348574792');
      expect(india?.isoCode, equals('IN'));
      expect(CountryCodeHelper.nationalNumberFromE164('+919348574792', india!), equals('9348574792'));

      final nepal = CountryCodeHelper.inferCountryFromE164('+9779841234567');
      expect(nepal?.isoCode, equals('NP'));
      expect(CountryCodeHelper.nationalNumberFromE164('+9779841234567', nepal!), equals('9841234567'));

      final us = CountryCodeHelper.inferCountryFromE164('+16505550004');
      expect(us?.dialCode, equals('+1'));
      expect(CountryCodeHelper.nationalNumberFromE164('+16505550004', us!), equals('6505550004'));
    });
  });
}
