import 'package:flutter_test/flutter_test.dart';
import 'package:careid_doctor/core/utils/record_category_mapper.dart';

void main() {
  group('RecordCategoryMapper', () {
    test('All Records matches every backend category', () {
      for (final cat in [
        'GENERAL_MEDICAL',
        'DENTAL',
        'VISION',
        'PET',
        'LAB_REPORT',
        'CLINICAL_NOTES',
      ]) {
        expect(
          RecordCategoryMapper.matchesCategory('All Records', category: cat),
          isTrue,
          reason: 'All Records should match $cat',
        );
      }
    });

    test('Dental matches DENTAL and excludes non-dental categories', () {
      expect(RecordCategoryMapper.matchesCategory('Dental', category: 'DENTAL'), isTrue);
      expect(RecordCategoryMapper.matchesCategory('Dental', category: 'VISION'), isFalse);
      expect(RecordCategoryMapper.matchesCategory('Dental', category: 'LAB_REPORT'), isFalse);
      expect(RecordCategoryMapper.matchesCategory('Dental', category: 'GENERAL_MEDICAL'), isFalse);
      expect(RecordCategoryMapper.matchesCategory('Dental', category: 'PET'), isFalse);
    });

    test('Vision matches VISION and excludes non-vision categories', () {
      expect(RecordCategoryMapper.matchesCategory('Vision', category: 'VISION'), isTrue);
      expect(RecordCategoryMapper.matchesCategory('Vision', category: 'DENTAL'), isFalse);
      expect(RecordCategoryMapper.matchesCategory('Vision', category: 'LAB_REPORT'), isFalse);
      expect(RecordCategoryMapper.matchesCategory('Vision', category: 'GENERAL_MEDICAL'), isFalse);
      expect(RecordCategoryMapper.matchesCategory('Vision', category: 'PET'), isFalse);
    });

    test('PET matches PET/Veterinary and never leaks into Clinical Notes or Lab Reports', () {
      expect(RecordCategoryMapper.matchesCategory('PET', category: 'PET'), isTrue);
      expect(RecordCategoryMapper.matchesCategory('PET', category: 'VETERINARY'), isTrue);
      expect(RecordCategoryMapper.matchesCategory('PET', category: 'GENERAL_MEDICAL'), isFalse);
      expect(RecordCategoryMapper.matchesCategory('Clinical Notes', category: 'PET'), isFalse);
      expect(RecordCategoryMapper.matchesCategory('Lab Reports', category: 'PET'), isFalse);
      expect(RecordCategoryMapper.matchesCategory('Medical', category: 'PET'), isFalse);
    });

    test('Lab Reports matches LAB_REPORT and excludes Dental/Vision/PET', () {
      expect(RecordCategoryMapper.matchesCategory('Lab Reports', category: 'LAB_REPORT'), isTrue);
      expect(
        RecordCategoryMapper.matchesCategory(
          'Lab Reports',
          category: 'GENERAL_MEDICAL',
          title: 'CBC Lab Report',
        ),
        isTrue,
      );
      expect(RecordCategoryMapper.matchesCategory('Lab Reports', category: 'DENTAL'), isFalse);
      expect(RecordCategoryMapper.matchesCategory('Lab Reports', category: 'VISION'), isFalse);
    });

    test('Medical matches GENERAL_MEDICAL and clinical categories but excludes Dental, Vision, PET', () {
      expect(RecordCategoryMapper.matchesCategory('Medical', category: 'GENERAL_MEDICAL'), isTrue);
      expect(RecordCategoryMapper.matchesCategory('Medical', category: 'LAB_REPORT'), isTrue);
      expect(RecordCategoryMapper.matchesCategory('Medical', category: 'DENTAL'), isFalse);
      expect(RecordCategoryMapper.matchesCategory('Medical', category: 'VISION'), isFalse);
      expect(RecordCategoryMapper.matchesCategory('Medical', category: 'PET'), isFalse);
    });

    test('Clinical Notes matches CLINICAL_NOTES and CONSULTATION only', () {
      expect(RecordCategoryMapper.matchesCategory('Clinical Notes', category: 'CLINICAL_NOTES'), isTrue);
      expect(RecordCategoryMapper.matchesCategory('Clinical Notes', category: 'CONSULTATION'), isTrue);
      expect(RecordCategoryMapper.matchesCategory('Clinical Notes', category: 'LAB_REPORT'), isFalse);
      expect(RecordCategoryMapper.matchesCategory('Clinical Notes', category: 'DENTAL'), isFalse);
    });
  });
}
