/// Preserve provider-specific document attributes without treating them as identity.
List<Map<String, String>> ocrAdditionalDocumentFields(Map<dynamic, dynamic> data) {
  final fields = <String, String>{};
  void collect(String label, Object? value) {
    if (value == null) return;
    if (value is Map) {
      for (final entry in value.entries) { collect('$label ${entry.key}', entry.value); }
    } else if (value is List) {
      for (var i = 0; i < value.length; i++) { collect('$label ${i + 1}', value[i]); }
    } else if (value.toString().trim().isNotEmpty) {
      fields[label.trim()] = value.toString().trim();
    }
  }
  final additional = data['additionalFields'];
  if (additional is List) {
    for (final row in additional.whereType<Map>()) {
      if (row['label'] != null) collect(row['label'].toString(), row['value']);
    }
  }
  final extracted = data['extractedFields'];
  if (extracted is Map) {
    for (final entry in extracted.entries) { collect(entry.key.toString(), entry.value); }
  }
  const known = {'data','meta','statusCode','message','timestamp','source','title','documentType','documentDate','patientName','prescribingDoctor','attendingDoctor','dentistName','providerOrFacility','clinicName','clinicOrOptometrist','documentedDiagnosis','vitals','symptoms','medications','medicines','laboratoryInvestigations','results','clinicalMeasurements','advisedInvestigations','recommendations','clinicalNotes','summaryText','personalNotes','additionalFields','extractedFields','confidence','ocrJobId','verificationStatus','engine','success','isIdentityMismatch','targetProfileId','targetPatientName','documentSubjectName','recipientType','familyMemberId','patientProfileId','bookingAccountId','clinicalSubjectId','clinicalSubjectType','category','fileBytes','filename','mimeType'};
  for (final entry in data.entries) {
    if (!known.contains(entry.key)) collect(entry.key.toString(), entry.value);
  }
  return fields.entries.map((entry) => {'label': entry.key, 'value': entry.value}).toList();
}
