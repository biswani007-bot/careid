bool _isPrivateOrReservedIpv4(int b0, int b1, int b2, int b3) {
  if (b0 < 0 || b0 > 255 || b1 < 0 || b1 > 255 || b2 < 0 || b2 > 255 || b3 < 0 || b3 > 255) {
    return true;
  }
  return b0 == 0 ||
      b0 == 10 ||
      b0 == 127 ||
      (b0 == 100 && b1 >= 64 && b1 <= 127) || // CGNAT 100.64.0.0/10
      (b0 == 169 && b1 == 254) || // Link-local
      (b0 == 172 && b1 >= 16 && b1 <= 31) || // RFC1918
      (b0 == 192 && b1 == 168) || // RFC1918
      b0 >= 224; // Multicast & reserved
}

bool hasSafeExternalHttpsUrl(String? url) {
  if (url == null) return false;
  final trimmed = url.trim();
  if (trimmed.isEmpty) return false;

  final uri = Uri.tryParse(trimmed);
  if (uri == null) return false;
  if (uri.scheme.toLowerCase() != 'https') return false;
  if (!uri.hasAuthority || uri.host.isEmpty) return false;

  var cleanHost = uri.host.toLowerCase().trim();
  if (cleanHost.startsWith('[') && cleanHost.endsWith(']')) {
    cleanHost = cleanHost.substring(1, cleanHost.length - 1);
  }
  // Normalize trailing DNS root dots (e.g., "localhost." -> "localhost").
  final host = cleanHost.replaceAll(RegExp(r'\.+$'), '');
  if (host.isEmpty) return false;

  if (host == 'localhost' ||
      host.endsWith('.localhost') ||
      host.endsWith('.local')) {
    return false;
  }

  // IPv6 literal checks using 16-byte parsing (handles ::1, ULA, link-local,
  // unspecified, and IPv4-mapped ::ffff:... / IPv4-compatible ::... addresses).
  if (host.contains(':')) {
    List<int> bytes;
    try {
      bytes = Uri.parseIPv6Address(host);
    } on FormatException {
      return false;
    }
    if (bytes.length != 16) return false;

    final isAllZeroPrefix12 = bytes.take(12).every((b) => b == 0);
    if (isAllZeroPrefix12) {
      // Covers :: (0.0.0.0), ::1 (0.0.0.1), and IPv4-compatible IPv6 ::w.x.y.z
      if ((bytes[12] == 0 && bytes[13] == 0 && bytes[14] == 0 && bytes[15] <= 1) ||
          _isPrivateOrReservedIpv4(bytes[12], bytes[13], bytes[14], bytes[15])) {
        return false;
      }
    }

    // IPv4-mapped IPv6 ::ffff:0:0/96
    final isIpv4Mapped = bytes.take(10).every((b) => b == 0) &&
        bytes[10] == 0xff &&
        bytes[11] == 0xff;
    if (isIpv4Mapped) {
      if (_isPrivateOrReservedIpv4(bytes[12], bytes[13], bytes[14], bytes[15])) {
        return false;
      }
    }

    // ULA fc00::/7, link-local fe80::/10, multicast ff00::/8
    if ((bytes[0] & 0xfe) == 0xfc ||
        (bytes[0] == 0xfe && (bytes[1] & 0xc0) == 0x80) ||
        bytes[0] == 0xff) {
      return false;
    }
    return true;
  }

  // Require a multi-label domain/IPv4 (rejects bare intranet hostnames,
  // single-integer IPv4 like 2130706433, and single-token hex like 0x7f000001).
  if (!host.contains('.')) {
    return false;
  }

  final labels = host.split('.');
  if (labels.any((l) => l.isEmpty)) {
    return false;
  }

  // If all labels are numeric/hex/octal tokens (e.g., "127.1", "0177.0.0.1",
  // "0x7f.0.0.1", "100.64.0.1", "172.32.0.1"), require strict 4-octet
  // decimal IPv4 without leading zeros and reject private/CGNAT/loopback ranges.
  final numericOrHexLabel = RegExp(r'^(?:\d+|0x[0-9a-f]+)$');
  if (labels.every(numericOrHexLabel.hasMatch)) {
    if (labels.length != 4) return false;
    final strictDecimalOctet = RegExp(r'^(?:0|[1-9]\d{0,2})$');
    if (!labels.every(strictDecimalOctet.hasMatch)) return false;
    final o0 = int.parse(labels[0]);
    final o1 = int.parse(labels[1]);
    final o2 = int.parse(labels[2]);
    final o3 = int.parse(labels[3]);
    if (_isPrivateOrReservedIpv4(o0, o1, o2, o3)) {
      return false;
    }
  }

  return true;
}

String? _nonEmptyString(dynamic value) {
  if (value == null) return null;
  final s = value.toString().trim();
  return s.isEmpty ? null : s;
}

DateTime? _parseUtcDateTime(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value.toUtc();
  final s = value.toString().trim();
  if (s.isEmpty) return null;
  return DateTime.tryParse(s)?.toUtc();
}

int? _parseInt(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString().trim());
}

double? _parseDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString().trim());
}

String _formatMoneyStatic(double amount, String currency) {
  final c = currency.trim().toUpperCase();
  final formatted = amount.toStringAsFixed(2);
  if (c == 'USD' || c.isEmpty) return '\$$formatted';
  return '$c $formatted';
}

String _formatDisplayTime12h(String? rawTime) {
  if (rawTime == null) return '';
  final trimmed = rawTime.trim();
  if (trimmed.isEmpty) return '';
  final match24 = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2})?$').firstMatch(trimmed);
  if (match24 != null) {
    final h = int.tryParse(match24.group(1)!) ?? 0;
    final m = match24.group(2)!;
    if (h >= 0 && h <= 23) {
      final period = h >= 12 ? 'PM' : 'AM';
      final h12 = h == 0 ? 12 : (h > 12 ? h - 12 : h);
      return '${h12.toString().padLeft(2, '0')}:$m $period';
    }
  }
  return trimmed;
}

class FacilityInfo {
  final String? id;
  final String name;
  final String? facilityType;
  final String? streetAddress;
  final String? city;
  final String? state;
  final String? country;
  final String? pinCode;
  final String? formattedAddress;
  final String? phone;
  final String? emergencyPhone;
  final String? timezone;
  final double? latitude;
  final double? longitude;
  final int? earlyCheckInMinutes;

  const FacilityInfo({
    this.id,
    this.name = '',
    this.facilityType,
    this.streetAddress,
    this.city,
    this.state,
    this.country,
    this.pinCode,
    this.formattedAddress,
    this.phone,
    this.emergencyPhone,
    this.timezone,
    this.latitude,
    this.longitude,
    this.earlyCheckInMinutes,
  });

  String get displayAddress {
    final explicit = formattedAddress?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final parts = [
      streetAddress,
      city,
      state,
      pinCode,
      country,
    ].map((e) => e?.trim() ?? '').where((e) => e.isNotEmpty).toList();
    return parts.join(', ');
  }

  String? get callablePhone {
    final p = phone?.trim();
    if (p != null && p.isNotEmpty) return p;
    final e = emergencyPhone?.trim();
    if (e != null && e.isNotEmpty) return e;
    return null;
  }

  factory FacilityInfo.fromJson(Map<String, dynamic> json) {
    return FacilityInfo(
      id: _nonEmptyString(json['id']),
      name: _nonEmptyString(json['name']) ?? '',
      facilityType: _nonEmptyString(json['facilityType']),
      streetAddress:
          _nonEmptyString(json['streetAddress']) ?? _nonEmptyString(json['address']),
      city: _nonEmptyString(json['city']),
      state: _nonEmptyString(json['state']),
      country: _nonEmptyString(json['country']),
      pinCode:
          _nonEmptyString(json['pinCode']) ?? _nonEmptyString(json['postalCode']),
      formattedAddress: _nonEmptyString(json['formattedAddress']),
      phone: _nonEmptyString(json['phone']),
      emergencyPhone: _nonEmptyString(json['emergencyPhone']),
      timezone: _nonEmptyString(json['timezone']),
      latitude: _parseDouble(json['latitude']),
      longitude: _parseDouble(json['longitude']),
      earlyCheckInMinutes: _parseInt(json['earlyCheckInMinutes']),
    );
  }
}

class PetSummary {
  final String id;
  final String? ownerUserId;
  final String name;
  final String species;
  final String? breed;
  final String? age;
  final String? dob;
  final String? gender;
  final double? weight;
  final String? microchipId;

  const PetSummary({
    required this.id,
    this.ownerUserId,
    required this.name,
    required this.species,
    this.breed,
    this.age,
    this.dob,
    this.gender,
    this.weight,
    this.microchipId,
  });

  factory PetSummary.fromJson(Map<String, dynamic> json) {
    return PetSummary(
      id: _nonEmptyString(json['id']) ?? '',
      ownerUserId: _nonEmptyString(json['ownerUserId']),
      name: _nonEmptyString(json['name']) ?? '',
      species: _nonEmptyString(json['species']) ?? '',
      breed: _nonEmptyString(json['breed']),
      age: _nonEmptyString(json['age']),
      dob: _nonEmptyString(json['dob']) ?? _nonEmptyString(json['dateOfBirth']),
      gender: _nonEmptyString(json['gender']),
      weight: _parseDouble(json['weight']),
      microchipId: _nonEmptyString(json['microchipId']),
    );
  }

  factory PetSummary.fromMap(Map<String, dynamic> map) => PetSummary.fromJson(map);

  Map<String, dynamic> toLegacyPetMap() {
    return <String, dynamic>{
      'id': id,
      if (ownerUserId != null) 'ownerUserId': ownerUserId,
      'name': name,
      'species': species,
      if (breed != null) 'breed': breed,
      if (age != null) 'age': age,
      if (dob != null) 'dob': dob,
      if (gender != null) 'gender': gender,
      if (weight != null) 'weight': weight,
      if (microchipId != null) 'microchipId': microchipId,
    };
  }
}

class AppointmentQrPass {
  final String? passId;
  final String? token;
  final String? tokenPreview;
  final String? verificationUrl;
  final String status;
  final DateTime? expiresAt;
  final DateTime? issuedAt;
  final bool isExternalHttpsApproved;

  const AppointmentQrPass({
    this.passId,
    this.token,
    this.tokenPreview,
    this.verificationUrl,
    this.status = 'ACTIVE',
    this.expiresAt,
    this.issuedAt,
    this.isExternalHttpsApproved = false,
  });

  bool get isSafeExternalHttpsUrl => hasSafeExternalHttpsUrl(verificationUrl);

  String? get scannableData {
    if (isExternalHttpsApproved && isSafeExternalHttpsUrl) {
      return verificationUrl!.trim();
    }
    final t = token?.trim();
    if (t != null && t.isNotEmpty) {
      return t;
    }
    return null;
  }

  factory AppointmentQrPass.fromJson(Map<String, dynamic> json) {
    return AppointmentQrPass(
      passId: _nonEmptyString(json['passId']) ?? _nonEmptyString(json['id']),
      token: _nonEmptyString(json['token']),
      tokenPreview: _nonEmptyString(json['tokenPreview']),
      verificationUrl: _nonEmptyString(json['verificationUrl']),
      status: _nonEmptyString(json['status'])?.toUpperCase() ?? 'ACTIVE',
      expiresAt: _parseUtcDateTime(json['expiresAt']),
      issuedAt: _parseUtcDateTime(json['issuedAt']) ?? _parseUtcDateTime(json['createdAt']),
      isExternalHttpsApproved: json['isExternalHttpsApproved'] == true,
    );
  }
}

class AppointmentEligibility {
  final bool canCancel;
  final bool canReschedule;
  final int? minNoticeHoursCancel;
  final int? minNoticeHoursReschedule;
  final int? maxReschedulesAllowed;
  final int rescheduleCount;
  final String? cancelDisabledReason;
  final String? rescheduleDisabledReason;

  const AppointmentEligibility({
    this.canCancel = true,
    this.canReschedule = true,
    this.minNoticeHoursCancel,
    this.minNoticeHoursReschedule,
    this.maxReschedulesAllowed,
    this.rescheduleCount = 0,
    this.cancelDisabledReason,
    this.rescheduleDisabledReason,
  });

  factory AppointmentEligibility.fromJson(Map<String, dynamic> json) {
    return AppointmentEligibility(
      canCancel: json['canCancel'] != false,
      canReschedule: json['canReschedule'] != false,
      minNoticeHoursCancel: _parseInt(json['minNoticeHoursCancel']),
      minNoticeHoursReschedule: _parseInt(json['minNoticeHoursReschedule']),
      maxReschedulesAllowed: _parseInt(json['maxReschedulesAllowed']),
      rescheduleCount: _parseInt(json['rescheduleCount']) ?? 0,
      cancelDisabledReason: _nonEmptyString(json['cancelDisabledReason']),
      rescheduleDisabledReason: _nonEmptyString(json['rescheduleDisabledReason']),
    );
  }
}

class AttachedAppointmentRecord {
  final String id;
  final String title;
  final String? recordType;
  final String? date;
  final String? summary;

  const AttachedAppointmentRecord({
    required this.id,
    required this.title,
    this.recordType,
    this.date,
    this.summary,
  });

  factory AttachedAppointmentRecord.fromJson(Map<String, dynamic> json) {
    return AttachedAppointmentRecord(
      id: _nonEmptyString(json['id']) ?? '',
      title: _nonEmptyString(json['title']) ?? _nonEmptyString(json['name']) ?? '',
      recordType:
          _nonEmptyString(json['recordType']) ?? _nonEmptyString(json['category']),
      date: _nonEmptyString(json['date']) ?? _nonEmptyString(json['dateLabel']),
      summary: _nonEmptyString(json['summary']),
    );
  }
}

class AppointmentVerificationResult {
  final bool valid;
  final String state;
  final String? appointmentNumber;
  final String? appointmentStatus;
  final bool requiresAuthentication;
  final bool canCheckIn;
  final DateTime? checkedInAt;
  final String? message;
  final PatientAppointment? appointment;

  const AppointmentVerificationResult({
    required this.valid,
    required this.state,
    this.appointmentNumber,
    this.appointmentStatus,
    this.requiresAuthentication = false,
    this.canCheckIn = false,
    this.checkedInAt,
    this.message,
    this.appointment,
  });

  factory AppointmentVerificationResult.fromJson(Map<String, dynamic> json) {
    PatientAppointment? apt;
    if (json['appointment'] is Map) {
      apt = PatientAppointment.fromBackendJson(
        Map<String, dynamic>.from(json['appointment'] as Map),
      );
    }
    return AppointmentVerificationResult(
      valid: json['valid'] == true,
      state: _nonEmptyString(json['state'])?.toUpperCase() ??
          (json['valid'] == true ? 'VALID' : 'INVALID'),
      appointmentNumber: _nonEmptyString(json['appointmentNumber']),
      appointmentStatus: _nonEmptyString(json['appointmentStatus']),
      requiresAuthentication: json['requiresAuthentication'] == true,
      canCheckIn: json['canCheckIn'] == true,
      checkedInAt: _parseUtcDateTime(json['checkedInAt']),
      message: _nonEmptyString(json['message']),
      appointment: apt,
    );
  }
}

class Doctor {
  final String id;
  final String name;
  final String specialty;
  final String category; // 'All', 'Medical', 'Dental', 'Vision', 'General Medicine', 'Veterinary'
  final String clinicalPracticeType; // 'HUMAN_HEALTHCARE' | 'VETERINARY_MEDICINE'
  final String clinic;
  final String address;
  final double? rating;
  final int reviewsCount;
  final int yearsExperience;
  final String patientsCount;
  final String successRate;
  final bool isVerified;
  final bool isPrimary;
  final String avatarAsset;
  final String bio;
  final List<String> education;
  final List<String> languages;
  final List<String> acceptedInsurances;
  final String copayAmount;
  final String? registrationNumber;
  final String? phone;
  final String? profilePhotoUrl;
  final String? facilityId;
  final FacilityInfo? facilityInfo;

  bool get isVeterinary =>
      clinicalPracticeType.toUpperCase().contains('VETERINARY') ||
      category == 'Veterinary' ||
      specialty.toLowerCase().contains('veterin') ||
      specialty.toLowerCase().contains('dvm');

  const Doctor({
    required this.id,
    required this.name,
    required this.specialty,
    required this.category,
    this.clinicalPracticeType = 'HUMAN_HEALTHCARE',
    required this.clinic,
    required this.address,
    this.rating,
    this.reviewsCount = 0,
    this.yearsExperience = 0,
    this.patientsCount = '',
    this.successRate = '',
    this.isVerified = true,
    this.isPrimary = false,
    required this.avatarAsset,
    required this.bio,
    this.education = const [],
    this.languages = const ['English'],
    this.acceptedInsurances = const [],
    this.copayAmount = '',
    this.registrationNumber,
    this.phone,
    this.profilePhotoUrl,
    this.facilityId,
    this.facilityInfo,
  });

  factory Doctor.fromJson(
    Map<String, dynamic> json, {
    FacilityInfo? fallbackFacility,
    String? fallbackPracticeType,
  }) {
    final firstName = _nonEmptyString(json['firstName']) ?? '';
    final lastName = _nonEmptyString(json['lastName']) ?? '';
    final combined = '$firstName $lastName'.trim();
    final name = _nonEmptyString(json['fullName']) ??
        _nonEmptyString(json['name']) ??
        (combined.isNotEmpty ? combined : 'Provider');

    final specialty = _nonEmptyString(json['primarySpecialization']) ??
        _nonEmptyString(json['specialization']) ??
        _nonEmptyString(json['specialty']) ??
        _nonEmptyString(json['department']) ??
        '';

    final rawPracticeType = _nonEmptyString(json['clinicalPracticeType']) ??
        fallbackPracticeType ??
        '';
    final isVet = rawPracticeType.toUpperCase().contains('VETERINARY') ||
        specialty.toLowerCase().contains('veterin') ||
        specialty.toLowerCase().contains('dvm');
    final practiceType = rawPracticeType.isNotEmpty
        ? rawPracticeType.toUpperCase()
        : (isVet ? 'VETERINARY_MEDICINE' : 'HUMAN_HEALTHCARE');

    String category = 'Medical';
    if (practiceType.contains('VETERINARY')) {
      category = 'Veterinary';
    } else if (specialty.toLowerCase().contains('dent')) {
      category = 'Dental';
    } else if (specialty.toLowerCase().contains('opt') ||
        specialty.toLowerCase().contains('vision') ||
        specialty.toLowerCase().contains('eye')) {
      category = 'Vision';
    }

    FacilityInfo? facilityInfo = fallbackFacility;
    if (json['facility'] is Map) {
      facilityInfo =
          FacilityInfo.fromJson(Map<String, dynamic>.from(json['facility'] as Map));
    }

    final clinic = facilityInfo?.name.isNotEmpty == true
        ? facilityInfo!.name
        : (_nonEmptyString(json['hospital']) ??
            _nonEmptyString(json['facilityName']) ??
            '');
    final address = _nonEmptyString(json['officeAddress']) ??
        (facilityInfo?.displayAddress.isNotEmpty == true
            ? facilityInfo!.displayAddress
            : (_nonEmptyString(json['address']) ?? ''));

    final photoUrl = _nonEmptyString(json['profilePhotoUrl']) ?? '';
    final bio = _nonEmptyString(json['biography']) ??
        _nonEmptyString(json['professionalSummary']) ??
        '';
    final educations = (json['qualifications'] is List)
        ? (json['qualifications'] as List)
            .map((q) {
              if (q is Map) {
                final deg = _nonEmptyString(q['degreeName']) ?? '';
                final inst = _nonEmptyString(q['instituteName']) ?? '';
                return [deg, inst].where((s) => s.isNotEmpty).join(' - ');
              }
              return q.toString().trim();
            })
            .where((s) => s.isNotEmpty)
            .toList()
        : const <String>[];
    final languages = (json['languagesSpoken'] is List)
        ? (json['languagesSpoken'] as List)
            .map((l) => l.toString().trim())
            .where((s) => s.isNotEmpty)
            .toList()
        : const <String>['English'];

    return Doctor(
      id: _nonEmptyString(json['id']) ?? '',
      name: name,
      specialty: specialty,
      category: category,
      clinicalPracticeType: practiceType,
      clinic: clinic,
      address: address,
      rating: _parseDouble(json['rating']),
      reviewsCount: _parseInt(json['reviewsCount']) ?? 0,
      yearsExperience: _parseInt(json['yearsOfExperience']) ??
          _parseInt(json['experienceYears']) ??
          0,
      patientsCount: '',
      successRate: '',
      isVerified: json['verificationStatus'] == null ||
          json['verificationStatus'].toString().toUpperCase() == 'VERIFIED',
      isPrimary: json['isPrimary'] == true,
      avatarAsset: photoUrl,
      bio: bio,
      education: educations,
      languages: languages,
      acceptedInsurances: const [],
      copayAmount: '',
      registrationNumber: _nonEmptyString(json['licenseNumber']) ??
          _nonEmptyString(json['registrationNumber']),
      phone: _nonEmptyString(json['phone']),
      profilePhotoUrl: photoUrl.isNotEmpty ? photoUrl : null,
      facilityId: facilityInfo?.id ?? _nonEmptyString(json['facilityId']),
      facilityInfo: facilityInfo,
    );
  }
}

class ConsultationOption {
  final String id;
  final String title;
  final String description;
  final String duration;
  final String price;
  final String iconSvg;
  final int durationMinutes;
  final double priceAmount;
  final String currency;
  final String consultationType;
  final String? facilityId;
  final String? facilityName;

  const ConsultationOption({
    required this.id,
    required this.title,
    required this.description,
    required this.duration,
    required this.price,
    required this.iconSvg,
    this.durationMinutes = 30,
    this.priceAmount = 0.0,
    this.currency = 'USD',
    this.consultationType = 'IN_PERSON',
    this.facilityId,
    this.facilityName,
  });
}

class AvailableSlot {
  final String id;
  final String scheduleId;
  final String slotDate; // YYYY-MM-DD
  final String startTime; // HH:mm
  final String endTime; // HH:mm
  final int durationMinutes;
  final String timezone;
  final String? facilityId;
  final String? startAtUtc;
  final String? endAtUtc;
  final String slotMode;
  final int maxCapacity;
  final int bookedCount;
  final int remainingCapacity;
  final int delayMinutes;
  final String queueStatus;

  const AvailableSlot({
    required this.id,
    required this.scheduleId,
    required this.slotDate,
    required this.startTime,
    required this.endTime,
    required this.durationMinutes,
    this.timezone = 'UTC',
    this.facilityId,
    this.startAtUtc,
    this.endAtUtc,
    this.slotMode = 'FIXED_SLOT',
    this.maxCapacity = 1,
    this.bookedCount = 0,
    this.remainingCapacity = 1,
    this.delayMinutes = 0,
    this.queueStatus = 'NOT_STARTED',
  });

  bool get isConsultationWindow => slotMode == 'CONSULTATION_WINDOW';
}

class DoctorAvailabilityResult {
  final String doctorProfileId;
  final String timezone;
  final List<String> availableDates;
  final List<AvailableSlot> slots;

  const DoctorAvailabilityResult({
    required this.doctorProfileId,
    required this.timezone,
    required this.availableDates,
    required this.slots,
  });
}

enum AppointmentStatus { upcoming, completed, cancelled }

class PatientAppointment {
  final String id;
  final Doctor doctor;
  final ConsultationOption consultationType;
  final DateTime appointmentDate;
  final String timeSlot;
  final String duration;
  final AppointmentStatus status;
  final String patientName;
  final String careIdNumber;
  final String reasonForVisit;
  final String copay;
  final String insuranceName;
  final int vaultRecordsSynced;
  final String qrPassRef;
  final String? slotId;
  final String? scheduleId;
  final String? timezone;
  final String? consultationServiceId;

  // Enriched backend fields
  final String? appointmentNumber;
  final String? rawStatus;
  final String? clinicalPracticeType;
  final DateTime? startAtUtc;
  final DateTime? endAtUtc;
  final String? appointmentDateStr;
  final String? startTimeStr;
  final String? endTimeStr;
  final int? durationMinutes;
  final double? bookedPrice;
  final String? bookedCurrency;
  final String? bookedServiceName;
  final String? bookedServiceDescription;
  final String? notes;
  final DateTime? checkedInAt;
  final String? cancellationReason;
  final String? patientId;
  final String? patientGender;
  final String? patientPhone;
  final String? patientEmail;
  final String? recipientType;
  final String? familyMemberId;
  final String? familyMemberName;
  final String? familyMemberRelationship;
  final FacilityInfo? facility;
  final PetSummary? pet;
  final String? petId;
  final AppointmentEligibility? eligibility;
  final List<AttachedAppointmentRecord> attachedRecords;
  final AppointmentQrPass? qrPass;
  final bool isHydratedFromBackend;

  const PatientAppointment({
    required this.id,
    required this.doctor,
    required this.consultationType,
    required this.appointmentDate,
    required this.timeSlot,
    this.duration = '',
    required this.status,
    this.patientName = '',
    this.careIdNumber = '',
    required this.reasonForVisit,
    this.copay = '',
    this.insuranceName = '',
    this.vaultRecordsSynced = 0,
    required this.qrPassRef,
    this.slotId,
    this.scheduleId,
    this.timezone,
    this.consultationServiceId,
    this.appointmentNumber,
    this.rawStatus,
    this.clinicalPracticeType,
    this.startAtUtc,
    this.endAtUtc,
    this.appointmentDateStr,
    this.startTimeStr,
    this.endTimeStr,
    this.durationMinutes,
    this.bookedPrice,
    this.bookedCurrency,
    this.bookedServiceName,
    this.bookedServiceDescription,
    this.notes,
    this.checkedInAt,
    this.cancellationReason,
    this.patientId,
    this.patientGender,
    this.patientPhone,
    this.patientEmail,
    this.recipientType,
    this.familyMemberId,
    this.familyMemberName,
    this.familyMemberRelationship,
    this.facility,
    this.pet,
    this.petId,
    this.eligibility,
    this.attachedRecords = const [],
    this.qrPass,
    this.isHydratedFromBackend = false,
  });

  String get patientCareId => careIdNumber;

  bool get isFamilyMember =>
      (recipientType?.toUpperCase() == 'FAMILY_MEMBER') ||
      (familyMemberId != null && familyMemberId!.trim().isNotEmpty);

  /// Clinical subject display name (never substitutes booking account holder for FAMILY_MEMBER).
  String get displaySubjectName {
    if (isVeterinary) {
      final petName = pet?.name.trim() ?? '';
      return petName.isNotEmpty ? petName : 'Pet Patient';
    }
    if (isFamilyMember) {
      final fmName = familyMemberName?.trim() ?? '';
      if (fmName.isNotEmpty) return fmName;
      return 'Family Member';
    }
    return patientName.trim().isNotEmpty ? patientName.trim() : 'Patient';
  }

  /// Clinical subject identifier (never borrows booking account's CareID for FAMILY_MEMBER).
  String get displaySubjectIdentifier {
    if (isFamilyMember) {
      final fmId = familyMemberId?.trim() ?? '';
      if (fmId.isNotEmpty) {
        final shortId = fmId.length > 8 ? fmId.substring(0, 8).toUpperCase() : fmId.toUpperCase();
        return 'FM-$shortId';
      }
      return '';
    }
    return careIdNumber;
  }

  bool get isVeterinary =>
      (clinicalPracticeType?.toUpperCase() == 'VETERINARY_MEDICINE') ||
      (clinicalPracticeType?.toUpperCase().contains('VETERINARY') ?? false) ||
      pet != null ||
      (petId != null && petId!.isNotEmpty) ||
      doctor.isVeterinary;

  String get displayReference {
    final numStr = appointmentNumber?.trim();
    if (numStr != null && numStr.isNotEmpty) return numStr;
    final ref = qrPassRef.trim();
    if (ref.isNotEmpty && !ref.startsWith('KP-')) return ref;
    return id;
  }

  String get effectiveStatusLabel {
    switch (rawStatus?.toUpperCase()) {
      case 'SCHEDULED':
        return 'Scheduled';
      case 'CONFIRMED':
        return 'Confirmed';
      case 'IN_PROGRESS':
        return 'In Progress';
      case 'COMPLETED':
        return 'Completed';
      case 'CANCELLED':
        return 'Cancelled';
      case 'RESCHEDULED':
        return 'Rescheduled';
      case 'NO_SHOW':
        return 'No Show';
      default:
        switch (status) {
          case AppointmentStatus.upcoming:
            return 'Upcoming';
          case AppointmentStatus.completed:
            return 'Completed';
          case AppointmentStatus.cancelled:
            return 'Cancelled';
        }
    }
  }

  String get effectiveTimezone {
    final tz = timezone?.trim();
    if (tz != null && tz.isNotEmpty) return tz;
    final facTz = facility?.timezone?.trim();
    if (facTz != null && facTz.isNotEmpty) return facTz;
    return 'UTC';
  }

  int get effectiveDurationMinutes {
    if (durationMinutes != null && durationMinutes! > 0) return durationMinutes!;
    if (consultationType.durationMinutes > 0) return consultationType.durationMinutes;
    return 30;
  }

  static AppointmentStatus mapBackendStatus(String? raw) {
    final upper = raw?.trim().toUpperCase() ?? '';
    switch (upper) {
      case 'COMPLETED':
        return AppointmentStatus.completed;
      case 'CANCELLED':
      case 'NO_SHOW':
        return AppointmentStatus.cancelled;
      case 'SCHEDULED':
      case 'CONFIRMED':
      case 'IN_PROGRESS':
      case 'RESCHEDULED':
        return AppointmentStatus.upcoming;
      default:
        if (upper.contains('COMPLET')) return AppointmentStatus.completed;
        if (upper.contains('CANCEL') || upper.contains('NO_SHOW')) {
          return AppointmentStatus.cancelled;
        }
        return AppointmentStatus.upcoming;
    }
  }

  factory PatientAppointment.fromJson(Map<String, dynamic> json) =>
      PatientAppointment.fromBackendJson(json);

  factory PatientAppointment.fromBackendJson(Map<String, dynamic> json) {
    final id = _nonEmptyString(json['id']) ?? '';
    final appointmentNumber = _nonEmptyString(json['appointmentNumber']);
    final rawStatus = _nonEmptyString(json['status'])?.toUpperCase();
    final mappedStatus = mapBackendStatus(rawStatus);

    final facility = json['facility'] is Map
        ? FacilityInfo.fromJson(Map<String, dynamic>.from(json['facility'] as Map))
        : null;

    final pet = json['pet'] is Map
        ? PetSummary.fromJson(Map<String, dynamic>.from(json['pet'] as Map))
        : null;
    final petId = _nonEmptyString(json['petId']) ??
        (pet != null && pet.id.isNotEmpty ? pet.id : null);

    String? practiceType = _nonEmptyString(json['clinicalPracticeType'])?.toUpperCase();

    final Doctor doctor;
    if (json['doctor'] is Map) {
      final docMap = Map<String, dynamic>.from(json['doctor'] as Map);
      if (practiceType == null &&
          (pet != null || (petId != null && petId.isNotEmpty))) {
        practiceType = 'VETERINARY_MEDICINE';
      }
      doctor = Doctor.fromJson(
        docMap,
        fallbackFacility: facility,
        fallbackPracticeType: practiceType,
      );
      practiceType ??= doctor.clinicalPracticeType;
    } else {
      final fallbackName = _nonEmptyString(json['doctorName']) ??
          _nonEmptyString(json['doctor']) ??
          'Provider';
      final isVet = (practiceType?.contains('VETERINARY') ?? false) || pet != null || petId != null;
      practiceType ??= isVet ? 'VETERINARY_MEDICINE' : 'HUMAN_HEALTHCARE';
      doctor = Doctor(
        id: _nonEmptyString(json['doctorProfileId']) ?? '',
        name: fallbackName,
        specialty: '',
        category: isVet ? 'Veterinary' : 'Medical',
        clinicalPracticeType: practiceType,
        clinic: facility?.name ?? '',
        address: facility?.displayAddress ?? '',
        avatarAsset: '',
        bio: '',
        facilityId: facility?.id ?? _nonEmptyString(json['facilityId']),
        facilityInfo: facility,
      );
    }

    if (practiceType.isEmpty &&
        (pet != null || petId != null || doctor.isVeterinary)) {
      practiceType = 'VETERINARY_MEDICINE';
    }

    final startAtUtc = _parseUtcDateTime(json['startAtUtc']);
    final endAtUtc = _parseUtcDateTime(json['endAtUtc']);

    final rawDateStr = _nonEmptyString(json['appointmentDate']) ?? _nonEmptyString(json['date']);
    String? appointmentDateStr;
    if (rawDateStr != null) {
      final datePrefix = RegExp(r'^(\d{4}-\d{2}-\d{2})').firstMatch(rawDateStr);
      appointmentDateStr = datePrefix != null ? datePrefix.group(1)! : rawDateStr;
    } else if (startAtUtc != null) {
      appointmentDateStr =
          '${startAtUtc.year.toString().padLeft(4, '0')}-${startAtUtc.month.toString().padLeft(2, '0')}-${startAtUtc.day.toString().padLeft(2, '0')}';
    }

    DateTime appointmentDate;
    if (appointmentDateStr != null) {
      final dateOnlyMatch =
          RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(appointmentDateStr);
      if (dateOnlyMatch != null) {
        appointmentDate = DateTime(
          int.parse(dateOnlyMatch.group(1)!),
          int.parse(dateOnlyMatch.group(2)!),
          int.parse(dateOnlyMatch.group(3)!),
        );
      } else {
        appointmentDate = DateTime.tryParse(appointmentDateStr) ??
            (startAtUtc != null
                ? DateTime(startAtUtc.year, startAtUtc.month, startAtUtc.day)
                : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true));
      }
    } else if (startAtUtc != null) {
      appointmentDate =
          DateTime(startAtUtc.year, startAtUtc.month, startAtUtc.day);
    } else {
      appointmentDate = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    }

    final startTimeStr = _nonEmptyString(json['startTime']) ??
        _nonEmptyString(json['timeSlot']) ??
        _nonEmptyString(json['time']);
    final endTimeStr = _nonEmptyString(json['endTime']);
    final displayTimeSlot = _formatDisplayTime12h(startTimeStr);

    final timezone = _nonEmptyString(json['timezone']) ?? facility?.timezone;

    final durationMins = _parseInt(json['durationMinutes']);
    final effectiveDurMins = (durationMins != null && durationMins > 0) ? durationMins : 30;
    final durationLabel = durationMins != null && durationMins > 0 ? '$durationMins min' : '';

    final bookedPrice = _parseDouble(json['bookedPrice']);
    final bookedCurrency = _nonEmptyString(json['bookedCurrency'])?.toUpperCase();
    final effectiveCurrency = bookedCurrency ?? 'USD';
    final formattedPrice =
        bookedPrice != null ? _formatMoneyStatic(bookedPrice, effectiveCurrency) : '';

    final typeRaw = _nonEmptyString(json['type'])?.toUpperCase() ?? 'IN_PERSON';
    final bookedServiceName = _nonEmptyString(json['bookedServiceName']);
    final serviceTitle = bookedServiceName ??
        (typeRaw == 'VIDEO'
            ? 'Video Consultation'
            : typeRaw == 'FOLLOW_UP'
                ? 'Follow-Up Consultation'
                : 'In-Person Consultation');
    final bookedServiceDesc = _nonEmptyString(json['bookedServiceDescription']) ?? '';

    final rawRecipientType = (_nonEmptyString(json['recipientType']) ??
            _nonEmptyString(json['clinicalSubjectType']))
        ?.toUpperCase();
    final familyMemberMap = json['familyMember'] is Map
        ? Map<String, dynamic>.from(json['familyMember'] as Map)
        : null;
    final familyMemberId = _nonEmptyString(json['familyMemberId']) ??
        (familyMemberMap != null ? _nonEmptyString(familyMemberMap['id']) : null);
    final familyMemberName = familyMemberMap != null
        ? _nonEmptyString(familyMemberMap['fullName'])
        : null;
    final familyMemberRelationship = familyMemberMap != null
        ? _nonEmptyString(familyMemberMap['relationship'])
        : null;
    final isFamilyBooking =
        rawRecipientType == 'FAMILY_MEMBER' ||
        (familyMemberId != null && familyMemberId.isNotEmpty);

    String patientName = '';
    String careIdNumber = '';
    String? patientId = _nonEmptyString(json['patientId']);
    String? patientGender;
    String? patientPhone;
    String? patientEmail;
    if (json['patient'] is Map) {
      final pMap = Map<String, dynamic>.from(json['patient'] as Map);
      patientId = _nonEmptyString(pMap['id']) ?? patientId;
      final pfn = _nonEmptyString(pMap['firstName']) ?? '';
      final pln = _nonEmptyString(pMap['lastName']) ?? '';
      final joined = '$pfn $pln'.trim();
      patientName = _nonEmptyString(pMap['fullName']) ?? joined;
      careIdNumber = _nonEmptyString(pMap['mrn']) ??
          _nonEmptyString(pMap['patientNumber']) ??
          _nonEmptyString(pMap['careIdNumber']) ??
          '';
      patientGender = _nonEmptyString(pMap['gender']);
      patientPhone = _nonEmptyString(pMap['phone']);
      patientEmail = _nonEmptyString(pMap['email']);
    }

    // Strict clinical subject separation: never substitute booking account holder
    // name or CareID when recipientType is FAMILY_MEMBER.
    if (isFamilyBooking) {
      patientName = familyMemberName ?? 'Family Member';
      final fmShort = (familyMemberId != null && familyMemberId.isNotEmpty)
          ? (familyMemberId.length > 8
              ? familyMemberId.substring(0, 8).toUpperCase()
              : familyMemberId.toUpperCase())
          : '';
      careIdNumber = fmShort.isNotEmpty ? 'FM-$fmShort' : '';
      patientGender = familyMemberMap != null
          ? _nonEmptyString(familyMemberMap['gender'])
          : null;
      patientPhone = null;
      patientEmail = null;
    }

    final eligibility = json['eligibility'] is Map
        ? AppointmentEligibility.fromJson(
            Map<String, dynamic>.from(json['eligibility'] as Map),
          )
        : null;

    final qrPass = json['qrPass'] is Map
        ? AppointmentQrPass.fromJson(
            Map<String, dynamic>.from(json['qrPass'] as Map),
          )
        : null;

    final attachedRecords = <AttachedAppointmentRecord>[];
    if (json['attachedRecords'] is List) {
      for (final r in (json['attachedRecords'] as List)) {
        if (r is Map) {
          attachedRecords.add(
            AttachedAppointmentRecord.fromJson(Map<String, dynamic>.from(r)),
          );
        }
      }
    }

    final reason = _nonEmptyString(json['reason']) ??
        _nonEmptyString(json['reasonForVisit']) ??
        '';

    return PatientAppointment(
      id: id,
      doctor: doctor,
      consultationType: ConsultationOption(
        id: _nonEmptyString(json['consultationServiceId']) ?? typeRaw,
        title: serviceTitle,
        description: bookedServiceDesc,
        duration: durationLabel.isNotEmpty ? durationLabel : '$effectiveDurMins min',
        price: formattedPrice,
        iconSvg: typeRaw == 'VIDEO'
            ? 'assets/icons/video_camera.svg'
            : typeRaw == 'FOLLOW_UP'
                ? 'assets/icons/clock_timer.svg'
                : 'assets/icons/book_type_in_person.svg',
        durationMinutes: effectiveDurMins,
        priceAmount: bookedPrice ?? 0.0,
        currency: effectiveCurrency,
        consultationType: typeRaw,
        facilityId: facility?.id ?? _nonEmptyString(json['facilityId']),
        facilityName: facility?.name.isNotEmpty == true ? facility!.name : null,
      ),
      appointmentDate: appointmentDate,
      timeSlot: displayTimeSlot,
      duration: durationLabel,
      status: mappedStatus,
      patientName: patientName,
      careIdNumber: careIdNumber,
      reasonForVisit: reason,
      copay: formattedPrice,
      insuranceName: '',
      vaultRecordsSynced: attachedRecords.length,
      qrPassRef: appointmentNumber ?? qrPass?.tokenPreview ?? '',
      slotId: _nonEmptyString(json['slotId']),
      scheduleId: _nonEmptyString(json['scheduleId']),
      timezone: timezone,
      consultationServiceId: _nonEmptyString(json['consultationServiceId']),
      appointmentNumber: appointmentNumber,
      rawStatus: rawStatus,
      clinicalPracticeType: practiceType,
      startAtUtc: startAtUtc,
      endAtUtc: endAtUtc,
      appointmentDateStr: appointmentDateStr,
      startTimeStr: startTimeStr,
      endTimeStr: endTimeStr,
      durationMinutes: durationMins,
      bookedPrice: bookedPrice,
      bookedCurrency: bookedCurrency,
      bookedServiceName: bookedServiceName,
      bookedServiceDescription:
          bookedServiceDesc.isNotEmpty ? bookedServiceDesc : null,
      notes: _nonEmptyString(json['notes']),
      checkedInAt: _parseUtcDateTime(json['checkedInAt']),
      cancellationReason: _nonEmptyString(json['cancellationReason']),
      patientId: patientId,
      patientGender: patientGender,
      patientPhone: patientPhone,
      patientEmail: patientEmail,
      recipientType: rawRecipientType ?? (isFamilyBooking ? 'FAMILY_MEMBER' : 'SELF'),
      familyMemberId: familyMemberId,
      familyMemberName: familyMemberName,
      familyMemberRelationship: familyMemberRelationship,
      facility: facility,
      pet: pet,
      petId: petId,
      eligibility: eligibility,
      attachedRecords: attachedRecords,
      qrPass: qrPass,
      isHydratedFromBackend: true,
    );
  }

  PatientAppointment copyWith({
    String? id,
    Doctor? doctor,
    ConsultationOption? consultationType,
    DateTime? appointmentDate,
    String? timeSlot,
    String? duration,
    AppointmentStatus? status,
    String? patientName,
    String? careIdNumber,
    String? reasonForVisit,
    String? copay,
    String? insuranceName,
    int? vaultRecordsSynced,
    String? qrPassRef,
    String? slotId,
    String? scheduleId,
    String? timezone,
    String? consultationServiceId,
    String? appointmentNumber,
    String? rawStatus,
    String? clinicalPracticeType,
    DateTime? startAtUtc,
    DateTime? endAtUtc,
    String? appointmentDateStr,
    String? startTimeStr,
    String? endTimeStr,
    int? durationMinutes,
    double? bookedPrice,
    String? bookedCurrency,
    String? bookedServiceName,
    String? bookedServiceDescription,
    String? notes,
    DateTime? checkedInAt,
    String? cancellationReason,
    String? patientId,
    String? patientGender,
    String? patientPhone,
    String? patientEmail,
    String? recipientType,
    String? familyMemberId,
    String? familyMemberName,
    String? familyMemberRelationship,
    FacilityInfo? facility,
    PetSummary? pet,
    String? petId,
    AppointmentEligibility? eligibility,
    List<AttachedAppointmentRecord>? attachedRecords,
    AppointmentQrPass? qrPass,
    bool? isHydratedFromBackend,
  }) {
    return PatientAppointment(
      id: id ?? this.id,
      doctor: doctor ?? this.doctor,
      consultationType: consultationType ?? this.consultationType,
      appointmentDate: appointmentDate ?? this.appointmentDate,
      timeSlot: timeSlot ?? this.timeSlot,
      duration: duration ?? this.duration,
      status: status ?? this.status,
      patientName: patientName ?? this.patientName,
      careIdNumber: careIdNumber ?? this.careIdNumber,
      reasonForVisit: reasonForVisit ?? this.reasonForVisit,
      copay: copay ?? this.copay,
      insuranceName: insuranceName ?? this.insuranceName,
      vaultRecordsSynced: vaultRecordsSynced ?? this.vaultRecordsSynced,
      qrPassRef: qrPassRef ?? this.qrPassRef,
      slotId: slotId ?? this.slotId,
      scheduleId: scheduleId ?? this.scheduleId,
      timezone: timezone ?? this.timezone,
      consultationServiceId: consultationServiceId ?? this.consultationServiceId,
      appointmentNumber: appointmentNumber ?? this.appointmentNumber,
      rawStatus: rawStatus ?? this.rawStatus,
      clinicalPracticeType: clinicalPracticeType ?? this.clinicalPracticeType,
      startAtUtc: startAtUtc ?? this.startAtUtc,
      endAtUtc: endAtUtc ?? this.endAtUtc,
      appointmentDateStr: appointmentDateStr ?? this.appointmentDateStr,
      startTimeStr: startTimeStr ?? this.startTimeStr,
      endTimeStr: endTimeStr ?? this.endTimeStr,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      bookedPrice: bookedPrice ?? this.bookedPrice,
      bookedCurrency: bookedCurrency ?? this.bookedCurrency,
      bookedServiceName: bookedServiceName ?? this.bookedServiceName,
      bookedServiceDescription:
          bookedServiceDescription ?? this.bookedServiceDescription,
      notes: notes ?? this.notes,
      checkedInAt: checkedInAt ?? this.checkedInAt,
      cancellationReason: cancellationReason ?? this.cancellationReason,
      patientId: patientId ?? this.patientId,
      patientGender: patientGender ?? this.patientGender,
      patientPhone: patientPhone ?? this.patientPhone,
      patientEmail: patientEmail ?? this.patientEmail,
      recipientType: recipientType ?? this.recipientType,
      familyMemberId: familyMemberId ?? this.familyMemberId,
      familyMemberName: familyMemberName ?? this.familyMemberName,
      familyMemberRelationship:
          familyMemberRelationship ?? this.familyMemberRelationship,
      facility: facility ?? this.facility,
      pet: pet ?? this.pet,
      petId: petId ?? this.petId,
      eligibility: eligibility ?? this.eligibility,
      attachedRecords: attachedRecords ?? this.attachedRecords,
      qrPass: qrPass ?? this.qrPass,
      isHydratedFromBackend:
          isHydratedFromBackend ?? this.isHydratedFromBackend,
    );
  }
}
