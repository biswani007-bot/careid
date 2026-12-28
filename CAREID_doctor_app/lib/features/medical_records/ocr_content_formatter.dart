import 'dart:convert';
import 'package:flutter/material.dart';

/// Parsed, human-readable representation of OCR `extractedFields` for
/// Medical, Vision, and Dental records.
///
/// Preserves every source value without discarding unknown fields or
/// inventing clinical data (reference ranges, abnormal flags, diagnoses, etc.).
class ParsedOcrContent {
  final List<OcrLabelValue> documentInfo;
  // Vision sections
  final List<OcrLabelValue> visualAcuity;
  final List<OcrLabelValue> rightEyeOd;
  final List<OcrLabelValue> leftEyeOs;
  final List<OcrLabelValue> refractionDetails;
  final List<OcrLabelValue> eyePressure;
  // Dental sections
  final List<OcrToothFinding> toothFindings;
  final List<OcrLabelValue> dentalExamination;
  final List<OcrLabelValue> dentalProcedures;
  // Shared clinical sections
  final List<OcrLabelValue> diagnosisAndAssessment;
  final List<OcrLabelValue> vitalSigns;
  final List<OcrMedicationEntry> medications;
  final List<OcrLabResultEntry> labResults;
  final List<String> clinicalNotes;
  final List<OcrLabelValue> treatmentAndFollowUp;
  final List<OcrLabelValue> otherFields;

  const ParsedOcrContent({
    this.documentInfo = const [],
    this.visualAcuity = const [],
    this.rightEyeOd = const [],
    this.leftEyeOs = const [],
    this.refractionDetails = const [],
    this.eyePressure = const [],
    this.toothFindings = const [],
    this.dentalExamination = const [],
    this.dentalProcedures = const [],
    this.diagnosisAndAssessment = const [],
    this.vitalSigns = const [],
    this.medications = const [],
    this.labResults = const [],
    this.clinicalNotes = const [],
    this.treatmentAndFollowUp = const [],
    this.otherFields = const [],
  });

  bool get isEmpty =>
      documentInfo.isEmpty &&
      visualAcuity.isEmpty &&
      rightEyeOd.isEmpty &&
      leftEyeOs.isEmpty &&
      refractionDetails.isEmpty &&
      eyePressure.isEmpty &&
      toothFindings.isEmpty &&
      dentalExamination.isEmpty &&
      dentalProcedures.isEmpty &&
      diagnosisAndAssessment.isEmpty &&
      vitalSigns.isEmpty &&
      medications.isEmpty &&
      labResults.isEmpty &&
      clinicalNotes.isEmpty &&
      treatmentAndFollowUp.isEmpty &&
      otherFields.isEmpty;
}

class OcrLabelValue {
  final String label;
  final String value;

  const OcrLabelValue({required this.label, required this.value});
}

class OcrMedicationEntry {
  final String name;
  final List<OcrLabelValue> details;

  const OcrMedicationEntry({required this.name, this.details = const []});
}

class OcrLabResultEntry {
  final String test;
  final String result;
  final String unit;
  final List<OcrLabelValue> extra;

  const OcrLabResultEntry({
    required this.test,
    required this.result,
    this.unit = '',
    this.extra = const [],
  });
}

class OcrToothFinding {
  final String toothLabel;
  final List<OcrLabelValue> details;

  const OcrToothFinding({required this.toothLabel, this.details = const []});
}

class OcrContentFormatter {
  OcrContentFormatter._();

  static const Set<String> _technicalKeys = {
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

  static const Set<String> _documentKeys = {
    'documenttitle',
    'documenttype',
    'documentdate',
    'date',
    'reportdate',
    'servicedate',
    'providerorfacility',
    'facility',
    'facilityname',
    'provider',
    'providername',
    'hospital',
    'clinic',
    'clinicname',
    'clinicoroptometrist',
    'prescribingdoctor',
    'attendingdoctor',
    'doctor',
    'doctorname',
    'physician',
    'optometrist',
    'ophthalmologist',
    'dentist',
    'dentistname',
    'patientname',
    'membername',
    'patient',
    'patientid',
    'mrn',
    'category',
    'recordtype',
    'encountertype',
  };

  // Vision keys
  static const Set<String> _visualAcuityKeys = {
    'visualacuity',
    'va',
    'ucva',
    'bcva',
    'acuity',
    'visualacuityod',
    'visualacuityos',
    'visualacuityou',
    'visualacuityright',
    'visualacuityleft',
    'distanceva',
    'nearva',
    'uncorrectedva',
    'correctedva',
  };

  static const Set<String> _rightEyeKeys = {
    'righteye',
    'righteyeod',
    'od',
    'odfindings',
    're',
    'righteyesphere',
    'righteyecylinder',
    'righteyeaxis',
    'righteyeadd',
    'sphereod',
    'sphericalod',
    'cylinderod',
    'axisod',
    'addod',
    'additionod',
    'odva',
    'odrx',
  };

  static const Set<String> _leftEyeKeys = {
    'lefteye',
    'lefteyeos',
    'os',
    'osfindings',
    'le',
    'lefteyesphere',
    'lefteyecylinder',
    'lefteyeaxis',
    'lefteyeadd',
    'sphereos',
    'sphericalos',
    'cylinderos',
    'axisos',
    'addos',
    'additionos',
    'osva',
    'osrx',
  };

  static const Set<String> _refractionKeys = {
    'refraction',
    'refractiondetails',
    'opticalmeasurements',
    'glassesprescription',
    'spectacleprescription',
    'contactlensprescription',
    'pd',
    'pupillarydistance',
    'sphere',
    'spherical',
    'cylinder',
    'axis',
    'prism',
    'basecurve',
    'diameter',
    'addpower',
  };

  static const Set<String> _eyePressureKeys = {
    'eyepressure',
    'iop',
    'intraocularpressure',
    'tonometry',
    'iopod',
    'iopos',
    'pressureod',
    'pressureos',
    'righteyeiop',
    'lefteyeiop',
  };

  // Dental keys
  static const Set<String> _toothKeys = {
    'teeth',
    'tooth',
    'toothnumber',
    'toothnumbers',
    'toothno',
    'procedureortooth',
    'toothinfo',
    'toothinformation',
    'toothfindings',
    'toothwisefindings',
    'dentalchart',
    'odontogram',
    'teethaffected',
    'toothstatus',
    'chart',
    'caries',
  };

  static const Set<String> _dentalExamKeys = {
    'dentalexamination',
    'dentalexam',
    'oralexam',
    'oralexamination',
    'periodontal',
    'periodontalstatus',
    'gingiva',
    'gums',
    'occlusion',
    'plaque',
    'calculus',
    'oralhygiene',
    'hygiene',
    'bleedingonprobing',
    'pocketdepth',
    'radiographicfindings',
    'xrayfindings',
  };

  static const Set<String> _dentalProcedureKeys = {
    'procedure',
    'procedures',
    'dentalprocedure',
    'dentalprocedures',
    'performedprocedures',
    'plannedprocedures',
  };

  // Shared clinical keys
  static const Set<String> _diagnosisKeys = {
    'diagnosis',
    'diagnoses',
    'documenteddiagnosis',
    'primarydiagnosis',
    'secondarydiagnosis',
    'assessment',
    'clinicalassessment',
    'clinicalfindings',
    'findings',
    'examinationresults',
    'examfindings',
    'impression',
    'chiefcomplaint',
  };

  static const Set<String> _vitalKeys = {
    'vitals',
    'vitalsigns',
    'bloodpressure',
    'bp',
    'heartrate',
    'pulse',
    'pulsebpm',
    'temperature',
    'temp',
    'weight',
    'height',
    'bmi',
    'oxygensaturation',
    'spo2',
    'respiratoryrate',
    'rr',
    'bloodsugar',
  };

  static const Set<String> _medicationKeys = {
    'medication',
    'medications',
    'medicine',
    'medicines',
    'prescription',
    'prescriptions',
    'drugs',
    'prescribedmedications',
    'currentmedications',
  };

  static const Set<String> _labKeys = {
    'labresults',
    'laboratoryresults',
    'laboratoryinvestigations',
    'labs',
    'testresults',
    'diagnosticresults',
    'investigations',
    'results',
    'tests',
    'labpanel',
  };

  static const Set<String> _clinicalNotesKeys = {
    'clinicalnotes',
    'notes',
    'observations',
    'doctorobservations',
    'summary',
    'summarytext',
    'personalnotes',
    'narrative',
    'comments',
    'remarks',
    'history',
  };

  static const Set<String> _treatmentKeys = {
    'treatment',
    'treatmentplan',
    'plan',
    'recommendations',
    'recommendation',
    'advisedinvestigations',
    'advice',
    'medicaladvice',
    'followup',
    'followupinstructions',
    'instructions',
    'careplan',
  };

  static const Set<String> _countMetaKeys = {
    'medicationscount',
    'labscount',
    'resultscount',
    'testscount',
    'fieldscount',
    'pagecount',
    'teethcount',
    'procedurescount',
  };

  static final Map<String, String> _labelOverrides = {
    'documenttitle': 'Document Title',
    'documenttype': 'Document Type',
    'documentdate': 'Document Date',
    'providerorfacility': 'Facility / Provider',
    'facilityname': 'Facility',
    'providername': 'Provider',
    'prescribingdoctor': 'Prescribing Doctor',
    'doctorname': 'Doctor',
    'patientname': 'Patient Name',
    'patientid': 'Patient ID',
    'visualacuity': 'Visual Acuity',
    'visualacuityod': 'Visual Acuity (OD)',
    'visualacuityos': 'Visual Acuity (OS)',
    'visualacuityou': 'Visual Acuity (OU)',
    'ucva': 'UCVA',
    'bcva': 'BCVA',
    'od': 'Right Eye (OD)',
    'os': 'Left Eye (OS)',
    'ou': 'Both Eyes (OU)',
    'righteye': 'Right Eye (OD)',
    'lefteye': 'Left Eye (OS)',
    'iop': 'Intraocular Pressure (IOP)',
    'iopod': 'IOP — Right Eye (OD)',
    'iopos': 'IOP — Left Eye (OS)',
    'eyepressure': 'Eye Pressure',
    'intraocularpressure': 'Intraocular Pressure (IOP)',
    'pd': 'Pupillary Distance (PD)',
    'pupillarydistance': 'Pupillary Distance (PD)',
    'toothnumber': 'Tooth Number',
    'toothno': 'Tooth Number',
    'dentalchart': 'Dental Chart',
    'primarydiagnosis': 'Primary Diagnosis',
    'secondarydiagnosis': 'Secondary Diagnosis',
    'clinicalfindings': 'Clinical Findings',
    'examinationresults': 'Examination Results',
    'clinicalassessment': 'Clinical Assessment',
    'chiefcomplaint': 'Chief Complaint',
    'bloodpressure': 'Blood Pressure',
    'bp': 'Blood Pressure',
    'heartrate': 'Heart Rate',
    'pulsebpm': 'Pulse',
    'oxygensaturation': 'Oxygen Saturation',
    'spo2': 'SpO2',
    'respiratoryrate': 'Respiratory Rate',
    'bmi': 'BMI',
    'treatmentplan': 'Treatment Plan',
    'followup': 'Follow-up',
    'followupinstructions': 'Follow-up Instructions',
    'clinicalnotes': 'Clinical Notes',
    'medicationscount': 'Medications Listed',
    'labscount': 'Lab Tests Listed',
    'resultscount': 'Results Listed',
    'clinicname': 'Clinic / Facility',
    'clinicoroptometrist': 'Clinic / Optometrist',
    'attendingdoctor': 'Attending Clinician',
    'dentistname': 'Attending Dentist',
    'documenteddiagnosis': 'Diagnosis',
    'righteyesphere': 'Sphere (SPH)',
    'righteyecylinder': 'Cylinder (CYL)',
    'righteyeaxis': 'Axis',
    'righteyeadd': 'Add Power',
    'lefteyesphere': 'Sphere (SPH)',
    'lefteyecylinder': 'Cylinder (CYL)',
    'lefteyeaxis': 'Axis',
    'lefteyeadd': 'Add Power',
    'procedureortooth': 'Tooth Numbers / Procedure',
    'toothnumbers': 'Tooth Numbers',
    'summarytext': 'Clinical Summary',
    'personalnotes': 'Personal Notes',
    'advisedinvestigations': 'Advised Investigations',
  };

  /// Converts camelCase / snake_case / UPPER_CASE keys into readable Title Case labels.
  static String humanizeLabel(String rawKey) {
    final trimmed = rawKey.trim();
    if (trimmed.isEmpty) return 'Field';
    final normalized = _normKey(trimmed);
    final override = _labelOverrides[normalized];
    if (override != null) return override;

    final withSpaces = trimmed
        .replaceAll(RegExp(r'[_\-]+'), ' ')
        .replaceAllMapped(RegExp(r'([a-z0-9])([A-Z])'), (m) => '${m[1]} ${m[2]}')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    return withSpaces.split(' ').map((word) {
      if (word.isEmpty) return word;
      final lower = word.toLowerCase();
      switch (lower) {
        case 'id':
        case 'mrn':
        case 'bp':
        case 'bmi':
        case 'ecg':
        case 'ekg':
        case 'ocr':
        case 'pdf':
        case 'ldl':
        case 'hdl':
        case 'po':
        case 'iv':
        case 'im':
        case 'od':
        case 'os':
        case 'ou':
        case 'iop':
        case 'pd':
        case 'ucva':
        case 'bcva':
        case 'va':
        case 'sph':
        case 'cyl':
        case 'd':
          return word.toUpperCase();
        case 'spo2':
          return 'SpO2';
        case 'egfr':
          return 'eGFR';
        default:
          return '${word[0].toUpperCase()}${word.substring(1)}';
      }
    }).join(' ');
  }

  static String _normKey(String key) =>
      key.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// Attempts to parse a JSON object or array string. Returns null for plain text
  /// or malformed JSON (never throws).
  static dynamic tryParseJsonValue(dynamic raw) {
    if (raw == null) return null;
    if (raw is Map || raw is List) return raw;
    if (raw is! String) return null;
    final trimmed = raw.trim();
    if (trimmed.length < 2) return null;
    final first = trimmed[0];
    final last = trimmed[trimmed.length - 1];
    if (!((first == '{' && last == '}') || (first == '[' && last == ']'))) {
      return null;
    }
    try {
      return jsonDecode(trimmed);
    } catch (_) {
      return null;
    }
  }

  static String _formatScalar(dynamic value) {
    if (value == null) return '';
    if (value is bool) return value ? 'Yes' : 'No';
    if (value is num) return value.toString();
    return value.toString().trim();
  }

  static bool _looksLikeRawJson(String raw) {
    final t = raw.trim();
    return (t.startsWith('{') && t.endsWith('}')) ||
        (t.startsWith('[') && t.endsWith(']')) ||
        (t.startsWith('{') && t.contains('":'));
  }

  static bool _isConfirmedOcrPayload(Map map) {
    final source = map['source']?.toString().trim().toUpperCase();
    final schema = map['schemaVersion']?.toString().trim().toLowerCase();
    return source == 'PATIENT_OCR_CONFIRMED' ||
        (schema != null && schema.startsWith('careid.ocr.'));
  }

  static String _formatValueAsReadableText(dynamic value) {
    final parsed = tryParseJsonValue(value) ?? value;
    if (parsed == null) return '';
    if (parsed is Map) {
      final parts = <String>[];
      parsed.forEach((k, v) {
        if (_technicalKeys.contains(_normKey(k.toString()))) return;
        final formatted = _formatValueAsReadableText(v);
        if (formatted.isNotEmpty) {
          parts.add('${humanizeLabel(k.toString())}: $formatted');
        }
      });
      return parts.join('\n');
    }
    if (parsed is List) {
      final items = parsed
          .map(_formatValueAsReadableText)
          .where((s) => s.isNotEmpty)
          .toList();
      return items.join('\n');
    }
    final s = _formatScalar(parsed);
    // Never expose raw/malformed JSON syntax in the normal structured view.
    if (_looksLikeRawJson(s)) {
      return 'Formatted details unavailable — see Original OCR Text below.';
    }
    if (RegExp(r'^[A-Z0-9]+(_[A-Z0-9]+)+$').hasMatch(s)) {
      return humanizeLabel(s.toLowerCase());
    }
    return s;
  }

  static bool _looksLikeMedicationMap(Map m) {
    final keys = m.keys.map((k) => _normKey(k.toString())).toSet();
    final hasName = keys.contains('name') ||
        keys.contains('drugname') ||
        keys.contains('medication') ||
        keys.contains('drug') ||
        keys.contains('medicinename');
    final hasMedAttr = keys.contains('strength') ||
        keys.contains('dose') ||
        keys.contains('dosage') ||
        keys.contains('route') ||
        keys.contains('frequency') ||
        keys.contains('instructions') ||
        keys.contains('sig');
    return hasName && hasMedAttr;
  }

  static bool _looksLikeLabMap(Map m) {
    final keys = m.keys.map((k) => _normKey(k.toString())).toSet();
    final hasTest = keys.contains('test') ||
        keys.contains('testname') ||
        keys.contains('analyte') ||
        keys.contains('parameter') ||
        keys.contains('investigation') ||
        keys.contains('name');
    final hasVal = keys.contains('value') || keys.contains('result');
    return hasTest && hasVal;
  }

  static bool _looksLikeToothMap(Map m) {
    final keys = m.keys.map((k) => _normKey(k.toString())).toSet();
    final hasTooth = keys.contains('toothnumber') ||
        keys.contains('toothno') ||
        keys.contains('tooth') ||
        keys.contains('toothid');
    return hasTooth && keys.isNotEmpty;
  }

  static bool _looksLikeEyeContainerMap(Map m) {
    final keys = m.keys.map((k) => _normKey(k.toString())).toSet();
    return keys.contains('righteye') ||
        keys.contains('lefteye') ||
        keys.contains('od') ||
        keys.contains('os');
  }

  static OcrMedicationEntry _parseMedication(Map m) {
    String name = '';
    final details = <OcrLabelValue>[];
    const order = <String>[
      'strength',
      'dose',
      'dosage',
      'route',
      'frequency',
      'duration',
      'timing',
      'instructions',
      'sig',
      'notes',
    ];
    final consumed = <String>{};

    for (final k in m.keys) {
      final nk = _normKey(k.toString());
      if (nk == 'name' || nk == 'drugname' || nk == 'medication' || nk == 'drug' || nk == 'medicinename') {
        name = _formatScalar(m[k]);
        consumed.add(k.toString());
        break;
      }
    }

    for (final target in order) {
      for (final entry in m.entries) {
        final k = entry.key.toString();
        if (consumed.contains(k)) continue;
        if (_normKey(k) == target) {
          final v = _formatValueAsReadableText(entry.value);
          if (v.isNotEmpty) {
            details.add(OcrLabelValue(label: humanizeLabel(k), value: v));
          }
          consumed.add(k);
        }
      }
    }

    for (final entry in m.entries) {
      final k = entry.key.toString();
      if (consumed.contains(k)) continue;
      final v = _formatValueAsReadableText(entry.value);
      if (v.isNotEmpty) {
        details.add(OcrLabelValue(label: humanizeLabel(k), value: v));
      }
    }

    return OcrMedicationEntry(
      name: name.isNotEmpty ? name : 'Medication',
      details: details,
    );
  }

  static OcrLabResultEntry _parseLabResult(Map m) {
    String test = '';
    String result = '';
    String unit = '';
    final extra = <OcrLabelValue>[];

    m.forEach((key, val) {
      final k = key.toString();
      final nk = _normKey(k);
      final text = _formatValueAsReadableText(val);
      if (text.isEmpty) return;

      if (test.isEmpty &&
          (nk == 'test' ||
              nk == 'testname' ||
              nk == 'analyte' ||
              nk == 'parameter' ||
              nk == 'investigation' ||
              nk == 'name')) {
        test = text;
      } else if (result.isEmpty && (nk == 'value' || nk == 'result')) {
        result = text;
      } else if (unit.isEmpty && (nk == 'unit' || nk == 'units')) {
        unit = text;
      } else {
        extra.add(OcrLabelValue(label: humanizeLabel(k), value: text));
      }
    });

    return OcrLabResultEntry(
      test: test.isNotEmpty ? test : 'Test',
      result: result,
      unit: unit,
      extra: extra,
    );
  }

  static OcrToothFinding _parseToothFinding(Map m, {String? fallbackLabel}) {
    String label = fallbackLabel ?? 'Tooth';
    final details = <OcrLabelValue>[];
    final consumed = <String>{};

    for (final k in m.keys) {
      final nk = _normKey(k.toString());
      if (nk == 'toothnumber' || nk == 'toothno' || nk == 'tooth' || nk == 'toothid') {
        final v = _formatScalar(m[k]);
        if (v.isNotEmpty) {
          label = v.toLowerCase().startsWith('tooth') ? v : 'Tooth $v';
          consumed.add(k.toString());
          break;
        }
      }
    }

    const order = <String>[
      'condition',
      'finding',
      'findings',
      'surface',
      'surfaces',
      'diagnosis',
      'treatment',
      'procedure',
      'status',
      'severity',
      'notes',
      'recommendations',
    ];

    for (final target in order) {
      for (final entry in m.entries) {
        final k = entry.key.toString();
        if (consumed.contains(k)) continue;
        if (_normKey(k) == target) {
          final v = _formatValueAsReadableText(entry.value);
          if (v.isNotEmpty) {
            details.add(OcrLabelValue(label: humanizeLabel(k), value: v));
          }
          consumed.add(k);
        }
      }
    }

    for (final entry in m.entries) {
      final k = entry.key.toString();
      if (consumed.contains(k)) continue;
      final v = _formatValueAsReadableText(entry.value);
      if (v.isNotEmpty) {
        details.add(OcrLabelValue(label: humanizeLabel(k), value: v));
      }
    }

    return OcrToothFinding(toothLabel: label, details: details);
  }

  static void _flattenInto(
    dynamic value,
    List<OcrLabelValue> target, {
    required String fallbackLabel,
  }) {
    final parsed = tryParseJsonValue(value) ?? value;
    if (parsed is Map) {
      parsed.forEach((k, v) {
        final child = tryParseJsonValue(v) ?? v;
        if (child is Map) {
          final prefix = humanizeLabel(k.toString());
          child.forEach((ck, cv) {
            final text = _formatValueAsReadableText(cv);
            if (text.isNotEmpty) {
              target.add(OcrLabelValue(
                label: '$prefix — ${humanizeLabel(ck.toString())}',
                value: text,
              ));
            }
          });
        } else {
          final text = _formatValueAsReadableText(child);
          if (text.isNotEmpty) {
            target.add(OcrLabelValue(label: humanizeLabel(k.toString()), value: text));
          }
        }
      });
      return;
    }
    final text = _formatValueAsReadableText(parsed);
    if (text.isNotEmpty) {
      target.add(OcrLabelValue(label: fallbackLabel, value: text));
    }
  }

  /// Parses structured content from `ocrExtractedFields`, falling back to
  /// JSON payloads embedded in `rawOcrText` or confirmed `rawClinicalNotes`
  /// (`PATIENT_OCR_CONFIRMED` / `careid.ocr.*`).
  static ParsedOcrContent parseFromSources({
    List<Map<String, dynamic>> extractedFields = const [],
    String? rawOcrText,
    String? rawClinicalNotes,
  }) {
    final combined = <Map<String, dynamic>>[...extractedFields];

    void appendFromJsonMap(Map map) {
      final existingKeys = combined
          .map((e) => _normKey(e['fieldName']?.toString() ?? ''))
          .where((k) => k.isNotEmpty)
          .toSet();
      map.forEach((k, v) {
        final keyStr = k.toString();
        final nk = _normKey(keyStr);
        if (nk.isEmpty || _technicalKeys.contains(nk) || existingKeys.contains(nk)) {
          return;
        }
        if (nk == 'extractedfields' && v is List) {
          for (final item in v.whereType<Map>()) {
            combined.add(Map<String, dynamic>.from(item));
          }
          return;
        }
        combined.add({'fieldName': keyStr, 'fieldValue': v});
      });
    }

    final rawTrimmed = rawOcrText?.trim() ?? '';
    if (rawTrimmed.isNotEmpty) {
      final decoded = tryParseJsonValue(rawTrimmed);
      if (decoded is Map) {
        appendFromJsonMap(decoded);
      }
    }

    final notesTrimmed = rawClinicalNotes?.trim() ?? '';
    if (notesTrimmed.isNotEmpty) {
      final decodedNotes = tryParseJsonValue(notesTrimmed);
      if (decodedNotes is Map && _isConfirmedOcrPayload(decodedNotes)) {
        appendFromJsonMap(decodedNotes);
      }
    }

    return parseFields(combined);
  }

  /// Main entry point: parses a list of backend `ocrExtractedFields` maps into
  /// clean medical/vision/dental sections. Unknown clinical keys are preserved
  /// in `otherFields`; internal technical keys are filtered out.
  static ParsedOcrContent parseFields(List<Map<String, dynamic>> rawFields) {
    final documentInfo = <OcrLabelValue>[];
    final visualAcuity = <OcrLabelValue>[];
    final rightEyeOd = <OcrLabelValue>[];
    final leftEyeOs = <OcrLabelValue>[];
    final refractionDetails = <OcrLabelValue>[];
    final eyePressure = <OcrLabelValue>[];
    final toothFindings = <OcrToothFinding>[];
    final dentalExamination = <OcrLabelValue>[];
    final dentalProcedures = <OcrLabelValue>[];
    final diagnosisAndAssessment = <OcrLabelValue>[];
    final vitalSigns = <OcrLabelValue>[];
    final medications = <OcrMedicationEntry>[];
    final labResults = <OcrLabResultEntry>[];
    final clinicalNotes = <String>[];
    final treatmentAndFollowUp = <OcrLabelValue>[];
    final otherFields = <OcrLabelValue>[];

    void routeEyeContainer(Map container) {
      container.forEach((k, v) {
        final nk = _normKey(k.toString());
        if (_rightEyeKeys.contains(nk)) {
          _flattenInto(v, rightEyeOd, fallbackLabel: 'Right Eye (OD)');
        } else if (_leftEyeKeys.contains(nk)) {
          _flattenInto(v, leftEyeOs, fallbackLabel: 'Left Eye (OS)');
        } else {
          _flattenInto(v, refractionDetails, fallbackLabel: humanizeLabel(k.toString()));
        }
      });
    }

    void routeEntry(String rawKey, dynamic rawVal) {
      final nk = _normKey(rawKey);
      if (nk.isEmpty || _technicalKeys.contains(nk)) return;

      if (_countMetaKeys.contains(nk)) {
        final val = _formatValueAsReadableText(rawVal);
        if (val.isNotEmpty) {
          otherFields.add(OcrLabelValue(label: humanizeLabel(rawKey), value: val));
        }
        return;
      }

      final parsed = tryParseJsonValue(rawVal) ?? rawVal;

      // 0. Unpack Patient App `additionalFields` array of {label, value} entries
      if (nk == 'additionalfields' && parsed is List) {
        for (final item in parsed) {
          final child = tryParseJsonValue(item) ?? item;
          if (child is Map) {
            final label = child['label']?.toString().trim() ?? '';
            final value = child['value'];
            if (label.isNotEmpty && value != null) {
              routeEntry(label, value);
            }
          }
        }
        return;
      }

      // 1. Vision: Right Eye (OD) / Left Eye (OS) / nested eye container
      if (_rightEyeKeys.contains(nk)) {
        _flattenInto(parsed, rightEyeOd, fallbackLabel: humanizeLabel(rawKey));
        return;
      }
      if (_leftEyeKeys.contains(nk)) {
        _flattenInto(parsed, leftEyeOs, fallbackLabel: humanizeLabel(rawKey));
        return;
      }
      if (parsed is Map && _looksLikeEyeContainerMap(parsed)) {
        routeEyeContainer(parsed);
        return;
      }
      if (_visualAcuityKeys.contains(nk)) {
        _flattenInto(parsed, visualAcuity, fallbackLabel: humanizeLabel(rawKey));
        return;
      }
      if (_eyePressureKeys.contains(nk)) {
        _flattenInto(parsed, eyePressure, fallbackLabel: humanizeLabel(rawKey));
        return;
      }
      if (_refractionKeys.contains(nk)) {
        _flattenInto(parsed, refractionDetails, fallbackLabel: humanizeLabel(rawKey));
        return;
      }

      // 2. Dental: Tooth findings / Dental chart / Dental exam / Procedures
      if (_toothKeys.contains(nk)) {
        if (parsed is List) {
          for (final item in parsed) {
            final child = tryParseJsonValue(item) ?? item;
            if (child is Map) {
              toothFindings.add(_parseToothFinding(child));
            } else {
              final s = _formatValueAsReadableText(child);
              if (s.isNotEmpty) {
                toothFindings.add(OcrToothFinding(toothLabel: s));
              }
            }
          }
          return;
        }
        if (parsed is Map) {
          // Case A: single tooth object { toothNumber: "16", condition: "Caries" }
          if (_looksLikeToothMap(parsed)) {
            toothFindings.add(_parseToothFinding(parsed));
          } else {
            // Case B: chart map { "16": "Caries", "18": { condition: "Impacted" } }
            parsed.forEach((tk, tv) {
              final child = tryParseJsonValue(tv) ?? tv;
              final label = tk.toString().toLowerCase().startsWith('tooth')
                  ? humanizeLabel(tk.toString())
                  : 'Tooth $tk';
              if (child is Map) {
                toothFindings.add(_parseToothFinding(child, fallbackLabel: label));
              } else {
                final s = _formatValueAsReadableText(child);
                if (s.isNotEmpty) {
                  toothFindings.add(OcrToothFinding(
                    toothLabel: label,
                    details: [OcrLabelValue(label: 'Finding', value: s)],
                  ));
                }
              }
            });
          }
          return;
        }
        final text = _formatValueAsReadableText(parsed);
        if (text.isNotEmpty) {
          toothFindings.add(OcrToothFinding(
            toothLabel: humanizeLabel(rawKey),
            details: [OcrLabelValue(label: 'Value', value: text)],
          ));
        }
        return;
      }
      if (parsed is Map && _looksLikeToothMap(parsed)) {
        toothFindings.add(_parseToothFinding(parsed));
        return;
      }
      if (parsed is List && parsed.isNotEmpty) {
        final decodedItems = parsed.map((e) => tryParseJsonValue(e) ?? e).toList();
        if (decodedItems.every((e) => e is Map && _looksLikeToothMap(e))) {
          for (final e in decodedItems) {
            toothFindings.add(_parseToothFinding(e as Map));
          }
          return;
        }
      }
      if (_dentalExamKeys.contains(nk)) {
        _flattenInto(parsed, dentalExamination, fallbackLabel: humanizeLabel(rawKey));
        return;
      }
      if (_dentalProcedureKeys.contains(nk)) {
        _flattenInto(parsed, dentalProcedures, fallbackLabel: humanizeLabel(rawKey));
        return;
      }

      // 3. Medications (list or single object or matching key)
      if (_medicationKeys.contains(nk)) {
        if (parsed is List) {
          for (final item in parsed) {
            final itemParsed = tryParseJsonValue(item) ?? item;
            if (itemParsed is Map) {
              medications.add(_parseMedication(itemParsed));
            } else {
              final s = _formatValueAsReadableText(itemParsed);
              if (s.isNotEmpty) medications.add(OcrMedicationEntry(name: s));
            }
          }
          return;
        }
        if (parsed is Map) {
          medications.add(_parseMedication(parsed));
          return;
        }
      }

      // 4. Lab / test results (list or single object or matching key)
      if (_labKeys.contains(nk)) {
        if (parsed is List) {
          for (final item in parsed) {
            final itemParsed = tryParseJsonValue(item) ?? item;
            if (itemParsed is Map) {
              final lab = _parseLabResult(itemParsed);
              if (_normKey(lab.test).contains('visualacuity')) {
                visualAcuity.add(OcrLabelValue(
                  label: lab.test,
                  value: lab.unit.isNotEmpty ? '${lab.result} ${lab.unit}' : lab.result,
                ));
              } else if (_normKey(lab.test).contains('eyepressure') || _normKey(lab.test) == 'iop') {
                eyePressure.add(OcrLabelValue(
                  label: lab.test,
                  value: lab.unit.isNotEmpty ? '${lab.result} ${lab.unit}' : lab.result,
                ));
              } else {
                labResults.add(lab);
              }
            } else {
              final s = _formatValueAsReadableText(itemParsed);
              if (s.isNotEmpty) {
                labResults.add(OcrLabResultEntry(test: s, result: ''));
              }
            }
          }
          return;
        }
        if (parsed is Map) {
          if (_looksLikeLabMap(parsed)) {
            labResults.add(_parseLabResult(parsed));
          } else {
            parsed.forEach((k, v) {
              final text = _formatValueAsReadableText(v);
              if (text.isNotEmpty) {
                labResults.add(OcrLabResultEntry(
                  test: humanizeLabel(k.toString()),
                  result: text,
                ));
              }
            });
          }
          return;
        }
      }

      // 5. Generic-key detection for medication / lab objects
      if (parsed is Map && _looksLikeMedicationMap(parsed)) {
        medications.add(_parseMedication(parsed));
        return;
      }
      if (parsed is Map && _looksLikeLabMap(parsed)) {
        final lab = _parseLabResult(parsed);
        if (_normKey(lab.test).contains('visualacuity')) {
          visualAcuity.add(OcrLabelValue(
            label: lab.test,
            value: lab.unit.isNotEmpty ? '${lab.result} ${lab.unit}' : lab.result,
          ));
        } else if (_normKey(lab.test).contains('eyepressure') || _normKey(lab.test) == 'iop') {
          eyePressure.add(OcrLabelValue(
            label: lab.test,
            value: lab.unit.isNotEmpty ? '${lab.result} ${lab.unit}' : lab.result,
          ));
        } else {
          labResults.add(lab);
        }
        return;
      }
      if (parsed is List && parsed.isNotEmpty) {
        final decodedItems = parsed.map((e) => tryParseJsonValue(e) ?? e).toList();
        if (decodedItems.every((e) => e is Map && _looksLikeMedicationMap(e))) {
          for (final e in decodedItems) {
            medications.add(_parseMedication(e as Map));
          }
          return;
        }
        if (decodedItems.every((e) => e is Map && _looksLikeLabMap(e))) {
          for (final e in decodedItems) {
            labResults.add(_parseLabResult(e as Map));
          }
          return;
        }
      }

      // 6. Vitals
      if (_vitalKeys.contains(nk)) {
        _flattenInto(parsed, vitalSigns, fallbackLabel: humanizeLabel(rawKey));
        return;
      }

      // 7. Document info
      if (_documentKeys.contains(nk)) {
        _flattenInto(parsed, documentInfo, fallbackLabel: humanizeLabel(rawKey));
        return;
      }

      // 8. Diagnosis & clinical assessment
      if (_diagnosisKeys.contains(nk)) {
        _flattenInto(parsed, diagnosisAndAssessment, fallbackLabel: humanizeLabel(rawKey));
        return;
      }

      // 9. Clinical notes
      if (_clinicalNotesKeys.contains(nk)) {
        final text = _formatValueAsReadableText(parsed);
        if (text.isNotEmpty) clinicalNotes.add(text);
        return;
      }

      // 10. Treatment & follow-up
      if (_treatmentKeys.contains(nk)) {
        _flattenInto(parsed, treatmentAndFollowUp, fallbackLabel: humanizeLabel(rawKey));
        return;
      }

      // 11. Fallback: preserve unrecognized fields cleanly without raw JSON
      if (parsed is Map) {
        parsed.forEach((k, v) {
          final text = _formatValueAsReadableText(v);
          if (text.isNotEmpty) {
            otherFields.add(OcrLabelValue(
              label: '${humanizeLabel(rawKey)} — ${humanizeLabel(k.toString())}',
              value: text,
            ));
          }
        });
        return;
      }

      final text = _formatValueAsReadableText(parsed);
      if (text.isNotEmpty) {
        otherFields.add(OcrLabelValue(label: humanizeLabel(rawKey), value: text));
      }
    }

    for (final field in rawFields) {
      final name = field['fieldName']?.toString() ?? '';
      final value = field['fieldValue'];
      if (name.trim().isEmpty && (value == null || value.toString().trim().isEmpty)) {
        continue;
      }
      routeEntry(name, value);
    }

    final cleanedOther = otherFields.where((entry) {
      final nk = _normKey(entry.label);
      if (nk == 'medicationslisted' && medications.isNotEmpty) return false;
      if ((nk == 'labtestslisted' || nk == 'resultslisted') && labResults.isNotEmpty) return false;
      if (nk == 'teethcount' && toothFindings.isNotEmpty) return false;
      if (nk == 'procedurescount' && dentalProcedures.isNotEmpty) return false;
      return true;
    }).toList();

    return ParsedOcrContent(
      documentInfo: documentInfo,
      visualAcuity: visualAcuity,
      rightEyeOd: rightEyeOd,
      leftEyeOs: leftEyeOs,
      refractionDetails: refractionDetails,
      eyePressure: eyePressure,
      toothFindings: toothFindings,
      dentalExamination: dentalExamination,
      dentalProcedures: dentalProcedures,
      diagnosisAndAssessment: diagnosisAndAssessment,
      vitalSigns: vitalSigns,
      medications: medications,
      labResults: labResults,
      clinicalNotes: clinicalNotes,
      treatmentAndFollowUp: treatmentAndFollowUp,
      otherFields: cleanedOther,
    );
  }
}

/// Renders [ParsedOcrContent] using CareID Doctor App's existing visual tokens.
class StructuredOcrContentView extends StatelessWidget {
  final ParsedOcrContent content;

  const StructuredOcrContentView({super.key, required this.content});

  @override
  Widget build(BuildContext context) {
    final sections = <Widget>[];

    void addSection(Widget w) {
      if (sections.isNotEmpty) sections.add(const SizedBox(height: 14));
      sections.add(w);
    }

    if (content.documentInfo.isNotEmpty) {
      addSection(_buildKeyValueSection(
        title: 'Document Information',
        icon: Icons.description_outlined,
        items: content.documentInfo,
      ));
    }
    // Vision sections
    if (content.visualAcuity.isNotEmpty) {
      addSection(_buildKeyValueSection(
        title: 'Visual Acuity',
        icon: Icons.visibility_outlined,
        items: content.visualAcuity,
      ));
    }
    if (content.rightEyeOd.isNotEmpty) {
      addSection(_buildCompactCardKeyValueSection(
        title: 'Right Eye (OD)',
        icon: Icons.remove_red_eye_outlined,
        items: content.rightEyeOd,
      ));
    }
    if (content.leftEyeOs.isNotEmpty) {
      addSection(_buildCompactCardKeyValueSection(
        title: 'Left Eye (OS)',
        icon: Icons.remove_red_eye_outlined,
        items: content.leftEyeOs,
      ));
    }
    if (content.refractionDetails.isNotEmpty) {
      addSection(_buildKeyValueSection(
        title: 'Refraction Details',
        icon: Icons.tune_rounded,
        items: content.refractionDetails,
      ));
    }
    if (content.eyePressure.isNotEmpty) {
      addSection(_buildKeyValueSection(
        title: 'Eye Pressure (IOP)',
        icon: Icons.speed_outlined,
        items: content.eyePressure,
      ));
    }
    // Dental sections
    if (content.dentalExamination.isNotEmpty) {
      addSection(_buildKeyValueSection(
        title: 'Dental Examination',
        icon: Icons.medical_services_outlined,
        items: content.dentalExamination,
      ));
    }
    if (content.toothFindings.isNotEmpty) {
      addSection(_buildToothFindingsSection(content.toothFindings));
    }
    if (content.dentalProcedures.isNotEmpty) {
      addSection(_buildKeyValueSection(
        title: 'Procedures',
        icon: Icons.healing_outlined,
        items: content.dentalProcedures,
      ));
    }
    // Shared clinical sections
    if (content.diagnosisAndAssessment.isNotEmpty) {
      addSection(_buildKeyValueSection(
        title: 'Diagnosis & Clinical Assessment',
        icon: Icons.medical_information_outlined,
        items: content.diagnosisAndAssessment,
      ));
    }
    if (content.vitalSigns.isNotEmpty) {
      addSection(_buildKeyValueSection(
        title: 'Vital Signs',
        icon: Icons.monitor_heart_outlined,
        items: content.vitalSigns,
      ));
    }
    if (content.medications.isNotEmpty) {
      addSection(_buildMedicationsSection(content.medications));
    }
    if (content.labResults.isNotEmpty) {
      addSection(_buildLabResultsSection(content.labResults));
    }
    if (content.clinicalNotes.isNotEmpty) {
      addSection(_buildNotesSection(content.clinicalNotes));
    }
    if (content.treatmentAndFollowUp.isNotEmpty) {
      addSection(_buildKeyValueSection(
        title: 'Treatment & Follow-up',
        icon: Icons.event_note_outlined,
        items: content.treatmentAndFollowUp,
      ));
    }
    if (content.otherFields.isNotEmpty) {
      addSection(_buildKeyValueSection(
        title: 'Additional Extracted Details',
        icon: Icons.notes_outlined,
        items: content.otherFields,
      ));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: sections,
    );
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 15, color: const Color(0xFF28006D)),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Color(0xFF28006D),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildKeyValueSection({
    required String title,
    required IconData icon,
    required List<OcrLabelValue> items,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(title, icon),
        const SizedBox(height: 8),
        ...items.map(
          (item) => Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 2,
                  child: Text(
                    item.label,
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF494552),
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 3,
                  child: SelectableText(
                    item.value,
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 13,
                      color: Color(0xFF191C1D),
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCompactCardKeyValueSection({
    required String title,
    required IconData icon,
    required List<OcrLabelValue> items,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(title, icon),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0x33CBC4D4), width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: items.asMap().entries.map((entry) {
              final item = entry.value;
              return Padding(
                padding: EdgeInsets.only(bottom: entry.key == items.length - 1 ? 0 : 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: Text(
                        item.label,
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF494552),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 3,
                      child: SelectableText(
                        item.value,
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF191C1D),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildToothFindingsSection(List<OcrToothFinding> teeth) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader('Dental Chart / Tooth-wise Findings', Icons.grid_view_outlined),
        const SizedBox(height: 8),
        ...teeth.asMap().entries.map((entry) {
          final tooth = entry.value;
          return Container(
            width: double.infinity,
            margin: EdgeInsets.only(bottom: entry.key == teeth.length - 1 ? 0 : 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0x33CBC4D4), width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(
                  tooth.toothLabel,
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF28006D),
                  ),
                ),
                if (tooth.details.isNotEmpty) const SizedBox(height: 6),
                ...tooth.details.map(
                  (d) => Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: SelectableText.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${d.label}: ',
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF494552),
                            ),
                          ),
                          TextSpan(
                            text: d.value,
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 12,
                              color: Color(0xFF191C1D),
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildMedicationsSection(List<OcrMedicationEntry> meds) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader('Medications', Icons.medication_outlined),
        const SizedBox(height: 8),
        ...meds.asMap().entries.map((entry) {
          final med = entry.value;
          return Container(
            width: double.infinity,
            margin: EdgeInsets.only(bottom: entry.key == meds.length - 1 ? 0 : 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0x33CBC4D4), width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(
                  med.name,
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF191C1D),
                  ),
                ),
                if (med.details.isNotEmpty) const SizedBox(height: 6),
                ...med.details.map(
                  (d) => Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: SelectableText.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${d.label}: ',
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF494552),
                            ),
                          ),
                          TextSpan(
                            text: d.value,
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 12,
                              color: Color(0xFF191C1D),
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildLabResultsSection(List<OcrLabResultEntry> labs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader('Laboratory & Diagnostic Results', Icons.science_outlined),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0x33CBC4D4), width: 1),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: const BoxDecoration(
                  color: Color(0xFFF5F3FF),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(7)),
                ),
                child: const Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: Text(
                        'Test',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF28006D),
                        ),
                      ),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: Text(
                        'Result',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF28006D),
                        ),
                      ),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: Text(
                        'Unit',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF28006D),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              ...labs.asMap().entries.map((entry) {
                final lab = entry.value;
                final isLast = entry.key == labs.length - 1;
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    border: isLast
                        ? null
                        : const Border(
                            bottom: BorderSide(color: Color(0x22CBC4D4), width: 1),
                          ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 4,
                            child: SelectableText(
                              lab.test,
                              style: const TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF191C1D),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: SelectableText(
                              lab.result.isNotEmpty ? lab.result : '—',
                              style: const TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF28006D),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: SelectableText(
                              lab.unit.isNotEmpty ? lab.unit : '—',
                              style: const TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 12,
                                color: Color(0xFF494552),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (lab.extra.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: SelectableText(
                            lab.extra.map((e) => '${e.label}: ${e.value}').join(' · '),
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 11,
                              color: Color(0xFF7A7583),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNotesSection(List<String> notes) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader('Clinical Notes', Icons.sticky_note_2_outlined),
        const SizedBox(height: 8),
        ...notes.asMap().entries.map(
          (entry) => Padding(
            padding: EdgeInsets.only(bottom: entry.key == notes.length - 1 ? 0 : 8),
            child: SelectableText(
              entry.value,
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 13,
                color: Color(0xFF494552),
                height: 1.55,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
