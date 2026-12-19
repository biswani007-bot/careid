import '../utils/ocr_document_formatter.dart';

/// Model representing an attachment on a health record.
class RecordAttachment {
  final String name;
  final String meta;
  final bool isPdf;
  final String? id;
  final String? filename;
  final String? mimeType;
  final String? fileUrl;
  final String? category;

  const RecordAttachment({
    required this.name,
    required this.meta,
    this.isPdf = true,
    this.id,
    this.filename,
    this.mimeType,
    this.fileUrl,
    this.category,
  });
}

/// Model representing the full details of a health record,
/// following the Record Details reference layout.
class RecordDetailData {
  final String title;
  final String category;
  final String recordType;
  final String serviceDate;
  final String lastAccessed;
  final String patientName;
  final String patientId;
  final String primaryDiagnosis;
  final String providerName;
  final String providerLicense;
  final String providerSpecialty;
  final String providerSubSpecialty;
  final String providerInitials;
  final String providerClinic;
  final String providerSuite;
  final String previewImage;
  final String previewTag;
  final String previewBadge;
  final String previewExportTag;
  final String previewCode;
  final List<RecordAttachment> attachments;
  final String doctorObservations;
  final String observationsDate;
  final String verificationId;
  final String id;

  /// Matches the standardized 4-chip domain filter ('All Records', 'Lab Reports', 'Prescriptions', 'Immunizations')
  /// using authoritative backend classification fields (category, recordType, attachment categories).
  bool matchesSubcategoryFilter(String filterLabel) {
    final catUpper = category.toUpperCase();
    final typeUpper = recordType.toUpperCase();
    final attCats = attachments
        .map((a) => (a.category ?? '').toUpperCase())
        .where((c) => c.isNotEmpty)
        .toSet();

    switch (filterLabel) {
      case 'Lab Reports':
        return catUpper.contains('LAB') ||
            typeUpper.contains('LAB') ||
            catUpper.contains('RADIOLOGY') ||
            catUpper.contains('IMAGING') ||
            attCats.any((c) =>
                c.contains('LAB') ||
                c == 'RADIOLOGY' ||
                c == 'DENTAL_REPORT' ||
                c == 'DENTAL_IMAGING' ||
                c == 'DENTAL_XRAY' ||
                c == 'EYE_TEST_REPORT' ||
                c == 'RETINAL_IMAGING' ||
                c == 'GENERAL_MEDICAL_REPORT');
      case 'Prescriptions':
        return catUpper.contains('PRESCRIP') ||
            typeUpper.contains('PRESCRIP') ||
            typeUpper.contains('RX') ||
            attCats.any((c) => c.contains('PRESCRIP'));
      case 'Immunizations':
        return catUpper.contains('IMMUNIZ') ||
            catUpper.contains('VACCIN') ||
            typeUpper.contains('IMMUNIZ') ||
            typeUpper.contains('VACCIN') ||
            attCats.any((c) => c.contains('IMMUNIZ') || c.contains('VACCIN'));
      case 'All Records':
      default:
        return true;
    }
  }
  final bool isFamilySupportingDocument;
  final String? familyMemberId;
  final String? recipientType;
  final String? clinicalSubjectName;
  final String? ownershipStatus;
  final bool isAmbiguousOwnership;
  final bool isLegacyMedicalReport;
  final String? ocrUploadStatus;
  final String? ocrReviewNotes;
  final String? ocrJobId;
  final String? ocrText;
  final String? uploadedAt;
  final bool isOcrPendingItem;
  final DateTime? sortTimestamp;
  final bool isVerified;
  final String verificationBadgeLabel;
  final String sourceType;
  final String? treatmentPlan;
  final String? followUpInstructions;
  final List<Map<String, dynamic>> prescribedMedications;
  final List<Map<String, dynamic>> vitalSigns;
  final List<Map<String, dynamic>> diagnoses;
  final List<Map<String, dynamic>> procedures;
  final String? facilityName;
  final String? encounterType;
  final int? refillsCompleted;
  final int? maxRefills;
  final String? prescriptionStatus;

  String get recordDate => serviceDate;
  String get hospital => providerClinic;
  String get doctorName => providerName;

  bool get isConsultationRecord {
    final cat = category.toUpperCase();
    final enc = (encounterType ?? '').toUpperCase();
    final t = title.toUpperCase();
    return cat.contains('CONSULT') ||
        enc.contains('CONSULT') ||
        t.contains('CONSULTATION');
  }

  const RecordDetailData({
    required this.title,
    required this.category,
    required this.recordType,
    required this.serviceDate,
    required this.lastAccessed,
    required this.patientName,
    required this.patientId,
    required this.primaryDiagnosis,
    required this.providerName,
    required this.providerLicense,
    required this.providerSpecialty,
    required this.providerSubSpecialty,
    required this.providerInitials,
    required this.providerClinic,
    required this.providerSuite,
    required this.previewImage,
    required this.previewTag,
    required this.previewBadge,
    required this.previewExportTag,
    required this.previewCode,
    required this.attachments,
    required this.doctorObservations,
    required this.observationsDate,
    this.verificationId = '#VIS-512-094',
    this.id = '',
    this.isFamilySupportingDocument = false,
    this.familyMemberId,
    this.recipientType,
    this.clinicalSubjectName,
    this.ownershipStatus,
    this.isAmbiguousOwnership = false,
    this.isLegacyMedicalReport = false,
    this.ocrUploadStatus,
    this.ocrReviewNotes,
    this.ocrJobId,
    this.ocrText,
    this.uploadedAt,
    this.isOcrPendingItem = false,
    this.sortTimestamp,
    this.isVerified = false,
    this.verificationBadgeLabel = 'Patient Uploaded',
    this.sourceType = 'Uploaded by Patient',
    this.treatmentPlan,
    this.followUpInstructions,
    this.prescribedMedications = const [],
    this.vitalSigns = const [],
    this.diagnoses = const [],
    this.procedures = const [],
    this.facilityName,
    this.encounterType,
    this.refillsCompleted,
    this.maxRefills,
    this.prescriptionStatus,
  });

  bool matchesPrescriptionSubject(String? memberId) => memberId == null
      ? recipientType == 'SELF' && familyMemberId == null
      : recipientType == 'FAMILY_MEMBER' && familyMemberId == memberId;

  bool get effectiveIsFamilySupportingDocument =>
      isFamilySupportingDocument ||
      category.toLowerCase().contains('supporting') ||
      recordType.toLowerCase().contains('supporting') ||
      title.toLowerCase().contains('supporting document');

  /// Factory corresponding directly to Screenshot 2 (Dental X-Ray).
  factory RecordDetailData.dentalXRay({String? patientName}) {
    return RecordDetailData(
      title: 'Dental X-Ray',
      category: 'Dental',
      recordType: 'Dental Record',
      serviceDate: 'Oct 04, 2023',
      lastAccessed: 'Oct 18, 2023 • 11:20 AM',
      patientName: patientName ?? 'Sarah Jenkins',
      patientId: 'CID-8472-9901',
      primaryDiagnosis: 'Routine Dental Examination',
      providerName: 'Dr. Michael Vance',
      providerLicense: 'Lic. #OD- 7721',
      providerSpecialty: 'Dental Care Specialists',
      providerSubSpecialty: 'Dentist & Orthodontist',
      providerInitials: 'MV',
      providerClinic: 'Metro Eye Pavilion',
      providerSuite: 'Suite 210, Metro Eye Pavilion',
      previewImage: 'assets/images/dental_panoramic_xray.png',
      previewTag: 'PDF Report • 2.4 MB',
      previewBadge: 'Care ID',
      previewExportTag: 'HIGH-RES OCT EXPORT',
      previewCode: 'P-78102',
      attachments: const [
        RecordAttachment(
          name: 'Dental X-Ray Observations.pdf',
          meta: '3.1 MB • Official Diagnostic Document',
          isPdf: true,
        ),
        RecordAttachment(
          name: 'Dental X-Ray.jpg',
          meta: '1.4 MB • High Resolution Scan',
          isPdf: false,
        ),
      ],
      doctorObservations:
          '“Routine panoramic X-ray taken for annual check-up. No significant abnormalities noted in the jaw structure or tooth alignment. Patient advised to continue regular flossing.”',
      observationsDate: 'Oct 05, 2023',
      verificationId: 'ID: #VIS-512-094',
    );
  }

  /// Factory for Full Blood Count Analysis record.
  factory RecordDetailData.fullBloodCount({String? patientName}) {
    return RecordDetailData(
      title: 'Full Blood Count Analysis',
      category: 'Lab Report',
      recordType: 'Diagnostic Lab Report',
      serviceDate: 'Oct 24, 2023',
      lastAccessed: 'Oct 24, 2023 • 02:45 PM',
      patientName: patientName ?? 'Sarah Jenkins',
      patientId: 'CID-8472-9901',
      primaryDiagnosis: 'Complete Blood Count & Metabolic Panel',
      providerName: 'Dr. Sarah Chen',
      providerLicense: 'Lic. #MD- 4819',
      providerSpecialty: "St. Mary's General Hospital",
      providerSubSpecialty: 'Clinical Pathologist & Hematologist',
      providerInitials: 'SC',
      providerClinic: "St. Mary's Diagnostic Wing",
      providerSuite: "Suite 405, St. Mary's General Hospital",
      previewImage: 'assets/images/scan_report_camera_sample.png',
      previewTag: 'PDF Report • 2.4 MB',
      previewBadge: 'Care ID',
      previewExportTag: 'VERIFIED LAB EXPORT',
      previewCode: 'LAB-90412',
      attachments: const [
        RecordAttachment(
          name: 'Full Blood Count Analysis.pdf',
          meta: '2.4 MB • Official Diagnostic Document',
          isPdf: true,
        ),
        RecordAttachment(
          name: 'Biomarker_Panel_Breakdown.pdf',
          meta: '1.2 MB • Complete Chemistry Results',
          isPdf: true,
        ),
      ],
      doctorObservations:
          '“Erythrocyte count, platelet distribution, and hemoglobin levels are within expected reference ranges. Mild vitamin D deficiency noted. Advised routine follow-up in 6 months.”',
      observationsDate: 'Oct 24, 2023',
      verificationId: 'ID: #LAB-881-204',
    );
  }

  /// Factory for Chronic Allergy Prescription.
  factory RecordDetailData.chronicAllergy({String? patientName}) {
    return RecordDetailData(
      title: 'Chronic Allergy Prescription',
      category: 'Prescription',
      recordType: 'Pharmacy Prescription',
      serviceDate: 'Sep 30, 2023',
      lastAccessed: 'Sep 30, 2023 • 10:15 AM',
      patientName: patientName ?? 'Sarah Jenkins',
      patientId: 'CID-8472-9901',
      primaryDiagnosis: 'Seasonal Allergic Rhinitis',
      providerName: 'Dr. Marcus Thorne',
      providerLicense: 'Lic. #MD- 6204',
      providerSpecialty: 'City Healthcare Clinic',
      providerSubSpecialty: 'Allergist & Immunologist',
      providerInitials: 'MT',
      providerClinic: 'City Healthcare Clinic',
      providerSuite: 'Suite 102, City Healthcare Clinic',
      previewImage: 'assets/images/prescription_attachment_sample.png',
      previewTag: 'Rx Document • 1.1 MB',
      previewBadge: 'Care ID',
      previewExportTag: 'E-PRESCRIPTION VERIFIED',
      previewCode: 'RX-44821',
      attachments: const [
        RecordAttachment(
          name: 'Chronic Allergy Prescription.pdf',
          meta: '1.1 MB • Official E-Prescription',
          isPdf: true,
        ),
      ],
      doctorObservations:
          '“Patient presented with allergic rhinitis symptoms. Cetirizine 10mg daily and Fluticasone nasal spray prescribed for 30 days. Avoid known seasonal allergen triggers.”',
      observationsDate: 'Sep 30, 2023',
      verificationId: 'ID: #RX-104-582',
    );
  }

  /// Factory constructed dynamically from live backend API JSON (GET /records).
  factory RecordDetailData.fromBackendJson(Map<String, dynamic> json, {String? patientName}) {
    final title = json['title']?.toString() ?? 'Clinical Health Record';
    final subCat = json['subCategory']?.toString() ?? '';
    final rawCat = json['category']?.toString() ?? 'Medical';
    final rawUpper = rawCat.trim().toUpperCase();
    final subUpper = subCat.trim().toUpperCase();
    String category = rawCat;
    if (rawUpper.contains('DENT')) {
      category = 'Dental';
    } else if (rawUpper.contains('OPT') || rawUpper.contains('VIS')) {
      category = 'Vision';
    } else if (rawUpper == 'PET' ||
        rawUpper.startsWith('PET_') ||
        rawUpper.contains('VETERINAR')) {
      category = 'Pet';
    } else if (rawUpper == 'LAB_REPORT' ||
        rawUpper == 'LAB_RESULT' ||
        rawUpper == 'LABORATORY') {
      category = 'Lab Report';
    } else if (rawUpper == 'IMAGING_RECORD' ||
        rawUpper == 'IMAGING' ||
        rawUpper == 'RADIOLOGY') {
      category = 'Imaging';
    } else if (rawUpper == 'CLINICAL_REPORT') {
      category = 'Clinical Report';
    } else if (rawUpper == 'CLINICAL_NOTE' ||
        rawUpper == 'CLINICAL' ||
        rawUpper == 'SOAP' ||
        rawUpper == 'PROGRESS_NOTE') {
      category = 'Clinical Note';
    } else if (rawUpper == 'CONSULTATION' || subUpper == 'CONSULTATION') {
      category = 'Consultation';
    } else if (rawUpper == 'GENERAL_MEDICAL' || rawUpper == 'MEDICAL') {
      category = 'Medical';
    }

    final rawRecordType = json['recordType']?.toString() ??
        (subCat.isNotEmpty ? subCat : 'Clinical Record');
    final recordType = humanReadableCategoryLabel(rawRecordType);

    final encounters = json['encounters'] is List ? json['encounters'] as List : const [];
    final firstEncounter = encounters.isNotEmpty && encounters.first is Map
        ? encounters.first as Map
        : null;

    final rawDate = firstEncounter?['encounterDate']?.toString() ??
        json['date']?.toString() ??
        json['createdAt']?.toString() ??
        '';
    final serviceDate = rawDate.isNotEmpty ? rawDate.split('T').first : 'Recent';

    final rawDoctorName = firstEncounter?['providerName']?.toString() ??
        (json['attendingDoctor'] is Map
            ? (json['attendingDoctor']['name'] ?? json['attendingDoctor']['fullName'])?.toString()
            : json['attendingDoctor']?.toString()) ??
        json['doctor']?.toString();
    final hasRealDoctor = rawDoctorName != null &&
        rawDoctorName.trim().isNotEmpty &&
        rawDoctorName.toLowerCase() != 'null';

    final rawFacilityName = firstEncounter?['facilityName']?.toString() ??
        json['facilityName']?.toString() ??
        json['hospital']?.toString();
    final hasRealFacility = rawFacilityName != null &&
        rawFacilityName.trim().isNotEmpty &&
        rawFacilityName.toLowerCase() != 'null';

    final bool isPatientUploaded = !hasRealDoctor && json['doctorId'] == null;

    final doctor = hasRealDoctor ? rawDoctorName! : 'Uploaded by Patient';
    final clinic = hasRealFacility ? rawFacilityName! : 'CareID Personal CareID';

    final diagnoses = json['diagnoses'] is List ? json['diagnoses'] as List : const [];
    final firstDiag = diagnoses.isNotEmpty && diagnoses.first is Map
        ? diagnoses.first as Map
        : null;
    final rawSummary = json['summary']?.toString().trim();
    final safeSummary = (rawSummary != null && rawSummary.isNotEmpty && !rawSummary.startsWith('{'))
        ? rawSummary
        : null;
    final diagnosis = firstDiag?['description']?.toString() ??
        json['chiefComplaint']?.toString() ??
        json['diagnosis']?.toString() ??
        safeSummary ??
        (isPatientUploaded ? 'Patient Uploaded Document' : 'Clinical Evaluation');

    final notesParts = <String>[];
    if (json['clinicalNotes'] != null && json['clinicalNotes'].toString().trim().isNotEmpty) {
      notesParts.add(json['clinicalNotes'].toString().trim());
    }
    if (json['treatmentPlan'] != null && json['treatmentPlan'].toString().trim().isNotEmpty) {
      notesParts.add('Plan: ${json['treatmentPlan'].toString().trim()}');
    }
    final observations = notesParts.isNotEmpty
        ? notesParts.join('\n\n')
        : (json['observations']?.toString() ??
            (isPatientUploaded
                ? 'Document uploaded by patient and stored in CareID.'
                : 'Clinical record verified in CareID.'));

    final rawAttachments = json['attachments'];
    final List<RecordAttachment> attachments = [];
    if (rawAttachments is List && rawAttachments.isNotEmpty) {
      for (final att in rawAttachments) {
        if (att is Map) {
          final originalName = att['originalName']?.toString() ??
              att['filename']?.toString() ??
              'Attachment.pdf';
          final mime = att['mimeType']?.toString() ?? 'application/pdf';
          final isPdf = mime.contains('pdf') || originalName.toLowerCase().endsWith('.pdf');
          final sizeBytes = (att['fileSize'] as num?)?.toInt() ??
              (att['size'] as num?)?.toInt() ??
              0;
          final sizeStr = sizeBytes > 0
              ? (sizeBytes > 1024 * 1024
                  ? '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB'
                  : '${(sizeBytes / 1024).ceil()} KB')
              : 'Verified';
          final storageUrl = att['storageUrl']?.toString() ?? att['fileUrl']?.toString() ?? att['url']?.toString();
          final attFileName = att['fileName']?.toString() ?? att['filename']?.toString();
          final effectiveUrl = storageUrl ?? (attFileName != null ? '/api/v1/attachments/file/$attFileName' : null);

          attachments.add(
            RecordAttachment(
              name: originalName,
              meta: isPatientUploaded
                  ? '$sizeStr • Patient Vault Document'
                  : '$sizeStr • CareID Clinical Document',
              isPdf: isPdf,
              id: att['id']?.toString(),
              filename: attFileName,
              mimeType: mime,
              fileUrl: effectiveUrl,
              category: att['category']?.toString(),
            ),
          );
        }
      }
    }

    final previewImg = (!attachments.isEmpty &&
            !attachments.first.isPdf &&
            attachments.first.fileUrl != null &&
            attachments.first.fileUrl!.isNotEmpty)
        ? attachments.first.fileUrl!
        : '';

    final initials = isPatientUploaded
        ? 'PU'
        : doctor
            .split(' ')
            .where((s) => s.isNotEmpty && !s.contains('.'))
            .take(2)
            .map((s) => s[0])
            .join()
            .toUpperCase();
    final rawId = json['id']?.toString() ?? '';
    final shortId = rawId.isNotEmpty
        ? rawId.substring(0, rawId.length > 10 ? 10 : rawId.length).toUpperCase()
        : 'REC-2026';

    final patientIdDisplay = (json['patientNumber']?.toString().trim().isNotEmpty ?? false)
        ? json['patientNumber'].toString().trim()
        : ((json['patientId']?.toString().startsWith('CID-') ?? false)
            ? json['patientId']!.toString()
            : 'Not recorded');

    final bool backendVerified = json['isVerified'] == true;
    final String sourceTypeStr = json['sourceType']?.toString() ??
        (backendVerified ? 'Prescribed by Doctor' : 'Uploaded by Patient');
    final bool isOcrReviewed = !backendVerified &&
        (sourceTypeStr.toLowerCase().contains('ocr') ||
            (json['clinicalNotes']?.toString().contains('verifiedByClinician') == true));
    final String verificationBadge = backendVerified
        ? 'Clinician Verified'
        : (isOcrReviewed ? 'OCR Reviewed' : 'Patient Uploaded');

    final resolvedPatientName =
        json['clinicalSubjectName']?.toString().trim().isNotEmpty == true
            ? json['clinicalSubjectName'].toString().trim()
            : (json['patientName']?.toString().trim().isNotEmpty == true
                ? json['patientName'].toString().trim()
                : (patientName?.trim().isNotEmpty == true ? patientName!.trim() : 'Not recorded'));

    final vitalsList = (json['vitalSigns'] is List)
        ? (json['vitalSigns'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : const <Map<String, dynamic>>[];
    final diagList = (json['diagnoses'] is List)
        ? (json['diagnoses'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : const <Map<String, dynamic>>[];
    final procList = (json['procedures'] is List)
        ? (json['procedures'] as List).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : const <Map<String, dynamic>>[];
    final firstEnc = (json['encounters'] is List && (json['encounters'] as List).isNotEmpty && (json['encounters'] as List).first is Map)
        ? Map<String, dynamic>.from((json['encounters'] as List).first as Map)
        : null;

    return RecordDetailData(
      sortTimestamp: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.tryParse(json['updatedAt']?.toString() ?? ''),
      title: title,
      category: category,
      recordType: recordType,
      serviceDate: serviceDate,
      lastAccessed: 'Synced',
      patientName: resolvedPatientName,
      patientId: patientIdDisplay,
      primaryDiagnosis: diagnosis,
      providerName: doctor,
      providerLicense: backendVerified ? 'CareID Verified Provider' : 'Self-Managed Patient Document',
      providerSpecialty: recordType,
      providerSubSpecialty: json['status']?.toString() ?? (isPatientUploaded ? 'Self-Managed' : 'Clinical Record'),
      providerInitials: hasRealDoctor && initials.isNotEmpty ? initials : (isPatientUploaded ? 'PT' : (initials.isNotEmpty ? initials : 'MD')),
      providerClinic: clinic,
      providerSuite: clinic,
      previewImage: previewImg,
      previewTag: attachments.isNotEmpty
          ? (attachments.first.isPdf ? 'PDF Document' : 'Image Scan')
          : 'Document',
      previewBadge: verificationBadge,
      previewExportTag: backendVerified ? 'CLINICIAN VERIFIED RECORD' : 'PATIENT UPLOADED RECORD',
      previewCode: shortId,
      attachments: attachments,
      doctorObservations: observations,
      observationsDate: serviceDate,
      verificationId: 'ID: #$shortId',
      id: rawId,
      isVerified: backendVerified,
      verificationBadgeLabel: verificationBadge,
      ocrJobId: json['ocrJobId']?.toString(),
      ocrUploadStatus: json['ocrStatus']?.toString(),
      ocrText: OcrDocumentFormatter.formatForDisplay(
        rawOcrText: json['ocrText']?.toString(),
        rawClinicalNotes: json['clinicalNotes']?.toString(),
        category: category,
        ocrStatus: json['ocrStatus']?.toString(),
      ),
      uploadedAt: json['createdAt']?.toString().split('T').first,
      sourceType: sourceTypeStr,
      treatmentPlan: json['treatmentPlan']?.toString(),
      followUpInstructions: json['followUpInstructions']?.toString(),
      vitalSigns: vitalsList,
      diagnoses: diagList,
      procedures: procList,
      facilityName: firstEnc?['facilityName']?.toString() ?? rawFacilityName,
      encounterType: firstEnc?['encounterType']?.toString() ?? json['subCategory']?.toString(),
      recipientType: json['recipientType']?.toString(),
      familyMemberId: json['familyMemberId']?.toString(),
      ownershipStatus: json['ownershipStatus']?.toString(),
      isAmbiguousOwnership: json['isAmbiguousOwnership'] == true,
    );
  }

  /// Factory constructed read-only from GET /patients/:id/prescriptions item.
  factory RecordDetailData.fromPrescriptionJson(
    Map<String, dynamic> json, {
    String? patientName,
  }) {
    final items = json['items'] is List ? json['items'] as List : const [];
    final firstItem = items.isNotEmpty && items.first is Map ? items.first as Map : null;
    final drugName = firstItem?['drugName']?.toString() ?? 'Prescribed Medication';
    final dosage = firstItem?['dosage']?.toString() ?? '';
    final frequency = firstItem?['frequency']?.toString() ?? '';
    final title = dosage.isNotEmpty ? '$drugName ($dosage)' : drugName;
    final rawDate = json['prescribedAt']?.toString() ?? json['createdAt']?.toString() ?? '';
    final serviceDate = rawDate.isNotEmpty ? rawDate.split('T').first : 'Recent';
    final doctor = json['doctorName']?.toString().trim() ?? 'Attending Physician';
    final safeDoctor = (doctor == 'Dr.' || doctor.isEmpty) ? 'Prescribing Clinician' : doctor;
    final rawId = json['id']?.toString() ?? '';
    final shortId = rawId.isNotEmpty
        ? rawId.substring(0, rawId.length > 8 ? 8 : rawId.length).toUpperCase()
        : 'RX-2026';

    final ambiguous = json['isAmbiguousOwnership'] == true ||
        json['ownershipStatus'] == 'UNSCOPED_LEGACY';
    final rawStatus = json['status']?.toString().trim().toUpperCase();
    final status = const {'DRAFT', 'ACTIVE', 'VERIFIED', 'DISCONTINUED', 'COMPLETED', 'UPLOADED', 'ARCHIVED', 'CANCELLED', 'DISPENSED', 'COLLECTED'}.contains(rawStatus) ? rawStatus! : 'UNKNOWN';
    final isDraft = status == 'DRAFT';
    final isUnknown = status == 'UNKNOWN';
    final medicationLines = items.whereType<Map>().map((item) => [
      item['drugName'], item['dosage'], item['frequency'],
      if (item['durationDays'] != null) '${item['durationDays']} days',
      item['route'], item['instructions'],
    ].where((value) => value != null && value.toString().trim().isNotEmpty).join(' • ')).where((line) => line.isNotEmpty);
    final clinicalExtras = <String>[
      if (json['chiefComplaint'] != null && json['chiefComplaint'].toString().trim().isNotEmpty)
        'Chief Complaint: ${json['chiefComplaint']}',
      if (json['symptoms'] != null && json['symptoms'].toString().trim().isNotEmpty)
        'Symptoms: ${json['symptoms']}',
      if (json['clinicalFindings'] != null && json['clinicalFindings'].toString().trim().isNotEmpty)
        'Clinical Findings: ${json['clinicalFindings']}',
      if (json['additionalDiagnosis'] != null && json['additionalDiagnosis'].toString().trim().isNotEmpty)
        'Additional Diagnosis: ${json['additionalDiagnosis']}',
    ];
    final recordedNotes = [
      ...clinicalExtras,
      ...medicationLines,
      if (json['notes'] != null && json['notes'].toString().trim().isNotEmpty) json['notes'].toString(),
    ].join('\n');
    final medsList = items.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    final bool rxVerified = !ambiguous && !isDraft && !isUnknown && status != 'UPLOADED';
    final String rxBadge = isDraft
        ? 'Draft'
        : (isUnknown || ambiguous
            ? 'Unverified'
            : (status == 'ACTIVE'
                ? 'Active Prescription'
                : (status == 'DISPENSED' || status == 'COLLECTED' || status == 'COMPLETED'
                    ? 'Finalized'
                    : (status == 'DISCONTINUED' || status == 'CANCELLED' ? status : 'Clinician Verified'))));

    return RecordDetailData(
      sortTimestamp: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.tryParse(json['updatedAt']?.toString() ?? ''),
      title: title,
      category: 'Prescription',
      recordType: ambiguous ? 'Prescription — ownership unverified' : (isDraft ? 'Draft prescription — not issued' : (isUnknown ? 'Prescription — status unconfirmed' : 'Electronic Prescription')),
      serviceDate: serviceDate,
      lastAccessed: 'Synced',
      patientName: ambiguous ? 'Ownership unverified' : (json['clinicalSubjectName']?.toString() ?? patientName ?? 'Not recorded'),
      patientId: json['patientNumber']?.toString() ?? json['patientProfileId']?.toString() ?? 'Not recorded',
      familyMemberId: json['familyMemberId']?.toString(),
      recipientType: json['recipientType']?.toString(),
      clinicalSubjectName: json['clinicalSubjectName']?.toString(),
      ownershipStatus: json['ownershipStatus']?.toString(),
      isAmbiguousOwnership: ambiguous,
      isLegacyMedicalReport: json['isLegacyMedicalReport'] == true,
      primaryDiagnosis: json['diagnosis']?.toString() ?? json['diagnosisCode']?.toString() ?? 'Not recorded',
      providerName: safeDoctor,
      providerLicense: 'Status: $status',
      providerSpecialty: frequency.isNotEmpty ? frequency : 'As directed',
      providerSubSpecialty: isDraft ? 'Not issued' : (isUnknown ? 'Status unconfirmed' : (json['collected'] == true ? 'Collected' : 'Pending Pickup')),
      providerInitials: 'RX',
      providerClinic: json['facilityName']?.toString() ?? 'CareID Pharmacy Network',
      providerSuite: 'Digital Prescription Record',
      previewImage: '',
      previewTag: isDraft ? 'Unissued draft' : (isUnknown ? 'Status unconfirmed' : 'Digital Rx'),
      previewBadge: rxBadge,
      previewExportTag: 'DIGITAL PRESCRIPTION RECORD',
      previewCode: 'RX-$shortId',
      attachments: isDraft || isUnknown || rawId.isEmpty ? [] : [
        RecordAttachment(
          name: 'Prescription_$shortId.pdf',
          meta: 'Official E-Prescription Record',
          isPdf: true,
          fileUrl: '/prescriptions/$rawId/export?format=PDF',
          mimeType: 'application/pdf',
        ),
      ],
      doctorObservations: recordedNotes.isNotEmpty ? recordedNotes : 'Not recorded',
      treatmentPlan: json['medicalAdvice']?.toString() ?? json['treatmentPlan']?.toString(),
      followUpInstructions: json['followUpInstructions']?.toString(),
      observationsDate: serviceDate,
      verificationId: 'ID: #RX-$shortId',
      id: rawId,
      isVerified: rxVerified,
      verificationBadgeLabel: rxBadge,
      sourceType: 'Prescribed by Doctor',
      prescribedMedications: medsList,
      facilityName: json['facilityName']?.toString(),
      refillsCompleted: (json['refillCount'] as num?)?.toInt(),
      maxRefills: (json['maxRefills'] as num?)?.toInt(),
      prescriptionStatus: status,
    );
  }

  /// Factory constructed read-only from GET /referrals item.
  factory RecordDetailData.fromReferralJson(
    Map<String, dynamic> json, {
    String? patientName,
  }) {
    final refNum = json['referralNumber']?.toString() ?? 'REF';
    final specialty = json['specialtyRequired']?.toString() ?? 'Specialist Consultation';
    final refDoc = json['referringDoctor'] is Map ? json['referringDoctor'] as Map : null;
    final recFac = json['receivingFacility'] is Map ? json['receivingFacility'] as Map : null;
    final doctorName = refDoc?['fullName']?.toString() ?? 'Referring Clinician';
    final facilityName = recFac?['name']?.toString() ?? 'Receiving Medical Center';
    final rawDate = json['createdAt']?.toString() ?? '';
    final serviceDate = rawDate.isNotEmpty ? rawDate.split('T').first : 'Recent';
    final rawId = json['id']?.toString() ?? '';
    final shortId = rawId.isNotEmpty
        ? rawId.substring(0, rawId.length > 8 ? 8 : rawId.length).toUpperCase()
        : refNum;

    return RecordDetailData(
      title: 'Referral: $specialty ($refNum)',
      category: 'Referral',
      recordType: json['referralType']?.toString() ?? 'SPECIALIST_CONSULTATION',
      serviceDate: serviceDate,
      lastAccessed: 'Synced',
      patientName: patientName ?? 'Patient',
      patientId: json['patientId']?.toString() ?? '',
      primaryDiagnosis: json['reasonForReferral']?.toString() ?? 'Specialist Evaluation',
      providerName: doctorName,
      providerLicense: 'Status: ${json['status']?.toString() ?? 'SUBMITTED'}',
      providerSpecialty: specialty,
      providerSubSpecialty: 'Priority: ${json['priority']?.toString() ?? 'ROUTINE'}',
      providerInitials: 'RF',
      providerClinic: facilityName,
      providerSuite: facilityName,
      previewImage: 'assets/images/dental_panoramic_xray.png',
      previewTag: 'Specialist Referral',
      previewBadge: 'Care ID',
      previewExportTag: 'REFERRAL RECORD (READ ONLY)',
      previewCode: refNum,
      attachments: [
        RecordAttachment(
          name: 'Referral_$refNum.pdf',
          meta: 'CareID Clinical Referral Summary',
          isPdf: true,
        ),
      ],
      doctorObservations:
          json['clinicalSummary']?.toString() ?? 'Specialist referral submitted.',
      observationsDate: serviceDate,
      verificationId: 'ID: #$refNum ($shortId)',
      id: rawId,
      recipientType: json['recipientType']?.toString(),
      familyMemberId: json['familyMemberId']?.toString(),
    );
  }

  /// Maps an OCR job response from GET /ocr/jobs into a domain-classified RecordDetailData
  /// for inline display inside Medical, Dental, or Vision categories with real backend status.
  static RecordDetailData? fromOcrJobJson(
    Map<String, dynamic> job, {
    String? patientName,
  }) {
    final docTypeRaw = (job['documentType'] ?? '').toString().toUpperCase();
    // Insurance cards belong to the Insurance hub, not clinical Medical/Dental/Vision vaults
    if (docTypeRaw.contains('INSURANCE')) return null;

    final pages = job['pages'] is List ? job['pages'] as List : const [];
    final firstPage = pages.isNotEmpty && pages.first is Map
        ? Map<String, dynamic>.from(pages.first as Map)
        : const <String, dynamic>{};
    final meta = firstPage['processingMetadata'] is Map
        ? Map<String, dynamic>.from(firstPage['processingMetadata'] as Map)
        : const <String, dynamic>{};

    final fields = <String, String>{};
    if (job['extractedFields'] is List) {
      for (final f in job['extractedFields'] as List) {
        if (f is Map && f['fieldName'] != null && f['fieldValue'] != null) {
          fields[f['fieldName'].toString().toLowerCase()] = f['fieldValue'].toString();
        }
      }
    }

    final extractedDocType = (fields['documenttype'] ?? '').toUpperCase();
    final title = (fields['title']?.trim().isNotEmpty == true)
        ? fields['title']!.trim()
        : (meta['originalFilename']?.toString().trim().isNotEmpty == true)
            ? meta['originalFilename'].toString().trim()
            : 'Scanned ${docTypeRaw.replaceAll('_', ' ')}';
    final titleUpper = title.toUpperCase();

    final providerClinic = fields['providerorfacility'] ??
        fields['clinicname'] ??
        fields['clinicoroptometrist'] ??
        '';
    final providerName = fields['prescribingdoctor'] ??
        fields['dentistname'] ??
        fields['doctorname'] ??
        '';
    final clinicUpper = providerClinic.toUpperCase();
    final doctorUpper = providerName.toUpperCase();

    String domainCategory = 'GENERAL_MEDICAL';
    String subRecordType = 'Medical Report';
    if (docTypeRaw.contains('DENT') ||
        extractedDocType.contains('DENT') ||
        clinicUpper.contains('DENTAL') ||
        doctorUpper.contains('DDS')) {
      domainCategory = 'DENTAL';
    } else if (docTypeRaw.contains('VIS') ||
        extractedDocType.contains('VISION') ||
        extractedDocType.contains('OPTOM') ||
        clinicUpper.contains('OPTOM') ||
        clinicUpper.contains('EYE')) {
      domainCategory = 'VISION';
    }

    if (docTypeRaw.contains('LAB') ||
        extractedDocType.contains('LAB') ||
        titleUpper.contains('LAB')) {
      if (domainCategory == 'GENERAL_MEDICAL') domainCategory = 'LAB_REPORT';
      subRecordType = 'Lab Report';
    } else if (docTypeRaw.contains('PRESCRIP') ||
        extractedDocType.contains('PRESCRIP') ||
        titleUpper.contains('PRESCRIP') ||
        titleUpper.contains('RX')) {
      if (domainCategory == 'GENERAL_MEDICAL') domainCategory = 'PRESCRIPTION';
      subRecordType = 'Prescription';
    } else if (docTypeRaw.contains('VACCIN') ||
        docTypeRaw.contains('IMMUN') ||
        extractedDocType.contains('VACCIN') ||
        extractedDocType.contains('IMMUN')) {
      if (domainCategory == 'GENERAL_MEDICAL') domainCategory = 'IMMUNIZATION';
      subRecordType = 'Immunization';
    }

    final rawStatus = (job['patientUploadStatus'] ?? job['status'] ?? 'PROCESSING')
        .toString()
        .toUpperCase();
    String statusLabel = 'Processing';
    if (rawStatus == 'AWAITING_REVIEW' || rawStatus == 'REVIEW_REQUIRED') {
      statusLabel = 'Awaiting Review';
    } else if (rawStatus == 'NEEDS_CORRECTION') {
      statusLabel = 'Needs Correction';
    } else if (rawStatus == 'REJECTED' || rawStatus == 'FAILED') {
      statusLabel = 'Rejected';
    } else if (rawStatus == 'APPROVED' || rawStatus == 'COMPLETED') {
      statusLabel = 'Approved';
    }

    final createdAt = (job['createdAt'] ?? '').toString();
    final dateLabel = createdAt.length >= 10 ? createdAt.substring(0, 10) : 'Recent';
    final attachmentId = job['medicalAttachmentId']?.toString();
    final mimeType = job['attachmentMimeType']?.toString();
    final fileName = job['attachmentFileName']?.toString() ?? title;
    final fileUrl = firstPage['imagePath']?.toString() ??
        (job['attachmentFileName'] != null
            ? '/api/v1/attachments/file/${job['attachmentFileName']}'
            : null);
    final isPdf = (mimeType?.toLowerCase().contains('pdf') ?? false) ||
        fileName.toLowerCase().endsWith('.pdf');
    final reviewNotes = job['reviewNotes']?.toString();
    final jobId = job['id']?.toString() ?? '';

    return RecordDetailData(
      id: job['publishedMedicalRecordId']?.toString() ?? '',
      ocrJobId: jobId,
      ocrUploadStatus: statusLabel,
      ocrReviewNotes: reviewNotes,
      isOcrPendingItem: statusLabel != 'Approved',
      title: title,
      category: domainCategory,
      recordType: subRecordType,
      serviceDate: dateLabel,
      lastAccessed: statusLabel,
      patientName: job['patientName']?.toString() ??
          job['targetPatientName']?.toString() ??
          patientName ??
          'Patient',
      patientId: job['patientNumber']?.toString() ??
          job['patientId']?.toString() ??
          job['targetProfileId']?.toString() ??
          '',
      primaryDiagnosis: fields['documenteddiagnosis'] ??
          fields['procedureortooth'] ??
          'OCR Document Upload ($statusLabel)',
      providerName: providerName.isNotEmpty ? providerName : 'Uploaded Scan',
      providerLicense: statusLabel,
      providerSpecialty: subRecordType,
      providerSubSpecialty: statusLabel,
      providerInitials: 'SC',
      providerClinic: providerClinic.isNotEmpty
          ? providerClinic
          : (reviewNotes != null && reviewNotes.isNotEmpty ? reviewNotes : 'Pending verification'),
      providerSuite: '',
      previewImage: 'assets/images/dental_panoramic_xray.png',
      previewTag: subRecordType,
      previewBadge: statusLabel,
      previewExportTag: statusLabel.toUpperCase(),
      previewCode: jobId.length >= 8 ? '#OCR-${jobId.substring(0, 8).toUpperCase()}' : '#OCR',
      attachments: [
        if (fileUrl != null || (attachmentId != null && attachmentId.isNotEmpty))
          RecordAttachment(
            id: attachmentId,
            name: fileName,
            filename: fileName,
            fileUrl: fileUrl,
            mimeType: mimeType,
            meta: 'Uploaded Scan • $statusLabel',
            isPdf: isPdf,
            category: subRecordType.toUpperCase().replaceAll(' ', '_'),
          ),
      ],
      doctorObservations: reviewNotes?.isNotEmpty == true
          ? reviewNotes!
          : (fields['clinicalnotes'] ?? fields['summarytext'] ?? 'Uploaded via CareID camera scan.'),
      observationsDate: dateLabel,
      verificationId: jobId.length >= 8 ? '#OCR-${jobId.substring(0, 8).toUpperCase()}' : '#OCR',
      sortTimestamp: DateTime.tryParse(createdAt) ?? DateTime.tryParse(job['updatedAt']?.toString() ?? ''),
      recipientType: job['recipientType']?.toString(),
      familyMemberId: job['familyMemberId']?.toString(),
    );
  }
}

String humanReadableCategoryLabel(String raw) {
  final upper = raw.trim().toUpperCase();
  switch (upper) {
    case 'GENERAL_MEDICAL':
    case 'MEDICAL':
    case 'MEDICAL_REPORT':
      return 'General Medical';
    case 'LAB_REPORT':
    case 'LAB_RESULT':
    case 'LABORATORY':
      return 'Lab Report';
    case 'PRESCRIPTION':
      return 'Prescription';
    case 'IMMUNIZATION':
    case 'VACCINATION_RECORD':
      return 'Immunization';
    case 'CLINICAL_REPORT':
      return 'Clinical Report';
    case 'CLINICAL_NOTE':
    case 'PROGRESS_NOTE':
    case 'SOAP':
      return 'Clinical Note';
    case 'DENTAL':
      return 'Dental';
    case 'VISION':
      return 'Vision';
    case 'IMAGING':
    case 'IMAGING_RECORD':
    case 'RADIOLOGY':
      return 'Imaging';
    default:
      if (!raw.contains('_') && raw != upper) return raw.trim();
      return raw
          .trim()
          .split('_')
          .where((w) => w.isNotEmpty)
          .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
          .join(' ');
  }
}

String? sanitizeOcrDisplayText(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  // Reject pure JSON objects or JSON arrays
  if ((trimmed.startsWith('{') && trimmed.endsWith('}')) ||
      (trimmed.startsWith('[') && trimmed.endsWith(']'))) {
    return null;
  }
  final cleanedLines = <String>[];
  for (final line in trimmed.split('\n')) {
    final l = line.trimRight();
    final t = l.trim();
    if (t.isEmpty) {
      cleanedLines.add('');
      continue;
    }
    if ((t.startsWith('{') && t.endsWith('}')) ||
        (t.startsWith('[') && t.endsWith(']')) ||
        RegExp(r'^"[a-zA-Z0-9_]+"\s*:').hasMatch(t) ||
        t.startsWith('[OCR-VERIFIED:')) {
      continue;
    }
    cleanedLines.add(l);
  }
  final result = cleanedLines.join('\n').trim();
  return result.isEmpty ? null : result;
}


