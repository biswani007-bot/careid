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

  const MedicalRecordItem({
    required this.id,
    required this.patientId,
    required this.title,
    required this.category,
    required this.date,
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
  });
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
