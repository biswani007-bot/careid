class Patient {
  final String id;
  final String name;
  final int age;
  final String gender;
  final String bloodGroup;
  final String careId;
  final List<String> allergies;
  final List<String> chronicConditions;
  final String? avatarUrl;
  final String queueStatus; // waiting, in_progress, done
  final String scheduledTime;
  final String primaryComplaint;
  final bool isCritical;
  final String clinicalSubjectType; // 'SELF' | 'FAMILY_MEMBER'
  final String? clinicalSubjectId;
  final String? familyMemberId;
  final String? bookingAccountId;
  final String? guardianName;
  final String? relationship;
  final double? weightKg;
  final String? accountVerificationStatus;

  const Patient({
    required this.id,
    required this.name,
    required this.age,
    required this.gender,
    required this.bloodGroup,
    required this.careId,
    this.allergies = const [],
    this.chronicConditions = const [],
    this.avatarUrl,
    this.queueStatus = 'waiting',
    this.scheduledTime = '09:00 AM',
    this.primaryComplaint = '',
    this.isCritical = false,
    this.clinicalSubjectType = 'SELF',
    this.clinicalSubjectId,
    this.familyMemberId,
    this.bookingAccountId,
    this.guardianName,
    this.relationship,
    this.weightKg,
    this.accountVerificationStatus,
  });

  bool get isFamilyMember =>
      clinicalSubjectType.toUpperCase() == 'FAMILY_MEMBER' ||
      (familyMemberId != null && familyMemberId!.isNotEmpty);

  PatientVerificationDisplay get verificationDisplay =>
      resolvePatientVerificationBadge(accountVerificationStatus);

  String get resolvedBookingAccountId =>
      (bookingAccountId != null && bookingAccountId!.isNotEmpty)
          ? bookingAccountId!
          : id;

  String get resolvedSubjectId {
    if (clinicalSubjectId != null && clinicalSubjectId!.isNotEmpty) {
      return clinicalSubjectId!;
    }
    if (isFamilyMember &&
        familyMemberId != null &&
        familyMemberId!.isNotEmpty) {
      return familyMemberId!;
    }
    return id;
  }

  Patient copyWith({
    String? id,
    String? name,
    int? age,
    String? gender,
    String? bloodGroup,
    String? careId,
    List<String>? allergies,
    List<String>? chronicConditions,
    String? avatarUrl,
    String? queueStatus,
    String? scheduledTime,
    String? primaryComplaint,
    bool? isCritical,
    String? clinicalSubjectType,
    String? clinicalSubjectId,
    String? familyMemberId,
    String? bookingAccountId,
    String? guardianName,
    String? relationship,
    double? weightKg,
  }) {
    return Patient(
      id: id ?? this.id,
      name: name ?? this.name,
      age: age ?? this.age,
      gender: gender ?? this.gender,
      bloodGroup: bloodGroup ?? this.bloodGroup,
      careId: careId ?? this.careId,
      allergies: allergies ?? this.allergies,
      chronicConditions: chronicConditions ?? this.chronicConditions,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      queueStatus: queueStatus ?? this.queueStatus,
      scheduledTime: scheduledTime ?? this.scheduledTime,
      primaryComplaint: primaryComplaint ?? this.primaryComplaint,
      isCritical: isCritical ?? this.isCritical,
      clinicalSubjectType: clinicalSubjectType ?? this.clinicalSubjectType,
      clinicalSubjectId: clinicalSubjectId ?? this.clinicalSubjectId,
      familyMemberId: familyMemberId ?? this.familyMemberId,
      bookingAccountId: bookingAccountId ?? this.bookingAccountId,
      guardianName: guardianName ?? this.guardianName,
      relationship: relationship ?? this.relationship,
      weightKg: weightKg ?? this.weightKg,
    );
  }
}

class Appointment {
  final String id;
  final Patient patient;
  final String time;
  final String date;
  final String type; // Consultation, Follow-up, Emergency, Lab Review
  final String status; // scheduled, completed, cancelled, rescheduled
  final String notes;

  const Appointment({
    required this.id,
    required this.patient,
    required this.time,
    required this.date,
    required this.type,
    this.status = 'scheduled',
    this.notes = '',
  });

  Appointment copyWith({
    String? id,
    Patient? patient,
    String? time,
    String? date,
    String? type,
    String? status,
    String? notes,
  }) {
    return Appointment(
      id: id ?? this.id,
      patient: patient ?? this.patient,
      time: time ?? this.time,
      date: date ?? this.date,
      type: type ?? this.type,
      status: status ?? this.status,
      notes: notes ?? this.notes,
    );
  }
}

class MedicalRecordItem {
  final String id;
  final String patientId;
  final String title;
  final String category; // Lab, Dental, Vision, Pet, General, Cardiology
  final String date;
  final String? recordedAtRaw;
  final String doctor;
  final String facility;
  final String summary;
  final List<String> flags;
  final List<String> addendums;
  final bool hasDocument;
  final String? documentUrl;
  final String? mimeType;
  final String? patientName;
  final String? originalFileName;
  final int? fileSize;
  final String? attachmentId;
  final String? familyMemberId;
  final String? status;
  final bool? isVerified;
  final String? verificationStatus;
  final String? chiefComplaint;
  final String? clinicalNotes;
  final String? treatmentPlan;
  final String? followUpInstructions;
  final List<String> diagnoses;
  final String? ocrJobId;
  final String? ocrStatus;
  final String? ocrText;
  final double? ocrConfidence;
  final String? ocrDocumentType;
  final List<Map<String, dynamic>> ocrExtractedFields;
  final List<Map<String, dynamic>> attachments;
  final String? aiInsights;

  const MedicalRecordItem({
    required this.id,
    required this.patientId,
    required this.title,
    required this.category,
    required this.date,
    this.recordedAtRaw,
    required this.doctor,
    required this.facility,
    required this.summary,
    this.flags = const [],
    this.addendums = const [],
    this.hasDocument = true,
    this.documentUrl,
    this.mimeType,
    this.patientName,
    this.originalFileName,
    this.fileSize,
    this.attachmentId,
    this.familyMemberId,
    this.status,
    this.isVerified,
    this.verificationStatus,
    this.chiefComplaint,
    this.clinicalNotes,
    this.treatmentPlan,
    this.followUpInstructions,
    this.diagnoses = const [],
    this.ocrJobId,
    this.ocrStatus,
    this.ocrText,
    this.ocrConfidence,
    this.ocrDocumentType,
    this.ocrExtractedFields = const [],
    this.attachments = const [],
    this.aiInsights,
  });

  factory MedicalRecordItem.fromApiJson(
    Map<String, dynamic> rec, {
    required String apiBaseUrl,
    String? fallbackPatientId,
    String? fallbackPatientName,
    String fallbackFacility = 'Not recorded',
    String fallbackSummary = '',
  }) {
    final recId = rec['id']?.toString() ?? '';
    final title = rec['title']?.toString() ?? 'Clinical Record';
    final category = rec['category']?.toString() ??
        rec['recordType']?.toString() ??
        'GENERAL_MEDICAL';

    final encounters = rec['encounters'] as List?;
    String doctorName = 'Not recorded';
    String facility = fallbackFacility;
    if (encounters != null && encounters.isNotEmpty && encounters.first is Map) {
      final enc = encounters.first as Map;
      if (enc['providerName'] != null &&
          enc['providerName'].toString().trim().isNotEmpty) {
        doctorName = enc['providerName'].toString().trim();
      }
      if (enc['facilityName'] != null &&
          enc['facilityName'].toString().trim().isNotEmpty) {
        facility = enc['facilityName'].toString().trim();
      }
    } else if (rec['facility'] is Map && rec['facility']['name'] != null) {
      facility = rec['facility']['name'].toString();
    }

    final dateRaw = rec['recordedAt']?.toString() ??
        rec['createdAt']?.toString() ??
        '';
    final date = dateRaw.length >= 10 ? dateRaw.substring(0, 10) : 'Recent';

    final chiefComplaint = _nonEmptyOrNull(rec['chiefComplaint']);
    final clinicalNotes = _nonEmptyOrNull(rec['clinicalNotes']);
    final treatmentPlan = _nonEmptyOrNull(rec['treatmentPlan']);
    final followUpInstructions = _nonEmptyOrNull(rec['followUpInstructions']);

    // Prefer clinicalNotes over chiefComplaint so detailed notes/OCR JSON are never shadowed.
    final summary = clinicalNotes ??
        chiefComplaint ??
        treatmentPlan ??
        (fallbackSummary.isNotEmpty ? fallbackSummary : title);

    final status = _nonEmptyOrNull(rec['status']) ?? 'FINAL';
    final isVerified = rec['isVerified'] is bool ? rec['isVerified'] as bool : null;
    final verificationStatus = _nonEmptyOrNull(rec['verificationStatus']) ??
        (isVerified == true ? 'VERIFIED' : (isVerified == false ? 'UNVERIFIED' : null));

    final rawDiagnoses = rec['diagnoses'] as List?;
    final diagnoses = <String>[];
    if (rawDiagnoses != null) {
      for (final d in rawDiagnoses) {
        if (d is Map) {
          final desc = _nonEmptyOrNull(d['description']) ?? _nonEmptyOrNull(d['name']);
          final code = _nonEmptyOrNull(d['code']);
          if (desc != null) {
            diagnoses.add(code != null ? '$desc ($code)' : desc);
          }
        } else if (d != null && d.toString().trim().isNotEmpty) {
          diagnoses.add(d.toString().trim());
        }
      }
    }

    final rawAddenda = rec['addenda'] as List?;
    final addendums = <String>[];
    if (rawAddenda != null) {
      for (final a in rawAddenda) {
        if (a is Map) {
          final note = _nonEmptyOrNull(a['addendumNotes']) ?? _nonEmptyOrNull(a['notes']);
          if (note != null) addendums.add(note);
        } else if (a != null && a.toString().trim().isNotEmpty) {
          addendums.add(a.toString().trim());
        }
      }
    }

    final rawAttachments = rec['attachments'] as List?;
    final attachments = <Map<String, dynamic>>[];
    String? docUrl;
    String? mime;
    String? origName;
    String? attId;
    int? fSize;
    String? firstAttOcrJobId;
    String? firstAttOcrStatus;
    String? firstAttOcrText;
    double? firstAttOcrConf;
    String? firstAttOcrDocType;
    List<Map<String, dynamic>> firstAttFields = const [];

    if (rawAttachments != null) {
      for (final item in rawAttachments) {
        if (item is! Map) continue;
        final att = Map<String, dynamic>.from(item);
        attachments.add(att);

        if (attId == null) {
          attId = _nonEmptyOrNull(att['id']);
          final rawUrl = att['storageUrl'] ?? att['url'] ?? att['fileUrl'];
          if (rawUrl != null && rawUrl.toString().isNotEmpty) {
            final s = rawUrl.toString();
            if (s.startsWith('http')) {
              docUrl = s;
            } else {
              var base = apiBaseUrl;
              if (base.endsWith('/api/v1') && s.startsWith('/api/v1/')) {
                base = base.substring(0, base.length - '/api/v1'.length);
              }
              docUrl = '$base${s.startsWith('/') ? s : '/$s'}';
            }
          }
          mime = _nonEmptyOrNull(att['mimeType']);
          origName = _nonEmptyOrNull(att['originalName']) ?? _nonEmptyOrNull(att['fileName']);
          if (att['fileSize'] is num) fSize = (att['fileSize'] as num).toInt();
        }

        if (firstAttOcrJobId == null &&
            (_nonEmptyOrNull(att['ocrJobId']) != null ||
                _nonEmptyOrNull(att['ocrStatus']) != null ||
                _nonEmptyOrNull(att['ocrText']) != null)) {
          firstAttOcrJobId = _nonEmptyOrNull(att['ocrJobId']);
          firstAttOcrStatus = _nonEmptyOrNull(att['ocrStatus']);
          firstAttOcrText = _nonEmptyOrNull(att['ocrText']);
          if (att['ocrConfidence'] is num) {
            firstAttOcrConf = (att['ocrConfidence'] as num).toDouble();
          }
          firstAttOcrDocType = _nonEmptyOrNull(att['ocrDocumentType']);
          if (att['ocrExtractedFields'] is List) {
            firstAttFields = (att['ocrExtractedFields'] as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          }
        }
      }
    }

    final topFields = rec['ocrExtractedFields'] is List
        ? (rec['ocrExtractedFields'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : firstAttFields;

    double? ocrConfidence;
    if (rec['ocrConfidence'] is num) {
      ocrConfidence = (rec['ocrConfidence'] as num).toDouble();
    } else {
      ocrConfidence = firstAttOcrConf;
    }

    return MedicalRecordItem(
      id: recId,
      patientId: _nonEmptyOrNull(rec['patientProfileId']) ?? fallbackPatientId ?? '',
      patientName: _nonEmptyOrNull(rec['clinicalSubjectName']) ?? fallbackPatientName,
      familyMemberId: _nonEmptyOrNull(rec['familyMemberId']),
      title: title,
      category: category,
      date: date,
      recordedAtRaw: dateRaw.isNotEmpty ? dateRaw : null,
      doctor: doctorName,
      facility: facility,
      summary: summary,
      flags: [category, status],
      addendums: addendums,
      hasDocument: attachments.isNotEmpty,
      documentUrl: docUrl,
      mimeType: mime,
      originalFileName: origName,
      fileSize: fSize,
      attachmentId: attId,
      status: status,
      isVerified: isVerified,
      verificationStatus: verificationStatus,
      chiefComplaint: chiefComplaint,
      clinicalNotes: clinicalNotes,
      treatmentPlan: treatmentPlan,
      followUpInstructions: followUpInstructions,
      diagnoses: diagnoses,
      ocrJobId: _nonEmptyOrNull(rec['ocrJobId']) ?? firstAttOcrJobId,
      ocrStatus: _nonEmptyOrNull(rec['ocrStatus']) ?? firstAttOcrStatus,
      ocrText: _nonEmptyOrNull(rec['ocrText']) ?? firstAttOcrText,
      ocrConfidence: ocrConfidence,
      ocrDocumentType: _nonEmptyOrNull(rec['ocrDocumentType']) ?? firstAttOcrDocType,
      ocrExtractedFields: topFields,
      attachments: attachments,
      aiInsights: _nonEmptyOrNull(rec['aiInsights']),
    );
  }

  static String? _nonEmptyOrNull(dynamic v) {
    if (v == null) return null;
    final s = v.toString().trim();
    return s.isEmpty ? null : s;
  }
}

class ReferralItem {
  final String id;
  final Patient patient;
  final String targetDoctor;
  final String specialty;
  final String urgency; // Critical, Urgent, Routine
  final String reason;
  final String clinicalNotes;
  final String date;
  final String status; // Pending, Accepted, Completed

  const ReferralItem({
    required this.id,
    required this.patient,
    required this.targetDoctor,
    required this.specialty,
    required this.urgency,
    required this.reason,
    required this.clinicalNotes,
    required this.date,
    this.status = 'Pending',
  });
}

class PrescriptionMedication {
  final String name;
  final String dosage;
  final String frequency;
  final String duration;
  final String instructions;

  const PrescriptionMedication({
    required this.name,
    required this.dosage,
    required this.frequency,
    required this.duration,
    required this.instructions,
  });
}

class PrescriptionItem {
  final String id;
  final Patient patient;
  final String diagnosis;
  final List<PrescriptionMedication> medications;
  final List<String> interactionWarnings;
  final String date;
  final bool isSigned;

  const PrescriptionItem({
    required this.id,
    required this.patient,
    required this.diagnosis,
    required this.medications,
    this.interactionWarnings = const [],
    required this.date,
    this.isSigned = true,
  });
}

class ClinicalAlert {
  final String id;
  final String title;
  final String message;
  final String time;
  final String severity; // critical, warning, info
  final bool isRead;

  const ClinicalAlert({
    required this.id,
    required this.title,
    required this.message,
    required this.time,
    required this.severity,
    this.isRead = false,
  });
}

class PatientVerificationDisplay {
  final String label;
  final bool showVerifiedIcon;
  final int bgColorHex;
  final int fgColorHex;

  const PatientVerificationDisplay({
    required this.label,
    required this.showVerifiedIcon,
    required this.bgColorHex,
    required this.fgColorHex,
  });
}

PatientVerificationDisplay resolvePatientVerificationBadge(String? rawStatus) {
  final upper = (rawStatus ?? '').trim().toUpperCase();
  if (upper == 'VERIFIED') {
    return const PatientVerificationDisplay(
      label: 'Verified',
      showVerifiedIcon: true,
      bgColorHex: 0xFFE6F4F1,
      fgColorHex: 0xFF006971,
    );
  }
  if (upper == 'PENDING') {
    return const PatientVerificationDisplay(
      label: 'Pending Verification',
      showVerifiedIcon: false,
      bgColorHex: 0xFFE1E3E4,
      fgColorHex: 0xFF494552,
    );
  }
  if (upper == 'REJECTED') {
    return const PatientVerificationDisplay(
      label: 'Verification Rejected',
      showVerifiedIcon: false,
      bgColorHex: 0xFFFFDAD6,
      fgColorHex: 0xFF93000A,
    );
  }
  return const PatientVerificationDisplay(
    label: 'Verification Unavailable',
    showVerifiedIcon: false,
    bgColorHex: 0xFFE1E3E4,
    fgColorHex: 0xFF494552,
  );
}
