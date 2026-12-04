/// Maps UI filter chips to backend medical record categories cleanly and deterministically.
class RecordCategoryMapper {
  RecordCategoryMapper._();

  /// Returns true if a record with [category], optional [subCategory], and optional [title]
  /// belongs to [selectedFilter].
  static bool matchesCategory(
    String selectedFilter, {
    required String category,
    String? subCategory,
    String? title,
  }) {
    final filter = selectedFilter.trim().toLowerCase();
    if (filter.isEmpty || filter == 'all records' || filter == 'all') {
      return true;
    }

    final cat = category.trim().toLowerCase();
    final sub = (subCategory ?? '').trim().toLowerCase();
    final ttl = (title ?? '').trim().toLowerCase();

    switch (filter) {
      case 'medical':
        return _isMedical(cat, sub);
      case 'dental':
        return _containsAny(cat, sub, const ['dental', 'tooth', 'oral', 'orthodont']);
      case 'vision':
        return _containsAny(cat, sub, const ['vision', 'eye', 'optom', 'ophthalm', 'optical']);
      case 'pet':
        return _containsAny(cat, sub, const ['pet', 'veterinary', 'vet', 'animal']);
      case 'lab reports':
      case 'lab report':
        return _containsAny(cat, sub, const ['lab_report', 'lab report', 'lab', 'pathology', 'blood']) ||
            ttl.contains('lab_report') ||
            ttl.contains('lab report');
      case 'clinical notes':
      case 'clinical note':
        return _containsAny(cat, sub, const [
          'clinical_note',
          'clinical note',
          'clinical notes',
          'clinical',
          'consultation',
          'progress_note',
          'progress note',
        ]);
      default:
        return cat.contains(filter) || sub.contains(filter);
    }
  }

  static bool _isMedical(String cat, String sub) {
    if (_containsAny(cat, sub, const [
      'dental',
      'vision',
      'eye',
      'optom',
      'ophthalm',
      'pet',
      'veterinary',
      'vet',
    ])) {
      return false;
    }
    return _containsAny(cat, sub, const [
      'general_medical',
      'general medical',
      'medical',
      'cardiology',
      'imaging',
      'radiology',
      'prescription',
      'lab_report',
      'lab report',
      'lab',
      'clinical',
      'consultation',
      'general',
    ]);
  }

  static bool _containsAny(String cat, String sub, List<String> keywords) {
    for (final k in keywords) {
      if (cat.contains(k) || sub.contains(k)) {
        return true;
      }
    }
    return false;
  }
}
