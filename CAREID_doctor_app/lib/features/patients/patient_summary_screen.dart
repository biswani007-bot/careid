import 'package:flutter/material.dart';
import '../../core/widgets/app_bottom_nav.dart';
import '../../core/routes/app_routes.dart';
import '../../core/services/session_service.dart';
import '../../core/widgets/patient_avatar_helper.dart';
import '../../data/models/clinical_models.dart';
import '../../data/services/careid_api_services.dart';

/// Exact implementation of Figma Node 10:1346
/// "Patient Summary - Quick Review"
class PatientSummaryScreen extends StatefulWidget {
  final Patient? patientArg;

  const PatientSummaryScreen({super.key, this.patientArg});

  @override
  State<PatientSummaryScreen> createState() => _PatientSummaryScreenState();
}

class _PatientSummaryScreenState extends State<PatientSummaryScreen> {
  Patient? _livePatient;
  Map<String, dynamic>? _patientDetail;
  Map<String, dynamic>? _latestVitals;
  List<Map<String, dynamic>> _medications = [];
  Map<String, dynamic>? _insurance;
  String _doctorName = 'Dr. Attending Physician';
  bool _isLoading = false;
  String? _loadedSubjectKey;

  @override
  void initState() {
    super.initState();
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

  String _subjectKeyFor(Patient p) =>
      '${p.isFamilyMember ? 'FAMILY_MEMBER' : 'SELF'}:${p.resolvedBookingAccountId}:${p.familyMemberId ?? 'SELF'}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final patient = _resolvePatient(context);
    if (patient == null) {
      _livePatient = null;
      _loadedSubjectKey = null;
      return;
    }
    final key = _subjectKeyFor(patient);
    if (_loadedSubjectKey != key) {
      _loadedSubjectKey = key;
      _livePatient = patient;
      _patientDetail = null;
      _latestVitals = null;
      _medications = [];
      _insurance = null;
      _loadPatientData(patient);
    }
  }

  Future<void> _loadPatientData(Patient patient) async {
    if (patient.id.isNotEmpty && !patient.id.startsWith('p-figma')) {
      setState(() => _isLoading = true);
      try {
        final docService = DoctorService();
        final isFamily = patient.isFamilyMember;
        final fmId = patient.familyMemberId ?? '';

        Map<String, dynamic> detail = {};
        List<Map<String, dynamic>> vitalsList = [];
        List<Map<String, dynamic>> prescList = [];
        List<Map<String, dynamic>> insList = [];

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
          ]);
          detail = results[0] as Map<String, dynamic>;
          vitalsList = results[1] as List<Map<String, dynamic>>;
          prescList = results[2] as List<Map<String, dynamic>>;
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
          ]);
          detail = results[0] as Map<String, dynamic>;
          vitalsList = results[1] as List<Map<String, dynamic>>;
          prescList = results[2] as List<Map<String, dynamic>>;
          insList = results[3] as List<Map<String, dynamic>>;
        }

        if (mounted) {
          // Flatten active medications from prescriptions
          final List<Map<String, dynamic>> activeMeds = [];
          for (final presc in prescList) {
            final items = (presc['medications'] as List?) ?? (presc['items'] as List?);
            if (items != null) {
              for (final it in items) {
                if (it is Map<String, dynamic>) {
                  activeMeds.add(it);
                }
              }
            }
          }

          setState(() {
            _patientDetail = detail.isNotEmpty ? detail : null;
            _latestVitals = vitalsList.isNotEmpty ? vitalsList.first : null;
            _medications = activeMeds;
            _insurance = insList.isNotEmpty ? insList.first : null;
            _isLoading = false;
          });
        }
        return;
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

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

  Patient? _resolvePatient(BuildContext context) {
    if (widget.patientArg != null) return widget.patientArg!;
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Patient) {
      return args;
    } else if (args is String && args.isNotEmpty) {
      return Patient(
        id: args,
        name: 'CareID Patient',
        age: 0,
        gender: 'Not Specified',
        bloodGroup: '',
        careId: '',
      );
    } else if (args is Map) {
      if (args['patient'] is Patient) {
        return args['patient'] as Patient;
      }
      final fmId = args['familyMemberId']?.toString();
      final subjType = (args['clinicalSubjectType'] ??
              args['recipientType'] ??
              ((fmId != null && fmId.isNotEmpty) ? 'FAMILY_MEMBER' : 'SELF'))
          .toString()
          .toUpperCase();
      final isFam = subjType == 'FAMILY_MEMBER' || (fmId != null && fmId.isNotEmpty);
      final bookingId = (args['bookingAccountId'] ??
              args['patientProfileId'] ??
              (!isFam ? args['id'] : null))
          ?.toString();
      final id = (args['clinicalSubjectId'] ?? (isFam ? fmId : bookingId) ?? args['id'])?.toString() ?? '';
      if (id.isNotEmpty) {
        return Patient(
          id: id,
          name: (args['clinicalSubjectName'] ?? args['patientName'] ?? args['fullName'] ?? 'CareID Patient').toString(),
          age: 0,
          gender: 'Not Specified',
          bloodGroup: '',
          careId: '',
          clinicalSubjectType: isFam ? 'FAMILY_MEMBER' : 'SELF',
          clinicalSubjectId: id,
          familyMemberId: isFam ? fmId : null,
          bookingAccountId: bookingId,
          guardianName: args['guardianName']?.toString(),
          relationship: args['relationship']?.toString(),
        );
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final patient = _resolvePatient(context);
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
                        const Icon(Icons.person_search_outlined, size: 52, color: Color(0xFF7A7583)),
                        const SizedBox(height: 12),
                        const Text(
                          'No Patient Selected',
                          style: TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF191C1D),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Select a patient or scan a CareID QR code to view a clinical summary.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 14,
                            color: Color(0xFF494552),
                          ),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: () => Navigator.pushNamed(context, AppRoutes.patientDirectory),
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

    // Prefer live backend data if available
    List<String> allergies = patient.allergies;
    if (_patientDetail != null && _patientDetail!['knownAllergies'] is List) {
      final list = (_patientDetail!['knownAllergies'] as List).map((e) => e.toString()).toList();
      if (list.isNotEmpty) allergies = list;
    } else if (_patientDetail != null && _patientDetail!['allergies'] is List) {
      final list = (_patientDetail!['allergies'] as List).map((e) => e.toString()).toList();
      if (list.isNotEmpty) allergies = list;
    }

    return Scaffold(
      // Gradient background matching Figma node 10:1346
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
                    // Top App Bar (Node 10:1347)
                    _buildTopAppBar(context),
                    if (_isLoading)
                      const LinearProgressIndicator(minHeight: 2),

                    // Scrollable Cards List
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 24, 16, 130),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 358),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // 1. Patient Profile Card (Node 10:1359)
                                _buildProfileCard(patient),

                                const SizedBox(height: 16),

                                // 2. Known Allergies Alert Card (Node 10:1377)
                                _buildAllergiesCard(allergies),

                                const SizedBox(height: 16),

                                // 3. Insurance Status Card (Node 10:1390)
                                _buildInsuranceCard(),

                                const SizedBox(height: 16),

                                // 4. Clinical Assignment Card (Node 10:1400)
                                _buildClinicalAssignmentCard(),

                                const SizedBox(height: 16),

                                // 5. Current Medications Card (Node 10:1426)
                                _buildMedicationsCard(),

                                const SizedBox(height: 16),

                                // 6. Recent Vitals Trend Card (Node 10:1448)
                                _buildVitalsCard(),

                                const SizedBox(height: 16),

                                // 7. Action Pad (Nodes 10:1476 & 10:1481)
                                _buildActionPad(context, patient),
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

            // Bottom Navigation Shell (Node 10:1486)
            _buildBottomNavigationShell(context),
          ],
        ),
      ),
    );
  }

  /// Top App Bar matching Figma node 10:1347
  Widget _buildTopAppBar(BuildContext context) {
    return Container(
      height: 64,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: Color(0xFFF8F9FA),
        boxShadow: [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            blurRadius: 1,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Left: Back button & Title (node 10:1348)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: () => Navigator.maybePop(context),
                behavior: HitTestBehavior.opaque,
                child: const SizedBox(
                  width: 32,
                  height: 32,
                  child: Center(
                    child: Icon(
                      Icons.arrow_back_rounded,
                      size: 22,
                      color: Color(0xFF28006D),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              const Text(
                'Patient Summary',
                style: TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF28006D),
                  height: 1.4,
                ),
              ),
            ],
          ),

          // Right: Notification Bell Button (node 10:1354)
          GestureDetector(
            onTap: () {
              Navigator.pushNamed(context, AppRoutes.notificationCenter);
            },
            behavior: HitTestBehavior.opaque,
            child: const SizedBox(
              width: 32,
              height: 36,
              child: Center(
                child: Icon(
                  Icons.notifications_none_rounded,
                  size: 24,
                  color: Color(0xFF28006D),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Patient Profile Image & Primary Meta Card matching Figma node 10:1359
  Widget _buildProfileCard(Patient patient) {
    final photoUrl = _getAuthorizedPhotoUrl(patient);
    final calculatedAge = _calculateAge(patient);
    final ageText = calculatedAge != null ? '$calculatedAge Years' : 'Age Unavailable';

    final bloodText = patient.bloodGroup.trim().isEmpty
        ? 'Not Specified'
        : PatientAvatarHelper.formatBloodGroup(patient.bloodGroup);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000), // rgba(0,0,0,0.04)
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
          BoxShadow(
            color: Color(0x05000000), // rgba(0,0,0,0.02)
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Avatar 160x160 with Verified Badge (Nodes 10:1360 - 10:1364)
          Center(
            child: SizedBox(
              width: 160,
              height: 160,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 160,
                    height: 160,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFFE8DDFF),
                        width: 4,
                      ),
                      color: const Color(0xFFEDEEEF),
                    ),
                    child: PatientAvatarHelper.buildAvatar(
                      name: patient.name,
                      photoUrl: photoUrl,
                      radius: 68,
                      backgroundColor: const Color(0xFFE8DDFF),
                      textColor: const Color(0xFF28006D),
                    ),
                  ),

                  // Verified Badge Dot at bottom-right (Node 10:1363)
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: const Color(0xFF28006D),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 4),
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.verified_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Heading 2: Patient Name (Node 10:1366)
          Text(
            patient.name,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.normal,
              color: Color(0xFF191C1D),
              height: 1.5,
            ),
            textAlign: TextAlign.center,
          ),

          if (patient.isFamilyMember) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFE8DDFF),
                borderRadius: BorderRadius.circular(9999),
              ),
              child: Text(
                patient.relationship != null && patient.relationship!.isNotEmpty
                    ? 'FAMILY_MEMBER • ${patient.relationship}'
                    : 'FAMILY_MEMBER',
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF4B2AAD),
                ),
              ),
            ),
            if (patient.guardianName != null && patient.guardianName!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Booked / Managed by ${patient.guardianName}',
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 12,
                    color: Color(0xFF494552),
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
          ],

          // Patient Care ID (Node 10:1368)
          Text(
            'CR-ID: ${patient.careId}',
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.normal,
              color: Color(0xFF494552),
              height: 1.5,
            ),
            textAlign: TextAlign.center,
          ),

          const SizedBox(height: 20),

          // Demographic Pills (Node 10:1370)
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              // Age Pill (Node 10:1371)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFEDEEEF),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Text(
                  ageText,
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.5,
                    color: Color(0xFF191C1D),
                    height: 1.33,
                  ),
                ),
              ),

              // Gender Pill (Node 10:1373)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFEDEEEF),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Text(
                  patient.gender,
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.5,
                    color: Color(0xFF191C1D),
                    height: 1.33,
                  ),
                ),
              ),

              // Blood Group Pill (Node 10:1375)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF76F1FF),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Text(
                  bloodText,
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                    color: Color(0xFF006D76),
                    height: 1.33,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Known Allergies Alert Card matching Figma node 10:1377
  Widget _buildAllergiesCard(List<String> allergies) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0x33FFDAD6), // rgba(255,218,214,0.2)
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFFFDAD6), width: 1),
      ),
      padding: const EdgeInsets.all(21),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Warning Icon + Title (node 10:1378)
          Row(
            children: const [
              Icon(
                Icons.warning_amber_rounded,
                size: 20,
                color: Color(0xFFBA1A1A),
              ),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Known Allergies',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 16,
                    fontWeight: FontWeight.normal,
                    color: Color(0xFFBA1A1A),
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Allergy Chips Row (node 10:1383)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: allergies.map((allergy) {
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFBA1A1A),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  allergy,
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.5,
                    color: Colors.white,
                    height: 1.33,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  /// Insurance Status Card matching Figma node 10:1390
  Widget _buildInsuranceCard() {
    String providerName = _livePatient?.isFamilyMember == true
        ? 'Dependent Subject (Guardian Account)'
        : 'No Active Policy';
    if (_livePatient?.isFamilyMember != true &&
        _insurance != null &&
        _insurance!['providerName'] != null) {
      providerName = _insurance!['providerName'].toString();
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: const Border(
          left: BorderSide(color: Color(0xFF006971), width: 4),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
          BoxShadow(
            color: Color(0x05000000),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.only(left: 24, right: 20, top: 20, bottom: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'INSURANCE STATUS',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.6,
                    color: Color(0xFF494552),
                    height: 1.33,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  providerName,
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 16,
                    fontWeight: FontWeight.normal,
                    color: Color(0xFF191C1D),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const Icon(Icons.shield_outlined, size: 26, color: Color(0xFF006971)),
        ],
      ),
    );
  }

  /// Clinical Assignment Card matching Figma node 10:1400
  Widget _buildClinicalAssignmentCard() {
    String physName = _doctorName;
    String emName = 'None on file';
    String emPhone = '';

    if (_patientDetail != null && _patientDetail!['emergencyContact'] is Map) {
      final em = _patientDetail!['emergencyContact'] as Map<String, dynamic>;
      final n = em['name']?.toString() ?? '';
      final rel = em['relationship']?.toString() ?? '';
      emName = rel.isNotEmpty ? '$n ($rel)' : n;
      emPhone = em['phone']?.toString() ?? '';
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
          BoxShadow(
            color: Color(0x05000000),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Title (node 10:1401)
          Row(
            children: const [
              Icon(
                Icons.medical_services_outlined,
                size: 20,
                color: Color(0xFF28006D),
              ),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Clinical Assignment',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 16,
                    fontWeight: FontWeight.normal,
                    color: Color(0xFF28006D),
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Primary Physician Item (node 10:1406)
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: Color(0xFFE8DDFF),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Icon(
                    Icons.health_and_safety_rounded,
                    size: 20,
                    color: Color(0xFF28006D),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Primary Physician',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.5,
                        color: Color(0xFF494552),
                        height: 1.33,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      physName,
                      style: const TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF191C1D),
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Emergency Contact Item (node 10:1415)
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: Color(0xFF87F3FF),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Icon(
                    Icons.phone_rounded,
                    size: 18,
                    color: Color(0xFF006971),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Emergency Contact',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.5,
                        color: Color(0xFF494552),
                        height: 1.33,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      emName,
                      style: const TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF191C1D),
                        height: 1.5,
                      ),
                    ),
                    if (emPhone.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        emPhone,
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.5,
                          color: Color(0xFF006971),
                          height: 1.33,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Current Medications Card matching Figma node 10:1426
  Widget _buildMedicationsCard() {
    List<Widget> medWidgets = [];
    if (_medications.isNotEmpty) {
      final displayMeds = _medications.take(2).toList();
      for (int i = 0; i < displayMeds.length; i++) {
        final med = displayMeds[i];
        final name = med['drugName']?.toString() ?? 'Medication';
        final dose = med['dosage']?.toString() ?? '';
        final freq = med['frequency']?.toString() ?? 'As directed';
        final title = dose.isNotEmpty ? '$name $dose' : name;

        if (i > 0) medWidgets.add(const SizedBox(height: 8));
        medWidgets.add(
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: const Color(0xFFF3F4F5),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF191C1D),
                          height: 1.5,
                        ),
                      ),
                      Text(
                        freq,
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.5,
                          color: Color(0xFF494552),
                          height: 1.33,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.check_circle_outline_rounded,
                  size: 20,
                  color: Color(0xFF006971),
                ),
              ],
            ),
          ),
        );
      }
    } else {
      medWidgets = [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F4F5),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
          ),
          child: const Center(
            child: Text(
              'No active prescriptions recorded',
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
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
          BoxShadow(
            color: Color(0x05000000),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Title (node 10:1427)
          Row(
            children: const [
              Icon(
                Icons.assignment_outlined,
                size: 20,
                color: Color(0xFF28006D),
              ),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Current Medications',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 16,
                    fontWeight: FontWeight.normal,
                    color: Color(0xFF28006D),
                    height: 1.5,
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

  /// Recent Vitals Trend Card matching Figma node 10:1448
  Widget _buildVitalsCard() {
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
        hrVal = '${_latestVitals!['pulseBpm']} bpm';
      }
      if (_latestVitals!['oxygenSaturation'] != null) {
        spo2Val = '${_latestVitals!['oxygenSaturation']}%';
      }
      if (_latestVitals!['temperatureC'] != null) {
        final c = double.tryParse(_latestVitals!['temperatureC'].toString());
        if (c != null) {
          final f = (c * 9 / 5) + 32;
          tempVal = '${f.toStringAsFixed(1)}°F';
        }
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
          BoxShadow(
            color: Color(0x05000000),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Title (node 10:1449)
          const Text(
            'Recent Vitals Trend',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.normal,
              color: Color(0xFF191C1D),
              height: 1.5,
            ),
          ),

          const SizedBox(height: 16),

          // 2x2 Grid (node 10:1451)
          Row(
            children: [
              // Tile 1: BP (node 10:1452)
              Expanded(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 14.5),
                  decoration: BoxDecoration(
                    color: const Color(0x4DE8DDFF), // rgba(232, 221, 255, 0.3)
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'BP',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.5,
                          color: Color(0xFF4F319C),
                          height: 1.33,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        bpVal,
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF191C1D),
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Stable',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.5,
                          color: Color(0xFF006971),
                          height: 1.33,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 16),

              // Tile 2: Heart Rate (node 10:1458)
              Expanded(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 14.5),
                  decoration: BoxDecoration(
                    color: const Color(0x4D87F3FF), // rgba(135, 243, 255, 0.3)
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Heart Rate',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.5,
                          color: Color(0xFF004F55),
                          height: 1.33,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hrVal,
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF191C1D),
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Normal',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.5,
                          color: Color(0xFF006971),
                          height: 1.33,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          Row(
            children: [
              // Tile 3: SpO2 (node 10:1464)
              Expanded(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 14.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEDEEEF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'SpO2',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.5,
                          color: Color(0xFF494552),
                          height: 1.33,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        spo2Val,
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF191C1D),
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Optimal',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.5,
                          color: Color(0xFF006971),
                          height: 1.33,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 16),

              // Tile 4: Temp (node 10:1470)
              Expanded(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 14.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEDEEEF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Temp',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.5,
                          color: Color(0xFF494552),
                          height: 1.33,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tempVal,
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF191C1D),
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Normal',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.5,
                          color: Color(0xFF006971),
                          height: 1.33,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Action Pad matching Figma nodes 10:1476 and 10:1481
  Widget _buildActionPad(BuildContext context, Patient patient) {
    return Column(
      children: [
        // Primary Button: "Open Full Profile" (node 10:1477)
        GestureDetector(
          onTap: () {
            Navigator.pushNamed(
              context,
              AppRoutes.patientProfile,
              arguments: patient,
            );
          },
          behavior: HitTestBehavior.opaque,
          child: Container(
            height: 40,
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
              ),
              borderRadius: BorderRadius.circular(9999),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                Icon(
                  Icons.assignment_ind_outlined,
                  size: 20,
                  color: Colors.white,
                ),
                SizedBox(width: 8),
                Text(
                  'Open Full Profile',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 16,
                    fontWeight: FontWeight.normal,
                    color: Colors.white,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 12),

        // Secondary Action: "Scan Another QR" (node 10:1482)
        GestureDetector(
          onTap: () {
            Navigator.pushNamed(context, AppRoutes.cameraPermission);
          },
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: const [
                Icon(
                  Icons.qr_code_scanner_rounded,
                  size: 20,
                  color: Color(0xFF28006D),
                ),
                SizedBox(width: 8),
                Text(
                  'Scan Another QR',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 16,
                    fontWeight: FontWeight.normal,
                    color: Color(0xFF28006D),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Bottom Navigation Shell matching Figma node 10:1486
  Widget _buildBottomNavigationShell(BuildContext context) {
    return const Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: AppBottomNav(currentIndex: 1),
    );
  }
}
