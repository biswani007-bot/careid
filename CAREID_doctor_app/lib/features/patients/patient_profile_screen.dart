import 'package:flutter/material.dart';
import '../../core/constants/api_constants.dart';
import '../../core/routes/app_routes.dart';
import '../../core/widgets/clinical_subject_selector.dart';
import '../../core/widgets/patient_avatar_helper.dart';
import '../../data/models/clinical_models.dart';
import '../../data/services/careid_api_services.dart';
import '../../core/services/session_service.dart';

/// Pixel-accurate implementation of Figma Node 10:1635
/// "Patient Profile - Medical Overview"
class PatientProfileScreen extends StatefulWidget {
  final dynamic patientArg;

  const PatientProfileScreen({super.key, this.patientArg});

  @override
  State<PatientProfileScreen> createState() => _PatientProfileScreenState();
}

class _PatientProfileScreenState extends State<PatientProfileScreen> {
  int _selectedTabIndex = 0;
  Map<String, dynamic>? _patientDetail;
  Map<String, dynamic>? _latestVitals;
  List<Map<String, dynamic>> _medications = [];
  List<Map<String, dynamic>> _insuranceCards = [];
  String? _authToken;
  String _doctorName = 'Dr. Attending Physician';

  Patient? _activePatient;
  String? _loadedSubjectKey;
  List<ClinicalSubject> _availableSubjects = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final patient = _resolveInitialPatient();
      if (patient != null && patient.id.isNotEmpty) {
        SessionService().recordViewedPatient(patient.id);
      }
    });
    _loadDoctorInfo();
  }

  Future<void> _loadDoctorInfo() async {
    final name = await SessionService().getDoctorName();
    if (name.isNotEmpty && mounted) {
      setState(() {
        _doctorName = name;
      });
    }
  }

  Patient? _resolveInitialPatient() {
    final raw = widget.patientArg ?? ModalRoute.of(context)?.settings.arguments;
    if (raw is Patient) return raw;
    if (raw is Map) {
      if (raw['patient'] is Patient) return raw['patient'] as Patient;
      final fmId = raw['familyMemberId']?.toString();
      final subjType = (raw['clinicalSubjectType'] ??
              raw['recipientType'] ??
              ((fmId != null && fmId.isNotEmpty) ? 'FAMILY_MEMBER' : 'SELF'))
          .toString()
          .toUpperCase();
      final isFam = subjType == 'FAMILY_MEMBER' || (fmId != null && fmId.isNotEmpty);
      final bookingId = (raw['bookingAccountId'] ??
              raw['patientProfileId'] ??
              (!isFam ? (raw['patientId'] ?? raw['id']) : null))
          ?.toString();
      final subjId = (raw['clinicalSubjectId'] ??
              (isFam ? fmId : bookingId) ??
              raw['patientId'] ??
              raw['id'])
          ?.toString() ??
          '';
      if (subjId.isEmpty && (bookingId == null || bookingId.isEmpty)) return null;
      return Patient(
        id: subjId.isNotEmpty ? subjId : bookingId!,
        name: (raw['clinicalSubjectName'] ??
                raw['patientName'] ??
                raw['fullName'] ??
                'CareID Patient')
            .toString(),
        age: 0,
        gender: (raw['gender'] ?? 'Not Specified').toString(),
        bloodGroup: (raw['bloodGroup'] ?? '').toString(),
        careId: (raw['careId'] ?? raw['careIdNumber'] ?? '').toString(),
        clinicalSubjectType: isFam ? 'FAMILY_MEMBER' : 'SELF',
        clinicalSubjectId: subjId.isNotEmpty ? subjId : bookingId,
        familyMemberId: isFam ? fmId : null,
        bookingAccountId: bookingId,
        guardianName: raw['guardianName']?.toString(),
        relationship: raw['relationship']?.toString(),
      );
    }
    if (raw is String && raw.isNotEmpty) {
      return Patient(
        id: raw,
        name: 'CareID Patient',
        age: 0,
        gender: 'Not Specified',
        bloodGroup: '',
        careId: '',
      );
    }
    return null;
  }

  String _subjectKeyFor(Patient p) =>
      '${p.isFamilyMember ? 'FAMILY_MEMBER' : 'SELF'}:${p.resolvedBookingAccountId}:${p.familyMemberId ?? 'SELF'}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final resolved = _activePatient ?? _resolveInitialPatient();
    if (resolved == null) {
      if (_loadedSubjectKey != null) {
        _loadedSubjectKey = null;
        _patientDetail = null;
        _latestVitals = null;
        _medications = [];
        _insuranceCards = [];
        _recordsList = [];
        _timelineEvents = [];
        _availableSubjects = [];
      }
      return;
    }
    final key = _subjectKeyFor(resolved);
    if (_loadedSubjectKey != key) {
      _loadedSubjectKey = key;
      _activePatient = resolved;
      _patientDetail = null;
      _latestVitals = null;
      _medications = [];
      _insuranceCards = [];
      _recordsList = [];
      _timelineEvents = [];
      _loadPatientData(resolved);
    }
  }

  void _onSubjectChanged(ClinicalSubject subject) {
    final isFam = subject.isFamilyMember;
    final fmId = isFam ? subject.familyMemberId : null;
    if (isFam && (fmId == null || fmId.isEmpty)) return;
    final nextId = (isFam && fmId != null && fmId.isNotEmpty)
        ? fmId
        : subject.patientProfileId;
    final nextPatient = Patient(
      id: nextId,
      name: subject.displayName,
      age: 0,
      gender: 'Not Specified',
      bloodGroup: '',
      careId: '',
      clinicalSubjectType: subject.normalizedSubjectType,
      clinicalSubjectId: nextId,
      familyMemberId: fmId,
      bookingAccountId: subject.patientProfileId,
      guardianName: subject.bookingUserName,
      relationship: subject.relationship,
    );
    final nextKey = _subjectKeyFor(nextPatient);
    if (_loadedSubjectKey == nextKey) return;
    setState(() {
      _activePatient = nextPatient;
      _loadedSubjectKey = nextKey;
      _patientDetail = null;
      _latestVitals = null;
      _medications = [];
      _insuranceCards = [];
      _recordsList = [];
      _timelineEvents = [];
    });
    _loadPatientData(nextPatient);
  }

  List<Map<String, dynamic>> _recordsList = [];
  List<Map<String, dynamic>> _timelineEvents = [];

  Future<void> _loadPatientData(Patient patient) async {
    final requestSubjectKey = _subjectKeyFor(patient);
    if (patient.id.isNotEmpty && !patient.id.startsWith('p-figma')) {
      try {
        final docService = DoctorService();
        final token = await SessionService().getAccessToken();
        final isFamily = patient.isFamilyMember;
        final fmId = patient.familyMemberId ?? '';

        Map<String, dynamic> detail = {};
        List<Map<String, dynamic>> vitalsList = [];
        List<Map<String, dynamic>> prescList = [];
        List<Map<String, dynamic>> insList = [];
        List<Map<String, dynamic>> recs = [];
        List<Map<String, dynamic>> times = [];

        if (isFamily && fmId.isNotEmpty) {
          final results = await Future.wait([
            docService
                .getFamilyClinicalSubjectProfile(fmId)
                .catchError((_) => <String, dynamic>{}),
            docService
                .getFamilyClinicalSubjectVitals(fmId)
                .catchError((_) => <Map<String, dynamic>>[]),
            docService
                .getFamilyClinicalSubjectPrescriptions(fmId)
                .catchError((_) => <Map<String, dynamic>>[]),
            docService
                .getFamilyClinicalSubjectMedicalRecords(fmId)
                .catchError((_) => <Map<String, dynamic>>[]),
          ]);
          detail = results[0] as Map<String, dynamic>;
          vitalsList = results[1] as List<Map<String, dynamic>>;
          prescList = results[2] as List<Map<String, dynamic>>;
          recs = results[3] as List<Map<String, dynamic>>;
        } else {
          final bookingId = patient.resolvedBookingAccountId;
          final results = await Future.wait([
            docService
                .getPatientById(bookingId)
                .catchError((_) => <String, dynamic>{}),
            docService
                .getPatientVitals(bookingId)
                .catchError((_) => <Map<String, dynamic>>[]),
            docService
                .getPatientPrescriptions(bookingId)
                .catchError((_) => <Map<String, dynamic>>[]),
            docService
                .getPatientInsuranceCards(bookingId)
                .catchError((_) => <Map<String, dynamic>>[]),
            docService
                .getPatientMedicalRecords(bookingId)
                .catchError((_) => <Map<String, dynamic>>[]),
            docService
                .getPatientTimeline(bookingId)
                .catchError((_) => <Map<String, dynamic>>[]),
          ]);
          detail = results[0] as Map<String, dynamic>;
          vitalsList = results[1] as List<Map<String, dynamic>>;
          prescList = results[2] as List<Map<String, dynamic>>;
          insList = results[3] as List<Map<String, dynamic>>;
          recs = results[4] as List<Map<String, dynamic>>;
          times = results[5] as List<Map<String, dynamic>>;
        }

        if (mounted && _loadedSubjectKey == requestSubjectKey) {
          final List<Map<String, dynamic>> activeMeds = [];
          for (final presc in prescList) {
            final items = (presc['medications'] as List?) ?? (presc['items'] as List?);
            if (items != null && items.isNotEmpty) {
              for (final it in items) {
                if (it is Map<String, dynamic>) {
                  activeMeds.add({
                    ...it,
                    'prescribedBy': it['prescribedBy'] ?? presc['prescribedBy'] ?? presc['doctorName'],
                    'reportDate': it['reportDate'] ?? presc['reportDate'] ?? presc['createdAt'],
                    'prescriptionStatus': presc['status'],
                  });
                }
              }
            } else if (presc['drugName'] != null ||
                presc['medicationName'] != null ||
                presc['name'] != null ||
                presc['title'] != null) {
              activeMeds.add(presc);
            }
          }

          final subjects = List<ClinicalSubject>.from(_availableSubjects);
          if (!isFamily && detail.isNotEmpty) {
            final selfName = (detail['fullName'] ??
                    '${detail['firstName'] ?? ''} ${detail['lastName'] ?? ''}')
                .toString()
                .trim();
            final bookingId = patient.resolvedBookingAccountId;
            final members = detail['familyMembers'];
            if (members is List && members.isNotEmpty) {
              subjects.clear();
              subjects.add(
                ClinicalSubject(
                  subjectType: 'SELF',
                  patientProfileId: bookingId,
                  displayName: selfName.isNotEmpty ? selfName : patient.name,
                ),
              );
              for (final m in members) {
                if (m is Map) {
                  final mId = m['id']?.toString() ?? '';
                  if (mId.isEmpty) continue;
                  final mName = (m['fullName'] ??
                          '${m['firstName'] ?? ''} ${m['lastName'] ?? ''}')
                      .toString()
                      .trim();
                  subjects.add(
                    ClinicalSubject(
                      subjectType: 'FAMILY_MEMBER',
                      patientProfileId: bookingId,
                      familyMemberId: mId,
                      displayName: mName.isNotEmpty ? mName : 'Dependent',
                      bookingUserName: selfName.isNotEmpty ? selfName : null,
                      relationship: m['relationship']?.toString(),
                    ),
                  );
                }
              }
            }
          }

          setState(() {
            _authToken = token;
            _patientDetail = detail.isNotEmpty ? detail : null;
            _latestVitals = vitalsList.isNotEmpty ? vitalsList.first : null;
            _medications = activeMeds;
            _insuranceCards = insList;
            _recordsList = recs;
            _timelineEvents = times;
            _availableSubjects = subjects;
            if (detail.isNotEmpty && _activePatient != null) {
              final dName = (detail['fullName'] ??
                      '${detail['firstName'] ?? ''} ${detail['lastName'] ?? ''}')
                  .toString()
                  .trim();
              final dCareId = (detail['careIdNumber'] ??
                      detail['patientNumber'] ??
                      detail['mrn'] ??
                      '')
                  .toString()
                  .trim();
              _activePatient = _activePatient!.copyWith(
                name: dName.isNotEmpty ? dName : _activePatient!.name,
                careId: dCareId.isNotEmpty ? dCareId : _activePatient!.careId,
                gender: detail['gender']?.toString() ?? _activePatient!.gender,
                bloodGroup: detail['bloodGroup']?.toString() ?? _activePatient!.bloodGroup,
                guardianName: detail['guardianName']?.toString() ?? _activePatient!.guardianName,
                relationship: detail['relationship']?.toString() ?? _activePatient!.relationship,
              );
            }
          });
        }
      } catch (_) {}
    }
  }

  static const List<String> _tabs = [
    'Overview',
    'Records',
    'Labs',
    'Prescriptions',
    'Insurance',
    'Timeline',
  ];

  String? _getAuthorizedPhotoUrl(Patient patient) {
    if (_patientDetail != null) {
      final photo = _patientDetail!['photoUrl'] ??
          _patientDetail!['profilePhotoUrl'] ??
          _patientDetail!['avatarUrl'] ??
          _patientDetail!['photoKey'];
      final resolved = PatientAvatarHelper.resolvePhotoUrl(photo?.toString());
      if (resolved != null) return resolved;
    }
    return PatientAvatarHelper.resolvePhotoUrl(patient.avatarUrl);
  }

  int? _calculateAge(Patient patient) {
    DateTime? dob;
    if (_patientDetail != null && _patientDetail!['dateOfBirth'] != null) {
      dob = DateTime.tryParse(_patientDetail!['dateOfBirth'].toString());
    }
    if (dob != null) {
      final today = DateTime.now();
      int age = today.year - dob.year;
      if (today.month < dob.month || (today.month == dob.month && today.day < dob.day)) {
        age--;
      }
      return age >= 0 ? age : null;
    }
    if (patient.age > 0) return patient.age;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final patient = _activePatient ?? _resolveInitialPatient();

    if (patient == null) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8F9FA),
        body: SafeArea(
          child: Column(
            children: [
              _buildTopAppBar(context),
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.person_search_outlined,
                          size: 56,
                          color: Color(0xFF7A7583),
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'No Patient Selected',
                          style: TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF191C1D),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Select a patient from the directory or scan a CareID QR code to view clinical records.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 14,
                            color: Color(0xFF494552),
                          ),
                        ),
                        const SizedBox(height: 20),
                        ElevatedButton(
                          onPressed: () {
                            Navigator.pushNamed(context, AppRoutes.patientDirectory);
                          },
                          child: const Text('Open Patient Directory'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final currentSubject = ClinicalSubject(
      subjectType: patient.isFamilyMember ? 'FAMILY_MEMBER' : 'SELF',
      patientProfileId: patient.resolvedBookingAccountId,
      familyMemberId: patient.familyMemberId,
      displayName: patient.name,
      bookingUserName: patient.guardianName,
      relationship: patient.relationship,
    );

    return Scaffold(
      // Gradient background matching Figma node 10:1635
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment(-0.6, -1.0),
            end: Alignment(0.6, 1.0),
            colors: [
              Color(0xFFFFF7ED), // rgb(255, 247, 237)
              Color(0xFFF5F3FF), // rgb(245, 243, 255)
            ],
            stops: [0.0, 0.5],
          ),
        ),
        child: Stack(
          children: [
            // Main Content Area
            Positioned.fill(
              child: SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    // Top App Bar (Node 10:1661)
                    _buildTopAppBar(context),

                    // Scrollable Cards List
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 20, 16, 120),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 358),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ClinicalSubjectSelector(
                                  selected: currentSubject,
                                  subjects: _availableSubjects,
                                  onChanged: _onSubjectChanged,
                                ),
                                const SizedBox(height: 12),

                                // 1. Patient Header Card (Node 10:1674)
                                _buildPatientHeaderCard(patient),

                                const SizedBox(height: 16),

                                // 2. Scrollable Tabs (Node 10:1694)
                                _buildScrollableTabs(context, patient),

                                const SizedBox(height: 16),

                                // Dynamic Tab Content
                                ..._buildTabContent(context, patient),

                                const SizedBox(height: 24),

                                // 10. Action Buttons (Nodes 10:1885 & 10:1881)
                                _buildActionButtons(context, patient),

                                const SizedBox(height: 16),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Floating Bottom Navigation Shell (Node 10:1636)
            Positioned(
              left: 0,
              right: 0,
              bottom: 18,
              child: Center(child: _buildBottomNav(context)),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // TOP APP BAR (Node 10:1661)
  // ==========================================
  Widget _buildTopAppBar(BuildContext context) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: Color(0xFFF8F9FA),
        border: Border(bottom: BorderSide(color: Color(0xFFCBC4D4), width: 1)),
        boxShadow: [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            offset: Offset(0, 1),
            blurRadius: 1,
          ),
        ],
      ),
      child: Row(
        children: [
          // Back Button (Node 10:1662)
          IconButton(
            icon: const Icon(
              Icons.arrow_back,
              size: 20,
              color: Color(0xFF191C1D),
            ),
            padding: const EdgeInsets.all(8),
            constraints: const BoxConstraints(),
            onPressed: () => Navigator.maybePop(context),
            tooltip: 'Back',
          ),
          const SizedBox(width: 8),

          // Title (Node 10:1666)
          const Expanded(
            child: Text(
              'Patient Profile',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 20,
                fontWeight: FontWeight.w600,
                height: 28 / 20,
                color: Color(0xFF191C1D),
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),

          // Right Action Icons (Node 10:1667)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Notification Bell with Badge (Node 10:1668)
              Stack(
                clipBehavior: Clip.none,
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.notifications_none_rounded,
                      size: 22,
                      color: Color(0xFF191C1D),
                    ),
                    padding: const EdgeInsets.all(8),
                    constraints: const BoxConstraints(),
                    onPressed: () {
                      Navigator.pushNamed(
                        context,
                        AppRoutes.notificationCenter,
                      );
                    },
                    tooltip: 'Notifications',
                  ),
                  Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: const Color(0xFFBA1A1A),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFF8F9FA),
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 8),

              // Doctor Profile Avatar (Node 10:1672)
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFE8DDFF),
                  border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
                ),
                child: const Icon(
                  Icons.person,
                  size: 18,
                  color: Color(0xFF28006D),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================
  // CARD 1: PATIENT HEADER CARD (Node 10:1674)
  // ==========================================
  Widget _buildPatientHeaderCard(Patient patient) {
    final photoUrl = _getAuthorizedPhotoUrl(patient);
    final calculatedAge = _calculateAge(patient);
    final ageText = calculatedAge != null ? '$calculatedAge Years' : 'Age Unavailable';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            // Top Right Corner Radial Overlay (Node 10:1675)
            Positioned(
              top: 0,
              right: 0,
              child: Container(
                width: 128,
                height: 128,
                decoration: const BoxDecoration(
                  color: Color(0x0D28006D), // rgba(40,0,109,0.05)
                  borderRadius: BorderRadius.only(
                    bottomLeft: Radius.circular(100),
                  ),
                ),
              ),
            ),

            // Card Content
            Padding(
              padding: const EdgeInsets.all(21),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Avatar Box (Node 10:1676)
                  Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFFE1E3E4),
                        width: 1,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x0D000000),
                          blurRadius: 2,
                          offset: Offset(0, 1),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: PatientAvatarHelper.buildAvatar(
                        name: patient.name,
                        photoUrl: photoUrl,
                        authToken: _authToken,
                        radius: 44,
                        backgroundColor: const Color(0xFFE8DDFF),
                        textColor: const Color(0xFF28006D),
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Name and Verified Checkmark (Node 10:1678)
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          patient.name,
                          style: const TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 24,
                            fontWeight: FontWeight.w600,
                            height: 32 / 24,
                            color: Color(0xFF191C1D),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Verified badge (Node 10:1681)
                      const Icon(
                        Icons.verified,
                        size: 20,
                        color: Color(0xFF006971),
                      ),
                    ],
                  ),

                  const SizedBox(height: 4),

                  // Care ID (Node 10:1683)
                  Row(
                    children: [
                      const Icon(
                        Icons.badge_outlined,
                        size: 15,
                        color: Color(0xFF494552),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          patient.careId.startsWith('CR-')
                              ? patient.careId
                              : 'CR-${patient.careId}',
                          style: const TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 14,
                            fontWeight: FontWeight.w400,
                            height: 20 / 14,
                            color: Color(0xFF494552),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  // Demographic Pills (Node 10:1687)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      // Age Pill (Node 10:1688)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE1E3E4),
                          borderRadius: BorderRadius.circular(9999),
                          border: Border.all(
                            color: const Color(0xFFCBC4D4),
                            width: 1,
                          ),
                        ),
                        child: Text(
                          ageText,
                          style: const TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 0.5,
                            height: 16 / 12,
                            color: Color(0xFF494552),
                          ),
                        ),
                      ),

                      // Gender Pill (Node 10:1690)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE1E3E4),
                          borderRadius: BorderRadius.circular(9999),
                          border: Border.all(
                            color: const Color(0xFFCBC4D4),
                            width: 1,
                          ),
                        ),
                        child: Text(
                          patient.gender,
                          style: const TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 0.5,
                            height: 16 / 12,
                            color: Color(0xFF494552),
                          ),
                        ),
                      ),

                      // Blood Group Pill (Node 10:1692)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF76F1FF),
                          borderRadius: BorderRadius.circular(9999),
                          border: Border.all(
                            color: const Color(
                              0x33006971,
                            ), // rgba(0,105,113,0.2)
                            width: 1,
                          ),
                        ),
                        child: Text(
                          patient.bloodGroup.contains('Positive')
                              ? patient.bloodGroup
                              : '${patient.bloodGroup} Positive',
                          style: const TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 0.5,
                            height: 16 / 12,
                            color: Color(0xFF006D76),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // SCROLLABLE TABS (Node 10:1694)
  // ==========================================
  Widget _buildScrollableTabs(BuildContext context, Patient patient) {
    return Container(
      height: 38,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFE1E3E4), width: 1)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: List.generate(_tabs.length, (index) {
            final tabTitle = _tabs[index];
            final isSelected = _selectedTabIndex == index;

            return GestureDetector(
              onTap: () {
                setState(() {
                  _selectedTabIndex = index;
                });
              },
              behavior: HitTestBehavior.opaque,
              child: Container(
                margin: const EdgeInsets.only(right: 20),
                padding: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: isSelected
                          ? const Color(0xFF28006D)
                          : Colors.transparent,
                      width: 2,
                    ),
                  ),
                ),
                child: Text(
                  tabTitle,
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 14,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    letterSpacing: 0.1,
                    height: 20 / 14,
                    color: isSelected
                        ? const Color(0xFF28006D)
                        : const Color(0xFF494552),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  List<Widget> _buildTabContent(BuildContext context, Patient patient) {
    switch (_selectedTabIndex) {
      case 1: // Records
        return [
          _buildRecordsTabContent(context, patient),
        ];
      case 2: // Labs
        return [
          _buildLabsTabContent(context, patient),
        ];
      case 3: // Prescriptions
        return [
          _buildPrescriptionsTabContent(context, patient),
        ];
      case 4: // Insurance
        return [
          _buildInsuranceCard(),
        ];
      case 5: // Timeline
        return [
          _buildTimelineTabContent(context, patient),
        ];
      case 0: // Overview
      default:
        return [
          _buildClinicalAlertsCard(patient),
          const SizedBox(height: 16),
          _buildOtherRelevantInfoCard(patient),
          const SizedBox(height: 16),
          _buildLatestVitalsSection(),
          const SizedBox(height: 16),
          _buildInternalReviewCommentsCard(context),
          const SizedBox(height: 16),
          _buildCurrentMedicationsCard(context),
          const SizedBox(height: 16),
          _buildInsuranceCard(),
          const SizedBox(height: 16),
          _buildCareTeamCard(),
        ];
    }
  }

  Widget _buildRecordsTabContent(BuildContext context, Patient patient) {
    if (_recordsList.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
        ),
        child: const Center(
          child: Text(
            'No medical records recorded for this patient.',
            style: TextStyle(fontFamily: 'Plus Jakarta Sans', color: Color(0xFF7A7583)),
          ),
        ),
      );
    }

    return Column(
      children: _recordsList.map((rec) {
        final recId = rec['id']?.toString() ?? '';
        final title = rec['title']?.toString() ?? 'Clinical Record';
        final category = rec['category']?.toString() ?? rec['recordType']?.toString() ?? 'GENERAL_MEDICAL';
        final encounters = rec['encounters'] as List?;
        String doctorName = 'Not recorded';
        String facility = 'CareID Facility';
        if (encounters != null && encounters.isNotEmpty && encounters.first is Map) {
          final enc = encounters.first as Map;
          if (enc['providerName'] != null && enc['providerName'].toString().isNotEmpty) {
            doctorName = enc['providerName'].toString();
          }
          if (enc['facilityName'] != null && enc['facilityName'].toString().isNotEmpty) {
            facility = enc['facilityName'].toString();
          }
        } else if (rec['facility'] is Map && rec['facility']['name'] != null) {
          facility = rec['facility']['name'].toString();
        }
        final dateRaw = rec['recordedAt']?.toString() ?? rec['createdAt']?.toString() ?? '';
        final date = dateRaw.length >= 10 ? dateRaw.substring(0, 10) : 'Recent';
        final summary = rec['chiefComplaint']?.toString() ??
            rec['clinicalNotes']?.toString() ??
            rec['treatmentPlan']?.toString() ??
            title;
        final status = rec['status']?.toString() ?? 'FINAL';
        final attachments = rec['attachments'] as List?;
        final hasDoc = attachments != null && attachments.isNotEmpty;
        String? docUrl;
        String? mime;
        String? origName;
        int? fSize;
        if (hasDoc && attachments.first is Map) {
          final att = attachments.first as Map;
          final rawUrl = att['storageUrl'] ?? att['url'] ?? att['fileUrl'];
          if (rawUrl != null && rawUrl.toString().isNotEmpty) {
            final s = rawUrl.toString();
            if (s.startsWith('http')) {
              docUrl = s;
            } else {
              var base = ApiConstants.baseUrl;
              if (base.endsWith('/api/v1') && s.startsWith('/api/v1/')) {
                base = base.substring(0, base.length - '/api/v1'.length);
              }
              docUrl = '$base${s.startsWith('/') ? s : '/$s'}';
            }
          }
          mime = att['mimeType']?.toString();
          origName = att['originalName']?.toString() ?? att['fileName']?.toString();
          if (att['fileSize'] is int) fSize = att['fileSize'] as int;
        }

        final recordItem = MedicalRecordItem(
          id: recId,
          patientId: patient.id,
          patientName: patient.name,
          title: title,
          category: category,
          date: date,
          doctor: doctorName,
          facility: facility,
          summary: summary,
          flags: [category, status],
          hasDocument: hasDoc,
          documentUrl: docUrl,
          mimeType: mime,
          originalFileName: origName,
          fileSize: fSize,
        );

        void openSelectedRecord() {
          if (recId.isEmpty) return;
          Navigator.pushNamed(
            context,
            AppRoutes.medicalRecordDetails,
            arguments: recordItem,
          );
        }

        return GestureDetector(
          onTap: openSelectedRecord,
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
            ),
            child: Row(
              children: [
                const Icon(Icons.description_outlined, color: Color(0xFF006971), size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: Color(0xFF191C1D),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$facility • $date',
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 12,
                          color: Color(0xFF7A7583),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right_rounded, color: Color(0xFF494552)),
                  onPressed: openSelectedRecord,
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildLabsTabContent(BuildContext context, Patient patient) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
      ),
      child: Column(
        children: [
          const Icon(Icons.science_outlined, size: 36, color: Color(0xFF006971)),
          const SizedBox(height: 12),
          const Text(
            'Diagnostic Lab Results',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFF191C1D),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'All official pathology and biochemistry reports for this patient.',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontSize: 13, color: Color(0xFF7A7583)),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () => Navigator.pushNamed(context, AppRoutes.uploadCenter, arguments: patient),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF28006D),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9999)),
            ),
            child: const Text('Open Lab Center', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildPrescriptionsTabContent(BuildContext context, Patient patient) {
    if (_medications.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
        ),
        child: const Center(
          child: Text(
            'No active prescriptions recorded.',
            style: TextStyle(fontFamily: 'Plus Jakarta Sans', color: Color(0xFF7A7583)),
          ),
        ),
      );
    }

    return Column(
      children: [
        ..._medications.map((m) {
          final drug = m['drugName'] ?? m['name'] ?? m['medicationName'] ?? m['title'] ?? 'Prescription';
          final dose = m['dosage'] ?? '';
          final freq = m['frequency'] ?? m['description'] ?? m['instructions'] ?? m['notes'] ?? 'As directed';
          final clinician = m['prescribedBy'] ?? m['doctorName'];
          final dateRaw = m['reportDate']?.toString() ?? m['createdAt']?.toString();
          final dateStr = (dateRaw != null && dateRaw.length >= 10) ? dateRaw.substring(0, 10) : null;
          final metaLine = [
            if (clinician != null && clinician.toString().isNotEmpty) clinician.toString(),
            ?dateStr,
            if (m['prescriptionStatus'] != null) m['prescriptionStatus'].toString(),
          ].join(' • ');
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.medication_rounded, color: Color(0xFF5B14B8), size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$drug $dose'.trim(),
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: Color(0xFF191C1D),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        freq.toString(),
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 12,
                          color: Color(0xFF7A7583),
                        ),
                      ),
                      if (metaLine.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          metaLine,
                          style: const TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 11,
                            color: Color(0xFF494552),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        }),
        const SizedBox(height: 8),
        Center(
          child: TextButton(
            onPressed: () => Navigator.pushNamed(context, AppRoutes.prescriptionHistory, arguments: patient),
            child: const Text('View Full Prescription History', style: TextStyle(color: Color(0xFF28006D))),
          ),
        ),
      ],
    );
  }

  Widget _buildTimelineTabContent(BuildContext context, Patient patient) {
    String registrationDuration = 'Registered Patient';
    if (_patientDetail != null && _patientDetail!['createdAt'] != null) {
      final regDate = DateTime.tryParse(_patientDetail!['createdAt'].toString());
      if (regDate != null) {
        final days = DateTime.now().difference(regDate).inDays;
        if (days == 0) {
          registrationDuration = 'Registered Today';
        } else if (days < 30) {
          registrationDuration = 'Registered $days days ago';
        } else if (days < 365) {
          final months = (days / 30).floor();
          registrationDuration = 'CareID Member for $months ${months == 1 ? "month" : "months"}';
        } else {
          final years = (days / 365).floor();
          registrationDuration = 'CareID Member for $years ${years == 1 ? "year" : "years"}';
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F4F5),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE1E3E4)),
          ),
          child: Row(
            children: [
              const Icon(Icons.history_rounded, size: 20, color: Color(0xFF006971)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  registrationDuration,
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF006971),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_timelineEvents.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
            ),
            child: const Center(
              child: Text(
                'No longitudinal clinical events recorded.',
                style: TextStyle(fontFamily: 'Plus Jakarta Sans', color: Color(0xFF7A7583)),
              ),
            ),
          )
        else
          ..._timelineEvents.map((ev) {
            final type = ev['type']?.toString() ?? ev['eventType']?.toString() ?? 'Clinical Event';
            final title = ev['title']?.toString() ?? ev['description']?.toString() ?? type;
            final date = ev['date']?.toString() ?? ev['recordedAt']?.toString() ?? 'Past Event';

            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Color(0xFF006971),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            color: Color(0xFF191C1D),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          date.length >= 10 ? date.substring(0, 10) : date,
                          style: const TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 12,
                            color: Color(0xFF7A7583),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  // ==========================================
  // CARD 2: CLINICAL ALERTS / ALLERGIES (Node 10:1708)
  // ==========================================
  Widget _buildClinicalAlertsCard(Patient patient) {
    List<String> allergies = patient.allergies;
    if (_patientDetail != null && _patientDetail!['knownAllergies'] is List) {
      final list = (_patientDetail!['knownAllergies'] as List).map((e) => e.toString()).toList();
      if (list.isNotEmpty) allergies = list;
    }
    if (allergies.isEmpty && patient.id.startsWith('p-figma')) {
      allergies = const ['Penicillin', 'Latex', 'Peanuts'];
    }

    return Container(
      decoration: BoxDecoration(
        color: const Color(0x66FFDAD6), // rgba(255,218,214,0.4)
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFFFDAD6), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ],
      ),
      padding: const EdgeInsets.all(21),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Warning Icon Circle Badge (Node 10:1709)
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: Color(0xFFBA1A1A),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Color(0x0D000000),
                  blurRadius: 1,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            child: const Center(
              child: Icon(
                Icons.warning_amber_rounded,
                color: Colors.white,
                size: 22,
              ),
            ),
          ),

          const SizedBox(width: 16),

          // Content
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title (Node 10:1714)
                const Text(
                  'Known Allergies',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    height: 24 / 16,
                    color: Color(0xFF93000A),
                  ),
                ),

                const SizedBox(height: 10),

                // Allergy Chips (Node 10:1715)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: allergies.map((allergy) {
                    IconData icon = Icons.medication_rounded;
                    if (allergy.toLowerCase().contains('latex')) {
                      icon = Icons.shield_outlined;
                    } else if (allergy.toLowerCase().contains('peanut')) {
                      icon = Icons.spa_outlined;
                    }

                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFDAD6),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: const Color(0x33BA1A1A), // rgba(186,26,26,0.2)
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 13, color: const Color(0xFF93000A)),
                          const SizedBox(width: 5),
                          Text(
                            allergy,
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 0.5,
                              height: 16 / 12,
                              color: Color(0xFF93000A),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // CARD 3: OTHER RELEVANT INFO (Node 10:1728)
  // ==========================================
  Widget _buildOtherRelevantInfoCard(Patient patient) {
    String weightText = 'Not recorded';
    String heightText = 'Not recorded';
    if (_latestVitals != null) {
      if (_latestVitals!['weightKg'] != null) {
        weightText = '${_latestVitals!['weightKg']} kg';
      }
      if (_latestVitals!['heightCm'] != null) {
        heightText = '${_latestVitals!['heightCm']} cm';
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFF6CC),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFF0CC59), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 1,
            offset: Offset(0, 1),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Title (Node 10:1730)
          const Text(
            'Other Relevant Info',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.w600,
              height: 24 / 16,
              color: Color(0xFFF59E0B),
            ),
          ),

          const SizedBox(height: 14),

          // 1. Weight Row (Node 10:1732)
          _buildInfoRow(label: 'Weight', pillText: weightText),

          const SizedBox(height: 10),

          // 2. Height Row (Node 10:1737)
          _buildInfoRow(label: 'Height', pillText: heightText),

          const SizedBox(height: 10),

          // 3. Behaviour Row (Node 10:1742)
          _buildInfoRow(label: 'Behavoiour', pillText: 'Normal'),

          const SizedBox(height: 10),

          // 4. Blood Type Row (Node 10:1747)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF3F4F5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE1E3E4), width: 1),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Blood Type',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.1,
                          height: 20 / 14,
                          color: Color(0xFF494552),
                        ),
                      ),
                      Text(
                        patient.bloodGroup.contains('Positive')
                            ? patient.bloodGroup
                            : '${patient.bloodGroup} Positive',
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                          height: 20 / 14,
                          color: Color(0xFF494552),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDE68A),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: const Text(
                    'Recorded',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.5,
                      height: 16 / 12,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow({required String label, required String pillText}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE1E3E4), width: 1),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 14,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.1,
                height: 20 / 14,
                color: Color(0xFF494552),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFFDE68A),
              borderRadius: BorderRadius.circular(9999),
            ),
            child: Text(
              pillText,
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 12,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.5,
                height: 16 / 12,
                color: Color(0xFF92400E),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // SECTION 5: LATEST VITALS BENTO GRID (Node 10:1753)
  // ==========================================
  Widget _buildLatestVitalsSection() {
    String bpVal = '—';
    String hrVal = '—';
    String spo2Val = '—';
    String tempVal = '—';

    if (_latestVitals != null && _latestVitals!.isNotEmpty) {
      if (_latestVitals!['bloodPressure'] != null) {
        bpVal = _latestVitals!['bloodPressure'].toString().replaceAll(' mmHg', '');
      } else if (_latestVitals!['systolicBp'] != null && _latestVitals!['diastolicBp'] != null) {
        bpVal = '${_latestVitals!['systolicBp']}/${_latestVitals!['diastolicBp']}';
      }
      if (_latestVitals!['pulseBpm'] != null) {
        hrVal = '${_latestVitals!['pulseBpm']}';
      }
      if (_latestVitals!['oxygenSaturation'] != null) {
        spo2Val = '${_latestVitals!['oxygenSaturation']}';
      }
      if (_latestVitals!['temperatureC'] != null) {
        final c = double.tryParse(_latestVitals!['temperatureC'].toString());
        if (c != null) {
          final f = (c * 9 / 5) + 32;
          tempVal = f.toStringAsFixed(1);
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Heading (Node 10:1755)
        const Text(
          'Latest Vitals',
          style: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 16,
            fontWeight: FontWeight.w600,
            height: 24 / 16,
            color: Color(0xFF191C1D),
          ),
        ),

        const SizedBox(height: 12),

        // Row 1: Blood Pressure & Heart Rate
        Row(
          children: [
            // 1. Blood Pressure (Node 10:1757)
            Expanded(
              child: Container(
                height: 112,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFDAD6),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0D000000),
                      blurRadius: 2,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: const [
                        Icon(
                          Icons.favorite_outline,
                          size: 16,
                          color: Color(0xFFBA1A1A),
                        ),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'BLOOD PRESSURE',
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.6,
                              color: Color(0xFF494552),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            bpVal,
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 22,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF191C1D),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Text(
                            'mmHg',
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              color: Color(0xFF494552),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(width: 14),

            // 2. Heart Rate (Node 10:1767)
            Expanded(
              child: Container(
                height: 112,
                decoration: BoxDecoration(
                  color: const Color(0x26006971), // rgba(0,105,113,0.15)
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0D000000),
                      blurRadius: 2,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: const [
                        Icon(
                          Icons.show_chart_rounded,
                          size: 16,
                          color: Color(0xFF006971),
                        ),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'HEART RATE',
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.6,
                              color: Color(0xFF494552),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            hrVal,
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 22,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF191C1D),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Text(
                            'bpm',
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              color: Color(0xFF494552),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 14),

        // Row 2: Temp & SpO2
        Row(
          children: [
            // 3. Temp (Node 10:1776)
            Expanded(
              child: Container(
                height: 112,
                decoration: BoxDecoration(
                  color: const Color(0xFFE8DDFF),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0D000000),
                      blurRadius: 2,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: const [
                        Icon(
                          Icons.thermostat_outlined,
                          size: 16,
                          color: Color(0xFF28006D),
                        ),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'TEMP',
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.6,
                              color: Color(0xFF494552),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            tempVal,
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 22,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF191C1D),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Text(
                            '°F',
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              color: Color(0xFF494552),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(width: 14),

            // 4. SpO2 (Node 10:1786)
            Expanded(
              child: Container(
                height: 112,
                decoration: BoxDecoration(
                  color: const Color(0x8076F1FF), // rgba(118,241,255,0.5)
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0D000000),
                      blurRadius: 2,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: const [
                        Icon(
                          Icons.air_rounded,
                          size: 16,
                          color: Color(0xFF006971),
                        ),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'SPO2',
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.6,
                              color: Color(0xFF494552),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            spo2Val,
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 22,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF191C1D),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Text(
                            '%',
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                              color: Color(0xFF494552),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ==========================================
  // CARD 5: INTERNAL REVIEW COMMENTS (Node 10:1797)
  // ==========================================
  Widget _buildInternalReviewCommentsCard(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 1,
            offset: Offset(0, 1),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Heading (Node 10:1798)
          Row(
            children: const [
              Icon(
                Icons.mode_comment_outlined,
                size: 20,
                color: Color(0xFF191C1D),
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Internal Review Comments',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    height: 24 / 16,
                    color: Color(0xFF191C1D),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Empty State Container (Node 10:1802)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFF8F9FA),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE1E3E4), width: 1),
            ),
            child: Column(
              children: [
                // Header Row (Node 10:1803)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        color: Color(0xFF28006D),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.chat_bubble_outline_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text(
                            'No internal comments yet',
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              height: 20 / 14,
                              color: Color(0xFF191C1D),
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Add a note for the care team to review before the next visit.',
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 14,
                              fontWeight: FontWeight.w400,
                              height: 20 / 14,
                              color: Color(0xFF494552),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Add Comment Action Button (Node 10:1810)
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      Navigator.pushNamed(
                        context,
                        AppRoutes.addAddendum,
                        arguments: {
                          'patient': _activePatient,
                          if (_recordsList.isNotEmpty)
                            'medicalRecordId': _recordsList.first['id']?.toString(),
                        },
                      );
                    },
                    borderRadius: BorderRadius.circular(9999),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF28006D),
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: const [
                            Icon(Icons.add, color: Colors.white, size: 18),
                            SizedBox(width: 8),
                            Text(
                              'Add internal comment',
                              style: TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // CARD 6: CURRENT MEDICATIONS (Node 10:1814)
  // ==========================================
  Widget _buildCurrentMedicationsCard(BuildContext context) {
    List<Widget> medWidgets = [];
    if (_medications.isNotEmpty) {
      final displayMeds = _medications.take(2).toList();
      for (int i = 0; i < displayMeds.length; i++) {
        final med = displayMeds[i];
        final name = med['drugName']?.toString() ??
            med['name']?.toString() ??
            med['medicationName']?.toString() ??
            med['title']?.toString() ??
            'Prescription';
        final dose = med['dosage']?.toString() ?? '';
        final freq = med['frequency']?.toString() ??
            med['description']?.toString() ??
            med['notes']?.toString() ??
            'As directed';
        final sub = dose.isNotEmpty ? '$dose • $freq' : freq;

        if (i > 0) medWidgets.add(const SizedBox(height: 12));
        medWidgets.add(
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: const Color(0xFFF3F4F5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE1E3E4), width: 1),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          height: 24 / 16,
                          color: Color(0xFF191C1D),
                        ),
                      ),
                      Text(
                        sub,
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                          height: 20 / 14,
                          color: Color(0xFF494552),
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.info_outline_rounded,
                  size: 20,
                  color: Color(0xFF494552),
                ),
              ],
            ),
          ),
        );
      }
    } else {
      medWidgets = [
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F4F5),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE1E3E4), width: 1),
          ),
          child: const Center(
            child: Text(
              'No active medications recorded',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Color(0xFF494552),
              ),
            ),
          ),
        ),
      ];
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 1,
            offset: Offset(0, 1),
          ),
        ],
      ),
      padding: const EdgeInsets.all(21),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row (Node 10:1815)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: const [
                    Icon(
                      Icons.medication_outlined,
                      size: 22,
                      color: Color(0xFF28006D),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Current Medications',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          height: 24 / 16,
                          color: Color(0xFF191C1D),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () {
                  Navigator.pushNamed(
                    context,
                    AppRoutes.prescriptionHistory,
                    arguments: _activePatient,
                  );
                },
                child: const Text(
                  'VIEW ALL',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                    height: 16 / 12,
                    color: Color(0xFF28006D),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),
          ...medWidgets,
        ],
      ),
    );
  }

  // ==========================================
  // CARD 7: INSURANCE SUMMARY (Node 10:1840)
  // ==========================================
  Widget _buildInsuranceCard() {
    if (_insuranceCards.isEmpty) {
      return Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0D000000),
              blurRadius: 2,
              offset: Offset(0, 1),
            ),
          ],
        ),
        padding: const EdgeInsets.all(21),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.shield_outlined, size: 20, color: Color(0xFF006971)),
                SizedBox(width: 8),
                Text(
                  'Insurance',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF191C1D),
                  ),
                ),
              ],
            ),
            SizedBox(height: 14),
            Text(
              'No insurance policies on file.',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 14,
                color: Color(0xFF7A7583),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: _insuranceCards.map((ins) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _buildSingleInsuranceCard(ins),
        );
      }).toList(),
    );
  }

  Widget _buildSingleInsuranceCard(Map<String, dynamic> insuranceItem) {
    String provName = insuranceItem['providerName']?.toString() ?? 'Health Insurance';
    final rawPol = insuranceItem['policyNumber']?.toString() ?? '';
    String polNumber = rawPol.isNotEmpty
        ? (rawPol.length > 4
            ? 'Policy: ••••${rawPol.substring(rawPol.length - 4)}'
            : 'Policy: #$rawPol')
        : 'Active Plan';
    String status = insuranceItem['status']?.toString() ?? 'Active';
    bool isActive = (status.toUpperCase() == 'ACTIVE');
    String? resolveImgUrl(dynamic raw) {
      if (raw == null || raw.toString().isEmpty) return null;
      final s = raw.toString();
      return s.startsWith('http') ? s : 'http://127.0.0.1:3001$s';
    }

    final String? cardFrontUrl = resolveImgUrl(
      insuranceItem['documentUrl'] ??
          insuranceItem['cardFrontUrl'] ??
          insuranceItem['frontImageUrl'] ??
          insuranceItem['storageUrl'],
    );
    final String? cardBackUrl = resolveImgUrl(
      insuranceItem['cardBackUrl'] ??
          insuranceItem['backImageUrl'] ??
          insuranceItem['backDocumentUrl'],
    );
    final authHeaders = _authToken != null && _authToken!.isNotEmpty
        ? <String, String>{'Authorization': 'Bearer $_authToken'}
        : null;

    return GestureDetector(
      onTap: () {
        if (cardFrontUrl != null || cardBackUrl != null) {
          showDialog(
            context: context,
            builder: (ctx) => Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: const EdgeInsets.all(16),
              child: Stack(
                alignment: Alignment.topRight,
                children: [
                  SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (cardFrontUrl != null)
                          InteractiveViewer(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Image.network(
                                cardFrontUrl,
                                headers: authHeaders,
                                fit: BoxFit.contain,
                                errorBuilder: (_, _, _) => Container(
                                  padding: const EdgeInsets.all(24),
                                  color: Colors.white,
                                  child: const Text('Insurance card front preview unavailable'),
                                ),
                              ),
                            ),
                          ),
                        if (cardFrontUrl != null && cardBackUrl != null)
                          const SizedBox(height: 12),
                        if (cardBackUrl != null)
                          InteractiveViewer(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Image.network(
                                cardBackUrl,
                                headers: authHeaders,
                                fit: BoxFit.contain,
                                errorBuilder: (_, _, _) => Container(
                                  padding: const EdgeInsets.all(24),
                                  color: Colors.white,
                                  child: const Text('Insurance card back preview unavailable'),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white, size: 28),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
            ),
          );
        }
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0D000000),
              blurRadius: 2,
              offset: Offset(0, 1),
            ),
          ],
        ),
        padding: const EdgeInsets.all(21),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Heading (Node 10:1841)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: const [
                    Icon(Icons.shield_outlined, size: 20, color: Color(0xFF006971)),
                    SizedBox(width: 8),
                    Text(
                      'Insurance',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        height: 24 / 16,
                        color: Color(0xFF191C1D),
                      ),
                    ),
                  ],
                ),
                if (cardFrontUrl != null || cardBackUrl != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Icon(Icons.visibility_outlined, size: 14, color: Color(0xFF006971)),
                      SizedBox(width: 4),
                      Text(
                        'View Card',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF006971),
                        ),
                      ),
                    ],
                  ),
              ],
            ),

            const SizedBox(height: 14),

            // Insurance Details Row (Node 10:1846)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        provName,
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.1,
                          height: 20 / 14,
                          color: Color(0xFF191C1D),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        polNumber,
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                          height: 20 / 14,
                          color: Color(0xFF494552),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isActive ? const Color(0xFF76F1FF) : const Color(0xFFEDEEEF),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_outline_rounded,
                        size: 13,
                        color: isActive ? const Color(0xFF006D76) : const Color(0xFF494552),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        status,
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.5,
                          height: 16 / 12,
                          color: isActive ? const Color(0xFF006D76) : const Color(0xFF494552),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // CARD 8: CARE TEAM & CONTACTS (Node 10:1856)
  // ==========================================
  Widget _buildCareTeamCard() {
    String physName = _doctorName;
    String emName = 'None on file';

    if (_patientDetail != null && _patientDetail!['emergencyContact'] is Map) {
      final em = _patientDetail!['emergencyContact'] as Map<String, dynamic>;
      final n = em['name']?.toString() ?? '';
      final rel = em['relationship']?.toString() ?? '';
      final ph = em['phone']?.toString() ?? '';
      emName = rel.isNotEmpty ? '$n ($rel)' : n;
      if (ph.isNotEmpty) emName = '$emName • $ph';
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 1,
            offset: Offset(0, 1),
          ),
        ],
      ),
      padding: const EdgeInsets.all(21),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Heading (Node 10:1858)
          const Text(
            'Care Team & Contacts',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.w600,
              height: 24 / 16,
              color: Color(0xFF191C1D),
            ),
          ),

          const SizedBox(height: 16),

          // Primary Physician (Node 10:1860)
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: Color(0xFF3F1D8B),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Icon(
                    Icons.medical_services_outlined,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'PRIMARY PHYSICIAN',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.6,
                        height: 16 / 12,
                        color: Color(0xFF494552),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      physName,
                      style: const TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.1,
                        height: 20 / 14,
                        color: Color(0xFF191C1D),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Emergency Contact (Node 10:1869)
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: Color(0xFFE1E3E4),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Icon(
                    Icons.phone_outlined,
                    color: Color(0xFF494552),
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'EMERGENCY CONTACT',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.6,
                        height: 16 / 12,
                        color: Color(0xFF494552),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      emName,
                      style: const TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.1,
                        height: 20 / 14,
                        color: Color(0xFF191C1D),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================
  // ACTION BUTTONS (Nodes 10:1885 & 10:1881)
  // ==========================================
  Widget _buildActionButtons(BuildContext context, Patient patient) {
    return Column(
      children: [
        // 1. Refer a Doctor Gradient Capsule (Node 10:1885)
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              Navigator.pushNamed(
                context,
                AppRoutes.createReferral,
                arguments: patient,
              );
            },
            borderRadius: BorderRadius.circular(9999),
            child: Container(
              width: double.infinity,
              height: 48,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                ),
                borderRadius: BorderRadius.circular(9999),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x335B14B8),
                    blurRadius: 8,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: const Center(
                child: Text(
                  'Refer a Doctor',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    height: 24 / 16,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),

        const SizedBox(height: 12),

        // 2. Write Prescription Outlined Capsule
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              Navigator.pushNamed(
                context,
                AppRoutes.prescriptionBuilder,
                arguments: patient,
              );
            },
            borderRadius: BorderRadius.circular(9999),
            child: Container(
              width: double.infinity,
              height: 48,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(9999),
                border: Border.all(color: const Color(0xFF5B14B8), width: 1),
              ),
              child: const Center(
                child: Text(
                  'Write Prescription',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF5B14B8),
                  ),
                ),
              ),
            ),
          ),
        ),

        const SizedBox(height: 12),

        // 3. View Health Records Outlined Capsule (Node 10:1881)
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () {
              Navigator.pushNamed(
                context,
                AppRoutes.medicalRecords,
                arguments: patient,
              );
            },
            borderRadius: BorderRadius.circular(9999),
            child: Container(
              width: double.infinity,
              height: 48,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(9999),
                border: Border.all(color: const Color(0xFF7A7583), width: 1),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    Icon(
                      Icons.folder_open_outlined,
                      size: 20,
                      color: Color(0xFF191C1D),
                    ),
                    SizedBox(width: 8),
                    Text(
                      'View Health Records',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.1,
                        height: 20 / 14,
                        color: Color(0xFF191C1D),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.pushNamed(
                    context,
                    AppRoutes.treatmentOfferCreate,
                    arguments: patient,
                  );
                },
                icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                label: const Text(
                  'Create Treatment Offer',
                  overflow: TextOverflow.ellipsis,
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF5B14B8),
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFF5B14B8), width: 1),
                  minimumSize: const Size(0, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9999),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.pushNamed(
                    context,
                    AppRoutes.treatmentOffers,
                    arguments: patient,
                  );
                },
                icon: const Icon(Icons.assignment_outlined, size: 18),
                label: const Text(
                  'Treatment Offers',
                  overflow: TextOverflow.ellipsis,
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF006971),
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFF006971), width: 1),
                  minimumSize: const Size(0, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(9999),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ==========================================
  // FLOATING BOTTOM NAVIGATION (Node 10:1636)
  // ==========================================
  Widget _buildBottomNav(BuildContext context) {
    return Container(
      width: 351,
      height: 82,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(
          color: const Color(0x4DCBC4D4), // rgba(203,196,212,0.3)
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000), // rgba(0,0,0,0.1)
            offset: Offset(0, 20),
            blurRadius: 25,
            spreadRadius: -5,
          ),
          BoxShadow(
            color: Color(0x1A000000),
            offset: Offset(0, 8),
            blurRadius: 10,
            spreadRadius: -6,
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              // 1. Home (Node 10:1660)
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    Navigator.pushNamedAndRemoveUntil(
                      context,
                      AppRoutes.dashboard,
                      (route) => false,
                    );
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Icon(
                        Icons.grid_view_rounded,
                        size: 20,
                        color: Color(0xFF006D76),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Home',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          height: 15 / 10,
                          color: Color(0xFF006D76),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // 2. Patients (Active cyan pill) (Node 10:1653)
              Expanded(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF76F1FF),
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(
                          Icons.people_alt_rounded,
                          size: 16,
                          color: Color(0xFF494552),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Patients',
                          style: TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            height: 15 / 10,
                            color: Color(0xFF494552),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Spacer for center elevated QR button
              const SizedBox(width: 56),

              // 4. Schedule (Node 10:1638)
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    Navigator.pushNamed(
                      context,
                      AppRoutes.appointmentsOverview,
                    );
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Icon(
                        Icons.calendar_today_outlined,
                        size: 18,
                        color: Color(0xFF494552),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Schedule',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          height: 15 / 10,
                          color: Color(0xFF494552),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // 5. Profile (Node 10:1643)
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    Navigator.pushNamed(context, AppRoutes.doctorProfile);
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Icon(
                        Icons.person_outline_rounded,
                        size: 18,
                        color: Color(0xFF494552),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Profile',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          height: 15 / 10,
                          color: Color(0xFF494552),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // 3. Elevated Center QR Scan Button (Node 10:1648)
          Positioned(
            top: -16,
            child: GestureDetector(
              onTap: () {
                Navigator.pushNamed(context, AppRoutes.cameraPermission);
              },
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: const Color(0xFF5B14B8),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFF8F9FF), width: 4),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x40000000), // rgba(0,0,0,0.25)
                      offset: Offset(0, 12),
                      blurRadius: 25,
                    ),
                  ],
                ),
                child: const Center(
                  child: Icon(
                    Icons.qr_code_scanner_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
