import 'package:flutter/material.dart';
import '../../core/constants/api_constants.dart';
import '../../core/network/api_client.dart';
import '../../core/routes/app_routes.dart';
import '../../core/services/session_service.dart';
import '../../core/widgets/patient_avatar_helper.dart';
import '../../data/models/api_models.dart';
import '../../data/models/clinical_models.dart';
import '../../data/services/careid_api_services.dart';

/// Appointment Details & Clinical Context — Real-data integration
class AppointmentDetailsScreen extends StatefulWidget {
  final dynamic appointmentArg;

  const AppointmentDetailsScreen({super.key, this.appointmentArg});

  @override
  State<AppointmentDetailsScreen> createState() =>
      _AppointmentDetailsScreenState();
}

class _AppointmentDetailsScreenState extends State<AppointmentDetailsScreen> {
  bool _isLoading = true;
  bool _isStartingVisit = false;
  String? _error;
  String? _appointmentId;
  String _initialPatientId = '';
  Appointment? _baseApt;
  AppointmentModel? _liveApt;
  Map<String, dynamic> _subjectProfile = {};
  List<Map<String, dynamic>> _insuranceCards = [];
  List<Map<String, dynamic>> _vaultRecords = [];
  String? _loadingVaultPreviewRecordId;
  String? _currentDoctorId;
  List<String> _currentRoles = [];
  String? _statusOverride;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final arg =
          widget.appointmentArg ?? ModalRoute.of(context)?.settings.arguments;
      if (arg is Appointment) {
        _baseApt = arg;
        _appointmentId = arg.id;
        _initialPatientId = arg.patient.resolvedBookingAccountId;
        _loadAll(arg.id, _initialPatientId);
      } else if (arg is AppointmentModel) {
        _liveApt = arg;
        _appointmentId = arg.id;
        _initialPatientId = arg.effectiveBookingAccountId ?? '';
        _loadAll(arg.id, _initialPatientId, allowSeededFallback: true);
      } else if (arg is Map<String, dynamic>) {
        final nested = arg['appointment'];
        if (nested is Map<String, dynamic>) {
          final parsed = AppointmentModel.fromJson(nested);
          _liveApt = parsed;
          _appointmentId = parsed.id;
          _initialPatientId = parsed.effectiveBookingAccountId ?? '';
          _loadAll(parsed.id, _initialPatientId, allowSeededFallback: true);
        } else {
          final id = (arg['id'] ?? arg['appointmentId'])?.toString() ?? '';
          final pid = (arg['bookingAccountId'] ?? arg['patientProfileId'])
                  ?.toString() ??
              '';
          if (arg['status'] != null && arg['appointmentDate'] != null) {
            _liveApt = AppointmentModel.fromJson(arg);
          }
          _appointmentId = id;
          _initialPatientId = pid;
          _loadAll(id, pid, allowSeededFallback: _liveApt != null);
        }
      } else if (arg is String && arg.isNotEmpty) {
        _appointmentId = arg;
        _initialPatientId = '';
        _loadAll(arg, '');
      } else {
        setState(() {
          _isLoading = false;
          _error = 'No appointment selected.';
        });
      }
    }
  }

  Future<void> _loadAll(
    String appointmentId,
    String initialPatientId, {
    bool allowSeededFallback = false,
  }) async {
    if (appointmentId.isEmpty) {
      setState(() {
        _isLoading = false;
        _error = 'Invalid appointment ID.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
      _subjectProfile = {};
      _insuranceCards = [];
      _vaultRecords = [];
    });

    try {
      String? docId = await SessionService().getDoctorId();
      if (docId == null || docId.isEmpty) {
        try {
          final myProfile = await DoctorService().getMyProfile();
          docId = myProfile.id;
        } catch (_) {}
      }
      List<String> roles = await SessionService().getRoles();
      if (roles.isEmpty) {
        try {
          final me = await AuthService().getMe();
          roles = me.roles;
        } catch (_) {}
      }

      AppointmentModel apt;
      try {
        apt = await AppointmentService().getAppointmentById(appointmentId);
      } catch (e) {
        if (allowSeededFallback && _liveApt != null) {
          apt = _liveApt!;
        } else {
          rethrow;
        }
      }

      final isPet = apt.pet != null;
      final isFamily = apt.isFamilyMember;
      final fmId = apt.familyMemberId ?? '';
      final patientId =
          apt.effectiveBookingAccountId ??
          apt.patient?['id']?.toString() ??
          initialPatientId;

      Map<String, dynamic> subjectProfile = {};
      List<Map<String, dynamic>> insuranceCards = [];
      List<Map<String, dynamic>> vaultRecords = [];

      final preAuth = apt.preAuthorizedVaultRecords;
      if (!isPet && preAuth != null && preAuth['records'] is List) {
        vaultRecords = (preAuth['records'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }

      if (isPet) {
        subjectProfile = Map<String, dynamic>.from(apt.pet!);
      } else if (isFamily && fmId.isNotEmpty) {
        // Strictly load dependent clinical profile only — NEVER guardian profile/insurance/records
        subjectProfile = await DoctorService()
            .getFamilyClinicalSubjectProfile(fmId)
            .catchError((_) => <String, dynamic>{});
      } else if (!isFamily && patientId.isNotEmpty) {
        final results = await Future.wait([
          DoctorService()
              .getPatientById(patientId)
              .catchError((_) => <String, dynamic>{}),
          DoctorService()
              .getPatientInsuranceCards(patientId)
              .catchError((_) => <Map<String, dynamic>>[]),
          if (preAuth == null)
            DoctorService()
                .getPatientMedicalRecords(patientId, page: 1, limit: 50)
                .catchError((_) => <Map<String, dynamic>>[]),
        ]);
        subjectProfile = results[0] as Map<String, dynamic>;
        insuranceCards = results[1] as List<Map<String, dynamic>>;
        if (preAuth == null && results.length > 2) {
          vaultRecords = results[2] as List<Map<String, dynamic>>;
        }
      }

      if (!mounted) return;
      setState(() {
        _liveApt = apt;
        _subjectProfile = subjectProfile;
        _insuranceCards = insuranceCards;
        _vaultRecords = vaultRecords;
        _currentDoctorId = docId;
        _currentRoles = roles;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = 'Failed to load appointment details. Please retry.';
      });
    }
  }

  String get _effectiveStatus =>
      (_statusOverride ?? _liveApt?.status ?? _baseApt?.status ?? '').toUpperCase();

  bool get _isAuthorizedDoctor {
    if (_currentRoles.any(
      (r) => r.toUpperCase() == 'ADMIN' || r.toUpperCase() == 'SUPER_ADMIN',
    )) {
      return true;
    }
    final assignedDocId =
        _liveApt?.doctorProfileId ?? _liveApt?.doctorProfile?['id']?.toString();
    if (assignedDocId == null || assignedDocId.isEmpty) {
      return false;
    }
    return _currentDoctorId != null &&
        _currentDoctorId!.isNotEmpty &&
        assignedDocId == _currentDoctorId;
  }

  bool get _isEligibleStatus {
    return const {'SCHEDULED', 'CONFIRMED', 'IN_PROGRESS'}
        .contains(_effectiveStatus);
  }

  Patient _buildSubjectPatient() {
    final a = _liveApt!;
    final isFamily = a.isFamilyMember;
    final subjectMap = isFamily
        ? (_subjectProfile.isNotEmpty
            ? _subjectProfile
            : (a.familyMember ?? const <String, dynamic>{}))
        : (_subjectProfile.isNotEmpty
            ? _subjectProfile
            : (a.patient ?? a.patientProfile ?? const <String, dynamic>{}));

    final first = subjectMap['firstName']?.toString() ?? '';
    final last = subjectMap['lastName']?.toString() ?? '';
    final combined = '$first $last'.trim();
    final rawName =
        (subjectMap['fullName'] ?? subjectMap['name'] ?? a.subjectDisplayName)
            .toString()
            .trim();
    final fullName = rawName.isNotEmpty
        ? rawName
        : (combined.isNotEmpty ? combined : (_baseApt?.patient.name ?? 'Patient'));

    final age = PatientAvatarHelper.calculateAge(
      subjectMap['age'],
      subjectMap['dateOfBirth']?.toString(),
    );
    final subjectId = a.effectiveSubjectId ??
        subjectMap['id']?.toString() ??
        _baseApt?.patient.id ??
        '';
    final bookingId = a.effectiveBookingAccountId ?? _baseApt?.patient.id ?? '';
    final allergies = <String>[];
    final conditions = <String>[];
    for (final alert in a.clinicalAlerts) {
      final label = alert['label']?.toString().trim() ?? '';
      final cat = alert['category']?.toString().toUpperCase() ?? '';
      if (label.isEmpty) continue;
      if (cat == 'ALLERGY') {
        allergies.add(label);
      } else {
        conditions.add(label);
      }
    }
    if (allergies.isEmpty && subjectMap['allergies'] is List) {
      allergies.addAll(
        (subjectMap['allergies'] as List)
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty),
      );
    }
    if (allergies.isEmpty && subjectMap['knownAllergies'] is List) {
      allergies.addAll(
        (subjectMap['knownAllergies'] as List)
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty),
      );
    }
    if (conditions.isEmpty && subjectMap['chronicConditions'] is List) {
      conditions.addAll(
        (subjectMap['chronicConditions'] as List)
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty),
      );
    }

    return Patient(
      id: subjectId,
      name: fullName,
      age: age > 0 ? age : (_baseApt?.patient.age ?? 0),
      gender: PatientAvatarHelper.formatGender(
        subjectMap['gender']?.toString() ?? _baseApt?.patient.gender,
      ),
      bloodGroup: subjectMap['bloodGroup']?.toString() ??
          _baseApt?.patient.bloodGroup ??
          '',
      careId: (subjectMap['careIdNumber'] ??
              subjectMap['patientNumber'] ??
              subjectMap['mrn'] ??
              _baseApt?.patient.careId ??
              '')
          .toString(),
      allergies: allergies,
      chronicConditions: conditions,
      avatarUrl: subjectMap['photoUrl']?.toString(),
      clinicalSubjectType: a.effectiveSubjectType,
      clinicalSubjectId: subjectId,
      familyMemberId: isFamily ? a.familyMemberId : null,
      bookingAccountId: bookingId.isNotEmpty ? bookingId : null,
      guardianName: isFamily && a.guardianDisplayName.isNotEmpty
          ? a.guardianDisplayName
          : null,
      relationship: isFamily
          ? (subjectMap['relationship'] ?? a.familyMember?['relationship'])
              ?.toString()
          : null,
    );
  }

  Appointment _effectiveAppointment() {
    if (_liveApt != null) {
      final a = _liveApt!;
      return Appointment(
        id: a.id,
        patient: _buildSubjectPatient(),
        time: a.startTime,
        date: a.appointmentDate,
        type: a.bookedServiceName ?? a.consultationType ?? a.type,
        status: _statusOverride ?? a.status,
        notes: a.reasonForVisit ?? a.reason ?? a.notes ?? '',
      );
    }
    return _baseApt!;
  }

  Future<void> _handleStartVisit() async {
    if (_isStartingVisit || _liveApt == null) return;
    if (!_isAuthorizedDoctor || !_isEligibleStatus) return;

    setState(() {
      _isStartingVisit = true;
    });

    try {
      final result = await AppointmentService().startVisit(_liveApt!.id);
      if (!mounted) return;
      final appointment = _liveApt!;
      if (appointment.pet != null) {
        final petId = appointment.pet!['id']?.toString() ?? '';
        if (petId.isEmpty) {
          throw StateError('Missing pet ID for veterinary appointment');
        }
        setState(() {
          _statusOverride = result.status.isNotEmpty ? result.status : 'IN_PROGRESS';
        });
        await Navigator.pushNamed(
          context,
          AppRoutes.petRecords,
          arguments: {
            'petId': petId,
            'appointmentId': appointment.id,
            'appointmentNumber': appointment.appointmentNumber,
            'appointmentStatus': _statusOverride ?? 'IN_PROGRESS',
            'consultationMode': true,
          },
        );
        if (mounted) {
          _loadAll(appointment.id, appointment.patientProfileId ?? '');
        }
        return;
      }
      if (result.appointmentId != appointment.id ||
          result.bookingAccountId != appointment.patientProfileId ||
          result.doctorId != appointment.doctorProfileId ||
          result.clinicalSubjectType != (appointment.clinicalSubjectType ?? appointment.recipientType) ||
          result.familyMemberId != appointment.familyMemberId) {
        throw StateError('Visit clinical subject does not match appointment');
      }

      setState(() {
        _statusOverride = result.status.isNotEmpty ? result.status : 'IN_PROGRESS';
      });

      final subjectPatient = _buildSubjectPatient().copyWith(
        clinicalSubjectType: result.clinicalSubjectType,
        clinicalSubjectId: result.clinicalSubjectId,
        familyMemberId: result.familyMemberId,
        bookingAccountId: result.bookingAccountId,
      );

      await Navigator.pushNamed(
        context,
        AppRoutes.prescriptionBuilder,
        arguments: {
          'appointmentId': result.appointmentId,
          'encounterId': result.encounterId,
          'doctorId': result.doctorId,
          'bookingAccountId': result.bookingAccountId,
          'clinicalSubjectType': result.clinicalSubjectType,
          'clinicalSubjectId': result.clinicalSubjectId,
          'familyMemberId': result.familyMemberId,
          'patient': subjectPatient,
          'reasonForVisit': _liveApt?.reasonForVisit ?? _liveApt?.reason ?? '',
          'consultationDate': _liveApt?.appointmentDate,
          'facilityName': _liveApt?.facility?['name']?.toString(),
        },
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceFirst('Exception: ', ''),
          ),
          backgroundColor: const Color(0xFFBA1A1A),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isStartingVisit = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: _buildTopAppBar(context),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFFF7ED), Color(0xFFF5F3FF)],
            stops: [0.0, 0.5],
          ),
        ),
        child: SafeArea(
          bottom: true,
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          size: 40,
                          color: Color(0xFFBA1A1A),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 14,
                            color: Color(0xFF494552),
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (_appointmentId != null && _appointmentId!.isNotEmpty)
                          ElevatedButton(
                            onPressed: () =>
                                _loadAll(_appointmentId!, _initialPatientId),
                            child: const Text('Retry'),
                          ),
                      ],
                    ),
                  ),
                )
              : SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.only(
                    left: 20,
                    right: 20,
                    top: 12,
                    bottom: 40,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildTitleHeader(),
                      const SizedBox(height: 16),
                      _buildTopStatusHero(context),
                      if (!(_liveApt?.pet != null ||
                          _baseApt?.patient.clinicalSubjectType == 'PET')) ...[
                        const SizedBox(height: 16),
                        _buildClinicalAlertsBanner(),
                      ],
                      const SizedBox(height: 16),
                      _buildPatientSummaryCard(context),
                      const SizedBox(height: 16),
                      _buildSpecificationBento(),
                      const SizedBox(height: 16),
                      _buildClinicalActions(context),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildTopAppBar(BuildContext context) {
    return PreferredSize(
      preferredSize: const Size.fromHeight(64),
      child: Container(
        decoration: const BoxDecoration(
          color: Color(0xFFF3F4F5),
          border: Border(
            bottom: BorderSide(color: Color(0xFFCBC4D4), width: 1.0),
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Container(
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned(
                  left: 0,
                  child: IconButton(
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 18,
                      color: Color(0xFF191C1D),
                    ),
                    onPressed: () => Navigator.maybePop(context),
                  ),
                ),
                const Center(
                  child: Text(
                    'CareID',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF28006D),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTitleHeader() {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Appointment Details',
          style: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: Color(0xFF191C1D),
          ),
        ),
        SizedBox(height: 4),
        Text(
          'Authoritative clinical schedule and patient context',
          style: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 13,
            color: Color(0xFF494552),
          ),
        ),
      ],
    );
  }

  Widget _buildTopStatusHero(BuildContext context) {
    final a = _liveApt!;
    final aptNum =
        a.appointmentNumber ??
        '#${a.id.substring(0, a.id.length >= 8 ? 8 : a.id.length).toUpperCase()}';
    final serviceLabel = a.bookedServiceName ?? a.consultationType ?? a.type;
    final durationStr = a.durationMinutes > 0
        ? '${a.durationMinutes}-minute $serviceLabel'
        : serviceLabel;
    final docName = (a.doctorProfile?['fullName'] ?? '').toString().trim();
    final docSpec = (a.doctorProfile?['primarySpecialization'] ?? '').toString().trim();
    final currentStatus = _statusOverride ?? a.status;

    final bookingSource = (a.bookingSource ?? '').toUpperCase();
    final isReferred = bookingSource == 'REFERRED' && a.referral != null;
    final isDirect =
        bookingSource == 'SELF_BOOKED' || bookingSource == 'DIRECT';

    final bookingLabel = isReferred
        ? 'Referred Patient'
        : (isDirect ? 'Direct Booking' : 'Booking source unavailable');

    final refMap = a.referral;
    final refNumber = refMap?['referralNumber']?.toString();
    final refDoctor = refMap?['referringDoctor'] as Map<String, dynamic>?;
    final refDocName = refDoctor?['fullName']?.toString();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8DDFF),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  currentStatus,
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF28006D),
                  ),
                ),
              ),
              const Spacer(),
              Text(
                aptNum,
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF494552),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            durationStr,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Color(0xFF191C1D),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${a.appointmentDate} • ${a.startTime} – ${a.endTime} (${a.timezone ?? 'UTC'})',
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 13,
              color: Color(0xFF494552),
            ),
          ),
          if (docName.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              docSpec.isNotEmpty
                  ? 'Assigned Doctor: $docName • $docSpec'
                  : 'Assigned Doctor: $docName',
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF28006D),
              ),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            'Consultation Type: ${a.consultationType ?? a.type}',
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 12,
              color: Color(0xFF494552),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isReferred
                      ? const Color(0x1A006971)
                      : const Color(0xFFF3F4F5),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  bookingLabel,
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isReferred
                        ? const Color(0xFF006971)
                        : const Color(0xFF494552),
                  ),
                ),
              ),
              if (isReferred && refNumber != null && refNumber.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F4F5),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'Ref #$refNumber',
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF494552),
                    ),
                  ),
                ),
            ],
          ),
          if (isReferred) ...[
            const SizedBox(height: 8),
            Text(
              refDocName != null && refDocName.isNotEmpty
                  ? 'Referred by: Dr. $refDocName'
                  : 'Referring doctor unavailable',
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Color(0xFF191C1D),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildClinicalAlertsBanner() {
    final dtoAlerts = _liveApt?.clinicalAlerts ?? const <Map<String, dynamic>>[];
    final alerts = <String>[];
    for (final alert in dtoAlerts) {
      final label = alert['label']?.toString().trim() ?? '';
      if (label.isNotEmpty) alerts.add(label);
    }

    if (alerts.isEmpty) {
      final allergies = (_subjectProfile['knownAllergies'] is List)
          ? (_subjectProfile['knownAllergies'] as List)
              .map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList()
          : (_subjectProfile['allergies'] is List
              ? (_subjectProfile['allergies'] as List)
                  .map((e) => e.toString())
                  .where((e) => e.isNotEmpty)
                  .toList()
              : <String>[]);
      final conditions = (_subjectProfile['chronicConditions'] is List)
          ? (_subjectProfile['chronicConditions'] as List)
              .map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList()
          : <String>[];
      alerts.addAll([...allergies, ...conditions]);
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: alerts.isEmpty
            ? Colors.white
            : const Color(0xFFFFDAD6).withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: alerts.isEmpty
              ? const Color(0xFFE1E3E4)
              : const Color(0xFFBA1A1A).withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                alerts.isEmpty
                    ? Icons.info_outline_rounded
                    : Icons.warning_amber_rounded,
                size: 18,
                color: alerts.isEmpty
                    ? const Color(0xFF494552)
                    : const Color(0xFFBA1A1A),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Critical Clinical Alerts',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF191C1D),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (alerts.isEmpty)
            const Text(
              'No recorded critical clinical alerts',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 13,
                color: Color(0xFF494552),
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: alerts
                  .map(
                    (a) => Chip(
                      label: Text(a, style: const TextStyle(fontSize: 12)),
                      backgroundColor: Colors.white,
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildPatientSummaryCard(BuildContext context) {
    final eff = _effectiveAppointment();
    final pat = eff.patient;
    final a = _liveApt!;
    final isFamily = a.isFamilyMember;
    final photoUrl = PatientAvatarHelper.resolvePhotoUrl(
      isFamily
          ? _subjectProfile['photoUrl']?.toString()
          : (a.patient?['photoUrl']?.toString() ??
              _subjectProfile['photoUrl']?.toString()),
    );
    final ecMap = !isFamily && a.patient?['emergencyContact'] is Map
        ? a.patient!['emergencyContact'] as Map
        : null;
    final ecName =
        (ecMap?['name'] ?? (!isFamily ? _subjectProfile['emergencyContactName'] : null))
            ?.toString();
    final ecPhone =
        (ecMap?['phone'] ?? (!isFamily ? _subjectProfile['emergencyContactPhone'] : null))
            ?.toString();
    final hasEc = ecName != null && ecName.isNotEmpty;

    final insSummary = !isFamily && a.patient?['insuranceSummary'] is Map
        ? a.patient!['insuranceSummary'] as Map
        : null;
    final primaryIns = !isFamily && _insuranceCards.isNotEmpty
        ? _insuranceCards.first
        : null;
    final insLabel = insSummary != null
        ? '${insSummary['providerName'] ?? 'Insurance'} • ${insSummary['verificationStatus'] ?? 'Verified'}'
        : (primaryIns != null
            ? '${primaryIns['providerName'] ?? primaryIns['provider'] ?? 'Insurance'} • ${primaryIns['status'] ?? 'Active'}'
            : 'No insurance on file');

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PatientAvatarHelper.buildAvatar(
                name: pat.name,
                photoUrl: photoUrl,
                radius: 26,
                backgroundColor: const Color(0xFFE8DDFF),
                textColor: const Color(0xFF28006D),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          pat.name,
                          style: const TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF191C1D),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: isFamily
                                ? const Color(0xFFE8DDFF)
                                : const Color(0xFFE0F7FA),
                            borderRadius: BorderRadius.circular(9999),
                          ),
                          child: Text(
                            _liveApt?.pet != null
                                ? 'PET'
                                : (isFamily ? 'FAMILY_MEMBER' : 'SELF'),
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: isFamily
                                  ? const Color(0xFF4B2AAD)
                                  : const Color(0xFF006971),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${pat.age > 0 ? '${pat.age} yrs • ' : ''}${pat.gender.isNotEmpty ? pat.gender : 'Gender N/A'}${pat.careId.isNotEmpty ? ' • ${pat.careId}' : ''}',
                      style: const TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 12,
                        color: Color(0xFF494552),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          if (_liveApt?.pet != null ||
              _baseApt?.patient.clinicalSubjectType == 'PET') ...[
            _infoRow(
              'Species',
              (_liveApt?.pet?['species']?.toString().trim().isNotEmpty ?? false)
                  ? _liveApt!.pet!['species'].toString()
                  : (pat.gender.isNotEmpty ? pat.gender : 'Pet'),
            ),
            const SizedBox(height: 8),
            _infoRow(
              'Booked By (Guardian)',
              a.guardianDisplayName.isNotEmpty
                  ? a.guardianDisplayName
                  : (a.effectiveBookingAccountId ?? 'Guardian Account'),
            ),
          ] else if (isFamily) ...[
            _infoRow(
              'Relationship',
              (pat.relationship != null && pat.relationship!.isNotEmpty)
                  ? pat.relationship!
                  : 'Dependent',
            ),
            const SizedBox(height: 8),
            _infoRow(
              'Booked By (Guardian)',
              a.guardianDisplayName.isNotEmpty
                  ? a.guardianDisplayName
                  : (a.effectiveBookingAccountId ?? 'Guardian Account'),
            ),
          ] else ...[
            _infoRow('Insurance', insLabel),
            const SizedBox(height: 8),
            _infoRow(
              'Emergency Contact',
              hasEc
                  ? '$ecName${ecPhone != null && ecPhone.isNotEmpty ? ' ($ecPhone)' : ''}'
                  : 'Not provided',
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSpecificationBento() {
    final a = _liveApt!;
    final isTele = a.isVirtual || a.type.toUpperCase().contains('TELE');
    final facName = a.facility?['name']?.toString();
    final facAddr = a.facility?['streetAddress']?.toString();
    final roomNum = a.facilityRoom?['roomNumber']?.toString();
    final reasonRaw = a.reasonForVisit ?? a.reason ?? a.notes;
    final reason = (reasonRaw != null && reasonRaw.trim().isNotEmpty)
        ? reasonRaw.trim()
        : 'No reason provided';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Specification & Logistics',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: Color(0xFF191C1D),
            ),
          ),
          const SizedBox(height: 12),
          _infoRow(
            'Facility',
            isTele
                ? 'Virtual Teleconsultation'
                : (facName ?? 'Address unavailable'),
          ),
          if (!isTele && facAddr != null && facAddr.isNotEmpty) ...[
            const SizedBox(height: 6),
            _infoRow('Address', facAddr),
          ],
          const SizedBox(height: 6),
          _infoRow('Room', isTele ? 'Virtual' : (roomNum ?? 'Not assigned')),
          const SizedBox(height: 6),
          _infoRow('Reason for Visit', reason),
          if (!(_liveApt?.pet != null ||
              _baseApt?.patient.clinicalSubjectType == 'PET')) ...[
            const Divider(height: 24),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Pre-authorized Vault Records',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF191C1D),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0x1A006971),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '${_vaultRecords.length} Shared',
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF006971),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_vaultRecords.isEmpty)
              const Text(
                'No records shared for this appointment',
                style: TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 13,
                  color: Color(0xFF7A7583),
                ),
              )
            else
              ..._vaultRecords
                  .take(5)
                  .map(
                    (r) {
                      final recordId = r['id']?.toString() ?? '';
                      final isLoadingThis =
                          recordId.isNotEmpty &&
                          _loadingVaultPreviewRecordId == recordId;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.description_outlined,
                          color: Color(0xFF28006D),
                        ),
                        title: Text(
                          r['title']?.toString() ?? 'Medical Record',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          (r['recordType'] ?? r['category'] ?? '').toString(),
                          style: const TextStyle(fontSize: 11),
                        ),
                        trailing: isLoadingThis
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFF006971),
                                ),
                              )
                            : IconButton(
                                key: Key('vault_preview_btn_$recordId'),
                                icon: const Icon(
                                  Icons.visibility_outlined,
                                  color: Color(0xFF006971),
                                  size: 20,
                                ),
                                tooltip: 'Preview original document',
                                onPressed: _loadingVaultPreviewRecordId != null
                                    ? null
                                    : () => _previewVaultRecord(r),
                              ),
                      );
                    },
                  ),
          ],
        ],
      ),
    );
  }

  bool _isCompletingConsultation = false;
  bool _isDocumentingConsultation = false;

  String _resolveAttachmentUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    var base = ApiConstants.baseUrl;
    if (base.endsWith('/api/v1') && trimmed.startsWith('/api/v1/')) {
      base = base.substring(0, base.length - '/api/v1'.length);
    } else if (base.endsWith('/') && trimmed.startsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    return trimmed.startsWith('/') ? '$base$trimmed' : '$base/$trimmed';
  }

  bool _isSupportedPreviewAttachment(AttachmentModel att, String url) {
    final mime = att.fileType.toLowerCase();
    final name = (att.originalName ?? att.fileName).toLowerCase();
    final cleanUrl = url.split('?').first.toLowerCase();
    return mime.contains('pdf') ||
        mime.contains('image/') ||
        mime.contains('jpeg') ||
        mime.contains('jpg') ||
        mime.contains('png') ||
        name.endsWith('.pdf') ||
        name.endsWith('.jpg') ||
        name.endsWith('.jpeg') ||
        name.endsWith('.png') ||
        cleanUrl.endsWith('.pdf') ||
        cleanUrl.endsWith('.jpg') ||
        cleanUrl.endsWith('.jpeg') ||
        cleanUrl.endsWith('.png');
  }

  Future<AttachmentModel?> _pickAttachment(List<AttachmentModel> attachments) async {
    return showModalBottomSheet<AttachmentModel>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Select Original Document',
                style: TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF191C1D),
                ),
              ),
              const SizedBox(height: 10),
              ...attachments.map((att) {
                final displayName =
                    (att.originalName != null && att.originalName!.trim().isNotEmpty)
                        ? att.originalName!.trim()
                        : att.fileName;
                final isPdf = att.fileType.toLowerCase().contains('pdf') ||
                    displayName.toLowerCase().endsWith('.pdf');
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    isPdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
                    color: const Color(0xFF28006D),
                  ),
                  title: Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    att.fileType,
                    style: const TextStyle(fontSize: 12, color: Color(0xFF494552)),
                  ),
                  trailing: const Icon(Icons.visibility_outlined, color: Color(0xFF006971)),
                  onTap: () => Navigator.of(ctx).pop(att),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  void _showPreviewError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFFBA1A1A),
      ),
    );
  }

  Future<void> _previewVaultRecord(Map<String, dynamic> recordMap) async {
    final recordId = recordMap['id']?.toString() ?? '';
    if (recordId.isEmpty) {
      _showPreviewError('Original document is unavailable for this record.');
      return;
    }

    setState(() => _loadingVaultPreviewRecordId = recordId);
    try {
      final attachments = await MedicalRecordService().getRecordAttachmentsStrict(recordId);
      if (!mounted) return;
      if (attachments.isEmpty) {
        setState(() => _loadingVaultPreviewRecordId = null);
        _showPreviewError('No original document attachment is available for this record.');
        return;
      }

      AttachmentModel? selected;
      if (attachments.length == 1) {
        selected = attachments.first;
      } else {
        setState(() => _loadingVaultPreviewRecordId = null);
        selected = await _pickAttachment(attachments);
        if (!mounted || selected == null) return;
        setState(() => _loadingVaultPreviewRecordId = recordId);
      }

      final directPath = (selected.downloadUrl != null &&
              selected.downloadUrl!.trim().startsWith('/api/v1/attachments/file/'))
          ? selected.downloadUrl!.trim()
          : (selected.fileName.trim().isNotEmpty
              ? '/api/v1/attachments/file/${selected.fileName.trim()}'
              : null);
      final rawDownloadUrl = directPath ??
          await AttachmentService().getDownloadUrlStrict(selected.id) ??
          selected.downloadUrl;
      if (!mounted) return;
      if (rawDownloadUrl == null || rawDownloadUrl.trim().isEmpty) {
        setState(() => _loadingVaultPreviewRecordId = null);
        _showPreviewError('Original document is unavailable.');
        return;
      }

      final resolvedUrl = _resolveAttachmentUrl(rawDownloadUrl);
      if (!_isSupportedPreviewAttachment(selected, resolvedUrl)) {
        setState(() => _loadingVaultPreviewRecordId = null);
        _showPreviewError('Unsupported file format for preview.');
        return;
      }

      final eff = _effectiveAppointment();
      final item = MedicalRecordItem(
        id: recordId,
        patientId: _liveApt?.patientProfileId ?? eff.patient.id,
        title: recordMap['title']?.toString() ?? 'Medical Record',
        category: (recordMap['recordType'] ?? recordMap['category'] ?? 'Medical').toString(),
        date: (recordMap['recordedAt']?.toString() ?? '').split('T').first,
        doctor: eff.patient.name,
        facility: 'Patient Vault',
        summary: recordMap['summary']?.toString() ?? '',
        hasDocument: true,
        documentUrl: resolvedUrl,
        mimeType: selected.fileType,
        patientName: eff.patient.name,
        originalFileName: selected.originalName ?? selected.fileName,
        fileSize: selected.fileSize,
        attachmentId: selected.id,
      );

      setState(() => _loadingVaultPreviewRecordId = null);
      await Navigator.of(context).pushNamed(
        AppRoutes.documentViewer,
        arguments: item,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _loadingVaultPreviewRecordId = null);
      if (e.statusCode == 401 || e.statusCode == 403) {
        _showPreviewError('Access denied or clinical consent has been revoked.');
      } else if (e.statusCode == 404) {
        _showPreviewError('Original document is unavailable.');
      } else {
        _showPreviewError('Unable to load original document. Please try again.');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingVaultPreviewRecordId = null);
      _showPreviewError('Network error while loading original document. Please try again.');
    }
  }

  Future<void> _documentConsultation() async {
    if (_isDocumentingConsultation || !_isAuthorizedDoctor || _liveApt == null || _effectiveStatus != 'IN_PROGRESS') return;
    final appointment = _liveApt!;
    String notes = '';
    final confirmed = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Finalize consultation documentation'),
      content: TextFormField(initialValue: '', maxLines: 6, decoration: const InputDecoration(labelText: 'Clinical notes'), onChanged: (value) => notes = value),
      actions: [TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')), TextButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Finalize notes'))],
    ));
    if (!mounted || confirmed != true) return;
    if (notes.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter actual consultation notes before finalizing.')));
      return;
    }
    setState(() => _isDocumentingConsultation = true);
    try {
      final visit = await AppointmentService().startVisit(appointment.id);
      final booking = appointment.patientProfileId;
      if (booking == null || booking.isEmpty || visit.appointmentId != appointment.id || visit.clinicalSubjectId != (visit.familyMemberId ?? booking)) throw StateError('Clinical subject could not be verified');
      final saved = await DoctorService().documentConsultation(booking, {
        'title': 'Clinical consultation', 'clinicalNotes': notes.trim(), 'status': 'FINAL',
        'appointmentId': appointment.id, 'encounterId': visit.encounterId,
        'recipientType': visit.clinicalSubjectType, 'clinicalSubjectId': visit.clinicalSubjectId,
        if (visit.familyMemberId != null) 'familyMemberId': visit.familyMemberId,
      });
      if (saved['status'] != 'FINAL' || saved['id'] == null) throw StateError('Server did not confirm finalized notes');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Consultation notes finalized.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Unable to finalize notes: $error')));
    } finally {
      if (mounted) setState(() => _isDocumentingConsultation = false);
    }
  }

  Future<void> _completeDocumentedConsultation() async {
    if (_isCompletingConsultation || !_isAuthorizedDoctor || _liveApt == null || _effectiveStatus != 'IN_PROGRESS') return;
    setState(() => _isCompletingConsultation = true);
    try {
      final updated = await AppointmentService().completeDocumentedConsultation(_liveApt!.id);
      if (!mounted) return;
      await _loadAll(updated.id, updated.patientProfileId ?? '');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Documented consultation completed. Unissued prescriptions remain drafts.')));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Unable to complete consultation: $error')));
    } finally {
      if (mounted) setState(() => _isCompletingConsultation = false);
    }
  }

  Widget _buildClinicalActions(BuildContext context) {
    final eff = _effectiveAppointment();
    final isReferred =
        (_liveApt?.bookingSource ?? '').toUpperCase() == 'REFERRED' &&
        _liveApt?.referralId != null;
    final canStartVisit = _isAuthorizedDoctor && _isEligibleStatus;
    final isPet = _liveApt?.pet != null || _baseApt?.patient.clinicalSubjectType == 'PET';
    final startLabel = isPet
        ? (_effectiveStatus == 'IN_PROGRESS'
            ? 'Continue Consultation'
            : 'Start Consultation')
        : (_effectiveStatus == 'IN_PROGRESS' ? 'Resume Visit' : 'Start Visit');
    String? disabledReason;
    if (!canStartVisit) {
      if (!_isAuthorizedDoctor) {
        disabledReason = 'Only the assigned doctor can start this visit.';
      } else {
        disabledReason =
            'Visit cannot be started when appointment status is $_effectiveStatus.';
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!isPet && _isAuthorizedDoctor && _effectiveStatus == 'IN_PROGRESS')
          OutlinedButton(onPressed: _isDocumentingConsultation ? null : _documentConsultation, child: const Text('Document and Finalize Consultation')),
        if (!isPet && _isAuthorizedDoctor && _effectiveStatus == 'IN_PROGRESS')
          OutlinedButton(key: const Key('complete_documented_consultation'), onPressed: _isCompletingConsultation ? null : _completeDocumentedConsultation, child: const Text('Complete Documented Consultation')),
        if (isPet && _liveApt != null && _effectiveStatus == 'COMPLETED') ...[
          OutlinedButton.icon(
            onPressed: () {
              final petId = _liveApt!.pet?['id']?.toString() ?? _baseApt?.patient.id ?? '';
              if (petId.isEmpty) return;
              Navigator.pushNamed(
                context,
                AppRoutes.petRecords,
                arguments: {
                  'petId': petId,
                  'appointmentId': _liveApt!.id,
                  'appointmentNumber': _liveApt!.appointmentNumber,
                  'appointmentStatus': 'COMPLETED',
                  'consultationMode': true,
                },
              );
            },
            icon: const Icon(Icons.pets_rounded, size: 18),
            label: const Text('View Pet Records'),
          ),
          const SizedBox(height: 10),
        ],
        ElevatedButton(
          onPressed: () {
            Navigator.pushNamed(
              context,
              AppRoutes.rescheduleAppointment,
              arguments: eff,
            );
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF28006D),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text('Reschedule Appointment'),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: () {
            Navigator.pushNamed(
              context,
              AppRoutes.cancelAppointment,
              arguments: eff,
            );
          },
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFBA1A1A),
            side: const BorderSide(color: Color(0xFFBA1A1A)),
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text('Cancel Visit'),
        ),
        if (isReferred) ...[
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () {
              Navigator.pushNamed(
                context,
                AppRoutes.referralDetails,
                arguments: _liveApt!.referralId,
              );
            },
            child: const Text('View Inbound Referral Packet'),
          ),
        ],
        const SizedBox(height: 16),
        ElevatedButton.icon(
          key: const Key('start_visit_button'),
          onPressed: (canStartVisit && !_isStartingVisit)
              ? _handleStartVisit
              : null,
          icon: _isStartingVisit
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.play_circle_outline_rounded),
          label: Text(
            startLabel,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF006971),
            foregroundColor: Colors.white,
            disabledBackgroundColor: const Color(0xFFE1E3E4),
            disabledForegroundColor: const Color(0xFF7A7583),
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        if (disabledReason != null) ...[
          const SizedBox(height: 6),
          Text(
            disabledReason,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 12,
              color: Color(0xFF7A7583),
            ),
          ),
        ],
      ],
    );
  }

  Widget _infoRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 12,
              color: Color(0xFF7A7583),
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Color(0xFF191C1D),
            ),
          ),
        ),
      ],
    );
  }
}
