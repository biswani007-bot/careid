import '../domain/models/appointment_models.dart';
import 'appointments_service.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/state/app_data_sync_manager.dart';

/// Authoritative, API-backed Appointments Repository for CareID Patient App.
/// Handles dynamic synchronization with GET /appointments, GET /appointments/:id,
/// POST /appointments, PUT /appointments/:id/reschedule, and PUT /appointments/:id/cancel.
class AppointmentsRepository {
  AppointmentsRepository._();
  static final AppointmentsRepository instance = AppointmentsRepository._();

  static bool isTestMode = false;
  bool get isTestModeInstance => isTestMode;

  String? pendingRecipientType;
  String? pendingFamilyMemberId;
  String? pendingPatientName;
  String? pendingRelationship;

  final List<Doctor> _doctors = [
    const Doctor(
      id: '9f4e74e5-a872-4a54-b089-a354b0e37e60',
      name: 'Dr. Sarah Jenkins, MD',
      specialty: 'Cardiology & Internal Medicine',
      category: 'Medical',
      clinic: 'Mount Sinai Hospital • Building B, Room 402',
      address: '1190 5th Ave, Suite 400, New York, NY 10029',
      rating: 4.9,
      reviewsCount: 128,
      yearsExperience: 14,
      patientsCount: '4.8k+',
      successRate: '99%',
      isVerified: true,
      isPrimary: true,
      avatarAsset: 'assets/images/doctor_sarah_jenkins.png',
      bio:
          'Board-certified cardiologist specializing in preventive cardiology, cardiovascular diagnostics, and heart failure management at Mount Sinai.',
      education: [
        'Harvard Medical School — MD with Honors',
        'Stanford University Medical Center — Cardiology Fellowship',
      ],
      languages: ['English', 'Spanish', 'French'],
      acceptedInsurances: [
        'Blue Cross Blue Shield',
        'Aetna Choice POS II',
        'Cigna Open Access Plus',
        'UnitedHealthcare Choice',
        'Medicare Part B',
      ],
      copayAmount: r'$35 Copay',
    ),
    const Doctor(
      id: 'doc_1',
      name: 'Dr. Julian Vance, DDS',
      specialty: 'Restorative Dentistry & Orthodontics',
      category: 'Dental',
      clinic: 'City Dental Care • Metro Pavilion',
      address: '452 Lexington Ave, Floor 8, New York, NY 10017',
      rating: 4.9,
      reviewsCount: 128,
      yearsExperience: 12,
      patientsCount: '3.2k+',
      successRate: '99%',
      isVerified: true,
      isPrimary: false,
      avatarAsset: 'assets/images/doctor_julian_vance.png',
      bio:
          'Specialist in restorative dentistry, smile makeovers, and orthodontic care with over a decade of clinical experience.',
      education: [
        'NYU College of Dentistry — DDS',
        'Columbia University — Orthodontics Fellowship',
      ],
      languages: ['English', 'Spanish'],
      acceptedInsurances: [
        'Delta Dental',
        'MetLife Dental',
        'Cigna Dental',
        'Guardian',
      ],
      copayAmount: r'$25 Copay',
    ),
    const Doctor(
      id: 'doc_3',
      name: 'Dr. Laura Zhao, OD',
      specialty: 'Optometry & Retinal Diagnostics',
      category: 'Vision',
      clinic: 'VisionCare Eye Specialists',
      address: '780 3rd Ave, Suite 1200, New York, NY 10017',
      rating: null,
      reviewsCount: 0,
      yearsExperience: 8,
      patientsCount: '1.9k+',
      successRate: '98%',
      isVerified: true,
      isPrimary: false,
      avatarAsset: 'assets/images/doctor_laura_zhao.png',
      bio:
          'Specializes in comprehensive eye examinations, glaucoma management, and advanced retinal OCT tomography imaging.',
      education: [
        'SUNY College of Optometry — OD',
        'Bascom Palmer Eye Institute — Retinal Diagnostics Residency',
      ],
      languages: ['English', 'Mandarin'],
      acceptedInsurances: [
        'VSP Vision Care',
        'EyeMed',
        'Davis Vision',
        'Blue Cross Blue Shield',
      ],
      copayAmount: r'$20 Copay',
    ),
    const Doctor(
      id: 'ef13c89d-abd8-4d71-9042-b3b609267d9d',
      name: 'Dr. Emily Thorne, DVM',
      specialty: 'Veterinary Medicine & Companion Animal Health',
      category: 'Veterinary',
      clinicalPracticeType: 'VETERINARY_MEDICINE',
      clinic: 'CareID Veterinary Health Center',
      address: 'Eastside Animal Hospital, Building V',
      rating: 4.9,
      reviewsCount: 142,
      yearsExperience: 14,
      patientsCount: '1.8k+',
      successRate: '99%',
      isVerified: true,
      avatarAsset: 'assets/images/doctor_4.png',
      bio: 'Board-certified veterinary medicine specialist dedicated to companion animals.',
    ),
  ];

  final List<ConsultationOption> _consultationOptions = const [
    ConsultationOption(
      id: 'in_person',
      title: 'In-Person Consultation',
      description:
          'Comprehensive in-clinic physical examination, diagnostics, and vital checks.',
      duration: '45 min',
      price: r'$120',
      iconSvg: 'assets/icons/book_type_in_person.svg',
    ),
    ConsultationOption(
      id: 'telehealth',
      title: 'Telehealth Video Visit',
      description:
          'Virtual consultation via high-definition encrypted CareID portal from home.',
      duration: '30 min',
      price: r'$75',
      iconSvg: 'assets/icons/video_camera.svg',
    ),
    ConsultationOption(
      id: 'follow_up',
      title: 'Follow-Up Review',
      description:
          'Quick review of lab results, medication adjustments, or test feedback.',
      duration: '20 min',
      price: r'$50',
      iconSvg: 'assets/icons/clock_timer.svg',
    ),
  ];

  List<PatientAppointment> _appointments = [];
  List<Doctor> _supplementalDoctors = [];
  bool _isSyncingDoctors = false;
  bool _isSyncingAppointments = false;
  String? _lastDoctorsError;
  String? _lastAppointmentsError;
  String? _lastMutationError;

  bool get isSyncing => _isSyncingDoctors || _isSyncingAppointments;
  bool get isSyncingDoctors => _isSyncingDoctors;
  bool get isSyncingAppointments => _isSyncingAppointments;
  String? get lastDoctorsError => _lastDoctorsError;
  String? get lastAppointmentsError => _lastAppointmentsError;
  String? get lastMutationError => _lastMutationError;

  /// Clears user-scoped appointment & provider caches on logout or account switch.
  void reset() {
    isTestMode = false;
    pendingRecipientType = null;
    pendingFamilyMemberId = null;
    pendingPatientName = null;
    pendingRelationship = null;
    _appointments = [];
    _supplementalDoctors = [];
    _isSyncingDoctors = false;
    _isSyncingAppointments = false;
    _lastDoctorsError = null;
    _lastAppointmentsError = null;
    _lastMutationError = null;
    AppDataSyncManager.instance.notifyAppointmentsUpdated();
  }

  List<Doctor> getDoctors({String category = 'All', String query = ''}) {
    final list = isTestMode ? _doctors : _supplementalDoctors;
    return list.where((doc) {
      final matchesCategory = (category == 'All' || doc.category == category);
      final matchesQuery = query.isEmpty ||
          doc.name.toLowerCase().contains(query.toLowerCase()) ||
          doc.specialty.toLowerCase().contains(query.toLowerCase()) ||
          doc.clinic.toLowerCase().contains(query.toLowerCase());
      return matchesCategory && matchesQuery;
    }).toList();
  }

  Doctor? getDoctorById(String id) {
    final all = getDoctors();
    for (final d in all) {
      if (d.id == id) return d;
    }
    return null;
  }

  List<ConsultationOption> getConsultationOptions() =>
      isTestMode ? _consultationOptions : const [];

  static DateTime parseAppointmentStart(PatientAppointment a) {
    final base = a.appointmentDate;
    final parts = (a.startTimeStr ?? '').split(':');
    final hour = parts.isNotEmpty ? (int.tryParse(parts[0]) ?? 0) : 0;
    final minute = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    return DateTime(base.year, base.month, base.day, hour, minute);
  }

  List<PatientAppointment> getAppointments({AppointmentStatus? status, DateTime? now}) {
    _ensureInitialAppointments();
    if (status == null) return _appointments;
    final refNow = now ?? DateTime.now();
    if (status == AppointmentStatus.upcoming) {
      final list = _appointments.where((a) {
        if (a.status != AppointmentStatus.upcoming) return false;
        return parseAppointmentStart(a).isAfter(refNow);
      }).toList();
      list.sort((a, b) => parseAppointmentStart(a).compareTo(parseAppointmentStart(b)));
      return list;
    }
    if (status == AppointmentStatus.completed) {
      return _appointments.where((a) {
        if (a.status == AppointmentStatus.completed) return true;
        if (a.status == AppointmentStatus.upcoming && !parseAppointmentStart(a).isAfter(refNow)) {
          return true;
        }
        return false;
      }).toList();
    }
    return _appointments.where((a) => a.status == status).toList();
  }

  /// Synchronous cache lookup. Returns `null` on cache miss (never falls back to `_appointments.first`).
  PatientAppointment? getAppointmentById(String id) {
    _ensureInitialAppointments();
    for (final apt in _appointments) {
      if (apt.id == id) return apt;
    }
    return null;
  }

  void _upsertAppointment(PatientAppointment apt) {
    final idx = _appointments.indexWhere((a) => a.id == apt.id);
    if (idx != -1) {
      _appointments[idx] = apt;
    } else {
      _appointments.insert(0, apt);
    }
  }

  /// Fetches the authoritative appointment from backend `GET /appointments/:id`.
  /// In live mode, catches [ApiException], updates [lastAppointmentsError], and
  /// returns [ApiResponse.error] without fabricating data.
  Future<ApiResponse<PatientAppointment>> fetchAppointmentById(String id) async {
    if (isTestMode) {
      _ensureInitialAppointments();
      final found = getAppointmentById(id);
      if (found != null) {
        return ApiResponse.success(200, found);
      }
      return ApiResponse.error(404, 'Appointment $id not found in test mode');
    }

    try {
      final apt = await AppointmentsService.instance.getAppointmentById(id);
      _upsertAppointment(apt);
      _lastAppointmentsError = null;
      AppDataSyncManager.instance.notifyAppointmentsUpdated();
      return ApiResponse.success(200, apt);
    } on ApiException catch (e) {
      _lastAppointmentsError = e.message;
      return ApiResponse.error(e.statusCode, e.message);
    } catch (e) {
      _lastAppointmentsError = e.toString();
      return ApiResponse.error(500, e.toString());
    }
  }

  /// Fetches appointments scoped to a specific pet ID.
  Future<ApiResponse<List<PatientAppointment>>> fetchAppointmentsForPet(
    String petId,
  ) async {
    if (isTestMode) {
      _ensureInitialAppointments();
      final filtered = _appointments.where((a) => a.petId == petId).toList();
      return ApiResponse.success(200, filtered);
    }

    final res = await AppointmentsService.instance.getMyAppointments(petId: petId);
    if (res.isSuccess && res.data != null) {
      for (final apt in res.data!) {
        _upsertAppointment(apt);
      }
      _lastAppointmentsError = null;
      AppDataSyncManager.instance.notifyAppointmentsUpdated();
    } else {
      _lastAppointmentsError =
          res.errorMessage ?? 'Failed to load appointments for pet';
    }
    return res;
  }

  /// Books via POST /appointments and retrieves the authoritative record via GET /appointments/:id.
  Future<ApiResponse<PatientAppointment>> bookAppointmentAndFetch({
    required String doctorProfileId,
    required String appointmentDate,
    required String startTime,
    int durationMinutes = 15,
    String? type,
    String? consultationServiceId,
    String? slotId,
    String? scheduleId,
    String? facilityId,
    String? reason,
    String? petId,
    String? recipientType,
    String? familyMemberId,
    Doctor? fallbackDoctorForTestMode,
    ConsultationOption? fallbackConsultationForTestMode,
    PetSummary? fallbackPetForTestMode,
    String? timezoneForTestMode,
  }) async {
    _lastMutationError = null;
    if (isTestMode) {
      _ensureInitialAppointments();
      final doc = fallbackDoctorForTestMode ??
          getDoctorById(doctorProfileId) ??
          _doctors.first;
      final opt =
          fallbackConsultationForTestMode ?? _consultationOptions.first;
      final parsedDate = DateTime.tryParse(appointmentDate) ?? DateTime.now();
      final newId = 'test-apt-${DateTime.now().millisecondsSinceEpoch}';
      final created = PatientAppointment(
        id: newId,
        appointmentNumber: 'APT-TEST-${newId.substring(newId.length - 4)}',
        rawStatus: 'SCHEDULED',
        doctor: doc,
        consultationType: opt,
        appointmentDate: parsedDate,
        appointmentDateStr: appointmentDate,
        startTimeStr: AppointmentsService.formatTo24Hour(startTime),
        timeSlot: startTime,
        duration: opt.duration,
        durationMinutes: durationMinutes,
        status: AppointmentStatus.upcoming,
        reasonForVisit: reason ?? opt.title,
        copay: opt.price,
        qrPassRef: 'APT-TEST-${newId.substring(newId.length - 4)}',
        slotId: slotId,
        scheduleId: scheduleId,
        timezone: timezoneForTestMode ?? doc.facilityInfo?.timezone ?? 'UTC',
        consultationServiceId: consultationServiceId,
        pet: fallbackPetForTestMode,
        petId: petId ?? fallbackPetForTestMode?.id,
        facility: doc.facilityInfo,
      );
      _appointments.insert(0, created);
      AppDataSyncManager.instance.notifyAppointmentsUpdated();
      return ApiResponse.success(201, created);
    }

    final res = await AppointmentsService.instance.bookAppointmentAndFetch(
      doctorProfileId: doctorProfileId,
      appointmentDate: appointmentDate,
      startTime: startTime,
      durationMinutes: durationMinutes,
      type: type,
      consultationServiceId: consultationServiceId,
      slotId: slotId,
      scheduleId: scheduleId,
      facilityId: facilityId,
      reason: reason,
      petId: petId,
      recipientType: recipientType,
      familyMemberId: familyMemberId,
    );

    if (res.isSuccess && res.data != null) {
      _upsertAppointment(res.data!);
      AppDataSyncManager.instance.notifyAppointmentsUpdated();
    } else {
      _lastMutationError =
          res.errorMessage ?? 'Failed to book appointment on server';
    }
    return res;
  }

  /// Reschedules via PUT /appointments/:id/reschedule and retrieves GET /appointments/:id.
  Future<ApiResponse<PatientAppointment>> rescheduleAppointmentAndFetch(
    String id, {
    required String newDate,
    required String newStartTime,
    String? slotId,
    String? reason,
  }) async {
    _lastMutationError = null;
    if (isTestMode) {
      _ensureInitialAppointments();
      final idx = _appointments.indexWhere((a) => a.id == id);
      if (idx == -1) {
        _lastMutationError = 'Appointment $id not found';
        return ApiResponse.error(404, _lastMutationError!);
      }
      final updated = _appointments[idx].copyWith(
        appointmentDate: DateTime.tryParse(newDate) ?? _appointments[idx].appointmentDate,
        appointmentDateStr: newDate,
        startTimeStr: AppointmentsService.formatTo24Hour(newStartTime),
        timeSlot: newStartTime,
        slotId: slotId ?? _appointments[idx].slotId,
        rawStatus: 'RESCHEDULED',
        status: AppointmentStatus.upcoming,
      );
      _appointments[idx] = updated;
      AppDataSyncManager.instance.notifyAppointmentsUpdated();
      return ApiResponse.success(200, updated);
    }

    final res = await AppointmentsService.instance.rescheduleAppointmentAndFetch(
      id,
      newDate: newDate,
      newStartTime: newStartTime,
      slotId: slotId,
      reason: reason,
    );
    if (res.isSuccess && res.data != null) {
      _upsertAppointment(res.data!);
      AppDataSyncManager.instance.notifyAppointmentsUpdated();
    } else {
      _lastMutationError =
          res.errorMessage ?? 'Failed to reschedule appointment';
    }
    return res;
  }

  /// Cancels via PUT /appointments/:id/cancel and retrieves GET /appointments/:id.
  Future<ApiResponse<PatientAppointment>> cancelAppointmentAndFetch(
    String id, {
    String? reason,
  }) async {
    _lastMutationError = null;
    if (isTestMode) {
      _ensureInitialAppointments();
      final idx = _appointments.indexWhere((a) => a.id == id);
      if (idx == -1) {
        _lastMutationError = 'Appointment $id not found';
        return ApiResponse.error(404, _lastMutationError!);
      }
      final updated = _appointments[idx].copyWith(
        status: AppointmentStatus.cancelled,
        rawStatus: 'CANCELLED',
        cancellationReason: reason ?? 'Cancelled by patient from CareID app',
      );
      _appointments[idx] = updated;
      AppDataSyncManager.instance.notifyAppointmentsUpdated();
      return ApiResponse.success(200, updated);
    }

    final res = await AppointmentsService.instance.cancelAppointmentAndFetch(
      id,
      reason: reason ?? 'Cancelled by patient from CareID app',
    );
    if (res.isSuccess && res.data != null) {
      _upsertAppointment(res.data!);
      AppDataSyncManager.instance.notifyAppointmentsUpdated();
    } else {
      _lastMutationError = res.errorMessage ?? 'Failed to cancel appointment';
    }
    return res;
  }

  /// Cancels an appointment on backend via PUT /appointments/:id/cancel,
  /// then re-fetches authoritative state. In live mode, never leaves an
  /// optimistic cancellation in `_appointments` when the API fails.
  Future<bool> cancelAppointment(String id, {String? reason}) async {
    _ensureInitialAppointments();
    _lastMutationError = null;

    if (!isTestMode &&
        !id.startsWith('#APT-') &&
        !id.startsWith('CR-') &&
        !id.startsWith('app_')) {
      final res = await AppointmentsService.instance.cancelAppointmentAndFetch(
        id,
        reason: reason ?? 'Cancelled by patient from CareID app',
      );
      if (!res.isSuccess) {
        _lastMutationError =
            res.errorMessage ?? 'Failed to cancel appointment';
        return false;
      }
      if (res.data != null) {
        _upsertAppointment(res.data!);
        AppDataSyncManager.instance.notifyAppointmentsUpdated();
      }
      await syncWithBackend();
      return true;
    }

    final idx = _appointments.indexWhere((a) => a.id == id);
    if (idx != -1) {
      final old = _appointments[idx];
      _appointments[idx] = old.copyWith(
        status: AppointmentStatus.cancelled,
        rawStatus: 'CANCELLED',
      );
      AppDataSyncManager.instance.notifyAppointmentsUpdated();
    }
    return true;
  }

  /// Reschedules an appointment on backend via PUT /appointments/:id/reschedule,
  /// then re-fetches authoritative list from GET /appointments.
  Future<bool> rescheduleAppointment(
    String id, {
    required String newDate,
    required String newStartTime,
    String? slotId,
    String? reason,
  }) async {
    _lastMutationError = null;
    if (!isTestMode &&
        !id.startsWith('#APT-') &&
        !id.startsWith('CR-') &&
        !id.startsWith('app_')) {
      final res =
          await AppointmentsService.instance.rescheduleAppointmentAndFetch(
        id,
        newDate: newDate,
        newStartTime: newStartTime,
        slotId: slotId,
        reason: reason,
      );
      if (!res.isSuccess) {
        _lastMutationError =
            res.errorMessage ?? 'Failed to reschedule appointment';
        return false;
      }
      if (res.data != null) {
        _upsertAppointment(res.data!);
        AppDataSyncManager.instance.notifyAppointmentsUpdated();
      }
      await syncWithBackend();
      return true;
    }

    await syncWithBackend();
    return true;
  }

  /// Books a new appointment via POST /appointments,
  /// then re-fetches authoritative list from GET /appointments.
  Future<bool> bookAppointment({
    required String doctorProfileId,
    required String appointmentDate,
    required String startTime,
    int durationMinutes = 15,
    String? type,
    String? consultationServiceId,
    String? slotId,
    String? scheduleId,
    String? facilityId,
    String? reason,
    String? petId,
  }) async {
    _lastMutationError = null;
    if (!isTestMode) {
      final res = await AppointmentsService.instance.bookAppointment(
        doctorProfileId: doctorProfileId,
        appointmentDate: appointmentDate,
        startTime: startTime,
        durationMinutes: durationMinutes,
        type: type ?? 'IN_PERSON',
        consultationServiceId: consultationServiceId,
        slotId: slotId,
        scheduleId: scheduleId,
        facilityId: facilityId,
        reason: reason,
        petId: petId,
      );
      if (!res.isSuccess) {
        _lastMutationError =
            res.errorMessage ?? 'Failed to book appointment';
        return false;
      }
    }

    await syncWithBackend();
    return true;
  }

  void addAppointment(PatientAppointment appointment) {
    _appointments.insert(0, appointment);
    AppDataSyncManager.instance.notifyAppointmentsUpdated();
  }

  /// Queries live backend for verified doctors only (does not block on appointments).
  Future<void> syncDoctorsOnly() async {
    if (_isSyncingDoctors) return;
    _isSyncingDoctors = true;
    try {
      final docRes = await AppointmentsService.instance.getDoctors();
      if (docRes.isSuccess && docRes.data != null) {
        _supplementalDoctors = List.from(docRes.data!);
        _lastDoctorsError = null;
      } else {
        _lastDoctorsError = docRes.errorMessage ??
            'Failed to load verified providers (HTTP ${docRes.statusCode})';
      }
    } catch (e) {
      _lastDoctorsError = e.toString();
    } finally {
      _isSyncingDoctors = false;
    }
  }

  /// Queries live backend for doctors and appointments via GET /doctors and GET /appointments
  Future<void> syncWithBackend() async {
    if (isTestMode || _isSyncingAppointments) return;
    _isSyncingAppointments = true;
    final shouldSyncDoctors = !_isSyncingDoctors;
    if (shouldSyncDoctors) {
      _isSyncingDoctors = true;
    }
    try {
      final appFuture = AppointmentsService.instance.getMyAppointments();
      late final ApiResponse<List<PatientAppointment>> appRes;

      if (shouldSyncDoctors) {
        final results = await Future.wait([
          AppointmentsService.instance.getDoctors(),
          appFuture,
        ]);
        final docRes = results[0] as ApiResponse<List<Doctor>>;
        appRes = results[1] as ApiResponse<List<PatientAppointment>>;

        if (docRes.isSuccess && docRes.data != null) {
          _supplementalDoctors = List.from(docRes.data!);
          _lastDoctorsError = null;
        } else {
          _lastDoctorsError =
              docRes.errorMessage ?? 'Failed to load verified providers';
        }
      } else {
        appRes = await appFuture;
      }

      if (appRes.isSuccess && appRes.data != null) {
        _appointments = List.from(appRes.data!);
        _lastAppointmentsError = null;
        AppDataSyncManager.instance.notifyAppointmentsUpdated();
      } else {
        _lastAppointmentsError =
            appRes.errorMessage ?? 'Failed to load appointments';
        AppDataSyncManager.instance.notifyAppointmentsUpdated();
      }
    } catch (e) {
      if (shouldSyncDoctors) {
        _lastDoctorsError = e.toString();
      }
      _lastAppointmentsError = e.toString();
      AppDataSyncManager.instance.notifyAppointmentsUpdated();
    } finally {
      _isSyncingAppointments = false;
      if (shouldSyncDoctors) {
        _isSyncingDoctors = false;
      }
    }
  }

  void _ensureInitialAppointments() {
    if (!isTestMode) return;
    if (_appointments.isEmpty) {
      _appointments = [
        PatientAppointment(
          id: '#APT-88204-NY',
          doctor: _doctors[0],
          consultationType: _consultationOptions[0],
          appointmentDate: DateTime.now().add(const Duration(days: 3)),
          timeSlot: '09:45 AM',
          duration: '45 min',
          status: AppointmentStatus.upcoming,
          patientName: 'Sarah Jenkins',
          careIdNumber: 'CID #8472-9901',
          reasonForVisit:
              'Routine cardiovascular checkup and lipid panel analysis.',
          copay: r'$35.00',
          insuranceName: 'Blue Cross Blue Shield • PPO Gold',
          vaultRecordsSynced: 5,
          qrPassRef: 'APT-88204',
        ),
        PatientAppointment(
          id: '#APT-77192-NY',
          doctor: _doctors[1],
          consultationType: _consultationOptions[0],
          appointmentDate: DateTime.now().add(const Duration(days: 15)),
          timeSlot: '02:30 PM',
          duration: '30 min',
          status: AppointmentStatus.upcoming,
          patientName: 'Sarah Jenkins',
          careIdNumber: 'CID #8472-9901',
          reasonForVisit:
              'Bi-annual dental hygiene cleaning and oral prophylaxis.',
          copay: r'$25.00',
          insuranceName: 'Delta Dental Premier',
          vaultRecordsSynced: 3,
          qrPassRef: 'APT-77192',
        ),
        PatientAppointment(
          id: '#APT-66102-NY',
          doctor: _doctors[2],
          consultationType: _consultationOptions[0],
          appointmentDate: DateTime.now().subtract(const Duration(days: 42)),
          timeSlot: '11:00 AM',
          duration: '45 min',
          status: AppointmentStatus.completed,
          patientName: 'Sarah Jenkins',
          careIdNumber: 'CID #8472-9901',
          reasonForVisit: 'Annual comprehensive vision exam & retinal check.',
          copay: r'$20.00',
          insuranceName: 'VSP Vision Care',
          vaultRecordsSynced: 2,
          qrPassRef: 'APT-66102',
        ),
        PatientAppointment(
          id: '#APT-44112-NY',
          doctor: _doctors[0],
          consultationType: _consultationOptions[0],
          appointmentDate: DateTime.now().subtract(const Duration(days: 120)),
          timeSlot: '10:00 AM',
          duration: '30 min',
          status: AppointmentStatus.cancelled,
          patientName: 'Sarah Jenkins',
          careIdNumber: 'CID #8472-9901',
          reasonForVisit: 'Routine consultation.',
          copay: r'$35.00',
          insuranceName: 'Blue Cross Blue Shield',
          vaultRecordsSynced: 1,
          qrPassRef: 'APT-44112',
        ),
      ];
    }
  }
}
