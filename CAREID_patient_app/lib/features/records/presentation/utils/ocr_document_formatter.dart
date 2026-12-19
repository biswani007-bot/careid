import 'dart:convert';

import '../widgets/structured_clinical_notes_view.dart';

class FormattedOcrSection {
  final String? heading;
  final List<String> lines;

  const FormattedOcrSection({
    this.heading,
    required this.lines,
  });
}

class FormattedOcrDocument {
  final String? documentTitle;
  final bool isStructuredFallback;
  final List<FormattedOcrSection> sections;

  const FormattedOcrDocument({
    this.documentTitle,
    required this.isStructuredFallback,
    required this.sections,
  });

  String toPlainText() {
    final buf = StringBuffer();
    if (documentTitle != null && documentTitle!.trim().isNotEmpty) {
      buf.writeln(documentTitle!.trim());
    }
    for (final section in sections) {
      if (section.lines.isEmpty) continue;
      if (buf.isNotEmpty) buf.writeln();
      if (section.heading != null && section.heading!.trim().isNotEmpty) {
        buf.writeln(section.heading!.trim());
      }
      for (final line in section.lines) {
        buf.writeln(line);
      }
    }
    return buf.toString().trim();
  }
}

class OcrDocumentFormatter {
  OcrDocumentFormatter._();

  static const Set<String> _technicalKeys = <String>{
    'schemaversion',
    'source',
    'verifiedbyclinician',
    'ocrjobid',
    'verificationstatus',
    'confidence',
    'engine',
    'issimulated',
    'isidentitymismatch',
    'success',
    'petcategory',
    'recordcategory',
    'documentcategory',
    'selectedsubcategory',
    'recipienttype',
    'familymemberid',
    'patientprofileid',
    'targetprofileid',
    'targetpatientname',
    'documentsubjectname',
    'bookingaccountid',
    'clinicalsubjectid',
    'clinicalsubjecttype',
    'raw',
  };

  static const Map<String, String> _labelOverrides = <String, String>{
    'patientname': 'Patient Name',
    'documentdate': 'Date of Examination',
    'facilityname': 'Clinic / Facility',
    'clinicname': 'Clinic / Facility',
    'clinicoroptometrist': 'Clinic / Optometrist',
    'providerorfacility': 'Clinic / Facility',
    'attendingdoctor': 'Attending Clinician',
    'dentistname': 'Attending Dentist',
    'prescribingdoctor': 'Prescribing Clinician',
    'procedureortooth': 'Tooth Numbers / Procedure',
    'toothnumbers': 'Tooth Numbers',
    'clinicalfindings': 'Clinical Findings',
    'documenteddiagnosis': 'Diagnosis',
    'visualacuity': 'Visual Acuity',
    'righteyesphere': 'Right Eye (OD) Sphere',
    'righteyecylinder': 'Right Eye (OD) Cylinder',
    'righteyeaxis': 'Right Eye (OD) Axis',
    'lefteyesphere': 'Left Eye (OS) Sphere',
    'lefteyecylinder': 'Left Eye (OS) Cylinder',
    'lefteyeaxis': 'Left Eye (OS) Axis',
    'addpower': 'Add Power',
    'pupillarydistance': 'Pupillary Distance (PD)',
    'prism': 'Prism',
  };

  static String? formatForDisplay({
    String? rawOcrText,
    String? rawClinicalNotes,
    String? category,
    String? ocrStatus,
  }) {
    final doc = parse(
      rawOcrText: rawOcrText,
      rawClinicalNotes: rawClinicalNotes,
      category: category,
      ocrStatus: ocrStatus,
    );
    if (doc == null) return null;
    final text = doc.toPlainText();
    return text.isEmpty ? null : text;
  }

  static FormattedOcrDocument? parse({
    String? rawOcrText,
    String? rawClinicalNotes,
    String? category,
    String? ocrStatus,
  }) {
    final normalizedStatus = (ocrStatus ?? '').trim().toUpperCase();

    final ocrTextTrimmed = rawOcrText?.trim() ?? '';
    if (ocrTextTrimmed.isNotEmpty) {
      final parsedJson = _tryParseJsonObject(ocrTextTrimmed);
      if (parsedJson != null) {
        return _formatStructuredMap(parsedJson, category: category);
      }

      if (_looksLikeRawJson(ocrTextTrimmed)) {
        return null;
      }

      final legacy = StructuredClinicalNotesView.tryParseLegacyOcrText(ocrTextTrimmed);
      if (legacy != null) {
        return _formatStructuredMap(legacy, category: category);
      }

      final cleaned = _cleanPlainTranscript(ocrTextTrimmed);
      if (cleaned == null) return null;
      return FormattedOcrDocument(
        isStructuredFallback: false,
        sections: [
          FormattedOcrSection(lines: cleaned.split('\n')),
        ],
      );
    }

    if (normalizedStatus == 'FAILED') {
      return null;
    }

    final notesTrimmed = rawClinicalNotes?.trim() ?? '';
    if (notesTrimmed.isEmpty) return null;

    final notesJson = _tryParseJsonObject(notesTrimmed);
    if (notesJson != null && _isConfirmedOcrPayload(notesJson)) {
      return _formatStructuredMap(notesJson, category: category);
    }

    final legacyNotes = StructuredClinicalNotesView.tryParseLegacyOcrText(notesTrimmed);
    if (legacyNotes != null) {
      return _formatStructuredMap(legacyNotes, category: category);
    }

    return null;
  }

  static bool _isConfirmedOcrPayload(Map<String, dynamic> map) {
    final source = map['source']?.toString().trim().toUpperCase();
    final schema = map['schemaVersion']?.toString().trim().toLowerCase();
    return source == 'PATIENT_OCR_CONFIRMED' ||
        (schema != null && schema.startsWith('careid.ocr.'));
  }

  static bool _looksLikeRawJson(String raw) {
    final t = raw.trim();
    return (t.startsWith('{') && t.endsWith('}')) ||
        (t.startsWith('[') && t.endsWith(']')) ||
        (t.startsWith('{') && t.contains('":'));
  }

  static Map<String, dynamic>? _tryParseJsonObject(String raw) {
    final t = raw.trim();
    if (!t.startsWith('{') || !t.endsWith('}')) return null;
    try {
      final decoded = jsonDecode(t);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      return null;
    }
    return null;
  }

  static String? _cleanPlainTranscript(String raw) {
    final lines = <String>[];
    for (final line in raw.split('\n')) {
      final trimmedRight = line.trimRight();
      final t = trimmedRight.trim();
      if (t.isEmpty) {
        lines.add('');
        continue;
      }
      if (_looksLikeRawJson(t) ||
          RegExp(r'^"[a-zA-Z0-9_]+"\s*:').hasMatch(t) ||
          t.startsWith('[OCR-VERIFIED:')) {
        continue;
      }
      final cleanedLine = trimmedRight
          .replaceAll(RegExp(r'\[OCR-VERIFIED:[^\]]+\]'), '')
          .trimRight();
      if (cleanedLine.trim().isNotEmpty) {
        lines.add(cleanedLine);
      }
    }
    final joined = lines.join('\n').trim();
    return joined.isEmpty ? null : joined;
  }

  static FormattedOcrDocument? _formatStructuredMap(
    Map<String, dynamic> map, {
    String? category,
  }) {
    final lowerCategory = (category ?? '').toLowerCase();
    final title = _firstNonEmpty(map, ['title', 'documentTitle']);
    final lowerTitle = (title ?? '').toLowerCase();
    final isDental = lowerCategory.contains('dent') ||
        lowerTitle.contains('dental') ||
        map.containsKey('dentistName') ||
        map.containsKey('procedureOrTooth');
    final isVision = lowerCategory.contains('vis') ||
        lowerCategory.contains('opt') ||
        lowerCategory.contains('eye') ||
        lowerTitle.contains('vision') ||
        lowerTitle.contains('optometr') ||
        map.containsKey('rightEyeSphere') ||
        map.containsKey('leftEyeSphere') ||
        map.containsKey('clinicOrOptometrist');

    final sections = <FormattedOcrSection>[];

    final patientLines = <String>[];
    final patientName = _firstNonEmpty(map, ['patientName', 'memberName']);
    final examDate = _firstNonEmpty(map, ['documentDate']);
    final facility = _firstNonEmpty(
      map,
      ['facilityName', 'clinicOrOptometrist', 'clinicName', 'providerOrFacility'],
    );
    final clinician = _firstNonEmpty(
      map,
      ['attendingDoctor', 'dentistName', 'prescribingDoctor'],
    );
    if (patientName != null) patientLines.add('Patient Name: $patientName');
    if (examDate != null) {
      patientLines.add(
        '${isVision ? 'Examination Date' : 'Date of Examination'}: $examDate',
      );
    }
    if (facility != null) {
      patientLines.add(
        '${isVision ? 'Clinic / Optometrist' : (isDental ? 'Dental Clinic' : 'Healthcare Facility')}: $facility',
      );
    }
    if (clinician != null) {
      patientLines.add(
        '${isDental ? 'Attending Dentist' : (isVision ? 'Prescribing Doctor' : 'Attending Clinician')}: $clinician',
      );
    }
    if (patientLines.isNotEmpty) {
      sections.add(
        FormattedOcrSection(
          heading: 'Patient Information',
          lines: patientLines,
        ),
      );
    }

    final additionalFields = _extractAdditionalFields(map['additionalFields']);
    final usedAdditionalLabels = <String>{};

    if (isDental) {
      final dentalLines = <String>[];
      final toothVal = _firstNonEmpty(map, ['procedureOrTooth', 'toothNumbers']) ??
          _consumeAdditional(
            additionalFields,
            usedAdditionalLabels,
            ['procedureortooth', 'toothnumbers', 'tooth', 'procedure'],
          );
      if (toothVal != null) {
        dentalLines.add('Tooth Numbers / Procedure: $toothVal');
      }
      final narrative = _firstNonEmpty(
        map,
        ['clinicalNotes', 'summaryText', 'personalNotes'],
      );
      if (narrative != null) {
        dentalLines.add('Clinical Findings: $narrative');
      }
      if (dentalLines.isNotEmpty) {
        sections.add(
          FormattedOcrSection(
            heading: 'Dental Examination',
            lines: dentalLines,
          ),
        );
      }
    } else if (isVision) {
      final odParts = _buildEyeParts(
        sphere: _firstNonEmpty(map, ['rightEyeSphere']),
        cylinder: _firstNonEmpty(map, ['rightEyeCylinder']),
        axis: _firstNonEmpty(map, ['rightEyeAxis']),
      );
      if (odParts != null) {
        sections.add(
          FormattedOcrSection(
            heading: 'Right Eye (OD)',
            lines: [odParts],
          ),
        );
      }

      final osParts = _buildEyeParts(
        sphere: _firstNonEmpty(map, ['leftEyeSphere']),
        cylinder: _firstNonEmpty(map, ['leftEyeCylinder']),
        axis: _firstNonEmpty(map, ['leftEyeAxis']),
      );
      if (osParts != null) {
        sections.add(
          FormattedOcrSection(
            heading: 'Left Eye (OS)',
            lines: [osParts],
          ),
        );
      }

      final rxLines = <String>[];
      final addPower = _firstNonEmpty(map, ['addPower']);
      final pd = _firstNonEmpty(map, ['pupillaryDistance']);
      final prism = _firstNonEmpty(map, ['prism']);
      if (addPower != null) rxLines.add('Add Power: $addPower');
      if (pd != null) rxLines.add('Pupillary Distance: $pd');
      if (prism != null) rxLines.add('Prism: $prism');
      if (rxLines.isNotEmpty) {
        sections.add(
          FormattedOcrSection(
            heading: 'Optical Measurements',
            lines: rxLines,
          ),
        );
      }

      final narrative = _firstNonEmpty(
        map,
        ['clinicalNotes', 'summaryText', 'personalNotes'],
      );
      if (narrative != null) {
        sections.add(
          FormattedOcrSection(
            heading: 'Clinical Findings',
            lines: narrative.split('\n').where((l) => l.trim().isNotEmpty).toList(),
          ),
        );
      }
    } else {
      final narrative = _firstNonEmpty(
        map,
        ['clinicalNotes', 'summaryText', 'personalNotes'],
      );
      if (narrative != null) {
        sections.add(
          FormattedOcrSection(
            heading: 'Clinical Findings',
            lines: narrative.split('\n').where((l) => l.trim().isNotEmpty).toList(),
          ),
        );
      }
    }

    final diagnosis = _firstNonEmpty(map, ['documentedDiagnosis', 'diagnosis']);
    if (diagnosis != null) {
      sections.add(
        FormattedOcrSection(
          heading: 'Diagnosis',
          lines: [diagnosis],
        ),
      );
    }

    final meds = _formatMedications(map['medications']);
    if (meds.isNotEmpty) {
      sections.add(
        FormattedOcrSection(
          heading: 'Prescribed / Documented Medications',
          lines: meds,
        ),
      );
    }

    final labs = _formatLabs(map['laboratoryInvestigations']);
    if (labs.isNotEmpty) {
      sections.add(
        FormattedOcrSection(
          heading: 'Investigations / Measurements',
          lines: labs,
        ),
      );
    }

    final recs = _formatStringList(map['recommendations']);
    final advised = _formatStringList(map['advisedInvestigations']);
    final recLines = <String>[
      ...advised.map((e) => 'Advised Investigation: $e'),
      ...recs,
    ];
    if (recLines.isNotEmpty) {
      sections.add(
        FormattedOcrSection(
          heading: 'Treatment / Recommendations',
          lines: recLines,
        ),
      );
    }

    final extraLines = <String>[];
    for (final entry in additionalFields) {
      final norm = _normalizeKey(entry.key);
      if (usedAdditionalLabels.contains(norm) || _technicalKeys.contains(norm)) {
        continue;
      }
      extraLines.add('${_humanizeLabel(entry.key)}: ${entry.value}');
    }

    const handledKeys = <String>{
      'title',
      'documenttitle',
      'documenttype',
      'patientname',
      'membername',
      'documentdate',
      'facilityname',
      'clinicoroptometrist',
      'clinicname',
      'providerorfacility',
      'attendingdoctor',
      'dentistname',
      'prescribingdoctor',
      'procedureortooth',
      'toothnumbers',
      'clinicalnotes',
      'summarytext',
      'personalnotes',
      'documenteddiagnosis',
      'diagnosis',
      'righteyesphere',
      'righteyecylinder',
      'righteyeaxis',
      'lefteyesphere',
      'lefteyecylinder',
      'lefteyeaxis',
      'addpower',
      'pupillarydistance',
      'prism',
      'medications',
      'laboratoryinvestigations',
      'recommendations',
      'advisedinvestigations',
      'additionalfields',
      'extractedfields',
      'rawtext',
    };

    for (final entry in map.entries) {
      final norm = _normalizeKey(entry.key);
      if (handledKeys.contains(norm) || _technicalKeys.contains(norm)) continue;
      final formattedVal = _formatAnyValue(entry.value);
      if (formattedVal != null) {
        extraLines.add('${_humanizeLabel(entry.key)}: $formattedVal');
      }
    }

    if (extraLines.isNotEmpty) {
      sections.add(
        FormattedOcrSection(
          heading: 'Additional Extracted Details',
          lines: extraLines,
        ),
      );
    }

    if (sections.isEmpty) return null;

    return FormattedOcrDocument(
      documentTitle: title,
      isStructuredFallback: true,
      sections: sections,
    );
  }

  static String? _buildEyeParts({
    String? sphere,
    String? cylinder,
    String? axis,
  }) {
    final parts = <String>[];
    if (sphere != null) parts.add('Sphere (SPH): $sphere');
    if (cylinder != null) parts.add('Cylinder (CYL): $cylinder');
    if (axis != null) parts.add('Axis: $axis');
    return parts.isEmpty ? null : parts.join(' | ');
  }

  static String? _firstNonEmpty(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final val = map[key];
      if (val == null) continue;
      final str = val.toString().trim();
      if (str.isNotEmpty &&
          str.toLowerCase() != 'null' &&
          !_looksLikeRawJson(str)) {
        return str;
      }
    }
    return null;
  }

  static List<MapEntry<String, String>> _extractAdditionalFields(dynamic raw) {
    final out = <MapEntry<String, String>>[];
    if (raw is! List) return out;
    for (final item in raw.whereType<Map>()) {
      final label = item['label']?.toString().trim() ?? '';
      final value = item['value']?.toString().trim() ?? '';
      if (label.isNotEmpty &&
          value.isNotEmpty &&
          value.toLowerCase() != 'null' &&
          !_looksLikeRawJson(value)) {
        out.add(MapEntry(label, value));
      }
    }
    return out;
  }

  static String? _consumeAdditional(
    List<MapEntry<String, String>> fields,
    Set<String> used,
    List<String> normalizedTargets,
  ) {
    for (final entry in fields) {
      final norm = _normalizeKey(entry.key);
      if (normalizedTargets.contains(norm)) {
        used.add(norm);
        return entry.value;
      }
    }
    return null;
  }

  static List<String> _formatMedications(dynamic raw) {
    if (raw is! List) return const [];
    final out = <String>[];
    for (final item in raw.whereType<Map>()) {
      final name = item['name']?.toString().trim() ??
          item['drugName']?.toString().trim() ??
          '';
      if (name.isEmpty) continue;
      final details = [
        item['strength']?.toString().trim(),
        item['dose']?.toString().trim(),
        item['frequency']?.toString().trim(),
        item['duration']?.toString().trim(),
        item['instructions']?.toString().trim(),
      ].where((v) => v != null && v.isNotEmpty && v.toLowerCase() != 'null').toList();
      out.add(details.isEmpty ? name : '$name (${details.join(', ')})');
    }
    return out;
  }

  static List<String> _formatLabs(dynamic raw) {
    if (raw is! List) return const [];
    final out = <String>[];
    for (final item in raw.whereType<Map>()) {
      final test = item['test']?.toString().trim() ?? '';
      final value = item['value']?.toString().trim() ?? '';
      if (test.isEmpty || value.isEmpty) continue;
      final unit = item['unit']?.toString().trim();
      final ref = item['referenceRange']?.toString().trim();
      final valWithUnit = (unit != null && unit.isNotEmpty) ? '$value $unit' : value;
      out.add(
        (ref != null && ref.isNotEmpty)
            ? '$test: $valWithUnit (Ref: $ref)'
            : '$test: $valWithUnit',
      );
    }
    return out;
  }

  static List<String> _formatStringList(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .map((e) => e?.toString().trim() ?? '')
        .where((s) => s.isNotEmpty && s.toLowerCase() != 'null' && !_looksLikeRawJson(s))
        .toList();
  }

  static String? _formatAnyValue(dynamic value) {
    if (value == null) return null;
    if (value is String) {
      final t = value.trim();
      if (t.isEmpty || t.toLowerCase() == 'null' || _looksLikeRawJson(t)) return null;
      return t;
    }
    if (value is num || value is bool) {
      return value.toString();
    }
    if (value is List) {
      final items = value
          .map(_formatAnyValue)
          .whereType<String>()
          .toList();
      return items.isEmpty ? null : items.join(', ');
    }
    if (value is Map) {
      final parts = <String>[];
      for (final e in value.entries) {
        final v = _formatAnyValue(e.value);
        if (v != null) {
          parts.add('${_humanizeLabel(e.key.toString())}: $v');
        }
      }
      return parts.isEmpty ? null : parts.join('; ');
    }
    return null;
  }

  static String _normalizeKey(String key) =>
      key.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toLowerCase();

  static String _humanizeLabel(String rawKey) {
    final norm = _normalizeKey(rawKey);
    if (_labelOverrides.containsKey(norm)) {
      return _labelOverrides[norm]!;
    }
    final spaced = rawKey
        .replaceAllMapped(RegExp(r'([a-z0-9])([A-Z])'), (m) => '${m[1]} ${m[2]}')
        .replaceAll('_', ' ')
        .trim();
    if (spaced.isEmpty) return rawKey;
    return spaced
        .split(RegExp(r'\s+'))
        .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }
}
