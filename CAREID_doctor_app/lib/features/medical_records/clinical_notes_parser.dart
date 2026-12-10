import 'dart:convert';

class ParsedMedication {
  final String name;
  final String strength;
  final String dosageForm;
  final String dose;
  final String route;
  final String frequency;
  final String duration;
  final String quantity;
  final String refills;
  final String instructions;
  final bool isUncertain;

  const ParsedMedication({
    required this.name,
    this.strength = '',
    this.dosageForm = '',
    this.dose = '',
    this.route = '',
    this.frequency = '',
    this.duration = '',
    this.quantity = '',
    this.refills = '',
    this.instructions = '',
    this.isUncertain = false,
  });

  String get dosageSummary {
    final parts = <String>[
      if (dose.isNotEmpty) dose,
      if (dosageForm.isNotEmpty &&
          !dose.toLowerCase().contains(dosageForm.toLowerCase()))
        dosageForm,
    ];
    return parts.join(' ').trim();
  }
}

class ClinicalReportField {
  final String label;
  final String value;
  final bool isUncertain;

  const ClinicalReportField({
    required this.label,
    required this.value,
    this.isUncertain = false,
  });
}

class ParsedClinicalReport {
  final String documentTitle;
  final String documentType;
  final String documentDate;
  final String facility;
  final String prescribingDoctor;
  final String patientName;
  final String patientDob;
  final List<ParsedMedication> medications;
  final String findings;
  final String diagnosis;
  final String observations;
  final String treatmentInstructions;
  final String narrativeText;
  final List<ClinicalReportField> otherFields;

  const ParsedClinicalReport({
    required this.documentTitle,
    required this.documentType,
    required this.documentDate,
    required this.facility,
    required this.prescribingDoctor,
    required this.patientName,
    required this.patientDob,
    this.medications = const [],
    this.findings = '',
    this.diagnosis = '',
    this.observations = '',
    this.treatmentInstructions = '',
    this.narrativeText = '',
    this.otherFields = const [],
  });

  bool get hasClinicalSections =>
      findings.isNotEmpty ||
      diagnosis.isNotEmpty ||
      observations.isNotEmpty ||
      treatmentInstructions.isNotEmpty ||
      narrativeText.isNotEmpty ||
      otherFields.isNotEmpty;
}

class ClinicalNotesParser {
  static final RegExp _ocrMarkerRegex = RegExp(
    r'\[OCR-VERIFIED:[^\]]*\]',
    caseSensitive: false,
  );

  static const Set<String> _hiddenInternalKeys = {
    'schemaversion',
    'source',
    'verifiedbyclinician',
    'ocrjobid',
    'confidence',
    'rawtext',
    'raw_text',
  };

  static const Set<String> _headerKeys = {
    'title',
    'documenttype',
    'document_type',
    'documentdate',
    'document_date',
    'facilityname',
    'facility_name',
    'providerorfacility',
    'provider_or_facility',
    'attendingdoctor',
    'attending_doctor',
    'prescribingdoctor',
    'prescribing_doctor',
    'doctor',
    'patientname',
    'patient_name',
    'dob',
    'patientdob',
    'patient_dob',
    'dateofbirth',
    'date_of_birth',
  };

  static String _cleanValue(dynamic val) {
    if (val == null) return '';
    return val.toString().replaceAll(_ocrMarkerRegex, '').trim();
  }

  static String _humanizeKey(String rawKey) {
    final cleaned = rawKey
        .replaceAll('_', ' ')
        .replaceAllMapped(
          RegExp(r'([a-z])([A-Z])'),
          (m) => '${m.group(1)} ${m.group(2)}',
        )
        .trim();
    if (cleaned.isEmpty) return rawKey;
    return cleaned
        .split(RegExp(r'\s+'))
        .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  static ParsedMedication? _tryParseMedicationMap(Map<dynamic, dynamic> map) {
    final name = _cleanValue(map['name'] ?? map['medication'] ?? map['drug']);
    final strength = _cleanValue(map['strength']);
    final dosageForm = _cleanValue(map['dosageForm'] ?? map['dosage_form']);
    final dose = _cleanValue(map['dose'] ?? map['dosage']);
    final route = _cleanValue(map['route']);
    final frequency = _cleanValue(map['frequency']);
    final duration = _cleanValue(map['duration']);
    final quantity = _cleanValue(map['quantity']);
    final refills = _cleanValue(map['refills']);
    final instructions = _cleanValue(map['instructions'] ?? map['sig']);
    final isUncertain =
        map['isUncertain'] == true ||
        map['uncertain'] == true ||
        name.toLowerCase().contains('[uncertain]');

    if (name.isEmpty && instructions.isEmpty && dose.isEmpty) return null;

    return ParsedMedication(
      name: name.isNotEmpty ? name : 'Medication',
      strength: strength,
      dosageForm: dosageForm,
      dose: dose,
      route: route,
      frequency: frequency,
      duration: duration,
      quantity: quantity,
      refills: refills,
      instructions: instructions,
      isUncertain: isUncertain,
    );
  }

  static ParsedClinicalReport parse(
    String rawNotes, {
    String fallbackTitle = '',
    String fallbackType = '',
    String fallbackDate = '',
    String fallbackFacility = '',
    String fallbackDoctor = '',
    String fallbackPatientName = '',
  }) {
    final sanitizedRaw = rawNotes.replaceAll(_ocrMarkerRegex, '').trim();
    if (sanitizedRaw.isEmpty) {
      return ParsedClinicalReport(
        documentTitle: fallbackTitle,
        documentType: _humanizeKey(fallbackType.toLowerCase()),
        documentDate: fallbackDate,
        facility: fallbackFacility,
        prescribingDoctor: fallbackDoctor,
        patientName: fallbackPatientName,
        patientDob: '',
      );
    }

    // 1. Try full JSON object parsing
    if (sanitizedRaw.startsWith('{') && sanitizedRaw.endsWith('}')) {
      try {
        final decoded = jsonDecode(sanitizedRaw);
        if (decoded is Map) {
          return _fromJsonMap(
            decoded,
            fallbackTitle: fallbackTitle,
            fallbackType: fallbackType,
            fallbackDate: fallbackDate,
            fallbackFacility: fallbackFacility,
            fallbackDoctor: fallbackDoctor,
            fallbackPatientName: fallbackPatientName,
          );
        }
      } catch (_) {
        // Fall through to structured key-value / malformed-JSON safe parser
      }
    }

    // 2. Key-value lines (e.g., "Extracted Fields:\nDOB: ...\nmedication_1: {...}")
    return _fromKeyValueOrProse(
      sanitizedRaw,
      fallbackTitle: fallbackTitle,
      fallbackType: fallbackType,
      fallbackDate: fallbackDate,
      fallbackFacility: fallbackFacility,
      fallbackDoctor: fallbackDoctor,
      fallbackPatientName: fallbackPatientName,
    );
  }

  static ParsedClinicalReport _fromJsonMap(
    Map<dynamic, dynamic> map, {
    required String fallbackTitle,
    required String fallbackType,
    required String fallbackDate,
    required String fallbackFacility,
    required String fallbackDoctor,
    required String fallbackPatientName,
  }) {
    String docTitle = _cleanValue(map['title']);
    String docType = _cleanValue(map['documentType'] ?? map['document_type']);
    String docDate = _cleanValue(map['documentDate'] ?? map['document_date']);
    String facility = _cleanValue(
      map['facilityName'] ?? map['providerOrFacility'] ?? map['facility'],
    );
    String doctor = _cleanValue(
      map['attendingDoctor'] ??
          map['prescribingDoctor'] ??
          map['doctorName'] ??
          map['doctor'],
    );
    String patientName = _cleanValue(map['patientName'] ?? map['patient_name']);
    String patientDob = _cleanValue(
      map['patientDob'] ?? map['dob'] ?? map['DOB'],
    );
    String findings = _cleanValue(map['findings']);
    String diagnosis = _cleanValue(map['diagnosis'] ?? map['assessment']);
    String observations = _cleanValue(map['observations'] ?? map['impression']);
    String treatment = _cleanValue(
      map['treatmentInstructions'] ??
          map['treatmentPlan'] ??
          map['instructions'],
    );

    final meds = <ParsedMedication>[];
    if (map['medications'] is List) {
      for (final item in map['medications'] as List) {
        if (item is Map) {
          final parsed = _tryParseMedicationMap(item);
          if (parsed != null) meds.add(parsed);
        }
      }
    }

    final otherFields = <ClinicalReportField>[];
    final seenLabels = <String>{};

    void addOtherField(String rawLabel, dynamic rawVal) {
      final keyNorm = rawLabel.toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
      if (_hiddenInternalKeys.contains(keyNorm)) return;
      final val = _cleanValue(rawVal);
      if (val.isEmpty) return;

      if (keyNorm == 'patientdob' ||
          keyNorm == 'dob' ||
          keyNorm == 'dateofbirth') {
        if (patientDob.isEmpty) patientDob = val;
        return;
      }
      if (_headerKeys.contains(keyNorm)) return;

      if (keyNorm == 'findings' && findings.isEmpty) {
        findings = val;
        return;
      }
      if ((keyNorm == 'diagnosis' || keyNorm == 'assessment') &&
          diagnosis.isEmpty) {
        diagnosis = val;
        return;
      }
      if ((keyNorm == 'observations' || keyNorm == 'impression') &&
          observations.isEmpty) {
        observations = val;
        return;
      }
      if ((keyNorm == 'treatmentplan' || keyNorm == 'treatmentinstructions') &&
          treatment.isEmpty) {
        treatment = val;
        return;
      }

      // Handle medication_1 style keys inside extractedFields
      if (keyNorm.startsWith('medication') && val.startsWith('{')) {
        try {
          final m = jsonDecode(val);
          if (m is Map) {
            final parsed = _tryParseMedicationMap(m);
            if (parsed != null) {
              meds.add(parsed);
              return;
            }
          }
        } catch (_) {}
      }

      final displayLabel = _humanizeKey(rawLabel);
      final labelKey = displayLabel.toLowerCase();
      if (seenLabels.add(labelKey)) {
        final uncertain =
            val.toLowerCase().contains('[uncertain]') ||
            val.toLowerCase().contains('(uncertain)');
        otherFields.add(
          ClinicalReportField(
            label: displayLabel,
            value: val,
            isUncertain: uncertain,
          ),
        );
      }
    }

    if (map['additionalFields'] is List) {
      for (final f in map['additionalFields'] as List) {
        if (f is Map) {
          final lbl = _cleanValue(f['label'] ?? f['key'] ?? f['name']);
          if (lbl.isNotEmpty) {
            addOtherField(lbl, f['value']);
          }
        }
      }
    }

    if (map['extractedFields'] is Map) {
      (map['extractedFields'] as Map).forEach((k, v) {
        addOtherField(k.toString(), v);
      });
    }

    // Any remaining top-level clinical keys
    const handledTopKeys = {
      'schemaversion',
      'source',
      'verifiedbyclinician',
      'title',
      'documenttype',
      'documentdate',
      'patientname',
      'patientdob',
      'dob',
      'attendingdoctor',
      'prescribingdoctor',
      'facilityname',
      'providerorfacility',
      'medications',
      'additionalfields',
      'extractedfields',
      'findings',
      'diagnosis',
      'assessment',
      'observations',
      'impression',
      'treatmentinstructions',
      'treatmentplan',
      'instructions',
    };
    map.forEach((k, v) {
      final norm = k.toString().toLowerCase().replaceAll(
        RegExp(r'[\s_-]+'),
        '',
      );
      if (!handledTopKeys.contains(norm) && v is! Map && v is! List) {
        addOtherField(k.toString(), v);
      }
    });

    return ParsedClinicalReport(
      documentTitle: docTitle.isNotEmpty ? docTitle : fallbackTitle,
      documentType: docType.isNotEmpty
          ? docType
          : _humanizeKey(fallbackType.toLowerCase()),
      documentDate: docDate.isNotEmpty ? docDate : fallbackDate,
      facility: facility.isNotEmpty ? facility : fallbackFacility,
      prescribingDoctor: doctor.isNotEmpty ? doctor : fallbackDoctor,
      patientName: patientName.isNotEmpty ? patientName : fallbackPatientName,
      patientDob: patientDob,
      medications: meds,
      findings: findings,
      diagnosis: diagnosis,
      observations: observations,
      treatmentInstructions: treatment,
      otherFields: otherFields,
    );
  }

  static ParsedClinicalReport _fromKeyValueOrProse(
    String rawText, {
    required String fallbackTitle,
    required String fallbackType,
    required String fallbackDate,
    required String fallbackFacility,
    required String fallbackDoctor,
    required String fallbackPatientName,
  }) {
    String docTitle = '';
    String docType = '';
    String docDate = '';
    String facility = '';
    String doctor = '';
    String patientName = '';
    String patientDob = '';
    String findings = '';
    String diagnosis = '';
    String observations = '';
    String treatment = '';
    final meds = <ParsedMedication>[];
    final otherFields = <ClinicalReportField>[];
    final proseLines = <String>[];
    final seenLabels = <String>{};

    final lines = rawText.split(RegExp(r'\r?\n'));
    int kvCount = 0;

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line.toLowerCase() == 'extracted fields:') continue;

      final colonIdx = line.indexOf(':');
      if (colonIdx > 0 && colonIdx < 42) {
        final rawKey = line.substring(0, colonIdx).trim();
        final rawVal = line.substring(colonIdx + 1).trim();
        final keyNorm = rawKey.toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');

        if (_hiddenInternalKeys.contains(keyNorm)) continue;

        if (rawVal.startsWith('{') && rawVal.endsWith('}')) {
          try {
            final decoded = jsonDecode(rawVal);
            if (decoded is Map) {
              if (keyNorm.startsWith('medication')) {
                final parsedMed = _tryParseMedicationMap(decoded);
                if (parsedMed != null) {
                  meds.add(parsedMed);
                  kvCount++;
                  continue;
                }
              }
            }
          } catch (_) {
            // Do not output raw malformed JSON object verbatim; strip braces
          }
        }

        if (rawVal.isNotEmpty && !RegExp(r'^[{\[]').hasMatch(rawVal)) {
          kvCount++;
          if (keyNorm == 'title' && docTitle.isEmpty) {
            docTitle = rawVal;
          } else if ((keyNorm == 'documenttype') && docType.isEmpty) {
            docType = rawVal;
          } else if ((keyNorm == 'documentdate') && docDate.isEmpty) {
            docDate = rawVal;
          } else if ((keyNorm == 'providerorfacility' ||
                  keyNorm == 'facilityname' ||
                  keyNorm == 'facility') &&
              facility.isEmpty) {
            facility = rawVal;
          } else if ((keyNorm == 'attendingdoctor' ||
                  keyNorm == 'prescribingdoctor' ||
                  keyNorm == 'doctor') &&
              doctor.isEmpty) {
            doctor = rawVal;
          } else if ((keyNorm == 'patientname') && patientName.isEmpty) {
            patientName = rawVal;
          } else if ((keyNorm == 'dob' ||
                  keyNorm == 'patientdob' ||
                  keyNorm == 'dateofbirth') &&
              patientDob.isEmpty) {
            patientDob = rawVal;
          } else if (keyNorm == 'findings' && findings.isEmpty) {
            findings = rawVal;
          } else if ((keyNorm == 'diagnosis' || keyNorm == 'assessment') &&
              diagnosis.isEmpty) {
            diagnosis = rawVal;
          } else if ((keyNorm == 'observations' || keyNorm == 'impression') &&
              observations.isEmpty) {
            observations = rawVal;
          } else if ((keyNorm == 'treatmentplan' ||
                  keyNorm == 'treatmentinstructions') &&
              treatment.isEmpty) {
            treatment = rawVal;
          } else {
            final label = _humanizeKey(rawKey);
            if (seenLabels.add(label.toLowerCase())) {
              final uncertain =
                  rawVal.toLowerCase().contains('[uncertain]') ||
                  rawVal.toLowerCase().contains('(uncertain)');
              otherFields.add(
                ClinicalReportField(
                  label: label,
                  value: rawVal,
                  isUncertain: uncertain,
                ),
              );
            }
          }
          continue;
        }
      }

      if (!(line.startsWith('{') && line.endsWith('}'))) {
        proseLines.add(line);
      }
    }

    // If it was mostly prose rather than structured key-value lines, keep narrative clean
    final narrative = kvCount == 0 && meds.isEmpty
        ? proseLines.join('\n')
        : (proseLines.isNotEmpty ? proseLines.join('\n') : '');

    return ParsedClinicalReport(
      documentTitle: docTitle.isNotEmpty ? docTitle : fallbackTitle,
      documentType: docType.isNotEmpty
          ? docType
          : _humanizeKey(fallbackType.toLowerCase()),
      documentDate: docDate.isNotEmpty ? docDate : fallbackDate,
      facility: facility.isNotEmpty ? facility : fallbackFacility,
      prescribingDoctor: doctor.isNotEmpty ? doctor : fallbackDoctor,
      patientName: patientName.isNotEmpty ? patientName : fallbackPatientName,
      patientDob: patientDob,
      medications: meds,
      findings: findings,
      diagnosis: diagnosis,
      observations: observations,
      treatmentInstructions: treatment,
      narrativeText: narrative,
      otherFields: otherFields,
    );
  }
}
