import 'dart:convert';

/// Serializes patient-reviewed OCR document fields as a versioned structured
/// JSON contract (`careid.ocr.v1`) stored in `clinicalNotes`.
///
/// These are patient-confirmed document transcriptions, not clinician-verified
/// findings or issued orders (`verifiedByClinician: false`).
String confirmedOcrNotes(Map<String, dynamic> data) {
  const excludedKeys = <String>{
    'fileBytes',
    'bytes',
    'imageBytes',
    'filename',
    'mimeType',
    'category',
    'engine',
    'isSimulated',
    'confidence',
    'ocrJobId',
    'verificationStatus',
    'success',
    'isIdentityMismatch',
    'targetProfileId',
    'targetPatientName',
    'documentSubjectName',
    'recipientType',
    'familyMemberId',
    'patientProfileId',
    'bookingAccountId',
    'clinicalSubjectId',
    'clinicalSubjectType',
  };

  final payload = <String, dynamic>{
    'schemaVersion': 'careid.ocr.v1',
    'source': 'PATIENT_OCR_CONFIRMED',
    'verifiedByClinician': false,
  };

  void setIfNonEmpty(String key, Object? value) {
    if (value == null) return;
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty) payload[key] = trimmed;
      return;
    }
    if (value is List) {
      if (value.isNotEmpty) payload[key] = value;
      return;
    }
    if (value is Map) {
      if (value.isNotEmpty) payload[key] = value;
      return;
    }
    payload[key] = value;
  }

  setIfNonEmpty('title', data['title']);
  setIfNonEmpty('documentType', data['documentType']);
  setIfNonEmpty('petCategory', data['petCategory']);
  setIfNonEmpty('recordCategory', data['recordCategory']);
  setIfNonEmpty('documentCategory', data['documentCategory']);
  setIfNonEmpty('selectedSubCategory', data['selectedSubCategory'] ?? data['subCategory']);
  setIfNonEmpty('documentDate', data['documentDate']);
  setIfNonEmpty('patientName', data['patientName']);
  setIfNonEmpty(
    'attendingDoctor',
    data['attendingDoctor'] ?? data['prescribingDoctor'] ?? data['dentistName'],
  );
  setIfNonEmpty(
    'facilityName',
    data['facilityName'] ?? data['providerOrFacility'] ?? data['clinicName'] ?? data['clinicOrOptometrist'],
  );
  setIfNonEmpty('documentedDiagnosis', data['documentedDiagnosis']);
  setIfNonEmpty(
    'clinicalNotes',
    data['clinicalNotes'] ?? data['summaryText'] ?? data['personalNotes'],
  );
  setIfNonEmpty('medications', data['medications'] ?? data['medicines']);
  setIfNonEmpty(
    'laboratoryInvestigations',
    data['laboratoryInvestigations'] ?? data['results'] ?? data['clinicalMeasurements'],
  );
  setIfNonEmpty('advisedInvestigations', data['advisedInvestigations']);
  setIfNonEmpty('recommendations', data['recommendations']);
  setIfNonEmpty('vitals', data['vitals']);
  setIfNonEmpty('symptoms', data['symptoms']);

  final rawAdditional = data['additionalFields'];
  if (rawAdditional is List) {
    final cleanedAdditional = <Map<String, dynamic>>[];
    for (final item in rawAdditional.whereType<Map>()) {
      final label = item['label']?.toString().trim() ?? '';
      final value = item['value']?.toString().trim() ?? '';
      if (label.isNotEmpty && value.isNotEmpty) {
        cleanedAdditional.add({'label': label, 'value': value});
      }
    }
    if (cleanedAdditional.isNotEmpty) {
      payload['additionalFields'] = cleanedAdditional;
    }
  }

  if (data['extractedFields'] is Map && (data['extractedFields'] as Map).isNotEmpty) {
    payload['extractedFields'] = Map<String, dynamic>.from(data['extractedFields'] as Map);
  }

  // Preserve any other valid unknown extracted fields without data loss.
  for (final entry in data.entries) {
    final key = entry.key.toString();
    if (excludedKeys.contains(key) || payload.containsKey(key)) continue;
    if (const {
      'prescribingDoctor',
      'dentistName',
      'providerOrFacility',
      'clinicName',
      'clinicOrOptometrist',
      'summaryText',
      'personalNotes',
      'medicines',
      'results',
      'clinicalMeasurements',
    }.contains(key)) {
      continue;
    }
    setIfNonEmpty(key, entry.value);
  }

  return jsonEncode(payload);
}
