// CAREID DOCTOR APPLICATION — AUTHORITATIVE API MODELS
// Generated strictly according to Postman collection & backend response structures.

// ==========================================
// 1. AUTHENTICATION & SESSION MODELS
// ==========================================

class OtpRequestResult {
  final String challengeId;
  final String message;

  OtpRequestResult({required this.challengeId, required this.message});

  factory OtpRequestResult.fromJson(Map<String, dynamic> json) {
    return OtpRequestResult(
      challengeId: json['challengeId'] ?? '',
      message: json['message'] ?? '',
    );
  }
}

class OtpVerifyResult {
  final String accessToken;
  final String refreshToken;
  final String? expiresIn;
  final Map<String, dynamic>? doctorProfile;
  final Map<String, dynamic>? user;

  OtpVerifyResult({
    required this.accessToken,
    required this.refreshToken,
    this.expiresIn,
    this.doctorProfile,
    this.user,
  });

  factory OtpVerifyResult.fromJson(Map<String, dynamic> json) {
    return OtpVerifyResult(
      accessToken: json['accessToken'] ?? '',
      refreshToken: json['refreshToken'] ?? '',
      expiresIn: json['expiresIn']?.toString(),
      doctorProfile: json['doctorProfile'] is Map<String, dynamic> ? json['doctorProfile'] : null,
      user: json['user'] is Map<String, dynamic> ? json['user'] : null,
    );
  }
}

class UserMe {
  final String id;
  final String phone;
  final String status;
  final List<String> roles;
  final List<String> permissions;

  UserMe({
    required this.id,
    required this.phone,
    required this.status,
    required this.roles,
    required this.permissions,
  });

  factory UserMe.fromJson(Map<String, dynamic> json) {
    return UserMe(
      id: json['id'] ?? '',
      phone: json['phone'] ?? '',
      status: json['status'] ?? 'ACTIVE',
      roles: (json['roles'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
      permissions: (json['permissions'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? [],
    );
  }
}

class ActiveSession {
  final String id;
  final String? ipAddress;
  final String? userAgent;
  final String? createdAt;
  final String? lastActiveAt;
  final bool isCurrent;

  ActiveSession({
    required this.id,
    this.ipAddress,
    this.userAgent,
    this.createdAt,
    this.lastActiveAt,
    this.isCurrent = false,
  });

  factory ActiveSession.fromJson(Map<String, dynamic> json) {
    return ActiveSession(
      id: json['id'] ?? '',
      ipAddress: json['ipAddress'],
      userAgent: json['userAgent'],
      createdAt: json['createdAt'],
      lastActiveAt: json['lastActiveAt'],
      isCurrent: json['isCurrent'] ?? false,
    );
  }
}

// ==========================================
// 2. DOCTOR PROFILE & REGISTRY MODELS
// ==========================================

class DoctorProfile {
  final String id;
  final String userId;
  final String fullName;
  final String? gender;
  final String? dateOfBirth;
  final String? professionalSummary;
  final String? biography;
  final int? yearsOfExperience;
  final String primarySpecialization;
  final List<String> secondarySpecializations;
  final String? medicalCouncil;
  final String? registrationNumber;
  final String? licenseNumber;
  final String? providerIdentifier;
  final String? registrationState;
  final String? registrationCountry;
  final String? registrationExpiryDate;
  final String verificationStatus;
  final String? verificationNotes;
  final String? department;
  final String? clinicalPracticeType;
  final List<String> languagesSpoken;
  final List<Map<String, dynamic>> facilities;
  final List<Map<String, dynamic>> certifications;
  final String? profilePhotoUrl;
  final String? createdAt;
  final String? deaLicense;
  final String? educationCredit;
  final String? certificationsText;
  final String? npdbLetters;
  final String? personalNpi;
  final String? groupNpi;
  final String? einNumber;

  DoctorProfile({
    required this.id,
    required this.userId,
    required this.fullName,
    this.gender,
    this.dateOfBirth,
    this.professionalSummary,
    this.biography,
    this.yearsOfExperience,
    required this.primarySpecialization,
    this.secondarySpecializations = const [],
    this.medicalCouncil,
    this.registrationNumber,
    this.licenseNumber,
    this.providerIdentifier,
    this.registrationState,
    this.registrationCountry,
    this.registrationExpiryDate,
    required this.verificationStatus,
    this.verificationNotes,
    this.department,
    this.clinicalPracticeType,
    this.languagesSpoken = const [],
    this.facilities = const [],
    this.certifications = const [],
    this.profilePhotoUrl,
    this.createdAt,
    this.deaLicense,
    this.educationCredit,
    this.certificationsText,
    this.npdbLetters,
    this.personalNpi,
    this.groupNpi,
    this.einNumber,
  });

  String? _extractFacilityName(Map<String, dynamic> f) {
    final nested = f['facility'];
    final nestedName = nested is Map ? nested['name'] : null;
    final name = (f['facilityName'] ?? f['name'] ?? nestedName)?.toString().trim();
    return (name != null && name.isNotEmpty) ? name : null;
  }

  Map<String, dynamic>? get primaryFacility {
    for (final f in facilities) {
      final isPrimary = f['isPrimary'] == true ||
          f['assignmentType']?.toString().toUpperCase() == 'PRIMARY';
      if (isPrimary && f['isActive'] != false && _extractFacilityName(f) != null) {
        return f;
      }
    }
    for (final f in facilities) {
      if (f['isActive'] != false && _extractFacilityName(f) != null) return f;
    }
    return null;
  }

  String? get primaryFacilityName {
    final primary = primaryFacility;
    if (primary == null) return null;
    return _extractFacilityName(primary);
  }

  String? get primaryFacilityId => primaryFacility?['facilityId']?.toString();
  String? get primaryFacilityAssignmentType =>
      primaryFacility?['assignmentType']?.toString();
  bool get hasActiveFacilityAffiliation => primaryFacility != null;

  factory DoctorProfile.fromJson(Map<String, dynamic> json) {
    return DoctorProfile(
      id: json['id'] ?? '',
      userId: json['userId'] ?? '',
      fullName: json['fullName'] ?? 'Doctor',
      gender: json['gender'],
      dateOfBirth: json['dateOfBirth'],
      professionalSummary: json['professionalSummary'],
      biography: json['biography'],
      yearsOfExperience: json['yearsOfExperience'] as int?,
      primarySpecialization: json['primarySpecialization'] ?? 'General Medicine',
      secondarySpecializations: (json['secondarySpecializations'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      medicalCouncil: json['medicalCouncil'],
      registrationNumber: json['registrationNumber'],
      licenseNumber: json['licenseNumber'],
      providerIdentifier: json['providerIdentifier'],
      registrationState: json['registrationState'],
      registrationCountry: json['registrationCountry'],
      registrationExpiryDate: json['registrationExpiryDate'],
      verificationStatus: json['verificationStatus'] ?? 'PENDING',
      verificationNotes: json['verificationNotes'],
      department: json['department'],
      clinicalPracticeType: json['clinicalPracticeType']?.toString(),
      languagesSpoken: (json['languagesSpoken'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      facilities: (json['facilities'] as List<dynamic>?)
              ?.whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList() ??
          [],
      certifications: (json['certifications'] as List<dynamic>?)
              ?.whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList() ??
          [],
      profilePhotoUrl: json['profilePhotoUrl']?.toString() ?? json['photoUrl']?.toString(),
      createdAt: json['createdAt'],
      deaLicense: json['deaLicense']?.toString(),
      educationCredit: json['educationCredit']?.toString(),
      certificationsText: json['certificationsText']?.toString(),
      npdbLetters: json['npdbLetters']?.toString(),
      personalNpi: json['personalNpi']?.toString(),
      groupNpi: json['groupNpi']?.toString(),
      einNumber: json['einNumber']?.toString(),
    );
  }
}

class DoctorDocumentItem {
  final String id;
  final String documentType;
  final String? documentLabel;
  final String? medicalAttachmentId;
  final String verificationStatus;
  final String? fileName;
  final String? mimeType;
  final int? fileSize;
  final String? fileUrl;
  final String? createdAt;

  DoctorDocumentItem({
    required this.id,
    required this.documentType,
    this.documentLabel,
    this.medicalAttachmentId,
    required this.verificationStatus,
    this.fileName,
    this.mimeType,
    this.fileSize,
    this.fileUrl,
    this.createdAt,
  });

  String get displayLabel {
    if (documentLabel != null && documentLabel!.trim().isNotEmpty) {
      return documentLabel!.trim();
    }
    switch (documentType.toUpperCase()) {
      case 'CERTIFICATION_UPLOAD':
      case 'MEDICAL_LICENSE':
        return 'Certification Upload';
      case 'NPDB_LETTERS_UPLOAD':
      case 'GOVERNMENT_ID':
        return 'NPDB Letters Upload';
      case 'LICENSE_UPLOAD':
      case 'AFFILIATION_LETTER':
        return 'License Upload';
      case 'DEGREE_CERTIFICATE':
        return 'Degree Certificate';
      case 'BOARD_CERTIFICATE':
        return 'Board Certificate';
      default:
        return documentType.replaceAll('_', ' ');
    }
  }

  factory DoctorDocumentItem.fromJson(Map<String, dynamic> json) {
    return DoctorDocumentItem(
      id: json['id'] ?? '',
      documentType: json['documentType'] ?? 'DOCUMENT',
      documentLabel: json['documentLabel']?.toString(),
      medicalAttachmentId: json['medicalAttachmentId'],
      verificationStatus: json['verificationStatus'] ?? 'PENDING',
      fileName: json['fileName'],
      mimeType: json['mimeType'],
      fileSize: json['fileSize'] is int ? json['fileSize'] : int.tryParse('${json['fileSize'] ?? ''}'),
      fileUrl: json['fileUrl'],
      createdAt: json['createdAt'],
    );
  }
}

class DoctorStats {
  final int totalDoctors;
  final int verifiedDoctors;
  final int pendingDoctors;
  final int suspendedDoctors;

  DoctorStats({
    required this.totalDoctors,
    required this.verifiedDoctors,
    required this.pendingDoctors,
    required this.suspendedDoctors,
  });

  factory DoctorStats.fromJson(Map<String, dynamic> json) {
    return DoctorStats(
      totalDoctors: json['totalDoctors'] ?? 0,
      verifiedDoctors: json['verifiedDoctors'] ?? 0,
      pendingDoctors: json['pendingDoctors'] ?? 0,
      suspendedDoctors: json['suspendedDoctors'] ?? 0,
    );
  }
}

// ==========================================
// 3. FACILITY MODELS
// ==========================================

class FacilityItem {
  final String id;
  final String name;
  final String? legalName;
  final String? facilityCode;
  final String? facilityType;
  final String? streetAddress;
  final String? city;
  final String? phone;

  FacilityItem({
    required this.id,
    required this.name,
    this.legalName,
    this.facilityCode,
    this.facilityType,
    this.streetAddress,
    this.city,
    this.phone,
  });

  factory FacilityItem.fromJson(Map<String, dynamic> json) {
    return FacilityItem(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      legalName: json['legalName'],
      facilityCode: json['facilityCode'],
      facilityType: json['facilityType'],
      streetAddress: json['streetAddress'],
      city: json['city'],
      phone: json['phone'],
    );
  }
}

class FacilityDepartment {
  final String id;
  final String name;
  final String? code;

  FacilityDepartment({required this.id, required this.name, this.code});

  factory FacilityDepartment.fromJson(Map<String, dynamic> json) {
    return FacilityDepartment(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      code: json['code'],
    );
  }
}

// ==========================================
// 4. ENTERPRISE QR & HEALTH CARDS
// ==========================================

class QrVerificationResult {
  final bool isValid;
  final String status;
  final String entityType;
  final String entityId;
  final String? ownerId;
  final String? scannedAt;
  final String? failureReason;
  final String? qrType;
  final String? clinicalSubjectType;
  final String? clinicalSubjectId;
  final String? familyMemberId;
  final String? petId;
  final String? bookingAccountId;
  final String? errorCode;
  final Map<String, dynamic>? patient;
  final Map<String, dynamic>? familyMember;
  final Map<String, dynamic>? pet;
  final Map<String, dynamic>? guardian;
  final Map<String, dynamic>? clinicalAccess;

  QrVerificationResult({
    required this.isValid,
    required this.status,
    required this.entityType,
    required this.entityId,
    this.ownerId,
    this.scannedAt,
    this.failureReason,
    this.qrType,
    this.clinicalSubjectType,
    this.clinicalSubjectId,
    this.familyMemberId,
    this.petId,
    this.bookingAccountId,
    this.errorCode,
    this.patient,
    this.familyMember,
    this.pet,
    this.guardian,
    this.clinicalAccess,
  });

  bool get valid => isValid;

  bool get isFamilyMember =>
      (clinicalSubjectType?.toUpperCase() == 'FAMILY_MEMBER') ||
      (qrType?.toUpperCase() == 'DEPENDENT_IDENTITY_QR') ||
      (familyMemberId != null && familyMemberId!.isNotEmpty);

  bool get isPet =>
      (clinicalSubjectType?.toUpperCase() == 'PET') ||
      (qrType?.toUpperCase() == 'PET_IDENTITY_QR') ||
      (pet != null);

  factory QrVerificationResult.fromJson(Map<String, dynamic> json) {
    final fm = json['familyMember'] is Map<String, dynamic>
        ? json['familyMember'] as Map<String, dynamic>
        : null;
    final petMap = json['pet'] is Map<String, dynamic>
        ? json['pet'] as Map<String, dynamic>
        : null;
    final fmId = json['familyMemberId']?.toString() ?? fm?['id']?.toString();
    final pId = json['petId']?.toString() ?? petMap?['id']?.toString();
    final rawSubjectType = json['clinicalSubjectType']?.toString();
    final rawQrType = json['qrType']?.toString();
    final derivedSubjectType = (rawSubjectType != null && rawSubjectType.isNotEmpty)
        ? rawSubjectType
        : ((rawQrType?.toUpperCase() == 'PET_IDENTITY_QR' || petMap != null)
            ? 'PET'
            : ((rawQrType?.toUpperCase() == 'DEPENDENT_IDENTITY_QR' ||
                    (fmId != null && fmId.isNotEmpty))
                ? 'FAMILY_MEMBER'
                : 'SELF'));
    final derivedBookingAccountId =
        json['bookingAccountId']?.toString() ??
        json['ownerId']?.toString() ??
        (json['guardian'] is Map ? json['guardian']['id']?.toString() : null);
    final derivedSubjectId =
        json['clinicalSubjectId']?.toString() ??
        (derivedSubjectType == 'PET'
            ? (pId ?? json['entityId']?.toString())
            : (derivedSubjectType == 'FAMILY_MEMBER'
                ? fmId
                : (json['entityId']?.toString() ?? derivedBookingAccountId)));

    return QrVerificationResult(
      isValid: json['valid'] == true || json['isValid'] == true,
      status: json['status']?.toString() ??
          ((json['valid'] == true || json['isValid'] == true) ? 'ACTIVE' : 'INVALID'),
      entityType: json['entityType']?.toString() ??
          (rawQrType ?? 'UNKNOWN'),
      entityId: json['entityId']?.toString() ?? derivedSubjectId ?? '',
      ownerId: json['ownerId']?.toString() ?? derivedBookingAccountId,
      scannedAt: json['scannedAt']?.toString(),
      failureReason: json['failureReason']?.toString(),
      qrType: rawQrType,
      clinicalSubjectType: derivedSubjectType,
      clinicalSubjectId: derivedSubjectId,
      familyMemberId: fmId,
      petId: pId,
      bookingAccountId: derivedBookingAccountId,
      errorCode: json['errorCode']?.toString(),
      patient: json['patient'] is Map<String, dynamic>
          ? json['patient'] as Map<String, dynamic>
          : null,
      familyMember: fm,
      pet: petMap,
      guardian: json['guardian'] is Map<String, dynamic>
          ? json['guardian'] as Map<String, dynamic>
          : null,
      clinicalAccess: json['clinicalAccess'] is Map<String, dynamic>
          ? json['clinicalAccess'] as Map<String, dynamic>
          : null,
    );
  }
}

class HealthCardItem {
  final String id;
  final String patientProfileId;
  final String cardNumber;
  final String status;
  final bool emergencyFlag;
  final String? issuedAt;
  final String? expiresAt;

  HealthCardItem({
    required this.id,
    required this.patientProfileId,
    required this.cardNumber,
    required this.status,
    this.emergencyFlag = false,
    this.issuedAt,
    this.expiresAt,
  });

  factory HealthCardItem.fromJson(Map<String, dynamic> json) {
    return HealthCardItem(
      id: json['id'] ?? '',
      patientProfileId: json['patientProfileId'] ?? '',
      cardNumber: json['cardNumber'] ?? '',
      status: json['status'] ?? 'ACTIVE',
      emergencyFlag: json['emergencyFlag'] ?? false,
      issuedAt: json['issuedAt'],
      expiresAt: json['expiresAt'],
    );
  }
}

// ==========================================
// 5. APPOINTMENTS & SCHEDULES
// ==========================================

class AppointmentModel {
  final String id;
  final String? appointmentNumber;
  final String? patientProfileId;
  final String? doctorProfileId;
  final String? facilityId;
  final String appointmentDate;
  final String startTime;
  final String endTime;
  final String? startAtUtc;
  final String? endAtUtc;
  final int durationMinutes;
  final String type;
  final String? consultationType;
  final bool isVirtual;
  final String status;
  final String? reason;
  final String? reasonForVisit;
  final String? notes;
  final String? bookedServiceName;
  final String? timezone;
  final String? bookingSource;
  final String? referralId;
  final Map<String, dynamic>? referral;
  final String? facilityRoomId;
  final Map<String, dynamic>? facilityRoom;
  final String? bookedBy;
  final String? recipientType;
  final String? clinicalSubjectType;
  final String? clinicalSubjectId;
  final String? familyMemberId;
  final String? bookingAccountId;
  final Map<String, dynamic>? familyMember;
  final String? patientDisplayName;
  final Map<String, dynamic>? patient;
  final Map<String, dynamic>? pet;
  final Map<String, dynamic>? patientProfile;
  final Map<String, dynamic>? doctorProfile;
  final Map<String, dynamic>? facility;
  final List<Map<String, dynamic>> clinicalAlerts;
  final Map<String, dynamic>? preAuthorizedVaultRecords;

  AppointmentModel({
    required this.id,
    this.appointmentNumber,
    this.patientProfileId,
    this.doctorProfileId,
    this.facilityId,
    required this.appointmentDate,
    required this.startTime,
    required this.endTime,
    this.startAtUtc,
    this.endAtUtc,
    this.durationMinutes = 15,
    required this.type,
    this.consultationType,
    this.isVirtual = false,
    required this.status,
    this.reason,
    this.reasonForVisit,
    this.notes,
    this.bookedServiceName,
    this.timezone,
    this.bookingSource,
    this.referralId,
    this.referral,
    this.facilityRoomId,
    this.facilityRoom,
    this.bookedBy,
    this.recipientType,
    this.clinicalSubjectType,
    this.clinicalSubjectId,
    this.familyMemberId,
    this.bookingAccountId,
    this.familyMember,
    this.patientDisplayName,
    this.patient,
    this.pet,
    this.patientProfile,
    this.doctorProfile,
    this.facility,
    this.clinicalAlerts = const [],
    this.preAuthorizedVaultRecords,
  });

  bool get isFamilyMember =>
      (clinicalSubjectType?.toUpperCase() == 'FAMILY_MEMBER') ||
      (recipientType?.toUpperCase() == 'FAMILY_MEMBER') ||
      (familyMemberId != null && familyMemberId!.isNotEmpty);

  String get effectiveSubjectType => isFamilyMember ? 'FAMILY_MEMBER' : 'SELF';

  String? get effectiveBookingAccountId =>
      (bookingAccountId != null && bookingAccountId!.isNotEmpty)
          ? bookingAccountId
          : patientProfileId;

  String? get effectiveSubjectId {
    if (clinicalSubjectId != null && clinicalSubjectId!.isNotEmpty) {
      return clinicalSubjectId;
    }
    if (isFamilyMember &&
        familyMemberId != null &&
        familyMemberId!.isNotEmpty) {
      return familyMemberId;
    }
    return effectiveBookingAccountId;
  }

  factory AppointmentModel.fromJson(Map<String, dynamic> json) {
    final fmId = json['familyMemberId']?.toString();
    final rawRecipientType = json['recipientType']?.toString();
    final rawSubjectType = json['clinicalSubjectType']?.toString();
    final isFam = (rawSubjectType?.toUpperCase() == 'FAMILY_MEMBER') ||
        (rawRecipientType?.toUpperCase() == 'FAMILY_MEMBER') ||
        (fmId != null && fmId.isNotEmpty);
    final derivedSubjectType = (rawSubjectType != null && rawSubjectType.isNotEmpty)
        ? rawSubjectType
        : (isFam ? 'FAMILY_MEMBER' : 'SELF');
    final patProfileId = json['patientProfileId']?.toString();
    final derivedBookingAccountId =
        json['bookingAccountId']?.toString() ?? patProfileId;
    final derivedSubjectId = json['clinicalSubjectId']?.toString() ??
        (isFam ? fmId : derivedBookingAccountId);
    final rawType = (json['type'] ?? json['appointmentType'] ?? 'IN_PERSON').toString();
    final parsedAlerts = json['clinicalAlerts'] is List
        ? (json['clinicalAlerts'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : const <Map<String, dynamic>>[];

    return AppointmentModel(
      id: json['id']?.toString() ?? '',
      appointmentNumber: json['appointmentNumber']?.toString(),
      patientProfileId: patProfileId,
      doctorProfileId: json['doctorProfileId']?.toString(),
      facilityId: json['facilityId']?.toString(),
      appointmentDate: json['appointmentDate']?.toString() ?? '',
      startTime: json['startTime']?.toString() ?? '09:00',
      endTime: json['endTime']?.toString() ?? '09:30',
      startAtUtc: json['startAtUtc']?.toString(),
      endAtUtc: json['endAtUtc']?.toString(),
      durationMinutes: (json['durationMinutes'] as num?)?.toInt() ?? 15,
      type: rawType,
      consultationType: json['consultationType']?.toString() ?? rawType,
      isVirtual: json['isVirtual'] == true ||
          rawType.toUpperCase().contains('TELE') ||
          rawType.toUpperCase().contains('VIRTUAL'),
      status: json['status']?.toString() ?? 'SCHEDULED',
      reason: json['reason']?.toString(),
      reasonForVisit: json['reasonForVisit']?.toString() ?? json['reason']?.toString(),
      notes: json['notes']?.toString(),
      bookedServiceName: json['bookedServiceName']?.toString(),
      timezone: json['timezone']?.toString(),
      bookingSource: json['bookingSource']?.toString(),
      referralId: json['referralId']?.toString(),
      referral: json['referral'] is Map<String, dynamic>
          ? json['referral'] as Map<String, dynamic>
          : null,
      facilityRoomId: json['facilityRoomId']?.toString(),
      facilityRoom: json['facilityRoom'] is Map<String, dynamic>
          ? json['facilityRoom'] as Map<String, dynamic>
          : null,
      bookedBy: json['bookedBy']?.toString(),
      recipientType: rawRecipientType ?? derivedSubjectType,
      clinicalSubjectType: derivedSubjectType,
      clinicalSubjectId: derivedSubjectId,
      familyMemberId: fmId,
      bookingAccountId: derivedBookingAccountId,
      familyMember: json['familyMember'] is Map<String, dynamic>
          ? json['familyMember'] as Map<String, dynamic>
          : null,
      patientDisplayName: json['patientDisplayName']?.toString(),
      patient: json['patient'] is Map<String, dynamic>
          ? json['patient'] as Map<String, dynamic>
          : null,
      pet: json['pet'] is Map<String, dynamic>
          ? json['pet'] as Map<String, dynamic>
          : null,
      patientProfile: json['patientProfile'] is Map<String, dynamic>
          ? json['patientProfile'] as Map<String, dynamic>
          : null,
      doctorProfile: (json['doctorProfile'] ?? json['doctor']) is Map<String, dynamic>
          ? (json['doctorProfile'] ?? json['doctor']) as Map<String, dynamic>
          : null,
      facility: json['facility'] is Map<String, dynamic>
          ? json['facility'] as Map<String, dynamic>
          : null,
      clinicalAlerts: parsedAlerts,
      preAuthorizedVaultRecords: json['preAuthorizedVaultRecords'] is Map<String, dynamic>
          ? json['preAuthorizedVaultRecords'] as Map<String, dynamic>
          : null,
    );
  }

  String get subjectDisplayName {
    if (isFamilyMember && familyMember != null) {
      final fmName = (familyMember?['fullName'] ?? '').toString().trim();
      if (fmName.isNotEmpty) return fmName;
    }
    if (patientDisplayName != null && patientDisplayName!.trim().isNotEmpty) {
      return patientDisplayName!.trim();
    }
    return (patient?['fullName'] ?? patientProfile?['fullName'] ?? '').toString().trim();
  }

  String get guardianDisplayName {
    return (patient?['fullName'] ??
            patientProfile?['fullName'] ??
            bookedBy ??
            '')
        .toString()
        .trim();
  }

  String get displayPatientName {
    if (patientDisplayName != null && patientDisplayName!.trim().isNotEmpty) {
      return patientDisplayName!.trim();
    }
    final bookingName =
        (patient?['fullName'] ?? patientProfile?['fullName'] ?? '').toString().trim();
    if (isFamilyMember && familyMember != null) {
      final fmName = (familyMember?['fullName'] ?? '').toString().trim();
      if (fmName.isNotEmpty) {
        return bookingName.isNotEmpty ? '$fmName ($bookingName)' : fmName;
      }
    }
    return bookingName;
  }
}

class StartVisitResult {
  final String appointmentId;
  final String encounterId;
  final String? medicalRecordId;
  final String doctorId;
  final String bookingAccountId;
  final String clinicalSubjectType;
  final String clinicalSubjectId;
  final String? familyMemberId;
  final String status;
  final bool resumed;

  StartVisitResult({
    required this.appointmentId,
    required this.encounterId,
    this.medicalRecordId,
    required this.doctorId,
    required this.bookingAccountId,
    required this.clinicalSubjectType,
    required this.clinicalSubjectId,
    this.familyMemberId,
    required this.status,
    this.resumed = false,
  });

  bool get isFamilyMember =>
      clinicalSubjectType.toUpperCase() == 'FAMILY_MEMBER' ||
      (familyMemberId != null && familyMemberId!.isNotEmpty);

  factory StartVisitResult.fromJson(Map<String, dynamic> json) {
    final fmId = json['familyMemberId']?.toString();
    final petId = json['petId']?.toString();
    final subjectType = json['clinicalSubjectType']?.toString() ?? '';
    final bookingId = json['bookingAccountId']?.toString() ?? '';
    final subjectId = json['clinicalSubjectId']?.toString() ?? '';
    final encounterId = json['encounterId']?.toString() ?? '';
    final isPet = subjectType == 'PET' &&
        (fmId == null || fmId.isEmpty) &&
        petId != null &&
        petId.isNotEmpty &&
        subjectId == petId;
    final isSelf = subjectType == 'SELF' &&
        (fmId == null || fmId.isEmpty) &&
        subjectId == bookingId &&
        encounterId.isNotEmpty;
    final isFamily = subjectType == 'FAMILY_MEMBER' &&
        fmId != null &&
        fmId.isNotEmpty &&
        fmId != bookingId &&
        subjectId == fmId &&
        encounterId.isNotEmpty;
    if (bookingId.isEmpty ||
        subjectId.isEmpty ||
        (json['appointmentId']?.toString() ?? '').isEmpty ||
        (json['doctorId']?.toString() ?? '').isEmpty ||
        !(isPet || isSelf || isFamily)) {
      throw const FormatException('Invalid visit clinical subject context');
    }
    return StartVisitResult(
      appointmentId: json['appointmentId']?.toString() ?? '',
      encounterId: encounterId,
      medicalRecordId: json['medicalRecordId']?.toString(),
      doctorId: json['doctorId']?.toString() ?? '',
      bookingAccountId: bookingId,
      clinicalSubjectType: subjectType,
      clinicalSubjectId: subjectId,
      familyMemberId: (fmId != null && fmId.isNotEmpty) ? fmId : null,
      status: json['status']?.toString() ?? 'IN_PROGRESS',
      resumed: json['resumed'] == true,
    );
  }
}

// ==========================================
// 6. REFERRALS & CARE COORDINATION
// ==========================================

class ReferralModel {
  final String id;
  final String? referralNumber;
  final String patientId;
  final String referringDoctorId;
  final String referringFacilityId;
  final String? receivingDoctorId;
  final String receivingFacilityId;
  final String priority;
  final String referralType;
  final String status;
  final String reasonForReferral;
  final String? clinicalSummary;
  final String? specialtyRequired;
  final String? expiresAt;
  final String? createdAt;
  final Map<String, dynamic>? patient;
  final Map<String, dynamic>? referringDoctor;
  final Map<String, dynamic>? receivingDoctor;
  final Map<String, dynamic>? referringFacility;
  final Map<String, dynamic>? receivingFacility;
  final List<Map<String, dynamic>> attachments;
  final List<Map<String, dynamic>> statusHistory;
  final List<Map<String, dynamic>> notes;

  ReferralModel({
    required this.id,
    this.referralNumber,
    required this.patientId,
    required this.referringDoctorId,
    required this.referringFacilityId,
    this.receivingDoctorId,
    required this.receivingFacilityId,
    required this.priority,
    required this.referralType,
    required this.status,
    required this.reasonForReferral,
    this.clinicalSummary,
    this.specialtyRequired,
    this.expiresAt,
    this.createdAt,
    this.patient,
    this.referringDoctor,
    this.receivingDoctor,
    this.referringFacility,
    this.receivingFacility,
    this.attachments = const [],
    this.statusHistory = const [],
    this.notes = const [],
  });

  factory ReferralModel.fromJson(Map<String, dynamic> json) {
    return ReferralModel(
      id: json['id'] ?? '',
      referralNumber: json['referralNumber'],
      patientId: json['patientId'] ?? '',
      referringDoctorId: json['referringDoctorId'] ?? '',
      referringFacilityId: json['referringFacilityId'] ?? '',
      receivingDoctorId: json['receivingDoctorId'],
      receivingFacilityId: json['receivingFacilityId'] ?? '',
      priority: json['priority'] ?? 'ROUTINE',
      referralType: json['referralType'] ?? 'SPECIALIST_CONSULTATION',
      status: json['status'] ?? 'SUBMITTED',
      reasonForReferral: json['reasonForReferral'] ?? '',
      clinicalSummary: json['clinicalSummary'],
      specialtyRequired: json['specialtyRequired'],
      expiresAt: json['expiresAt'],
      createdAt: json['createdAt'],
      patient: json['patient'] is Map<String, dynamic> ? json['patient'] : null,
      referringDoctor: json['referringDoctor'] is Map<String, dynamic> ? json['referringDoctor'] : null,
      receivingDoctor: json['receivingDoctor'] is Map<String, dynamic> ? json['receivingDoctor'] : null,
      referringFacility: json['referringFacility'] is Map<String, dynamic> ? json['referringFacility'] : null,
      receivingFacility: json['receivingFacility'] is Map<String, dynamic> ? json['receivingFacility'] : null,
      attachments: json['attachments'] is List
          ? (json['attachments'] as List).whereType<Map<String, dynamic>>().toList()
          : const [],
      statusHistory: json['statusHistory'] is List
          ? (json['statusHistory'] as List).whereType<Map<String, dynamic>>().toList()
          : const [],
      notes: json['notes'] is List
          ? (json['notes'] as List).whereType<Map<String, dynamic>>().toList()
          : const [],
    );
  }
}

class ReferralStats {
  final int totalReferrals;
  final int pendingTriageCount;
  final int acceptedCount;
  final int completedCount;
  final double avgCompletionTimeHours;

  ReferralStats({
    required this.totalReferrals,
    required this.pendingTriageCount,
    required this.acceptedCount,
    required this.completedCount,
    required this.avgCompletionTimeHours,
  });

  factory ReferralStats.fromJson(Map<String, dynamic> json) {
    return ReferralStats(
      totalReferrals: json['totalReferrals'] ?? 0,
      pendingTriageCount: json['pendingTriageCount'] ?? 0,
      acceptedCount: json['acceptedCount'] ?? 0,
      completedCount: json['completedCount'] ?? 0,
      avgCompletionTimeHours: (json['avgCompletionTimeHours'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

// ==========================================
// 7. NOTIFICATIONS & ALERTS
// ==========================================

class NotificationItem {
  final String id;
  final String? title;
  final String message;
  final String? notificationType;
  final String? channel;
  final String status;
  final String? createdAt;
  final Map<String, dynamic>? metadata;

  NotificationItem({
    required this.id,
    this.title,
    required this.message,
    this.notificationType,
    this.channel,
    required this.status,
    this.createdAt,
    this.metadata,
  });

  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    final rawMeta = json['metadata'];
    return NotificationItem(
      id: json['id'] ?? '',
      title: json['title'] ?? 'CareID Notification',
      message: json['message'] ?? '',
      notificationType: json['notificationType'] ?? 'ALERT',
      channel: json['channel'] ?? 'IN_APP',
      status: json['status'] ?? 'SENT',
      createdAt: json['createdAt'],
      metadata: rawMeta is Map<String, dynamic>
          ? rawMeta
          : (rawMeta is Map ? Map<String, dynamic>.from(rawMeta) : null),
    );
  }
}

class NotificationPreferencesModel {
  final String? id;
  final String? userId;
  final bool emailEnabled;
  final bool smsEnabled;
  final bool pushEnabled;
  final bool inAppEnabled;

  NotificationPreferencesModel({
    this.id,
    this.userId,
    required this.emailEnabled,
    required this.smsEnabled,
    required this.pushEnabled,
    required this.inAppEnabled,
  });

  factory NotificationPreferencesModel.fromJson(Map<String, dynamic> json) {
    return NotificationPreferencesModel(
      id: json['id'],
      userId: json['userId'],
      emailEnabled: json['emailEnabled'] ?? true,
      smsEnabled: json['smsEnabled'] ?? true,
      pushEnabled: json['pushEnabled'] ?? true,
      inAppEnabled: json['inAppEnabled'] ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
        'emailEnabled': emailEnabled,
        'smsEnabled': smsEnabled,
        'pushEnabled': pushEnabled,
        'inAppEnabled': inAppEnabled,
      };
}

// ==========================================
// 8. OCR & DOCUMENT EXTRACTION
// ==========================================

class OcrDashboardStats {
  final int totalJobs;
  final int completedJobs;
  final int reviewRequiredJobs;
  final int failedJobs;
  final double averageConfidence;
  final int activeTemplatesCount;

  OcrDashboardStats({
    required this.totalJobs,
    required this.completedJobs,
    required this.reviewRequiredJobs,
    required this.failedJobs,
    required this.averageConfidence,
    required this.activeTemplatesCount,
  });

  factory OcrDashboardStats.fromJson(Map<String, dynamic> json) {
    return OcrDashboardStats(
      totalJobs: json['totalJobs'] ?? 0,
      completedJobs: json['completedJobs'] ?? 0,
      reviewRequiredJobs: json['reviewRequiredJobs'] ?? 0,
      failedJobs: json['failedJobs'] ?? 0,
      averageConfidence: (json['averageConfidence'] as num?)?.toDouble() ?? 0.0,
      activeTemplatesCount: json['activeTemplatesCount'] ?? 0,
    );
  }
}

class OcrJobItem {
  final String id;
  final String? medicalAttachmentId;
  final String documentType;
  final String status;
  final double? overallConfidence;
  final String? confidenceLevel;
  final String? rawText;
  final List<OcrExtractedField> extractedFields;
  final String? createdAt;

  OcrJobItem({
    required this.id,
    this.medicalAttachmentId,
    required this.documentType,
    required this.status,
    this.overallConfidence,
    this.confidenceLevel,
    this.rawText,
    this.extractedFields = const [],
    this.createdAt,
  });

  factory OcrJobItem.fromJson(Map<String, dynamic> json) {
    final fields = (json['extractedFields'] as List<dynamic>?)
            ?.map((e) => OcrExtractedField.fromJson(e as Map<String, dynamic>))
            .toList() ??
        [];
    return OcrJobItem(
      id: json['id'] ?? '',
      medicalAttachmentId: json['medicalAttachmentId'],
      documentType: json['documentType'] ?? 'LAB_REPORT',
      status: json['status'] ?? 'COMPLETED',
      overallConfidence: (json['overallConfidence'] as num?)?.toDouble(),
      confidenceLevel: json['confidenceLevel'],
      rawText: json['rawText']?.toString() ?? json['ocrText']?.toString(),
      extractedFields: fields,
      createdAt: json['createdAt'],
    );
  }
}

class OcrExtractedField {
  final String id;
  final String fieldName;
  final String fieldValue;
  final double confidence;
  final String validationStatus;
  final bool requiresReview;

  OcrExtractedField({
    required this.id,
    required this.fieldName,
    required this.fieldValue,
    required this.confidence,
    required this.validationStatus,
    this.requiresReview = false,
  });

  factory OcrExtractedField.fromJson(Map<String, dynamic> json) {
    return OcrExtractedField(
      id: json['id'] ?? '',
      fieldName: json['fieldName'] ?? '',
      fieldValue: json['fieldValue'] ?? '',
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      validationStatus: json['validationStatus'] ?? 'VALIDATED',
      requiresReview: json['requiresReview'] ?? false,
    );
  }
}

// ==========================================
// 9. SUPPORT TICKETS & PETS
// ==========================================

class SupportTicketItem {
  final String id;
  final String subject;
  final String description;
  final String status;
  final String priority;
  final String? createdAt;

  SupportTicketItem({
    required this.id,
    required this.subject,
    required this.description,
    required this.status,
    required this.priority,
    this.createdAt,
  });

  factory SupportTicketItem.fromJson(Map<String, dynamic> json) {
    return SupportTicketItem(
      id: json['id'] ?? '',
      subject: json['subject'] ?? '',
      description: json['description'] ?? '',
      status: json['status'] ?? 'OPEN',
      priority: json['priority'] ?? 'MEDIUM',
      createdAt: json['createdAt'],
    );
  }
}

class PetVaccinationItem {
  final String id;
  final String petId;
  final String vaccineName;
  final String administeredDate;
  final String? dueDate;
  final String? dose;
  final String? batchNumber;
  final String? veterinarian;
  final String? clinicName;
  final String? notes;
  final String? doctorId;
  final String? appointmentId;
  final String? clinicalRecordId;
  final String? source;
  final String? createdAt;

  PetVaccinationItem({
    required this.id,
    required this.petId,
    required this.vaccineName,
    required this.administeredDate,
    this.dueDate,
    this.dose,
    this.batchNumber,
    this.veterinarian,
    this.clinicName,
    this.notes,
    this.doctorId,
    this.appointmentId,
    this.clinicalRecordId,
    this.source,
    this.createdAt,
  });

  factory PetVaccinationItem.fromJson(Map<String, dynamic> json) {
    return PetVaccinationItem(
      id: (json['id'] ?? '').toString(),
      petId: (json['petId'] ?? '').toString(),
      vaccineName: (json['vaccineName'] ?? '').toString(),
      administeredDate: (json['administeredDate'] ?? '').toString(),
      dueDate: json['dueDate']?.toString(),
      dose: json['dose']?.toString(),
      batchNumber: json['batchNumber']?.toString(),
      veterinarian: json['veterinarian']?.toString(),
      clinicName: json['clinicName']?.toString(),
      notes: json['notes']?.toString(),
      doctorId: json['doctorId']?.toString(),
      appointmentId: json['appointmentId']?.toString(),
      clinicalRecordId: json['clinicalRecordId']?.toString(),
      source: json['source']?.toString(),
      createdAt: json['createdAt']?.toString(),
    );
  }
}

class PetClinicalRecordItem {
  final String id;
  final String petId;
  final String doctorId;
  final String? doctorName;
  final String? appointmentId;
  final String diagnosis;
  final String? treatmentPlan;
  final String? notes;
  final num? weightKg;
  final num? temperatureC;
  final String createdAt;

  PetClinicalRecordItem({
    required this.id,
    required this.petId,
    required this.doctorId,
    this.doctorName,
    this.appointmentId,
    required this.diagnosis,
    this.treatmentPlan,
    this.notes,
    this.weightKg,
    this.temperatureC,
    required this.createdAt,
  });

  factory PetClinicalRecordItem.fromJson(Map<String, dynamic> json) {
    return PetClinicalRecordItem(
      id: (json['id'] ?? '').toString(),
      petId: (json['petId'] ?? '').toString(),
      doctorId: (json['doctorId'] ?? '').toString(),
      doctorName: json['doctorName']?.toString(),
      appointmentId: json['appointmentId']?.toString(),
      diagnosis: (json['diagnosis'] ?? '').toString(),
      treatmentPlan: json['treatmentPlan']?.toString(),
      notes: json['notes']?.toString(),
      weightKg: json['weightKg'] as num?,
      temperatureC: json['temperatureC'] as num?,
      createdAt: (json['createdAt'] ?? '').toString(),
    );
  }
}

class VeterinaryAppointmentItem {
  final String id;
  final String petId;
  final String petName;
  final String species;
  final String? guardianName;
  final String appointmentDate;
  final String startTime;
  final String endTime;
  final String? timezone;
  final String? reason;
  final String status;

  VeterinaryAppointmentItem({
    required this.id,
    required this.petId,
    required this.petName,
    required this.species,
    this.guardianName,
    required this.appointmentDate,
    required this.startTime,
    required this.endTime,
    this.timezone,
    this.reason,
    required this.status,
  });

  factory VeterinaryAppointmentItem.fromJson(Map<String, dynamic> json) {
    return VeterinaryAppointmentItem(
      id: (json['id'] ?? '').toString(),
      petId: (json['petId'] ?? '').toString(),
      petName: (json['petName'] ?? '').toString(),
      species: (json['species'] ?? 'PET').toString(),
      guardianName: json['guardianName']?.toString(),
      appointmentDate: (json['appointmentDate'] ?? '').toString(),
      startTime: (json['startTime'] ?? '').toString(),
      endTime: (json['endTime'] ?? '').toString(),
      timezone: json['timezone']?.toString(),
      reason: json['reason']?.toString(),
      status: (json['status'] ?? 'SCHEDULED').toString(),
    );
  }
}

class PetItem {
  final String id;
  final String name;
  final String species;
  final String? breed;
  final String? gender;
  final num? weight;
  final String? ownerName;
  final String? ownerPhone;
  final String? ownerEmail;
  final int? age;
  final String? dob;
  final String? ownerId;
  final String? microchipNumber;
  final String? notes;
  final List<PetVaccinationItem> vaccinations;
  final List<PetClinicalRecordItem> clinicalRecords;

  PetItem({
    required this.id,
    required this.name,
    required this.species,
    this.breed,
    this.gender,
    this.weight,
    this.ownerName,
    this.ownerPhone,
    this.ownerEmail,
    this.age,
    this.dob,
    this.ownerId,
    this.microchipNumber,
    this.notes,
    this.vaccinations = const [],
    this.clinicalRecords = const [],
  });

  factory PetItem.fromJson(Map<String, dynamic> json) {
    final vaxRaw = json['vaccinations'];
    final recsRaw = json['clinicalRecords'];
    return PetItem(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      species: (json['species'] ?? 'Canine').toString(),
      breed: json['breed']?.toString(),
      gender: json['gender']?.toString(),
      weight: json['weight'] as num?,
      ownerName: json['ownerName']?.toString(),
      ownerPhone: json['ownerPhone']?.toString(),
      ownerEmail: json['ownerEmail']?.toString(),
      age: json['age'] is int ? json['age'] as int : int.tryParse(json['age']?.toString() ?? ''),
      dob: json['dob']?.toString(),
      ownerId: (json['ownerId'] ?? json['ownerUserId'])?.toString(),
      microchipNumber: (json['microchipId'] ?? json['microchipNumber'])?.toString(),
      notes: json['notes']?.toString(),
      vaccinations: vaxRaw is List
          ? vaxRaw.whereType<Map<String, dynamic>>().map(PetVaccinationItem.fromJson).toList()
          : const [],
      clinicalRecords: recsRaw is List
          ? recsRaw.whereType<Map<String, dynamic>>().map(PetClinicalRecordItem.fromJson).toList()
          : const [],
    );
  }
}

// ==========================================
// 12. MEDICAL RECORD & ATTACHMENT MODELS
// ==========================================

class MedicalRecordModel {
  final String id;
  final String patientProfileId;
  final String? familyMemberId;
  final String? clinicalSubjectType;
  final String? clinicalSubjectId;
  final String? bookingAccountId;
  final String? doctorProfileId;
  final String? facilityId;
  final String recordType;
  final String title;
  final String? description;
  final String? diagnosis;
  final String? icd10Code;
  final String? notes;
  final String? chiefComplaint;
  final String? clinicalNotes;
  final String? treatmentPlan;
  final String? followUpInstructions;
  final bool? isVerified;
  final String? verificationStatus;
  final String? ocrJobId;
  final String? ocrStatus;
  final String? ocrText;
  final double? ocrConfidence;
  final String? ocrDocumentType;
  final List<OcrExtractedField> ocrExtractedFields;
  final String status;
  final String? recordedAt;
  final String? createdAt;
  final List<AttachmentModel> attachments;
  final List<MedicalRecordAddendumModel> addenda;

  MedicalRecordModel({
    required this.id,
    required this.patientProfileId,
    this.familyMemberId,
    this.clinicalSubjectType,
    this.clinicalSubjectId,
    this.bookingAccountId,
    this.doctorProfileId,
    this.facilityId,
    required this.recordType,
    required this.title,
    this.description,
    this.diagnosis,
    this.icd10Code,
    this.notes,
    this.chiefComplaint,
    this.clinicalNotes,
    this.treatmentPlan,
    this.followUpInstructions,
    this.isVerified,
    this.verificationStatus,
    this.ocrJobId,
    this.ocrStatus,
    this.ocrText,
    this.ocrConfidence,
    this.ocrDocumentType,
    this.ocrExtractedFields = const [],
    required this.status,
    this.recordedAt,
    this.createdAt,
    this.attachments = const [],
    this.addenda = const [],
  });

  factory MedicalRecordModel.fromJson(Map<String, dynamic> json) {
    var rawAttachments = json['attachments'];
    List<AttachmentModel> parsedAttachments = [];
    if (rawAttachments is List) {
      parsedAttachments = rawAttachments
          .map((a) => AttachmentModel.fromJson(a as Map<String, dynamic>))
          .toList();
    }

    var rawAddenda = json['addenda'];
    List<MedicalRecordAddendumModel> parsedAddenda = [];
    if (rawAddenda is List) {
      parsedAddenda = rawAddenda
          .map((a) => MedicalRecordAddendumModel.fromJson(a as Map<String, dynamic>))
          .toList();
    }

    var rawOcrFields = json['ocrExtractedFields'];
    List<OcrExtractedField> parsedOcrFields = [];
    if (rawOcrFields is List) {
      parsedOcrFields = rawOcrFields
          .whereType<Map<String, dynamic>>()
          .map((f) => OcrExtractedField.fromJson(f))
          .toList();
    }

    final fmId = json['familyMemberId']?.toString();
    final patId = json['patientProfileId']?.toString() ?? '';
    final subjType = json['clinicalSubjectType']?.toString() ??
        ((fmId != null && fmId.isNotEmpty) ? 'FAMILY_MEMBER' : 'SELF');
    final bookingId = json['bookingAccountId']?.toString() ?? patId;
    final subjId = json['clinicalSubjectId']?.toString() ??
        (subjType == 'FAMILY_MEMBER' ? fmId : bookingId);

    return MedicalRecordModel(
      id: json['id']?.toString() ?? '',
      patientProfileId: patId,
      familyMemberId: fmId,
      clinicalSubjectType: subjType,
      clinicalSubjectId: subjId,
      bookingAccountId: bookingId,
      doctorProfileId: json['doctorProfileId']?.toString(),
      facilityId: json['facilityId']?.toString(),
      recordType: json['recordType']?.toString() ?? json['type']?.toString() ?? 'GENERAL',
      title: json['title']?.toString() ?? 'Medical Record',
      description: json['description']?.toString(),
      diagnosis: json['diagnosis']?.toString(),
      icd10Code: json['icd10Code']?.toString(),
      notes: json['notes']?.toString(),
      chiefComplaint: json['chiefComplaint']?.toString(),
      clinicalNotes: json['clinicalNotes']?.toString(),
      treatmentPlan: json['treatmentPlan']?.toString(),
      followUpInstructions: json['followUpInstructions']?.toString(),
      isVerified: json['isVerified'] is bool ? json['isVerified'] as bool : null,
      verificationStatus: json['verificationStatus']?.toString(),
      ocrJobId: json['ocrJobId']?.toString(),
      ocrStatus: json['ocrStatus']?.toString(),
      ocrText: json['ocrText']?.toString(),
      ocrConfidence: (json['ocrConfidence'] as num?)?.toDouble(),
      ocrDocumentType: json['ocrDocumentType']?.toString(),
      ocrExtractedFields: parsedOcrFields,
      status: json['status']?.toString() ?? 'ACTIVE',
      recordedAt: json['recordedAt']?.toString() ?? json['recordDate']?.toString(),
      createdAt: json['createdAt']?.toString(),
      attachments: parsedAttachments,
      addenda: parsedAddenda,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'patientProfileId': patientProfileId,
      if (familyMemberId != null) 'familyMemberId': familyMemberId,
      if (clinicalSubjectType != null) 'clinicalSubjectType': clinicalSubjectType,
      if (clinicalSubjectId != null) 'clinicalSubjectId': clinicalSubjectId,
      if (bookingAccountId != null) 'bookingAccountId': bookingAccountId,
      if (doctorProfileId != null) 'doctorProfileId': doctorProfileId,
      if (facilityId != null) 'facilityId': facilityId,
      'recordType': recordType,
      'title': title,
      if (description != null) 'description': description,
      if (diagnosis != null) 'diagnosis': diagnosis,
      if (icd10Code != null) 'icd10Code': icd10Code,
      if (notes != null) 'notes': notes,
      'status': status,
      if (recordedAt != null) 'recordedAt': recordedAt,
    };
  }
}

class AttachmentModel {
  final String id;
  final String? medicalRecordId;
  final String fileName;
  final String? originalName;
  final String fileType;
  final int fileSize;
  final String s3Key;
  final String? downloadUrl;
  final String? uploadedAt;
  final String? ocrJobId;
  final String? ocrStatus;
  final String? ocrText;
  final double? ocrConfidence;
  final String? ocrDocumentType;
  final List<OcrExtractedField> ocrExtractedFields;

  AttachmentModel({
    required this.id,
    this.medicalRecordId,
    required this.fileName,
    this.originalName,
    required this.fileType,
    required this.fileSize,
    required this.s3Key,
    this.downloadUrl,
    this.uploadedAt,
    this.ocrJobId,
    this.ocrStatus,
    this.ocrText,
    this.ocrConfidence,
    this.ocrDocumentType,
    this.ocrExtractedFields = const [],
  });

  factory AttachmentModel.fromJson(Map<String, dynamic> json) {
    final fields = (json['ocrExtractedFields'] as List<dynamic>?)
            ?.whereType<Map<String, dynamic>>()
            .map((e) => OcrExtractedField.fromJson(e))
            .toList() ??
        [];
    return AttachmentModel(
      id: json['id']?.toString() ?? '',
      medicalRecordId: json['medicalRecordId']?.toString(),
      fileName: json['fileName']?.toString() ?? 'attachment',
      originalName: json['originalName']?.toString(),
      fileType: json['fileType']?.toString() ?? json['mimeType']?.toString() ?? 'application/octet-stream',
      fileSize: (json['fileSize'] as num?)?.toInt() ?? 0,
      s3Key: json['s3Key']?.toString() ?? json['storageKey']?.toString() ?? json['url']?.toString() ?? '',
      downloadUrl: json['downloadUrl']?.toString() ?? json['url']?.toString() ?? json['storageUrl']?.toString(),
      uploadedAt: json['uploadedAt']?.toString() ?? json['createdAt']?.toString(),
      ocrJobId: json['ocrJobId']?.toString(),
      ocrStatus: json['ocrStatus']?.toString(),
      ocrText: json['ocrText']?.toString(),
      ocrConfidence: (json['ocrConfidence'] as num?)?.toDouble(),
      ocrDocumentType: json['ocrDocumentType']?.toString(),
      ocrExtractedFields: fields,
    );
  }
}

class MedicalRecordAddendumModel {
  final String id;
  final String medicalRecordId;
  final String authorDoctorId;
  final String note;
  final String reason;
  final String createdAt;

  MedicalRecordAddendumModel({
    required this.id,
    required this.medicalRecordId,
    required this.authorDoctorId,
    required this.note,
    required this.reason,
    required this.createdAt,
  });

  factory MedicalRecordAddendumModel.fromJson(Map<String, dynamic> json) {
    return MedicalRecordAddendumModel(
      id: json['id']?.toString() ?? '',
      medicalRecordId: json['medicalRecordId']?.toString() ?? '',
      authorDoctorId: json['authorDoctorId']?.toString() ?? '',
      note: json['note']?.toString() ?? '',
      reason: json['reason']?.toString() ?? '',
      createdAt: json['createdAt']?.toString() ?? '',
    );
  }
}

// ==========================================
// 13. PHASE 3 SPECIALIZED MODELS (DENTAL, VISION, LAB, RX, CHAT, SHARE)
// ==========================================

class DentalRecordModel {
  final String id;
  final String patientId;
  final String toothNumber; // FDI 11-48
  final String surface; // M, D, O, B, L
  final String procedureCode; // CDT D0120 etc.
  final String procedureName;
  final String diagnosis;
  final String status;
  final String? date;
  final String? notes;

  DentalRecordModel({
    required this.id,
    required this.patientId,
    required this.toothNumber,
    required this.surface,
    required this.procedureCode,
    required this.procedureName,
    required this.diagnosis,
    required this.status,
    this.date,
    this.notes,
  });

  factory DentalRecordModel.fromJson(Map<String, dynamic> json) {
    return DentalRecordModel(
      id: json['id']?.toString() ?? '',
      patientId: json['patientId']?.toString() ?? '',
      toothNumber: json['toothNumber']?.toString() ?? '',
      surface: json['surface']?.toString() ?? '',
      procedureCode: json['procedureCode']?.toString() ?? '',
      procedureName: json['procedureName']?.toString() ?? '',
      diagnosis: json['diagnosis']?.toString() ?? '',
      status: json['status']?.toString() ?? 'COMPLETED',
      date: json['date']?.toString(),
      notes: json['notes']?.toString(),
    );
  }
}

class VisionRecordModel {
  final String id;
  final String patientId;
  final String date;
  // Right Eye (OD)
  final double odSphere;
  final double odCylinder;
  final int odAxis;
  final String odVcu;
  // Left Eye (OS)
  final double osSphere;
  final double osCylinder;
  final int osAxis;
  final String osVcu;
  final double? intraocularPressure;
  final String? notes;

  VisionRecordModel({
    required this.id,
    required this.patientId,
    required this.date,
    required this.odSphere,
    required this.odCylinder,
    required this.odAxis,
    required this.odVcu,
    required this.osSphere,
    required this.osCylinder,
    required this.osAxis,
    required this.osVcu,
    this.intraocularPressure,
    this.notes,
  });

  factory VisionRecordModel.fromJson(Map<String, dynamic> json) {
    return VisionRecordModel(
      id: json['id']?.toString() ?? '',
      patientId: json['patientId']?.toString() ?? '',
      date: json['date']?.toString() ?? '',
      odSphere: (json['odSphere'] as num?)?.toDouble() ?? 0.0,
      odCylinder: (json['odCylinder'] as num?)?.toDouble() ?? 0.0,
      odAxis: (json['odAxis'] as num?)?.toInt() ?? 0,
      odVcu: json['odVcu']?.toString() ?? '20/20',
      osSphere: (json['osSphere'] as num?)?.toDouble() ?? 0.0,
      osCylinder: (json['osCylinder'] as num?)?.toDouble() ?? 0.0,
      osAxis: (json['osAxis'] as num?)?.toInt() ?? 0,
      osVcu: json['osVcu']?.toString() ?? '20/20',
      intraocularPressure: (json['intraocularPressure'] as num?)?.toDouble(),
      notes: json['notes']?.toString(),
    );
  }
}

class LaboratoryReportModel {
  final String id;
  final String patientId;
  final String testName;
  final String panelName;
  final String status; // NORMAL, ABNORMAL, CRITICAL
  final String value;
  final String unit;
  final String referenceRange;
  final String date;
  final String? labName;

  LaboratoryReportModel({
    required this.id,
    required this.patientId,
    required this.testName,
    required this.panelName,
    required this.status,
    required this.value,
    required this.unit,
    required this.referenceRange,
    required this.date,
    this.labName,
  });

  factory LaboratoryReportModel.fromJson(Map<String, dynamic> json) {
    return LaboratoryReportModel(
      id: json['id']?.toString() ?? '',
      patientId: json['patientId']?.toString() ?? '',
      testName: json['testName']?.toString() ?? '',
      panelName: json['panelName']?.toString() ?? '',
      status: json['status']?.toString() ?? 'NORMAL',
      value: json['value']?.toString() ?? '',
      unit: json['unit']?.toString() ?? '',
      referenceRange: json['referenceRange']?.toString() ?? '',
      date: json['date']?.toString() ?? '',
      labName: json['labName']?.toString(),
    );
  }
}

class PrescriptionSubmissionModel {
  final String patientProfileId;
  final String? appointmentId;
  final String? encounterId;
  final String? recipientType;
  final String? familyMemberId;
  final String? clinicalSubjectType;
  final String? clinicalSubjectId;
  final String? bookingAccountId;
  final String? idempotencyKey;
  final String? title;
  final String? diagnosis;
  final String? diagnosisCode;
  final String? facilityName;
  final String? notes;
  final String? status;
  final List<Map<String, dynamic>> items;

  PrescriptionSubmissionModel({
    required this.patientProfileId,
    this.appointmentId,
    this.encounterId,
    this.recipientType,
    this.familyMemberId,
    this.clinicalSubjectType,
    this.clinicalSubjectId,
    this.bookingAccountId,
    this.idempotencyKey,
    this.title,
    this.diagnosis,
    this.diagnosisCode,
    this.facilityName,
    this.notes,
    this.status,
    required this.items,
  });

  Map<String, dynamic> toJson() {
    final effBookingId = (bookingAccountId != null && bookingAccountId!.isNotEmpty)
        ? bookingAccountId!
        : patientProfileId;
    final effSubjectType = clinicalSubjectType ??
        recipientType ??
        ((familyMemberId != null && familyMemberId!.isNotEmpty) ? 'FAMILY_MEMBER' : 'SELF');
    final effSubjectId = clinicalSubjectId ??
        (effSubjectType == 'FAMILY_MEMBER' ? familyMemberId : effBookingId);

    return {
      if (appointmentId != null && appointmentId!.isNotEmpty) 'appointmentId': appointmentId,
      if (encounterId != null && encounterId!.isNotEmpty) 'encounterId': encounterId,
      'recipientType': recipientType ?? effSubjectType,
      if (familyMemberId != null && familyMemberId!.isNotEmpty) 'familyMemberId': familyMemberId,
      'clinicalSubjectType': effSubjectType,
      if (effSubjectId != null && effSubjectId.isNotEmpty) 'clinicalSubjectId': effSubjectId,
      'bookingAccountId': effBookingId,
      if (idempotencyKey != null && idempotencyKey!.isNotEmpty) 'idempotencyKey': idempotencyKey,
      if (title != null && title!.isNotEmpty) 'title': title,
      if (diagnosis != null && diagnosis!.isNotEmpty) 'diagnosis': diagnosis,
      if (diagnosisCode != null && diagnosisCode!.isNotEmpty) 'diagnosisCode': diagnosisCode,
      if (facilityName != null && facilityName!.isNotEmpty) 'facilityName': facilityName,
      if (notes != null && notes!.isNotEmpty) 'notes': notes,
      if (status != null && status!.isNotEmpty) 'status': status,
      'items': items,
    };
  }
}

class DrugInteractionResultModel {
  final String severity; // HIGH, MODERATE, LOW, NONE
  final String medicationA;
  final String medicationB;
  final String description;
  final String clinicalRecommendation;
  final String? source;

  DrugInteractionResultModel({
    required this.severity,
    required this.medicationA,
    required this.medicationB,
    required this.description,
    required this.clinicalRecommendation,
    this.source,
  });

  factory DrugInteractionResultModel.fromJson(Map<String, dynamic> json) {
    return DrugInteractionResultModel(
      severity: json['severity']?.toString() ?? 'LOW',
      medicationA: json['drugA']?.toString() ?? json['medicationA']?.toString() ?? '',
      medicationB: json['drugB']?.toString() ?? json['medicationB']?.toString() ?? '',
      description: json['clinicalDescription']?.toString() ?? json['description']?.toString() ?? '',
      clinicalRecommendation:
          json['recommendation']?.toString() ?? json['clinicalRecommendation']?.toString() ?? '',
      source: json['source']?.toString(),
    );
  }
}

class AllergyAlertModel {
  final String drugName;
  final String allergyMatched;
  final String severity;
  final String reaction;

  AllergyAlertModel({
    required this.drugName,
    required this.allergyMatched,
    required this.severity,
    required this.reaction,
  });

  factory AllergyAlertModel.fromJson(Map<String, dynamic> json) {
    return AllergyAlertModel(
      drugName: json['drugName']?.toString() ?? '',
      allergyMatched: json['allergyMatched']?.toString() ?? json['allergen']?.toString() ?? '',
      severity: json['severity']?.toString() ?? 'MODERATE',
      reaction: json['reaction']?.toString() ?? json['description']?.toString() ?? '',
    );
  }
}

class DuplicateTherapyAlertModel {
  final String drugA;
  final String drugB;
  final String therapeuticClass;
  final String warning;

  DuplicateTherapyAlertModel({
    required this.drugA,
    required this.drugB,
    required this.therapeuticClass,
    required this.warning,
  });

  factory DuplicateTherapyAlertModel.fromJson(Map<String, dynamic> json) {
    return DuplicateTherapyAlertModel(
      drugA: json['drugA']?.toString() ?? json['medicationA']?.toString() ?? '',
      drugB: json['drugB']?.toString() ?? json['medicationB']?.toString() ?? '',
      therapeuticClass: json['therapeuticClass']?.toString() ?? '',
      warning: json['warning']?.toString() ?? json['description']?.toString() ?? '',
    );
  }
}

class DrugInteractionCheckResponse {
  final bool hasConflict;
  final String severity;
  final String screeningStatus;
  final List<String> missingData;
  final String? patientProfileId;
  final String? recipientType;
  final String? familyMemberId;
  final String? clinicalSubjectId;
  final String? allergyHistoryState;
  final String? medicationHistoryState;
  final bool? issuable;
  final List<DrugInteractionResultModel> interactions;
  final List<AllergyAlertModel> allergyAlerts;
  final List<DuplicateTherapyAlertModel> duplicateTherapyAlerts;

  DrugInteractionCheckResponse({
    required this.hasConflict,
    required this.severity,
    this.screeningStatus = 'INCOMPLETE',
    this.missingData = const [],
    this.patientProfileId,
    this.recipientType,
    this.familyMemberId,
    this.clinicalSubjectId,
    this.allergyHistoryState,
    this.medicationHistoryState,
    this.issuable,
    this.interactions = const [],
    this.allergyAlerts = const [],
    this.duplicateTherapyAlerts = const [],
  });

  int get totalAlertsCount =>
      interactions.length + allergyAlerts.length + duplicateTherapyAlerts.length;

  bool get isComplete => (issuable == true) || (screeningStatus == 'COMPLETE' && missingData.isEmpty);

  bool matchesSubject(String bookingId, String type, String? memberId) =>
      bookingId.isNotEmpty && patientProfileId == bookingId && recipientType == type &&
      familyMemberId == memberId && clinicalSubjectId == (memberId ?? bookingId);

  factory DrugInteractionCheckResponse.fromJson(Map<String, dynamic> json) {
    final interactions = json['interactions'] is List
        ? (json['interactions'] as List)
            .whereType<Map>()
            .map((e) => DrugInteractionResultModel.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <DrugInteractionResultModel>[];
    final allergies = json['allergyAlerts'] is List
        ? (json['allergyAlerts'] as List)
            .whereType<Map>()
            .map((e) => AllergyAlertModel.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <AllergyAlertModel>[];
    final duplicates = json['duplicateTherapyAlerts'] is List
        ? (json['duplicateTherapyAlerts'] as List)
            .whereType<Map>()
            .map((e) => DuplicateTherapyAlertModel.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <DuplicateTherapyAlertModel>[];
    final hasAny = interactions.isNotEmpty || allergies.isNotEmpty || duplicates.isNotEmpty;
    final missing = json['missingData'] is List && (json['missingData'] as List).every((v) => v is String)
        ? (json['missingData'] as List).cast<String>().toList()
        : <String>['SCREENING_STATUS_UNAVAILABLE'];
    final complete = json['screeningStatus'] == 'COMPLETE' && missing.isEmpty &&
        json['hasConflict'] is bool && json['interactions'] is List &&
        json['allergyAlerts'] is List && json['duplicateTherapyAlerts'] is List;
    return DrugInteractionCheckResponse(
      hasConflict: json['hasConflict'] == true || hasAny,
      severity: !complete && !hasAny ? 'UNKNOWN' : (json['severity']?.toString() ?? (hasAny ? 'MODERATE' : 'UNKNOWN')),
      screeningStatus: complete ? 'COMPLETE' : 'INCOMPLETE',
      missingData: missing,
      patientProfileId: json['patientProfileId']?.toString(),
      recipientType: json['recipientType']?.toString(),
      familyMemberId: json['familyMemberId']?.toString(),
      clinicalSubjectId: json['clinicalSubjectId']?.toString(),
      allergyHistoryState: json['allergyHistoryState']?.toString(),
      medicationHistoryState: json['medicationHistoryState']?.toString(),
      issuable: json['issuable'] is bool ? json['issuable'] as bool : null,
      interactions: interactions,
      allergyAlerts: allergies,
      duplicateTherapyAlerts: duplicates,
    );
  }
}

class PatientConversationModel {
  final String id;
  final String patientId;
  final String patientName;
  final String lastMessage;
  final String lastMessageTime;
  final int unreadCount;
  final String? subject;
  final String? patientPhotoUrl;

  PatientConversationModel({
    required this.id,
    required this.patientId,
    required this.patientName,
    required this.lastMessage,
    required this.lastMessageTime,
    required this.unreadCount,
    this.subject,
    this.patientPhotoUrl,
  });

  factory PatientConversationModel.fromJson(Map<String, dynamic> json) {
    final rawLast = json['lastMessage'];
    final String parsedLastMessage = rawLast is Map<String, dynamic>
        ? (rawLast['content']?.toString() ?? '')
        : (rawLast?.toString() ?? '');
    return PatientConversationModel(
      id: json['id']?.toString() ?? '',
      patientId: json['patientProfileId']?.toString() ??
          json['patientId']?.toString() ??
          '',
      patientName: json['patientName']?.toString() ?? 'Patient',
      lastMessage: parsedLastMessage,
      lastMessageTime: json['lastMessageAt']?.toString() ??
          json['lastMessageTime']?.toString() ??
          '',
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
      subject: json['subject']?.toString(),
      patientPhotoUrl: json['patientPhotoUrl']?.toString() ??
          (json['patient'] is Map<String, dynamic>
              ? json['patient']['photoUrl']?.toString()
              : null) ??
          json['photoUrl']?.toString() ??
          json['avatarUrl']?.toString(),
    );
  }
}

class DirectMessageModel {
  final String id;
  final String conversationId;
  final String senderId;
  final String senderRole;
  final String text;
  final String timestamp;
  final bool isFromMe;
  final bool isRead;

  DirectMessageModel({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.senderRole,
    required this.text,
    required this.timestamp,
    required this.isFromMe,
    this.isRead = false,
  });

  factory DirectMessageModel.fromJson(Map<String, dynamic> json) {
    final role = json['senderRole']?.toString().toUpperCase() ?? 'PATIENT';
    return DirectMessageModel(
      id: json['id']?.toString() ?? '',
      conversationId: json['conversationId']?.toString() ?? '',
      senderId: json['senderUserId']?.toString() ??
          json['senderId']?.toString() ??
          '',
      senderRole: role,
      text: json['content']?.toString() ?? json['text']?.toString() ?? '',
      timestamp: json['createdAt']?.toString() ??
          json['timestamp']?.toString() ??
          '',
      isFromMe: json['isFromMe'] == true || role == 'DOCTOR',
      isRead: json['isRead'] == true,
    );
  }
}

class RecordShareGrantModel {
  final String id;
  final String medicalRecordId;
  final String recipientDoctorId;
  final String recipientName;
  final String permissions; // READ_ONLY, FULL
  final String expiresAt;
  final String status; // ACTIVE, REVOKED, EXPIRED

  RecordShareGrantModel({
    required this.id,
    required this.medicalRecordId,
    required this.recipientDoctorId,
    required this.recipientName,
    required this.permissions,
    required this.expiresAt,
    required this.status,
  });

  factory RecordShareGrantModel.fromJson(Map<String, dynamic> json) {
    return RecordShareGrantModel(
      id: json['id']?.toString() ?? '',
      medicalRecordId: json['medicalRecordId']?.toString() ?? '',
      recipientDoctorId: json['recipientDoctorId']?.toString() ?? '',
      recipientName: json['recipientName']?.toString() ?? 'Doctor',
      permissions: json['permissions']?.toString() ?? 'READ_ONLY',
      expiresAt: json['expiresAt']?.toString() ?? '',
      status: json['status']?.toString() ?? 'ACTIVE',
    );
  }
}

